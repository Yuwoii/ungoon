package ch.phish.ungoon.core.design

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

/**
 * The mark as numbers: an open ring with a dot in the gap (a loop, let go). Used by the block screen, the launcher and
 * notification icons and in the app; not a level symbol.
 *
 * Mark space = the ring's own 1 x 1 square. Icon space = the disk or tile around it. Angles in degrees from 3 o'clock,
 * clockwise on screen.
 */
object BrandMarkGeometry {
    const val STROKE_RATIO = 0.15

    /** Centre line of the ring: its outer edge touches the square. */
    const val RING_RADIUS_RATIO = 0.5 - STROKE_RATIO / 2
    const val GAP_DEGREES = 60.0
    const val GAP_CENTRE_DEGREES = -90.0

    /** The arc runs clockwise around the bottom, with round caps. */
    const val ARC_START_DEGREES = GAP_CENTRE_DEGREES + GAP_DEGREES / 2
    const val ARC_END_DEGREES = GAP_CENTRE_DEGREES - GAP_DEGREES / 2 + 360
    const val ARC_SWEEP_DEGREES = ARC_END_DEGREES - ARC_START_DEGREES
    const val DOT_DIAMETER_RATIO = STROKE_RATIO

    val centre = UnitPoint(0.5, 0.5)

    fun pointOnRing(degrees: Double): UnitPoint {
        val radians = degrees * PI / 180
        return UnitPoint(centre.x + RING_RADIUS_RATIO * cos(radians), centre.y + RING_RADIUS_RATIO * sin(radians))
    }

    val dotCentre: UnitPoint get() = pointOnRing(GAP_CENTRE_DEGREES)

    /** Clear space between the dot and the nearest round cap. */
    val dotClearance: Double
        get() {
            val end = pointOnRing(ARC_START_DEGREES)
            return hypot(end.x - dotCentre.x, end.y - dotCentre.y) - DOT_DIAMETER_RATIO / 2 - STROKE_RATIO / 2
        }

    /** Side of the mark as a share of the disk or the visible launcher tile. */
    const val ICON_MARK_SIDE_RATIO = 0.6
    const val DISK_DIAMETER_RATIO = 1.0
    const val ICON_STROKE_RATIO = ICON_MARK_SIDE_RATIO * STROKE_RATIO

    /** The mark's centred square in an icon of [side]. */
    fun markFrame(side: Double): MarkFrame {
        val markSide = side * ICON_MARK_SIDE_RATIO
        return MarkFrame(inset = (side - markSide) / 2, side = markSide)
    }

    data class MarkFrame(val inset: Double, val side: Double)
}
