package ch.phish.ungoon.ui.components

import java.text.BreakIterator
import java.util.Locale

/**
 * First letters of the first and last word ("Anna Maria Keller" -> "AK"). Counts whole characters as people see them,
 * so an emoji or an accented letter is never torn apart.
 */
fun initials(name: String): String {
    val words = name.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
    val picked = if (words.size > 1) listOf(words.first(), words.last()) else words
    return picked.joinToString("") { firstCharacter(it) }.uppercase(Locale.ROOT).ifEmpty { "?" }
}

private fun firstCharacter(word: String): String {
    val breaks = BreakIterator.getCharacterInstance(Locale.ROOT)
    breaks.setText(word)
    val end = breaks.next()
    return if (end == BreakIterator.DONE) "" else word.substring(0, end)
}
