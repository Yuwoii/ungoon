package ch.phish.ungoon.ui

import androidx.core.content.ContextCompat
import androidx.test.core.app.ApplicationProvider
import ch.phish.ungoon.R
import ch.phish.ungoon.core.design.BrandMarkGeometry
import ch.phish.ungoon.core.design.Hearth
import ch.phish.ungoon.core.design.UnitPoint
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The icon files hold copies of core numbers and colours: these must not drift. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class IconGeometryTest {
    private val number = Regex("-?\\d+(?:\\.\\d+)?")

    private fun check(name: String, size: Double, side: Double) {
        val xml = File("src/main/res/drawable/$name.xml").readText()
        val inset = (size - side) / 2
        val stroke = side * BrandMarkGeometry.STROKE_RATIO
        fun x(point: UnitPoint) = inset + point.x * side
        fun y(point: UnitPoint) = inset + point.y * side
        assertEquals(stroke, Regex("strokeWidth=\"([^\"]+)").find(xml)!!.groupValues[1].toDouble(), 1e-3)
        val (ring, dot) = Regex("pathData=\"([^\"]+)").findAll(xml)
            .map { match -> number.findAll(match.groupValues[1]).map { it.value.toDouble() }.toList() }.toList()
        val start = BrandMarkGeometry.pointOnRing(BrandMarkGeometry.ARC_START_DEGREES)
        val end = BrandMarkGeometry.pointOnRing(BrandMarkGeometry.ARC_END_DEGREES)
        val radius = side * BrandMarkGeometry.RING_RADIUS_RATIO
        // x, y, radius, radius, rotation, large arc, clockwise, x, y
        val arc = listOf(x(start), y(start), radius, radius, 0.0, 1.0, 1.0, x(end), y(end))
        assertEquals(arc.size, ring.size)
        arc.zip(ring).forEach { (expected, found) -> assertEquals(expected, found, 1e-3) }
        assertEquals(x(BrandMarkGeometry.dotCentre) - stroke / 2, dot[0], 1e-3)
        assertEquals(y(BrandMarkGeometry.dotCentre), dot[1], 1e-3)
        assertEquals(stroke / 2, dot[2], 1e-3)
    }

    @Test fun launcherMarkIsSixtyPercentOfTheVisibleTile() {
        val visible = 72.0
        val side = BrandMarkGeometry.markFrame(visible).side
        check("ic_launcher_foreground", size = 108.0, side = side)
        assertTrue("inside the 66 dp every launcher shape shows", side <= 66)
    }

    @Test fun notificationMark() = check("ic_notification", size = 24.0, side = 20.0)

    @Test fun windowColoursAreTheTokens() = checkColors(Hearth.oat.argb)

    @Test @Config(qualifiers = "night") fun windowColoursAreTheTokensAtNight() = checkColors(Hearth.night.argb)

    private fun checkColors(ground: Int) {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        assertEquals(ground, ContextCompat.getColor(context, R.color.window_ground))
        assertEquals(Hearth.oat.argb, ContextCompat.getColor(context, R.color.hearth_oat))
        assertEquals(Hearth.sage.argb, ContextCompat.getColor(context, R.color.notification_accent))
    }
}
