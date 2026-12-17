package ch.phish.ungoon.core.design

import ch.phish.ungoon.core.rules.Level

/** A point in unit space: origin top-left, y pointing down. */
data class UnitPoint(val x: Double, val y: Double)

/**
 * The level glyph as numbers: three dots that fill up with the level. Unit space: one dot diameter = 1, the frame is
 * [ASPECT_RATIO] wide and 1 high.
 */
data class LevelGlyphSpec(val level: Level, val filledDotCount: Int) {
    /** Index 0 is the first dot in reading direction. */
    fun isFilled(index: Int): Boolean = index in 0 until filledDotCount

    companion object {
        const val DOT_COUNT = 3
        const val GAP_RATIO = 0.5
        const val ASPECT_RATIO = DOT_COUNT + (DOT_COUNT - 1) * GAP_RATIO

        /** In sp/dp at the default text size. */
        const val DEFAULT_DOT_DIAMETER = 7.0
        const val RING_STROKE_RATIO = 1.5 / 7

        /** Centre line of the ring of an unfilled dot; its outer edge equals the edge of a filled dot. */
        const val RING_RADIUS_RATIO = 0.5 - RING_STROKE_RATIO / 2

        fun dotCentre(index: Int) = UnitPoint(0.5 + index * (1 + GAP_RATIO), 0.5)

        fun of(level: Level) = LevelGlyphSpec(
            level,
            when (level) {
                Level.NUDGE -> 1
                Level.COMMIT -> 2
                Level.LOCKDOWN -> 3
            },
        )
    }
}
