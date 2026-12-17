package ch.phish.ungoon.data.state

import java.io.IOException
import java.nio.file.Files
import java.nio.file.Path

/**
 * Copies of state files that could not be decoded, next to the original as `<name>.unreadable-<n>.json`. They hold
 * private things, so they go when the journal is erased or the account deleted.
 */
internal class SetAsideCopies(private val original: Path) {
    private val directory: Path = original.toAbsolutePath().parent
    private val prefix = "${original.fileName.toString().removeSuffix(SUFFIX)}.unreadable-"

    val count: Int get() = numbers().size

    /** True only once a copy with the same bytes is on the disk. Keeps the newest [LIMIT]. */
    fun add(bytes: ByteArray): Boolean = try {
        val existing = numbers()
        val isKept = existing.any { Files.readAllBytes(copy(it)).contentEquals(bytes) }
        if (!isKept) {
            val file = AtomicFile(copy((existing.lastOrNull() ?: 0) + 1))
            file.write(bytes)
            check(file.read().contentEquals(bytes)) { "copy differs" }
            numbers().dropLast(LIMIT).forEach { Files.deleteIfExists(copy(it)) }
        }
        true
    } catch (_: IOException) {
        false
    } catch (_: IllegalStateException) {
        false
    }

    /** False when one is still there. */
    fun removeAll(): Boolean = try {
        numbers().forEach { Files.deleteIfExists(copy(it)) }
        true
    } catch (_: IOException) {
        false
    }

    private fun copy(number: Int): Path = directory.resolve("$prefix$number$SUFFIX")

    /** Oldest first. */
    private fun numbers(): List<Int> {
        if (!Files.isDirectory(directory)) return emptyList()
        return Files.newDirectoryStream(directory).use { files ->
            files.map { it.fileName.toString() }
                .filter { it.startsWith(prefix) && it.endsWith(SUFFIX) }
                .mapNotNull { it.removePrefix(prefix).removeSuffix(SUFFIX).toIntOrNull() }
                .sorted()
        }
    }

    private companion object {
        const val LIMIT = 3
        const val SUFFIX = ".json"
    }
}
