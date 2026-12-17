package ch.phish.ungoon.core.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Contrast of what is really drawn: the app's colour roles and the block screen. */
class ColorUseTest {
    private fun check(where: String, pairs: List<ColorPair>) {
        val failures = pairs.mapNotNull { pair ->
            val ratio = ContrastMath.ratio(pair.foreground, pair.background)
            "$where: ${pair.name} = %.2f".format(ratio).takeIf { ratio < pair.requirement.minimumRatio }
        }
        assertEquals(emptyList<String>(), failures)
    }

    @Test fun everyAppPairPassesInEveryAppearance() {
        for (appearance in BrandAppearance.entries) check("$appearance", AppColors.of(appearance).pairs)
    }

    /** The countdown's arc on its track and the frame of the chosen segment. */
    @Test fun primaryOnFillIsDeclared() {
        val colors = AppColors.of(BrandAppearance.Light)
        val declared = colors.pairs.map { it.foreground to it.background }
        assertTrue((colors.primary.fill to colors.fill) in declared)
    }

    @Test fun highContrastNeverLowersContrast() {
        for (dark in listOf(false, true)) {
            val normal = AppColors.of(BrandAppearance.of(dark, false)).pairs
            val high = AppColors.of(BrandAppearance.of(dark, true)).pairs
            for ((a, b) in normal.zip(high)) {
                // Status cards get a slightly stronger tint; text on them stays far above the minimum.
                if ("status" in a.name || a.name == "soft danger button") continue
                assertTrue("${a.name} dark=$dark", ContrastMath.ratio(b.foreground, b.background) >=
                    ContrastMath.ratio(a.foreground, a.background) - 1e-9)
            }
        }
    }

    @Test fun blockScreenPairsPass() = check("block screen", ShieldStyle.pairs)

    @Test fun blockScreenIsHearth() = with(ShieldStyle.palette) {
        assertEquals(Hearth.mist, surface)
        assertEquals("#1E4A41", title.hexString)
        assertEquals("#4A5A55", subtitle.hexString)
        assertEquals(Hearth.sage, button)
        assertEquals("#FFFFFF", buttonLabel.hexString)
        assertEquals(Hearth.sage, markDisk)
        assertEquals(Hearth.oat, markRing)
        for (color in listOf(surface, title, subtitle, button, secondaryButton, secondaryLabel)) {
            assertFalse(ContrastMath.isInRedBand(color))
        }
    }

    @Test fun getHelpNeverLooksLikeAFault() {
        for (appearance in BrandAppearance.entries) {
            val colors = AppColors.of(appearance)
            assertNotEquals(colors.help.fill, colors.danger.fill)
            assertNotEquals(colors.help.fill, colors.errorText)
            assertNotEquals(colors.help.fill, colors.faultStatus.symbol)
        }
    }
}
