package ch.phish.ungoon.core.design

/** Every colour of the block screen. Only the words depend on the level. Fixed: the same for each level, module and for light and dark mode. */
data class ShieldPalette(
    val surface: BrandRgb,
    val title: BrandRgb,
    val subtitle: BrandRgb,
    val button: BrandRgb,
    val buttonLabel: BrandRgb,
    val secondaryButton: BrandRgb,
    val secondaryLabel: BrandRgb,
    val help: BrandRgb,
    val markDisk: BrandRgb,
    val markRing: BrandRgb,
)

/**
 * The Hearth block screen. The iPhone's comparison styles (B, C, Plain) and its blur are not ported: they exist there
 * only for a TestFlight switch and because iOS draws the screen.
 */
object ShieldStyle {
    private fun token(token: BrandToken) = BrandPalette.value(token, BrandAppearance.Light)

    val palette = ShieldPalette(
        surface = token(BrandToken.ShieldSurface),
        title = token(BrandToken.ShieldTitle),
        subtitle = token(BrandToken.ShieldSubtitle),
        button = token(BrandToken.ShieldButton),
        buttonLabel = token(BrandToken.ShieldButtonLabel),
        // iOS draws the second button's pill itself and its colour changes with the phone. Here we draw it, so it is a
        // fixed white pill with the title colour instead of `shield.secondaryLabel` (white, made for a grey pill).
        secondaryButton = BrandRgb.hex(0xFFFFFF),
        secondaryLabel = token(BrandToken.ShieldTitle),
        help = Hearth.ember,
        markDisk = token(BrandToken.ShieldMarkDisk),
        markRing = token(BrandToken.ShieldMarkRing),
    )

    val pairs: List<ColorPair> = with(palette) {
        listOf(
            ColorPair("title on surface", title, surface, ContrastRequirement.Text),
            ColorPair("subtitle on surface", subtitle, surface, ContrastRequirement.Text),
            ColorPair("button label", buttonLabel, button, ContrastRequirement.Text),
            ColorPair("second button label", secondaryLabel, secondaryButton, ContrastRequirement.Text),
            ColorPair("help on surface", help, surface, ContrastRequirement.Text),
            ColorPair("mark on disk", markRing, markDisk, ContrastRequirement.Graphic),
            ColorPair("disk on surface", markDisk, surface, ContrastRequirement.Graphic),
        )
    }
}

/** A resolved foreground and background that are drawn on each other. */
data class ColorPair(
    val name: String,
    val foreground: BrandRgb,
    val background: BrandRgb,
    val requirement: ContrastRequirement,
)
