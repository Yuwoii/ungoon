package ch.phish.ungoon.data.state

import java.io.IOException
import java.nio.ByteBuffer
import java.nio.channels.FileChannel
import java.nio.file.Files
import java.nio.file.NoSuchFileException
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.nio.file.StandardOpenOption

/**
 * A file that is always either the old one or the new one, also when the app dies or the battery goes while writing:
 * the bytes go to a second file, are forced to the disk, and only then take the name.
 */
internal open class AtomicFile(val path: Path) {
    private val temporary: Path = path.resolveSibling("${path.fileName}.tmp")

    /** Null = there is no file. */
    @Throws(IOException::class)
    open fun read(): ByteArray? = try {
        Files.readAllBytes(path)
    } catch (_: NoSuchFileException) {
        null
    }

    @Throws(IOException::class)
    fun write(bytes: ByteArray) {
        Files.createDirectories(path.toAbsolutePath().parent)
        FileChannel.open(
            temporary, StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING, StandardOpenOption.WRITE,
        ).use { channel ->
            val buffer = ByteBuffer.wrap(bytes)
            while (buffer.hasRemaining()) channel.write(buffer)
            channel.force(true)
        }
        rename(temporary, path)
        syncDirectory()
    }

    /** What a write left behind that never finished. */
    fun removeLeftover() {
        try {
            Files.deleteIfExists(temporary)
        } catch (_: IOException) {
            // Harmless: the next write replaces it.
        }
    }

    @Throws(IOException::class)
    protected open fun rename(from: Path, to: Path) {
        Files.move(from, to, StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
    }

    private fun syncDirectory() = try {
        FileChannel.open(path.toAbsolutePath().parent, StandardOpenOption.READ).use { it.force(true) }
    } catch (_: IOException) {
        // Not every file system allows it. The content is safe already; only the new name may need a moment.
    }
}
