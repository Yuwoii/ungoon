package ch.phish.ungoon.features.help

import android.content.ContentResolver
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.net.Uri
import ch.phish.ungoon.app.PrivateFolder
import ch.phish.ungoon.app.WhyMediaFolder
import ch.phish.ungoon.core.notes.WhyMediaKind
import ch.phish.ungoon.core.notes.WhyMediaRef
import ch.phish.ungoon.core.notes.WhyMediaRejection
import ch.phish.ungoon.core.notes.WhyMediaRules
import ch.phish.ungoon.core.notes.WhyMediaScope
import ch.phish.ungoon.state.AppCore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.util.UUID
import kotlin.math.max
import kotlin.math.roundToInt

/** X4-ImportFailed: one message per reason, nothing added. */
internal enum class ImportFailure { TOO_LONG, FILE_TYPE, LIMIT, SAVE_FAILED }

/** What a picked item is, from its type. Null: neither a photo nor a video (X4 "This file type can't be used."). */
internal fun mediaKindOf(mimeType: String?): WhyMediaKind? = when {
    mimeType == null -> null
    mimeType.startsWith("image/") -> WhyMediaKind.PHOTO
    mimeType.startsWith("video/") -> WhyMediaKind.VIDEO
    else -> null
}

/** The why-media files: the same folder the app core sweeps and erases. */
internal fun whyMediaFolder(core: AppCore, context: Context): File =
    ((core.services.whyMedia as? WhyMediaFolder)?.folder ?: PrivateFolder(context).whyMedia).apply { mkdirs() }

/** The stored file of an item: `<id>.jpg` for a photo, `<id>.mp4` for a video (SO-3 naming, see [WhyMediaFolder]). */
internal fun mediaFile(folder: File, ref: WhyMediaRef): File =
    File(folder, "${ref.id}.${if (ref.kind == WhyMediaKind.PHOTO) PHOTO_EXT else VIDEO_EXT}")

/** A still of a video, made at import, for the thumbnail. */
internal fun posterFile(folder: File, id: UUID): File = File(folder, "$id.$POSTER_EXT")

private const val PHOTO_EXT = "jpg"
private const val VIDEO_EXT = "mp4"
private const val POSTER_EXT = "poster.jpg"
private const val JPEG_QUALITY = 90
private const val POSTER_PIXELS = 512
private const val BUFFER_BYTES = 1 shl 20

/**
 * SO-3 import, all on this phone. A photo is decoded and written again as a plain JPEG: no EXIF survives, so no place
 * or camera data is kept. A video is copied track by track into a new MP4 without any metadata (no place); it is
 * not shrunk (no transcoding on this phone). Videos over 60 s are refused, there is no trimming.
 */
/** How far a copy is, 0..1, from the sample time and the length (both in µs). Unknown length: 0. */
internal fun importProgress(sampleMicros: Long, durationMicros: Long): Float =
    if (durationMicros <= 0) 0f else (sampleMicros.toFloat() / durationMicros).coerceIn(0f, 1f)

