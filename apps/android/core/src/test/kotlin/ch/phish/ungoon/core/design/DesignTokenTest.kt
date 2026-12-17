package ch.phish.ungoon.core.design

import ch.phish.ungoon.core.design.BrandToken.BrandAccent
import ch.phish.ungoon.core.design.BrandToken.BrandOnAccent
import ch.phish.ungoon.core.design.BrandToken.BrandOnPrimary
import ch.phish.ungoon.core.design.BrandToken.BrandPrimary
import ch.phish.ungoon.core.design.BrandToken.Group
import ch.phish.ungoon.core.design.BrandToken.SurfaceBase
import ch.phish.ungoon.core.design.BrandToken.SurfaceCard
import ch.phish.ungoon.core.design.BrandToken.SurfaceFill
import ch.phish.ungoon.core.design.BrandToken.SurfaceOnSurface
import ch.phish.ungoon.core.design.BrandToken.SurfaceOnSurfaceSecondary
import ch.phish.ungoon.core.design.BrandToken.SurfaceSeparator
import ch.phish.ungoon.core.design.BrandToken.SurfaceTint
import ch.phish.ungoon.core.rules.Level
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Twin of `DesignTokenTests.swift`. The iPhone-only styles B, C and Plain are not ported. */
class DesignTokenTest {
    private fun hex(value: Int) = BrandRgb.hex(value)
    private fun ratio(a: BrandRgb, b: BrandRgb) = ContrastMath.ratio(a, b)
    private fun value(token: BrandToken, appearance: BrandAppearance) = BrandPalette.value(token, appearance)

    @Test fun hexRoundTrip() {
        val color = hex(0x143C44)
        assertEquals(20.0 / 255, color.red, 1e-12)
        assertEquals(60.0 / 255, color.green, 1e-12)
        assertEquals(68.0 / 255, color.blue, 1e-12)
        assertEquals("#143C44", color.hexString)
        assertEquals(0xFF143C44.toInt(), color.argb)
        assertEquals(color, BrandRgb.parse("#143c44"))
        assertEquals(color, BrandRgb.parse("143C44"))
        for (bad in listOf("#143C4", "#GG3C44", "", "#+43C44")) assertNull(bad, BrandRgb.parse(bad))
    }

    @Test fun tintOverGround() {
        assertEquals(hex(0x808080), hex(0xFFFFFF).over(hex(0x000000), 128.0 / 255))
        assertEquals(hex(0x123456), hex(0xFFFFFF).over(hex(0x123456), 0.0))
    }

    @Test fun appearanceFromSettings() {
        assertEquals(BrandAppearance.Light, BrandAppearance.of(isDark = false, isHighContrast = false))
        assertEquals(BrandAppearance.Dark, BrandAppearance.of(isDark = true, isHighContrast = false))
        assertEquals(BrandAppearance.LightHighContrast, BrandAppearance.of(isDark = false, isHighContrast = true))
        assertEquals(BrandAppearance.DarkHighContrast, BrandAppearance.of(isDark = true, isHighContrast = true))
    }

    @Test fun contrastMatchesKnownValues() {
        val white = hex(0xFFFFFF)
        val black = hex(0x000000)
        assertEquals(3.52, ratio(white, hex(0x0088FF)), 0.01)
        assertEquals(4.02, ratio(white, hex(0x007AFF)), 0.01)
        assertEquals(21.0, ratio(black, white), 1e-9)
        assertEquals(1.0, ratio(white, white), 1e-12)
        assertEquals(ratio(white, hex(0x1F4E4A)), ratio(hex(0x1F4E4A), white), 0.0)
        assertEquals(9.35, ratio(white, hex(0x1F4E4A)), 0.01)
        assertEquals(4.63, ratio(white, hex(0xC2522D)), 0.01)
        assertEquals(3.68, ratio(white, hex(0xE4572E)), 0.01)
        assertEquals(10.5, ratio(hex(0xFFB547), hex(0x14102B)), 0.05)
    }

