package ch.phish.ungoon.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import ch.phish.ungoon.core.design.AppColors
import ch.phish.ungoon.core.design.BrandAppearance

private val LocalLoggoutColors = staticCompositionLocalOf {
    AppColors.of(BrandAppearance.Light).toLoggoutColors(isDark = false)
}
private val LocalReducedMotion = staticCompositionLocalOf { false }

/**
 * The look "Hearth". No dynamic colour: the brand colours carry meaning (Ember = help, red = fault).
 *
 * The urge guide passes `darkTheme = true` because it is always dark.
 */
@Composable
fun LoggoutTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    highContrast: Boolean = rememberHighContrast(),
    reducedMotion: Boolean = rememberReducedMotion().value,
    content: @Composable () -> Unit,
) {
    val colors = remember(darkTheme, highContrast) {
        AppColors.of(BrandAppearance.of(darkTheme, highContrast)).toLoggoutColors(darkTheme)
    }
    MaterialTheme(
        colorScheme = remember(colors) { colors.toMaterial() },
        shapes = LoggoutShapes.material,
        typography = LoggoutType.material,
    ) {
        CompositionLocalProvider(
            LocalLoggoutColors provides colors,
            LocalReducedMotion provides reducedMotion,
            LocalContentColor provides colors.text,
            LocalTextStyle provides LoggoutType.body,
            content = content,
        )
    }
}

object LoggoutTheme {
    val colors: LoggoutColors
        @Composable @ReadOnlyComposable get() = LocalLoggoutColors.current

    /** True when the person switched animations off: no movement, no scaling. */
    val reducedMotion: Boolean
        @Composable @ReadOnlyComposable get() = LocalReducedMotion.current
}
