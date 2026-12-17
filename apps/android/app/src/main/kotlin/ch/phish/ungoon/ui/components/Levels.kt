package ch.phish.ungoon.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.core.design.BrandMarkGeometry
import ch.phish.ungoon.core.design.LevelGlyphSpec
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.withText

/** Three dots that fill up with the level, from the reading side. Silent: the word next to it says the level. */
@Composable
fun LevelGlyph(level: Level, modifier: Modifier = Modifier, dot: Dp = LevelGlyphSpec.DEFAULT_DOT_DIAMETER.dp) {
    val color = LoggoutTheme.colors.level
    val height = dot.withText()
    val spec = LevelGlyphSpec.of(level)
    Canvas(modifier.size(height * LevelGlyphSpec.ASPECT_RATIO.toFloat(), height)) {
        val diameter = size.height
        repeat(LevelGlyphSpec.DOT_COUNT) { index ->
            val unit = LevelGlyphSpec.dotCentre(index)
            val fromStart = unit.x.toFloat() * diameter
            val x = if (layoutDirection == LayoutDirection.Rtl) size.width - fromStart else fromStart
            val centre = Offset(x, unit.y.toFloat() * diameter)
            if (spec.isFilled(index)) {
                drawCircle(color, diameter / 2, centre)
            } else {
                val stroke = Stroke(diameter * LevelGlyphSpec.RING_STROKE_RATIO.toFloat())
                drawCircle(color, diameter * LevelGlyphSpec.RING_RADIUS_RATIO.toFloat(), centre, style = stroke)
            }
        }
    }
}

/**
 * Dots and the level's name. [spoken] = "Level Commit". The name is never broken or cut: the badge asks for its full
 * width, and only where even a line of its own is too narrow the letters get smaller.
 */
@Composable
fun LevelBadge(level: Level, name: String, spoken: String, modifier: Modifier = Modifier) {
    Row(
        modifier
            // Its smallest width is the whole name, not the longest word; layouts around it can rely on that.
            .width(IntrinsicSize.Max)
            .background(LoggoutTheme.colors.tint, RoundedCornerShape(percent = 50))
            .padding(horizontal = Spacing.s, vertical = Spacing.xxs)
            .clearAndSetSemantics { contentDescription = spoken },
        horizontalArrangement = Arrangement.spacedBy(6.dp.withText()),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LevelGlyph(level)
        Text(
            name,
            color = LoggoutTheme.colors.text,
            style = LoggoutType.caption,
            maxLines = 1,
            softWrap = false,
            autoSize = TextAutoSize.StepBased(LoggoutType.caption.fontSize / 2, LoggoutType.caption.fontSize),
        )
    }
}

@get:DrawableRes
val ModuleKind.icon: Int
    get() = when (this) {
        ModuleKind.SOCIAL -> R.drawable.ic_social
        ModuleKind.GAMING -> R.drawable.ic_gaming
        ModuleKind.GAMBLING -> R.drawable.ic_gambling
        ModuleKind.PORN -> R.drawable.ic_porn
        ModuleKind.CUSTOM -> R.drawable.ic_custom
    }

/** The symbol of a module kind on a Mist tile: 40 dp in rows, 56 dp in a header. Silent. */
@Composable
fun KindIcon(kind: ModuleKind, modifier: Modifier = Modifier, side: Dp = 40.dp) = IconTile(kind.icon, modifier, side)

@Composable
fun IconTile(@DrawableRes icon: Int, modifier: Modifier = Modifier, side: Dp = 40.dp) {
    Box(
        modifier.size(side.withText()).background(LoggoutTheme.colors.tint, LoggoutShapes.medium),
        contentAlignment = Alignment.Center,
    ) {
        Icon(painterResource(icon), null, Modifier.size((side * 0.58f).withText()), LoggoutTheme.colors.primary.fill)
    }
}

/** The open ring with a dot. Silent: the app's name stands next to it. */
@Composable
fun BrandMark(modifier: Modifier = Modifier, side: Dp = 28.dp, color: Color = LoggoutTheme.colors.primary.fill) {
    Canvas(modifier.size(side)) {
        val stroke = size.width * BrandMarkGeometry.STROKE_RATIO.toFloat()
        val radius = size.width * BrandMarkGeometry.RING_RADIUS_RATIO.toFloat()
        drawArc(
            color,
            startAngle = BrandMarkGeometry.ARC_START_DEGREES.toFloat(),
            sweepAngle = BrandMarkGeometry.ARC_SWEEP_DEGREES.toFloat(),
            useCenter = false,
            topLeft = Offset(center.x - radius, center.y - radius),
            size = Size(radius * 2, radius * 2),
            style = Stroke(stroke, cap = StrokeCap.Round),
        )
        val dot = BrandMarkGeometry.dotCentre
        drawCircle(color, stroke / 2, Offset(dot.x.toFloat() * size.width, dot.y.toFloat() * size.height))
    }
}