    @Test fun greyscaleAndHueHelpers() {
        assertEquals(100.0, ContrastMath.greyscaleLightness(hex(0xFFFFFF)), 1e-6)
        assertEquals(0.0, ContrastMath.greyscaleLightness(hex(0x000000)), 0.0)
        assertEquals(50.0, ContrastMath.greyscaleLightness(hex(0x777777)), 0.5)
        assertNull(ContrastMath.hue(hex(0x808080)))
        for ((color, hue) in listOf(0xFF0000 to 0.0, 0x00FF00 to 120.0, 0x0000FF to 240.0, 0xFF00FF to 300.0)) {
            assertEquals(hue, ContrastMath.hue(hex(color))!!, 1e-9)
        }
        for (red in listOf(0xFF3B30, 0xD70015)) assertTrue(ContrastMath.isInRedBand(hex(red)))
        for (other in listOf(0x143C44, 0x8E8E93, 0xFFB547, 0x2F6B5E)) assertFalse(ContrastMath.isInRedBand(hex(other)))
    }

    @Test fun everyTokenHasAValue() {
        assertEquals(27, BrandToken.entries.size)
        assertEquals(
            mapOf(Group.Brand to 4, Group.Surface to 7, Group.Level to 4, Group.Status to 4, Group.Shield to 8),
            BrandToken.entries.groupingBy { it.group }.eachCount(),
        )
        assertEquals(27, BrandToken.entries.map { it.specName }.toSet().size)
        for (appearance in BrandAppearance.entries) BrandToken.entries.forEach { value(it, appearance) }
    }

    @Test fun shieldTokensAreFixed() {
        for (token in BrandToken.entries.filter { it.group == Group.Shield }) {
            assertEquals(token.specName, 1, BrandAppearance.entries.map { value(token, it) }.toSet().size)
        }
    }

    @Test fun hearthColoursAreVerbatim() {
        val expected = mapOf(
            SurfaceBase to "#FBF6F0 #1E1916 #FBF6F0 #1E1916",
            SurfaceCard to "#FFFFFF #2B2521 #FFFFFF #2B2521",
            SurfaceTint to "#E3EEE9 #2E3B36 #E3EEE9 #2E3B36",
            SurfaceFill to "#EFE6DC #3A322D #EFE6DC #3A322D",
            SurfaceSeparator to "#EDE4DA #3A322D #CFC3B6 #5A4F48",
            SurfaceOnSurface to "#2B2521 #FBF6F0 #2B2521 #FFFFFF",
            SurfaceOnSurfaceSecondary to "#6E625A #C9BDB2 #5A4F48 #DDD3CA",
            BrandPrimary to "#2F6B5E #8CC2B3 #24564B #A6D4C7",
            BrandOnPrimary to "#FFFFFF #1E1916 #FFFFFF #1E1916",
            BrandAccent to "#A2442E #E8907A #8E3B27 #F0A893",
            BrandOnAccent to "#FFFFFF #1E1916 #FFFFFF #1E1916",
        )
        for ((token, row) in expected) {
            assertEquals(token.specName, row, BrandAppearance.entries.joinToString(" ") { value(token, it).hexString })
        }
        assertEquals(value(SurfaceBase, BrandAppearance.Light), Hearth.oat)
        assertEquals(value(SurfaceOnSurface, BrandAppearance.Light), Hearth.cocoa)
        assertEquals(value(SurfaceOnSurfaceSecondary, BrandAppearance.Light), Hearth.stone)
        assertEquals(value(BrandPrimary, BrandAppearance.Light), Hearth.sage)
        assertEquals(value(BrandPrimary, BrandAppearance.Dark), Hearth.lightSage)
        assertEquals(value(SurfaceTint, BrandAppearance.Light), Hearth.mist)
        assertEquals(value(BrandAccent, BrandAppearance.Light), Hearth.ember)
        assertEquals(value(SurfaceBase, BrandAppearance.Dark), Hearth.night)
    }

    @Test fun declaredPairsPassInEveryAppearance() {
        assertEquals(15, BrandPalette.declaredPairs.size)
        for (appearance in BrandAppearance.entries) for (pair in BrandPalette.declaredPairs + BrandPalette.shieldPairs) {
            val ratio = ratio(value(pair.foreground, appearance), value(pair.background, appearance))
            assertTrue("$appearance $pair = $ratio", ratio >= pair.requirement.minimumRatio)
        }
    }

