package ch.phish.ungoon.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import ch.phish.ungoon.core.design.AppColors
import ch.phish.ungoon.core.design.BrandAppearance
import ch.phish.ungoon.core.design.BrandRgb
import ch.phish.ungoon.core.design.ContrastMath
import ch.phish.ungoon.ui.components.disabledOutline
import ch.phish.ungoon.ui.theme.toLoggoutColors
import org.junit.Assert.assertTrue
import org.junit.Test

/** Gate 2: a disabled pill was beige on beige. Its label must stay readable and its outline must show its shape. */
class DisabledButtonContrastTest {
    private fun Color.rgb() = BrandRgb.hex(toArgb() and 0xFFFFFF)

    @Test fun disabledButtonsAreReadableAndVisibleInEveryLook() {
        for (dark in listOf(false, true)) for (high in listOf(false, true)) {
            val colors = AppColors.of(BrandAppearance.of(dark, high)).toLoggoutColors(dark)
            val label = ContrastMath.ratio(colors.disabled.content.rgb(), colors.disabled.fill.rgb())
            assertTrue("label $label (dark=$dark, high=$high)", label >= 4.5)
            for (ground in listOf(colors.ground, colors.card)) {
                val outline = ContrastMath.ratio(disabledOutline(colors).rgb(), ground.rgb())
                assertTrue("outline $outline (dark=$dark, high=$high)", outline >= 3.0)
            }
        }
    }
}
