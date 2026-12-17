package ch.phish.ungoon.ui.components

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.isLargeText

/**
 * Time left as a number in a ring that empties. [fractionLeft] 1 = all of it, 0 = over. [spoken] = "8 minutes left";
 * not a live region, or TalkBack would talk every second.
 */
@Composable
fun CountdownRing(
    time: String,
    fractionLeft: Float,
    spoken: String,
    modifier: Modifier = Modifier,
    caption: String? = null,
    diameter: Dp = 240.dp,
) {
    val colors = LoggoutTheme.colors
    val target = fractionLeft.coerceIn(0f, 1f)
    val motion = if (LoggoutTheme.reducedMotion) snap<Float>() else tween(durationMillis = 300)
    val shown by animateFloatAsState(target, motion, label = "countdown")
    Column(
        modifier.fillMaxWidth(),
        Arrangement.spacedBy(Spacing.xs),
        Alignment.CenterHorizontally,
    ) {
        Box(
            Modifier
                .widthIn(max = diameter)
                .fillMaxWidth()
                .aspectRatio(1f)
                .clearAndSetSemantics {
                    contentDescription = spoken
                    progressBarRangeInfo = ProgressBarRangeInfo(target, 0f..1f)
                }
                .drawBehind {
                    val width = 10.dp.toPx()
                    val topLeft = Offset(width / 2, width / 2)
                    val ring = Size(size.width - width, size.height - width)
                    drawArc(colors.fill, 0f, 360f, false, topLeft, ring, style = Stroke(width))
                    val style = Stroke(width, cap = StrokeCap.Round)
                    if (shown > 0f) drawArc(colors.primary.fill, -90f, 360f * shown, false, topLeft, ring, style = style)
                }
                .padding(Spacing.xl),
            Alignment.Center,
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    time,
                    style = LoggoutType.timer,
                    maxLines = 1,
                    autoSize = TextAutoSize.StepBased(minFontSize = 20.sp, maxFontSize = LoggoutType.timer.fontSize),
                )
                // Large text does not fit into the circle: the caption goes under it.
                if (caption != null && !isLargeText()) RingCaption(caption)
            }
        }
        if (caption != null && isLargeText()) RingCaption(caption)
    }
}

@Composable
private fun RingCaption(text: String) =
    Text(text, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.subhead, textAlign = TextAlign.Center)

/** 4 s in, 4 s out. */
object BreathingCycle {
    const val BREATH_MILLIS = 4_000

    fun isBreathingIn(elapsedMillis: Long): Boolean = Math.floorMod(elapsedMillis / BREATH_MILLIS, 2L) == 0L
}

/**
 * The breathing circle: grows while [breathingIn], shrinks otherwise. With animations switched off it keeps its size
 * and only the word changes. Silent: the screen says once what to do.
 */
@Composable
fun BreathingRing(breathingIn: Boolean, cue: String, modifier: Modifier = Modifier, diameter: Dp = 180.dp) {
    val colors = LoggoutTheme.colors
    val still = LoggoutTheme.reducedMotion
    val scale by animateFloatAsState(
        if (still || breathingIn) 1f else SMALLEST_BREATH,
        if (still) snap() else tween(BreathingCycle.BREATH_MILLIS, easing = FastOutSlowInEasing),
        label = "breath",
    )
    Column(
        modifier.fillMaxWidth().clearAndSetSemantics {},
        Arrangement.spacedBy(Spacing.xs),
        Alignment.CenterHorizontally,
    ) {
        Box(Modifier.size(diameter), Alignment.Center) {
            Box(
                Modifier
                    .size(diameter)
                    .graphicsLayer {
                        scaleX = scale
                        scaleY = scale
                    }
                    .background(colors.primary.fill, CircleShape),
            )
            if (!isLargeText()) Text(cue, color = colors.primary.content, style = LoggoutType.headline)
        }
        if (isLargeText()) Text(cue, style = LoggoutType.headline, textAlign = TextAlign.Center)
    }
}

private const val SMALLEST_BREATH = 0.65f