    @Test fun declaredPairsMatchTheSpecTable() {
        fun check(foreground: BrandToken, background: BrandToken, vararg expected: Double) =
            BrandAppearance.entries.forEachIndexed { index, appearance ->
                val ratio = ratio(value(foreground, appearance), value(background, appearance))
                assertEquals("$foreground on $background, $appearance", expected[index], ratio, 0.06)
            }
        check(SurfaceOnSurface, SurfaceBase, 14.1, 16.2, 14.1, 17.4)
        check(SurfaceOnSurface, SurfaceCard, 15.1, 14.1, 15.1, 15.1)
        check(SurfaceOnSurfaceSecondary, SurfaceBase, 5.5, 9.5, 7.4, 11.8)
        check(SurfaceOnSurfaceSecondary, SurfaceCard, 5.9, 8.2, 7.9, 10.3)
        check(SurfaceOnSurfaceSecondary, SurfaceTint, 5.0, 6.4, 6.7, 7.9)
        check(BrandOnPrimary, BrandPrimary, 6.2, 8.7, 8.4, 10.7)
        check(BrandPrimary, SurfaceBase, 5.8, 8.7, 7.8, 10.7)
        check(BrandPrimary, SurfaceCard, 6.2, 7.6, 8.4, 9.3)
        check(BrandPrimary, SurfaceTint, 5.2, 5.8, 7.1, 7.2)
        check(BrandOnAccent, BrandAccent, 6.2, 7.2, 7.5, 8.9)
        check(BrandAccent, SurfaceBase, 5.7, 7.2, 7.0, 8.9)
    }

    @Test fun levelsAreAllSage() {
        for (appearance in BrandAppearance.entries) for (token in BrandToken.levelSteps + BrandToken.LevelTrack) {
            assertEquals(value(BrandPrimary, appearance), value(token, appearance))
        }
        assertEquals(BrandToken.levelSteps, Level.entries.map(BrandToken::level))
    }

    @Test fun onlyFaultIsRed() {
        for (appearance in BrandAppearance.entries) {
            assertTrue(ContrastMath.isInRedBand(value(BrandToken.StatusFault, appearance)))
            val others = BrandToken.entries.filter { it.group == Group.Level || it.group == Group.Surface } +
                listOf(BrandPrimary, BrandOnPrimary, BrandToken.StatusOk, BrandToken.StatusWarn, BrandToken.StatusNeutral)
            for (token in others) assertFalse("$appearance $token", ContrastMath.isInRedBand(value(token, appearance)))
        }
    }

    @Test fun emberIsForGetHelpOnly() {
        for (appearance in BrandAppearance.entries) {
            val ember = value(BrandAccent, appearance)
            assertTrue(ratio(ember, value(BrandToken.StatusFault, appearance)) > 1.2)
            for (token in BrandToken.entries - BrandAccent) assertNotEquals(token.specName, ember, value(token, appearance))
        }
    }

    @Test fun glyphsHaveOneTwoThreeFilledDots() {
        val specs = Level.entries.map(LevelGlyphSpec::of)
        assertEquals(Level.entries.toList(), specs.map { it.level })
        assertEquals(listOf(1, 2, 3), specs.map { it.filledDotCount })
        for (spec in specs) {
            assertEquals(
                (0 until spec.filledDotCount).toList(),
                (0 until LevelGlyphSpec.DOT_COUNT).filter(spec::isFilled),
            )
            assertFalse(spec.isFilled(-1) || spec.isFilled(LevelGlyphSpec.DOT_COUNT))
        }
    }

    @Test fun dotGeometryFitsTheFrame() {
        assertEquals(4.0, LevelGlyphSpec.ASPECT_RATIO, 1e-12)
        val centres = (0 until LevelGlyphSpec.DOT_COUNT).map(LevelGlyphSpec::dotCentre)
        assertTrue(centres.all { it.y == 0.5 })
        assertEquals(0.5, centres[0].x, 1e-12)
        assertEquals(LevelGlyphSpec.ASPECT_RATIO - 0.5, centres[2].x, 1e-12)
        assertEquals(centres[1].x - centres[0].x, centres[2].x - centres[1].x, 1e-12)
        assertTrue(centres[1].x - centres[0].x > 1)
        assertEquals(1.5, LevelGlyphSpec.RING_STROKE_RATIO * LevelGlyphSpec.DEFAULT_DOT_DIAMETER, 1e-12)
        assertEquals(0.5, LevelGlyphSpec.RING_RADIUS_RATIO + LevelGlyphSpec.RING_STROKE_RATIO / 2, 1e-12)
    }
}
