package ch.phish.ungoon.core.notes

import ch.phish.ungoon.core.rules.characterCount
import ch.phish.ungoon.core.rules.trimWhitespaceLikeSwift
import java.text.BreakIterator
import java.util.Locale
import java.util.UUID

/** Why an item cannot be added (X4-ImportFailed). */
enum class WhyMediaRejection {
    /** "Videos can be up to 60 seconds". */
    TOO_LONG,
    LIMIT_REACHED,

    /** The length could not be read. */
    UNSUPPORTED,
}

/** Result of [WhyMediaRules.sweep]. */
data class WhyMediaSweep(
    /** In their original order. */
    val kept: List<WhyMediaRef>,
    /** The file is gone, or a later duplicate of the same id. */
    val dropped: List<WhyMediaRef>,
    /** Files nothing points to: the caller deletes them. */
    val orphanFileIds: Set<UUID>,
) {
    val changedReferences: Boolean get() = dropped.isNotEmpty()
}

/** The limits of why media (PRD SO-3), the same numbers as on iPhone. */
object WhyMediaRules {
    const val GENERAL_LIMIT = 6
    const val MODULE_LIMIT = 3

    /** Longer clips are refused; there is no trimming screen. */
    const val MAX_VIDEO_SECONDS = 60.0

    /** A 1-minute recording often measures a few hundredths more. From 60.5 s on it is refused. */
    const val VIDEO_ROUNDING_TOLERANCE = 0.5

    /** Characters as a person counts them. */
    const val CAPTION_LIMIT = 120

    /** Longest side after import. */
    const val MAX_STILL_PIXELS = 2048
    const val MAX_VIDEO_PIXELS = 1280

    fun limit(scope: WhyMediaScope): Int = if (scope.slot == null) GENERAL_LIMIT else MODULE_LIMIT

    /** How many more items fit (never negative). */
    fun remaining(scope: WhyMediaScope, existing: List<WhyMediaRef>): Int =
        maxOf(0, limit(scope) - existing.count { it.scope == scope })

    fun canAdd(scope: WhyMediaScope, existing: List<WhyMediaRef>): Boolean = remaining(scope, existing) > 0

    /** Null = the clip may be added. */
    fun validateVideo(durationSeconds: Double): WhyMediaRejection? = when {
        !durationSeconds.isFinite() || durationSeconds <= 0 -> WhyMediaRejection.UNSUPPORTED
        durationSeconds < MAX_VIDEO_SECONDS + VIDEO_ROUNDING_TOLERANCE -> null
        else -> WhyMediaRejection.TOO_LONG
    }

    /** Trimmed and cut to [CAPTION_LIMIT] characters; null when nothing is left. */
    fun clampCaption(caption: String?): String? {
        val trimmed = caption?.trimWhitespaceLikeSwift().orEmpty()
        val cut = if (trimmed.characterCount > CAPTION_LIMIT) {
            trimmed.firstCharacters(CAPTION_LIMIT).trimWhitespaceLikeSwift()
        } else {
            trimmed
        }
        return cut.ifEmpty { null }
    }

    private fun String.firstCharacters(count: Int): String {
        val breaks = BreakIterator.getCharacterInstance(Locale.ROOT)
        breaks.setText(this)
        return substring(0, breaks.next(count))
    }

    /**
     * Clean-up at launch. [fileIds] = the ids that have a stored file. Run it **only** after the stored state was
     * really read: with an empty list every file would be an orphan.
     */
    fun sweep(refs: List<WhyMediaRef>, fileIds: Set<UUID>): WhyMediaSweep {
        val seen = mutableSetOf<UUID>()
        val (kept, dropped) = refs.partition { it.id in fileIds && seen.add(it.id) }
        return WhyMediaSweep(kept, dropped, fileIds - seen)
    }
}
