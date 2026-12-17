package ch.phish.ungoon.core.design

import ch.phish.ungoon.core.rules.Level

/** Token names of 06 Wireframes 2.2 "Hearth" (same values as UngoonCore `BrandTokens.swift`). */
enum class BrandToken(val specName: String, val group: Group) {
    BrandPrimary("brand.primary", Group.Brand),
    BrandOnPrimary("brand.onPrimary", Group.Brand),

    /** Ember: "Get help" only, never a fault, never a level. */
    BrandAccent("brand.accent", Group.Brand),
    BrandOnAccent("brand.onAccent", Group.Brand),
    SurfaceBase("surface.base", Group.Surface),
    SurfaceCard("surface.card", Group.Surface),
    SurfaceTint("surface.tint", Group.Surface),
    SurfaceFill("surface.fill", Group.Surface),
    SurfaceSeparator("surface.separator", Group.Surface),
    SurfaceOnSurface("surface.onSurface", Group.Surface),
    SurfaceOnSurfaceSecondary("surface.onSurfaceSecondary", Group.Surface),
    LevelNudge("level.nudge", Group.Level),
    LevelCommit("level.commit", Group.Level),
    LevelLockdown("level.lockdown", Group.Level),
    LevelTrack("level.track", Group.Level),
    StatusOk("status.ok", Group.Status),
    StatusWarn("status.warn", Group.Status),
    StatusFault("status.fault", Group.Status),
    StatusNeutral("status.neutral", Group.Status),
    ShieldSurface("shield.surface", Group.Shield),
    ShieldTitle("shield.title", Group.Shield),
    ShieldSubtitle("shield.subtitle", Group.Shield),
    ShieldButton("shield.button", Group.Shield),
    ShieldButtonLabel("shield.buttonLabel", Group.Shield),
    ShieldSecondaryLabel("shield.secondaryLabel", Group.Shield),
    ShieldMarkDisk("shield.markDisk", Group.Shield),
    ShieldMarkRing("shield.markRing", Group.Shield);

    enum class Group { Brand, Surface, Level, Status, Shield }

    companion object {
        /** Weakest first. All are Sage: the number of filled dots carries the level, never the colour. */
        val levelSteps = listOf(LevelNudge, LevelCommit, LevelLockdown)

        fun level(level: Level): BrandToken = when (level) {
            Level.NUDGE -> LevelNudge
            Level.COMMIT -> LevelCommit
            Level.LOCKDOWN -> LevelLockdown
        }
    }
}

/** How strong a contrast pair must be. */
enum class ContrastRequirement(val minimumRatio: Double) {
    Text(4.5),

    /** 18 pt and larger, or bold from 14 pt. */
    LargeOrBoldText(3.0),
    Graphic(3.0),
}

data class BrandContrastPair(
    val foreground: BrandToken,
    val background: BrandToken,
    val requirement: ContrastRequirement,
)

/** The named base colours, for code that needs one fixed value (icon, notification colour, tests). */
object Hearth {
    val oat = BrandRgb.hex(0xFBF6F0)
    val cocoa = BrandRgb.hex(0x2B2521)
    val stone = BrandRgb.hex(0x6E625A)
    val sage = BrandRgb.hex(0x2F6B5E)
    val lightSage = BrandRgb.hex(0x8CC2B3)
    val mist = BrandRgb.hex(0xE3EEE9)
    val ember = BrandRgb.hex(0xA2442E)
    val night = BrandRgb.hex(0x1E1916)
}

object BrandPalette {
    /** The Hearth value of [token]. Shield tokens are fixed: the block screen looks the same in every appearance. */
    fun value(token: BrandToken, appearance: BrandAppearance): BrandRgb = row(token).let { row ->
        BrandRgb.hex(row[if (row.size == 1) 0 else appearance.ordinal])
    }

