package ch.phish.ungoon.core.privacy

import java.io.File

/** A small reader for `api/openapi.yaml` in the layout this repo uses; the twin of the one in `PayloadPrivacyTests`. */
object OpenApiSpec {
    class Schema(
        val properties: Set<String>,
        val required: Set<String>,
        val examples: List<String>,
        val text: String,
    )

    private val lines: List<String> by lazy {
        File(checkNotNull(System.getProperty("ungoon.repo")), "api/openapi.yaml").readLines()
    }

    private val String.indent get() = takeWhile { it == ' ' }.length
    private val String.key get() = trim().substringBefore(":")

    /** `components.schemas.<name>`: names at 4 spaces, their keys at 6, properties and examples at 8. */
    fun schema(name: String): Schema {
        val block = blockAfter("    $name:", indent = 4)
        fun section(key: String) = block.dropWhile { it.indent != 6 || it.key != key }.drop(1)
            .takeWhile { it.isBlank() || it.indent > 6 }.filter { it.indent == 8 }
        val required = block.firstOrNull { it.indent == 6 && it.key == "required" }
            ?.substringAfter("[", "")?.substringBefore("]").orEmpty()
        return Schema(
            properties = section("properties").mapTo(mutableSetOf()) { it.key },
            required = required.split(",").map(String::trim).filter(String::isNotEmpty).toSet(),
            examples = section("examples").map(String::trim).filter { it.startsWith("- ") }.map { it.drop(2) },
            text = block.joinToString("\n"),
        )
    }

    /** The properties of an operation's inline JSON body (`publish_squad_stats` has no named schema). */
    fun inlineRequestProperties(path: String): Set<String> {
        val block = blockAfter("  $path:", indent = 2).dropWhile { it.trim() != "properties:" }
        val open = block.first().indent
        return block.drop(1).takeWhile { it.isBlank() || it.indent > open }
            .filter { it.indent == open + 2 }.mapTo(mutableSetOf()) { it.key }
    }

    private fun blockAfter(header: String, indent: Int): List<String> {
        val start = lines.indexOf(header)
        check(start >= 0) { "$header is missing in the spec" }
        return lines.drop(start + 1).takeWhile { it.isBlank() || it.indent > indent }
    }
}
