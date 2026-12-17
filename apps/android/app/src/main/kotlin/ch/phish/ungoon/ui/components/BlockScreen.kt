package ch.phish.ungoon.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.core.design.BrandMarkGeometry
import ch.phish.ungoon.core.design.ShieldStyle
import ch.phish.ungoon.ui.theme.FilledColors
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.toColor

/**
 * What the block screen says. The words depend on the level (`ShieldCopyRules`); the look never does.
 *
 * @property secondary "Open after 8 seconds", "Give a reason to open", "Ask partner to open" or "Open Loggout"
 * @property help always there: on Android the second button can skip the help screen, so help needs its own way in
 */
data class BlockScreenState(
    val title: String,
    val subtitle: String,
    val close: UiAction,
    val secondary: UiAction,
    val help: GetHelpAction,
)

/**
 * The block screen, for the block activity and the overlay window alike: no dialogs, no back handling, no view model,
 * nothing that needs an activity. Fixed colours (light Mist) in light and dark mode, so whoever hosts it must ask for
 * dark status bar icons.
 */
@Composable
fun BlockScreenContent(state: BlockScreenState, modifier: Modifier = Modifier) {
    BoxWithConstraints(
        modifier
            .fillMaxSize()
            .background(ShieldStyle.palette.surface.toColor())
            .semantics { paneTitle = state.title }
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .padding(Spacing.l),
    ) {
        if (maxWidth > maxHeight) {
            Row(Modifier.fillMaxSize(), Arrangement.spacedBy(Spacing.l), Alignment.CenterVertically) {
                BlockWords(state, Modifier.weight(1f).fillMaxHeight())
                BlockButtons(state, Modifier.weight(1f))
            }
        } else {
            val most = maxHeight * MOST_HEIGHT_FOR_BUTTONS
            Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
                BlockWords(state, Modifier.weight(1f).widthIn(max = Spacing.contentWidth))
                BlockButtons(state, Modifier.heightIn(max = most).widthIn(max = Spacing.contentWidth))
            }
        }
    }
}

/** The words scroll when they need more room, the buttons stay on screen. */
private const val MOST_HEIGHT_FOR_BUTTONS = 0.65f

@Composable
private fun BlockWords(state: BlockScreenState, modifier: Modifier) {
    val palette = ShieldStyle.palette
    Box(modifier.fillMaxWidth(), Alignment.Center) {
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(vertical = Spacing.m),
            Arrangement.spacedBy(Spacing.m),
            Alignment.CenterHorizontally,
        ) {
            ShieldMark()
            Text(
                state.title,
                Modifier.semantics { heading() },
                color = palette.title.toColor(),
                style = LoggoutType.title,
                textAlign = TextAlign.Center,
            )
            Text(state.subtitle, color = palette.subtitle.toColor(), textAlign = TextAlign.Center)
        }
    }
}

@Composable
private fun BlockButtons(state: BlockScreenState, modifier: Modifier) {
    val palette = ShieldStyle.palette
    Column(modifier.fillMaxWidth().verticalScroll(rememberScrollState()), Arrangement.spacedBy(Spacing.s)) {
        val close = FilledColors(palette.button.toColor(), palette.buttonLabel.toColor())
        val second = FilledColors(palette.secondaryButton.toColor(), palette.secondaryLabel.toColor())
        PillButton(state.close.label, state.close.onClick, close)
        PillButton(state.secondary.label, state.secondary.onClick, second)
        GetHelpLink(state.help, color = palette.help.toColor(), arrangement = Arrangement.Center)
    }
}

/** The mark in Oat on its Sage disk. */
@Composable
fun ShieldMark(modifier: Modifier = Modifier, side: Dp = 72.dp) {
    val palette = ShieldStyle.palette
    Box(modifier.size(side).background(palette.markDisk.toColor(), CircleShape), Alignment.Center) {
        BrandMark(side = side * BrandMarkGeometry.ICON_MARK_SIDE_RATIO.toFloat(), color = palette.markRing.toColor())
    }
}
