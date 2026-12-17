package ch.phish.ungoon.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.StatusCardColors
import ch.phish.ungoon.ui.theme.withText

/** Nothing here yet: symbol, title, one sentence, one button. */
@Composable
fun EmptyState(
    @DrawableRes icon: Int,
    title: String,
    message: String,
    modifier: Modifier = Modifier,
    action: UiAction? = null,
) {
    val colors = LoggoutTheme.colors
    StateColumn(icon, StatusCardColors(colors.tint, colors.primary.fill), title, message, modifier) {
        if (action != null) PrimaryButton(action.label, action.onClick)
    }
}

/** No connection. Blocking still works, so this is a calm state, not a red one. */
@Composable
fun OfflineState(title: String, message: String, retry: UiAction, modifier: Modifier = Modifier) =
    StateColumn(R.drawable.ic_offline, LoggoutTheme.colors.neutralStatus, title, message, modifier) {
        SecondaryButton(retry.label, retry.onClick)
    }

/** Something failed: a plain reason (never a code) and a way to try again. */
@Composable
fun ErrorState(title: String, message: String, retry: UiAction, modifier: Modifier = Modifier) =
    StateColumn(R.drawable.ic_error, LoggoutTheme.colors.faultStatus, title, message, modifier) {
        PrimaryButton(retry.label, retry.onClick)
    }

/** A spinner with a verb ("Sending…"). */
@Composable
fun LoadingRow(verb: String, modifier: Modifier = Modifier) {
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = Spacing.touch)
            .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
        Arrangement.spacedBy(Spacing.s, Alignment.CenterHorizontally),
        Alignment.CenterVertically,
    ) {
        CircularProgressIndicator(Modifier.size(24.dp), color = LoggoutTheme.colors.primary.fill, strokeWidth = 3.dp)
        Text(verb, Modifier.weight(1f, fill = false))
    }
}

@Composable
private fun StateColumn(
    @DrawableRes icon: Int,
    tile: StatusCardColors,
    title: String,
    message: String,
    modifier: Modifier,
    button: @Composable () -> Unit,
) {
    Column(
        modifier.fillMaxWidth().padding(Spacing.m),
        Arrangement.spacedBy(Spacing.m),
        Alignment.CenterHorizontally,
    ) {
        Box(Modifier.size(64.dp.withText()).background(tile.fill, LoggoutShapes.card), Alignment.Center) {
            Icon(painterResource(icon), null, Modifier.size(34.dp.withText()), tile.symbol)
        }
        Column(
            Modifier.semantics { liveRegion = LiveRegionMode.Polite },
            Arrangement.spacedBy(Spacing.xs),
            Alignment.CenterHorizontally,
        ) {
            Text(title, Modifier.semantics { heading() }, style = LoggoutType.title, textAlign = TextAlign.Center)
            Text(message, color = LoggoutTheme.colors.textSecondary, textAlign = TextAlign.Center)
        }
        button()
    }
}