internal class WhyMediaImporter(private val core: AppCore, private val resolver: ContentResolver, private val folder: File) {
    /**
     * Null = added. [mimeType]: what the picker says the item is. [onProgress]: 0..1 while a video is copied
     * (X4-Importing), from a background thread; a photo is one quick step and reports none.
     */
    suspend fun import(
        uri: Uri,
        scope: WhyMediaScope,
        mimeType: String? = resolver.getType(uri),
        onProgress: (Float) -> Unit = {},
    ): ImportFailure? {
        val journal = core.journal
        // Read before the copy: an erase during the import makes addWhyMedia refuse and delete the file.
        val era = journal.era
        if (!journal.canAddWhyMedia(scope)) return ImportFailure.LIMIT
        val kind = mediaKindOf(mimeType) ?: return ImportFailure.FILE_TYPE
        val id = UUID.randomUUID()
        val stored = withContext(Dispatchers.IO) {
            try {
                if (kind == WhyMediaKind.PHOTO) storePhoto(uri, id) else storeVideo(uri, id, onProgress)
            } catch (_: IOException) {
                Stored.Failed(ImportFailure.SAVE_FAILED)
            } catch (_: SecurityException) {
                Stored.Failed(ImportFailure.SAVE_FAILED)
            } catch (_: IllegalArgumentException) {
                Stored.Failed(ImportFailure.FILE_TYPE)
            } catch (_: IllegalStateException) {
                // MediaMuxer / MediaExtractor: a format MP4 cannot hold.
                Stored.Failed(ImportFailure.FILE_TYPE)
            }
        }
        val failure = (stored as? Stored.Failed)?.reason
        if (failure != null) {
            deleteFiles(id)
            return failure
        }
        val seconds = (stored as Stored.Done).durationSeconds
        val ref = WhyMediaRef(kind, scope, core.device.now(), id, durationSeconds = seconds)
        if (journal.addWhyMedia(ref, era)) return null
        // Full now, or erased meanwhile: the journal refused it, so no file may stay behind.
        deleteFiles(id)
        return ImportFailure.LIMIT
    }

    private sealed interface Stored {
        data class Done(val durationSeconds: Double?) : Stored
        data class Failed(val reason: ImportFailure) : Stored
    }

    private fun storePhoto(uri: Uri, id: UUID): Stored {
        val bitmap = decodeScaled(uri, WhyMediaRules.MAX_STILL_PIXELS) ?: return Stored.Failed(ImportFailure.FILE_TYPE)
        val upright = rotate(bitmap, orientation(uri))
        writeJpeg(upright, File(folder, "$id.$PHOTO_EXT"))
        return Stored.Done(null)
    }

    private fun storeVideo(uri: Uri, id: UUID, onProgress: (Float) -> Unit): Stored {
        val retriever = MediaMetadataRetriever()
        try {
            resolver.openFileDescriptor(uri, "r")?.use { retriever.setDataSource(it.fileDescriptor) }
                ?: return Stored.Failed(ImportFailure.SAVE_FAILED)
            val millis = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toDoubleOrNull() ?: 0.0
            val seconds = millis / 1000.0
            when (WhyMediaRules.validateVideo(seconds)) {
                WhyMediaRejection.TOO_LONG -> return Stored.Failed(ImportFailure.TOO_LONG)
                WhyMediaRejection.UNSUPPORTED, WhyMediaRejection.LIMIT_REACHED -> return Stored.Failed(ImportFailure.FILE_TYPE)
                null -> Unit
            }
            val rotation = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            remux(uri, File(folder, "$id.$VIDEO_EXT"), rotation, (millis * 1000).toLong(), onProgress)
            retriever.getFrameAtTime(0)?.let { writeJpeg(scaleDown(it, POSTER_PIXELS), posterFile(folder, id)) }
            return Stored.Done(seconds)
        } finally {
            retriever.release()
        }
    }

    /** Copies the samples into a fresh MP4. MediaMuxer writes a place only when asked to, and it is never asked. */
    private fun remux(uri: Uri, target: File, rotation: Int, durationMicros: Long, onProgress: (Float) -> Unit) {
        val part = File(folder, "${target.nameWithoutExtension}.part")
        val extractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        try {
            resolver.openFileDescriptor(uri, "r")?.use { extractor.setDataSource(it.fileDescriptor) }
                ?: throw IOException("unreadable")
            muxer = MediaMuxer(part.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val tracks = mutableMapOf<Int, Int>()
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                val mime = format.getString(MediaFormat.KEY_MIME).orEmpty()
                if (mime.startsWith("video/") || mime.startsWith("audio/")) {
                    extractor.selectTrack(index)
                    tracks[index] = muxer.addTrack(format)
                }
            }
            if (tracks.none { extractor.getTrackFormat(it.key).getString(MediaFormat.KEY_MIME).orEmpty().startsWith("video/") }) {
                throw IllegalArgumentException("no video track")
            }
            muxer.setOrientationHint(rotation)
            muxer.start()
            val buffer = ByteBuffer.allocate(BUFFER_BYTES)
            val info = android.media.MediaCodec.BufferInfo()
            var shownPercent = -1
            while (true) {
                val size = extractor.readSampleData(buffer, 0)
                if (size < 0) break
                val track = tracks[extractor.sampleTrackIndex]
                if (track != null) {
                    // Extractor and muxer use different flag words: only "key frame" carries over.
                    val isKey = extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0
                    info.set(0, size, extractor.sampleTime, if (isKey) android.media.MediaCodec.BUFFER_FLAG_KEY_FRAME else 0)
                    muxer.writeSampleData(track, buffer, info)
                }
                val percent = (importProgress(extractor.sampleTime, durationMicros) * 100).toInt()
                if (percent > shownPercent) {
                    shownPercent = percent
                    onProgress(percent / 100f)
                }
                extractor.advance()
            }
            muxer.stop()
            onProgress(1f)
            if (!part.renameTo(target)) throw IOException("rename")
        } finally {
            runCatching { muxer?.release() }
            extractor.release()
            part.delete()
        }
    }

