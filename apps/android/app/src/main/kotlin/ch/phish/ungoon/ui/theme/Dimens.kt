package ch.phish.ungoon.ui.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Shapes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

object Spacing {
    val xxs = 4.dp
    val xs = 8.dp
    val s = 12.dp
    val m = 16.dp
    val l = 24.dp
    val xl = 32.dp

    /** Smallest touch target. */
    val touch = 48.dp

    /** Text and buttons do not grow wider than this on tablets and in landscape. */
    val contentWidth = 600.dp
}

object LoggoutShapes {
    val small = RoundedCornerShape(10.dp)
    val medium = RoundedCornerShape(14.dp)
    val card = RoundedCornerShape(22.dp)

    /** Half the height of a one-line button: a capsule that becomes a rounded box when the label needs two lines. */
    val pill = RoundedCornerShape(26.dp)

    val material = Shapes(small, small, medium, card, card)
}

/** A size that grows with the text (icons, dots, tiles): [this] at the default font size. */
@Composable
@ReadOnlyComposable
fun Dp.withText(): Dp = with(LocalDensity.current) { value.sp.toDp() }

/** From this font scale on, rows put their parts below each other. */
const val LARGE_TEXT_SCALE = 1.5f

@Composable
@ReadOnlyComposable
fun isLargeText(): Boolean = LocalDensity.current.fontScale >= LARGE_TEXT_SCALE
