package ch.phish.ungoon.data.partner

import java.util.Locale

/** PA-1: 8 characters that cannot be mistaken for each other (no 0/O, 1/I/L). */
object InviteCode {
    const val LENGTH = 8
    private const val ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

    /** A letter or digit with accents or joiners attached is one character to the reader, and never part of a code. */
    private val composed = Regex("[\\p{L}\\p{N}][\\p{M}\\u200C\\u200D]+")
    private val wordEnd = Regex("[^\\p{L}\\p{N}-]+")

    /** What is typed, as far as it can be part of a code. */
    fun normalise(text: String): String = text.uppercase(Locale.ROOT).filter { it in ALPHABET }.take(LENGTH)

    fun isComplete(code: String): Boolean = code.length == LENGTH && code.all { it in ALPHABET }

    /**
     * The code in pasted text, the same way as on the iPhone. In this order: the whole text when it is one code, a
     * `K7P2-XQ9M` word inside a message, the word after `/i/` in an invite link, else the first 8 fitting characters.
     */
    fun extract(text: String): String {
        val upper = text.uppercase(Locale.ROOT).replace(composed, "Ä")
        val compact = upper.filterNot { it == '-' || it.isWhitespace() }
        if (isComplete(compact)) return compact
        val words = upper.split(wordEnd).filter { it.isNotEmpty() }
        return words.firstNotNullOfOrNull(::joinedHalves)
            ?: words.zipWithNext().firstOrNull { (before, word) -> before == "I" && isComplete(word) }?.second
            ?: normalise(upper)
    }

    private fun joinedHalves(word: String): String? {
        val halves = word.split('-')
        return halves.joinToString("").takeIf { halves.size == 2 && halves[0].length == LENGTH / 2 && isComplete(it) }
    }

    /** `K7P2-XQ9M`. */
    fun display(code: String): String =
        if (code.length == LENGTH) "${code.take(LENGTH / 2)}-${code.drop(LENGTH / 2)}" else code
}