    private fun decodeScaled(uri: Uri, maxSide: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        // With inJustDecodeBounds the decode returns null by design; only a missing stream is an error.
        val stream = resolver.openInputStream(uri) ?: throw IOException("unreadable")
        stream.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val options = BitmapFactory.Options().apply { inSampleSize = sampleSize(max(bounds.outWidth, bounds.outHeight), maxSide) }
        val decoded = resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) } ?: return null
        return scaleDown(decoded, maxSide)
    }

    private fun orientation(uri: Uri): Int = runCatching {
        resolver.openInputStream(uri)?.use { ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL) }
    }.getOrNull() ?: ExifInterface.ORIENTATION_NORMAL

    private fun deleteFiles(id: UUID) {
        folder.listFiles()?.filter { it.name.substringBefore('.') == id.toString() }?.forEach { it.delete() }
    }
}

/** The biggest power of two that keeps the longest side at least [maxSide]: decoding stays small, scaling stays sharp. */
internal fun sampleSize(longest: Int, maxSide: Int): Int {
    var sample = 1
    while (longest / (sample * 2) >= maxSide) sample *= 2
    return sample
}

internal fun scaleDown(bitmap: Bitmap, maxSide: Int): Bitmap {
    val longest = max(bitmap.width, bitmap.height)
    if (longest <= maxSide) return bitmap
    val factor = maxSide.toFloat() / longest
    return Bitmap.createScaledBitmap(bitmap, (bitmap.width * factor).roundToInt().coerceAtLeast(1), (bitmap.height * factor).roundToInt().coerceAtLeast(1), true)
}

/** The EXIF orientation applied to the pixels, because the new file carries no EXIF to say it. */
private fun rotate(bitmap: Bitmap, orientation: Int): Bitmap {
    val matrix = Matrix()
    when (orientation) {
        ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
        ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
        ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
        ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
        ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
        else -> return bitmap
    }
    return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
}

/** Through a `.part` file, so a half-written photo is never taken for a whole one. */
private fun writeJpeg(bitmap: Bitmap, target: File) {
    val part = File(target.parentFile, "${target.name.substringBefore('.')}.part")
    part.outputStream().use { if (!bitmap.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, it)) throw IOException("encode") }
    if (!part.renameTo(target)) {
        part.delete()
        throw IOException("rename")
    }
}

/** A small picture of an item for a thumbnail. Null: the file is not readable (it is then left out, not faked). */
internal fun thumbnail(folder: File, ref: WhyMediaRef, side: Int): Bitmap? {
    val file = if (ref.kind == WhyMediaKind.PHOTO) mediaFile(folder, ref) else posterFile(folder, ref.id)
    if (!file.exists()) return null
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(file.path, bounds)
    if (bounds.outWidth <= 0) return null
    val options = BitmapFactory.Options().apply { inSampleSize = sampleSize(max(bounds.outWidth, bounds.outHeight), side) }
    return BitmapFactory.decodeFile(file.path, options)?.let { scaleDown(it, side * 2) }
}
