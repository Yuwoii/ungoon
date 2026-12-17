package ch.phish.ungoon.ui.theme

import androidx.compose.material3.Typography
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import ch.phish.ungoon.R

/**
 * Nunito (OFL, licence in assets/licences), cut down to Latin, one file per weight. Rounded like the iPhone's SF Pro
 * Rounded; all digits have the same width, so timers do not jump. Other scripts fall back to the system font.
 */
val Nunito = FontFamily(
    Font(R.font.nunito_light, FontWeight.Light),
    Font(R.font.nunito_regular, FontWeight.Normal),
    Font(R.font.nunito_semibold, FontWeight.SemiBold),
    Font(R.font.nunito_bold, FontWeight.Bold),
)

private fun style(size: Int, line: Int, weight: FontWeight = FontWeight.Normal, tracking: TextUnit = 0.sp) = TextStyle(
    fontFamily = Nunito,
    fontSize = size.sp,
    lineHeight = line.sp,
    fontWeight = weight,
    letterSpacing = tracking,
    // Long German words break at a syllable instead of running out of a narrow card.
    hyphens = Hyphens.Auto,
    lineBreak = LineBreak.Paragraph,
)

/** The Hearth type scale (06 Wireframes 2.2). Sizes are the iPhone defaults in sp and follow the font size setting. */
object LoggoutType {
    val timer = style(72, 80, FontWeight.Light)
    val largeTitle = style(34, 41, FontWeight.Bold)
    val title = style(22, 28, FontWeight.SemiBold)
    val headline = style(17, 23, FontWeight.SemiBold)
    val body = style(17, 24)
    val subhead = style(15, 21)
    val footnote = style(13, 18)
    val caption = style(12, 16, FontWeight.SemiBold)

    val material = Typography(
        displayLarge = timer,
        displayMedium = largeTitle,
        displaySmall = largeTitle,
        headlineLarge = largeTitle,
        headlineMedium = title,
        headlineSmall = title,
        titleLarge = title,
        titleMedium = headline,
        titleSmall = headline,
        bodyLarge = body,
        bodyMedium = subhead,
        bodySmall = footnote,
        labelLarge = headline,
        labelMedium = caption,
        labelSmall = caption,
    )
}
