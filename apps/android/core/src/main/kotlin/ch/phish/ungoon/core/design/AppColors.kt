package ch.phish.ungoon.core.design

/** A filled control or card: what it is filled with and what is written on it. */
data class OnColor(val fill: BrandRgb, val content: BrandRgb)

/** A status card: an opaque tint, the symbol on it and the text on it. */
data class StatusColors(val fill: BrandRgb, val symbol: BrandRgb)

/**
 * Every colour the app's own screens draw, resolved for one appearance. The Compose theme only converts these, so the
 * contrast test over [pairs] covers what is on screen. A component that needs a new combination adds it to [pairs].
 */
data class AppColors(
    val ground: BrandRgb,
    val card: BrandRgb,
    val tint: BrandRgb,
    val fill: BrandRgb,
    val separator: BrandRgb,
    /** Body text is black or white like the system label on iPhone (owner, 2026-12-07), not Cocoa and Oat. */
    val text: BrandRgb,
    val textSecondary: BrandRgb,
    val primary: OnColor,
    /** "Get help" only. */
    val help: OnColor,
    val danger: OnColor,
    val dangerSoft: OnColor,
    val disabled: OnColor,
    val errorText: BrandRgb,
    val level: BrandRgb,
    val neutralStatus: StatusColors,
    val okStatus: StatusColors,
    val warnStatus: StatusColors,
    val faultStatus: StatusColors,
) {
    val statuses: List<StatusColors> get() = listOf(neutralStatus, okStatus, warnStatus, faultStatus)

    val pairs: List<ColorPair>
        get() = buildList {
            fun text(name: String, foreground: BrandRgb, background: BrandRgb) =
                add(ColorPair(name, foreground, background, ContrastRequirement.Text))
            fun graphic(name: String, foreground: BrandRgb, background: BrandRgb) =
                add(ColorPair(name, foreground, background, ContrastRequirement.Graphic))

            val grounds = listOf("ground" to ground, "card" to card, "tint" to tint)
            for ((name, surface) in grounds) {
                text("text on $name", text, surface)
                text("secondary text on $name", textSecondary, surface)
                text("primary on $name", primary.fill, surface)
                text("error text on $name", errorText, surface)
                graphic("level dots on $name", level, surface)
                graphic("field border on $name", textSecondary, surface)
            }
            text("text on fill", text, fill)
            graphic("primary on fill", primary.fill, fill)
            text("help link on ground", help.fill, ground)
            text("help link on card", help.fill, card)
            text("primary button", primary.content, primary.fill)
            text("help button", help.content, help.fill)
            text("danger button", danger.content, danger.fill)
            text("soft danger button", dangerSoft.content, dangerSoft.fill)
            // Disabled controls are exempt from WCAG, but a label nobody can read helps nobody.
            text("disabled button", disabled.content, disabled.fill)
            statuses.forEachIndexed { index, status ->
                text("text on status $index", text, status.fill)
                text("secondary text on status $index", textSecondary, status.fill)
                for ((name, surface) in grounds) graphic("status $index symbol on $name", status.symbol, surface)
                graphic("status $index symbol on its card", status.symbol, status.fill)
            }
        }

    companion object {
        /** Share of the status colour in a status card (12 % on iPhone). */
        const val STATUS_TINT = 0.12

        fun of(appearance: BrandAppearance): AppColors {
            fun token(token: BrandToken) = BrandPalette.value(token, appearance)
            // Symbols use the high contrast variant of the status colour: plain orange and green are about 2:1 on white.
            val strong = BrandAppearance.of(appearance.isDark, isHighContrast = true)
            val card = token(BrandToken.SurfaceCard)
            fun status(token: BrandToken) = StatusColors(
                fill = token(token).over(card, STATUS_TINT),
                symbol = BrandPalette.value(token, strong),
            )
            val errorText = BrandRgb.hex(
                when (appearance) {
                    BrandAppearance.Light -> 0xB3261E
                    BrandAppearance.LightHighContrast -> 0x8C1D18
                    BrandAppearance.Dark -> 0xFF8A80
                    BrandAppearance.DarkHighContrast -> 0xFFA59E
                },
            )
            val white = BrandRgb.hex(0xFFFFFF)
            return AppColors(
                ground = token(BrandToken.SurfaceBase),
                card = card,
                tint = token(BrandToken.SurfaceTint),
                fill = token(BrandToken.SurfaceFill),
                separator = token(BrandToken.SurfaceSeparator),
                text = if (appearance.isDark) white else BrandRgb.hex(0x000000),
                textSecondary = token(BrandToken.SurfaceOnSurfaceSecondary),
                primary = OnColor(token(BrandToken.BrandPrimary), token(BrandToken.BrandOnPrimary)),
                help = OnColor(token(BrandToken.BrandAccent), token(BrandToken.BrandOnAccent)),
                danger = OnColor(BrandRgb.hex(if (appearance.isHighContrast) 0x8C1D18 else 0xB3261E), white),
                dangerSoft = OnColor(token(BrandToken.StatusFault).over(card, STATUS_TINT), errorText),
                disabled = OnColor(token(BrandToken.SurfaceFill), token(BrandToken.SurfaceOnSurfaceSecondary)),
                errorText = errorText,
                level = token(BrandToken.LevelNudge),
                neutralStatus = StatusColors(token(BrandToken.SurfaceFill), token(BrandToken.SurfaceOnSurfaceSecondary)),
                okStatus = status(BrandToken.StatusOk),
                warnStatus = status(BrandToken.StatusWarn),
                faultStatus = status(BrandToken.StatusFault),
            )
        }
    }
}
