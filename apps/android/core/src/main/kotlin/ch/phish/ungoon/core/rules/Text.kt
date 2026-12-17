package ch.phish.ungoon.core.rules

import java.text.BreakIterator
import java.util.Locale

/**
 * Trims what Swift's `.whitespacesAndNewlines` trims, so both apps count the same reason and the same label. Kotlin's
 * `trim()` keeps U+0085 and U+200B, which would let invisible characters fill up a Commit reason.
 */
internal fun String.trimWhitespaceLikeSwift(): String = trim { char ->
    when (char) {
        '\t', in '\n'..'\r', '\u0085', '\u200B' -> true
        else -> char.category == CharCategory.SPACE_SEPARATOR ||
            char.category == CharCategory.LINE_SEPARATOR ||
            char.category == CharCategory.PARAGRAPH_SEPARATOR
    }
}

/** Characters as a person counts them, like Swift's `count`: one emoji is one character, whatever its length. */
internal val String.characterCount: Int
    get() {
        val breaks = BreakIterator.getCharacterInstance(Locale.ROOT)
        breaks.setText(this)
        var count = 0
        while (breaks.next() != BreakIterator.DONE) count++
        return count
    }
