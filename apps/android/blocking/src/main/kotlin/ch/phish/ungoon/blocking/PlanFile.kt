package ch.phish.ungoon.blocking

import android.content.Context
import ch.phish.ungoon.blocking.api.BlockingPlan
import ch.phish.ungoon.core.rules.SnapshotJson
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

/**
 * The engine's own copy of the plan, so the service can block before the app has loaded anything. Always the old or
 * the new plan, never half of one. Not thread-safe: one owner, off the main thread.
 *
 * Readable only after the first unlock since boot, like all of the app's files; `BOOT_COMPLETED` comes after that.
 */
internal class PlanFile(private val file: File) {
    /** Outside every backup: package names never leave the phone. */
    constructor(context: Context) : this(File(context.noBackupFilesDir, "blocking-plan.json"))

    /**
     * Null = there is none, or it is unreadable. Then nothing can be blocked until the app applies the plan again,
     * which it does in every process start; until then the service must not report that it runs.
     */
    fun read(): BlockingPlan? = try {
        SnapshotJson.decodeFromString(BlockingPlan.serializer(), file.readText())
    } catch (_: IOException) {
        null
    } catch (_: RuntimeException) {
        null
    }

    /** False = the old plan is still the stored one. */
    fun write(plan: BlockingPlan): Boolean = try {
        val fresh = File(file.path + ".tmp")
        FileOutputStream(fresh).use {
            it.write(SnapshotJson.encodeToString(BlockingPlan.serializer(), plan).toByteArray())
            it.fd.sync()
        }
        Files.move(
            fresh.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING,
        )
        true
    } catch (_: IOException) {
        false
    }
}
