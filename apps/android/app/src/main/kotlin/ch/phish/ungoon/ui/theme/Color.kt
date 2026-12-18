package ch.phish.ungoon.ui.theme

import androidx.compose.material3.ColorScheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Immutable
import androidx.compose.ui.graphics.Color
import ch.phish.ungoon.core.design.AppColors
import ch.phish.ungoon.core.design.BrandRgb
import ch.phish.ungoon.core.design.OnColor
import ch.phish.ungoon.core.design.StatusColors

fun BrandRgb.toColor(): Color = Color(argb)

@Immutable
data class FilledColors(val fill: Color, val content: Color)

@Immutable
data class StatusCardColors(val fill: Color, val symbol: Color)

/** `core` AppColors as Compose colours. Values and contrast rules live there, nowhere else. */
@Immutable
data class LoggoutColors(
    val isDark: Boolean,
    val ground: Color,
    val card: Color,
    val tint: Color,
    val fill: Color,
    val separator: Color,
    val text: Color,
    val textSecondary: Color,
    val primary: FilledColors,
    val help: FilledColors,
    val danger: FilledColors,
    val dangerSoft: FilledColors,
    val disabled: FilledColors,
    val errorText: Color,
    val level: Color,
    val neutralStatus: StatusCardColors,
    val okStatus: StatusCardColors,
    val warnStatus: StatusCardColors,
    val faultStatus: StatusCardColors,
)

private fun OnColor.toFilled() = FilledColors(fill.toColor(), content.toColor())

private fun StatusColors.toCard() = StatusCardColors(fill.toColor(), symbol.toColor())

fun AppColors.toLoggoutColors(isDark: Boolean) = LoggoutColors(
    isDark = isDark,
    ground = ground.toColor(),
    card = card.toColor(),
    tint = tint.toColor(),
    fill = fill.toColor(),
    separator = separator.toColor(),
    text = text.toColor(),
    textSecondary = textSecondary.toColor(),
    primary = primary.toFilled(),
    help = help.toFilled(),
    danger = danger.toFilled(),
    dangerSoft = dangerSoft.toFilled(),
    disabled = disabled.toFilled(),
    errorText = errorText.toColor(),
    level = level.toColor(),
    neutralStatus = neutralStatus.toCard(),
    okStatus = okStatus.toCard(),
    warnStatus = warnStatus.toCard(),
    faultStatus = faultStatus.toCard(),
)

/** Fills every role a Material component may pick, so no default purple shows up (date picker, menus, ripples). */
fun LoggoutColors.toMaterial(): ColorScheme {
    val base = if (isDark) darkColorScheme() else lightColorScheme()
    return base.copy(
        primary = primary.fill,
        onPrimary = primary.content,
        primaryContainer = tint,
        onPrimaryContainer = text,
        inversePrimary = primary.content,
        secondary = primary.fill,
        onSecondary = primary.content,
        secondaryContainer = tint,
        onSecondaryContainer = text,
        tertiary = primary.fill,
        onTertiary = primary.content,
        tertiaryContainer = tint,
        onTertiaryContainer = text,
        background = ground,
        onBackground = text,
        surface = ground,
        onSurface = text,
        surfaceVariant = fill,
        onSurfaceVariant = textSecondary,
        surfaceTint = Color.Transparent,
        inverseSurface = text,
        inverseOnSurface = ground,
        error = errorText,
        onError = ground,
        errorContainer = faultStatus.fill,
        onErrorContainer = text,
        outline = textSecondary,
        outlineVariant = separator,
        surfaceBright = card,
        surfaceDim = fill,
        surfaceContainerLowest = card,
        surfaceContainerLow = card,
        surfaceContainer = card,
        surfaceContainerHigh = card,
        surfaceContainerHighest = fill,
    )
}

/** A small label laid over a photo or video (video length, the "…" button on a Why item): the ground, see-through. */
val LoggoutColors.overPhoto: Color get() = ground.copy(alpha = 0.9f)

/** Page dots: the dots of the pages that are not shown. The shown page's dot is [LoggoutColors.text]. */
val LoggoutColors.pageDotIdle: Color get() = textSecondary.copy(alpha = 0.4f)