    /** "Declared contrast pairs" of 2.2, tested in all four appearances. */
    val declaredPairs: List<BrandContrastPair> =
        listOf(
            BrandContrastPair(BrandToken.SurfaceOnSurface, BrandToken.SurfaceBase, ContrastRequirement.Text),
            BrandContrastPair(BrandToken.SurfaceOnSurface, BrandToken.SurfaceCard, ContrastRequirement.Text),
            BrandContrastPair(BrandToken.SurfaceOnSurfaceSecondary, BrandToken.SurfaceBase, ContrastRequirement.Text),
            BrandContrastPair(BrandToken.SurfaceOnSurfaceSecondary, BrandToken.SurfaceCard, ContrastRequirement.Text),
            BrandContrastPair(BrandToken.SurfaceOnSurfaceSecondary, BrandToken.SurfaceTint, ContrastRequirement.Text),
            BrandContrastPair(BrandToken.BrandOnPrimary, BrandToken.BrandPrimary, ContrastRequirement.Text),
            BrandContrastPair(BrandToken.BrandPrimary, BrandToken.SurfaceBase, ContrastRequirement.Text),
            BrandContrastPair(BrandToken.BrandPrimary, BrandToken.SurfaceCard, ContrastRequirement.Text),
            BrandContrastPair(BrandToken.BrandPrimary, BrandToken.SurfaceTint, ContrastRequirement.Text),
            BrandContrastPair(BrandToken.BrandOnAccent, BrandToken.BrandAccent, ContrastRequirement.Text),
            BrandContrastPair(BrandToken.BrandAccent, BrandToken.SurfaceBase, ContrastRequirement.Text),
        ) + (BrandToken.levelSteps + BrandToken.LevelTrack).map {
            BrandContrastPair(it, BrandToken.SurfaceCard, ContrastRequirement.Graphic)
        }

    val shieldPairs: List<BrandContrastPair> = listOf(
        BrandContrastPair(BrandToken.ShieldTitle, BrandToken.ShieldSurface, ContrastRequirement.Text),
        BrandContrastPair(BrandToken.ShieldSubtitle, BrandToken.ShieldSurface, ContrastRequirement.Text),
        BrandContrastPair(BrandToken.ShieldButtonLabel, BrandToken.ShieldButton, ContrastRequirement.Text),
        BrandContrastPair(BrandToken.ShieldMarkRing, BrandToken.ShieldMarkDisk, ContrastRequirement.Graphic),
        BrandContrastPair(BrandToken.ShieldMarkDisk, BrandToken.ShieldSurface, ContrastRequirement.Graphic),
    )

    private val sage = intArrayOf(0x2F6B5E, 0x8CC2B3, 0x24564B, 0xA6D4C7)

    /** Light, dark, light + high contrast, dark + high contrast; one value = fixed. */
    private fun row(token: BrandToken): IntArray = when (token) {
        BrandToken.SurfaceBase -> intArrayOf(0xFBF6F0, 0x1E1916, 0xFBF6F0, 0x1E1916)
        BrandToken.SurfaceCard -> intArrayOf(0xFFFFFF, 0x2B2521, 0xFFFFFF, 0x2B2521)
        BrandToken.SurfaceTint -> intArrayOf(0xE3EEE9, 0x2E3B36, 0xE3EEE9, 0x2E3B36)
        BrandToken.SurfaceFill -> intArrayOf(0xEFE6DC, 0x3A322D, 0xEFE6DC, 0x3A322D)
        BrandToken.SurfaceSeparator -> intArrayOf(0xEDE4DA, 0x3A322D, 0xCFC3B6, 0x5A4F48)
        BrandToken.SurfaceOnSurface -> intArrayOf(0x2B2521, 0xFBF6F0, 0x2B2521, 0xFFFFFF)
        BrandToken.SurfaceOnSurfaceSecondary -> intArrayOf(0x6E625A, 0xC9BDB2, 0x5A4F48, 0xDDD3CA)
        BrandToken.BrandPrimary, BrandToken.LevelNudge, BrandToken.LevelCommit, BrandToken.LevelLockdown,
        BrandToken.LevelTrack,
        -> sage
        BrandToken.BrandOnPrimary, BrandToken.BrandOnAccent -> intArrayOf(0xFFFFFF, 0x1E1916, 0xFFFFFF, 0x1E1916)
        BrandToken.BrandAccent -> intArrayOf(0xA2442E, 0xE8907A, 0x8E3B27, 0xF0A893)
        BrandToken.StatusOk -> intArrayOf(0x34C759, 0x30D158, 0x248A3D, 0x30DB5B)
        BrandToken.StatusWarn -> intArrayOf(0xFF9500, 0xFF9F0A, 0xC93400, 0xFFB340)
        BrandToken.StatusFault -> intArrayOf(0xFF3B30, 0xFF453A, 0xD70015, 0xFF6961)
        BrandToken.StatusNeutral -> intArrayOf(0x8E8E93, 0x8E8E93, 0x6C6C70, 0xAEAEB2)
        BrandToken.ShieldSurface -> intArrayOf(0xE3EEE9)
        BrandToken.ShieldTitle -> intArrayOf(0x1E4A41)
        BrandToken.ShieldSubtitle -> intArrayOf(0x4A5A55)
        BrandToken.ShieldButton, BrandToken.ShieldMarkDisk -> intArrayOf(0x2F6B5E)
        BrandToken.ShieldButtonLabel, BrandToken.ShieldSecondaryLabel -> intArrayOf(0xFFFFFF)
        BrandToken.ShieldMarkRing -> intArrayOf(0xFBF6F0)
    }
}
