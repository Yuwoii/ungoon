package ch.phish.ungoon.ui.components

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.withText

/**
 * The one way to help, the same words and target everywhere. [spoken] = "Get help. Tools for a strong urge, your
 * partner and helplines."
 */
data class GetHelpAction(val label: String, val spoken: String, val onClick: () -> Unit)

/** The Ember pill, full width (Home, "your partner said no", access lost). Ember is used for nothing else. */
@Composable
fun GetHelpButton(action: GetHelpAction, modifier: Modifier = Modifier) = PillButton(
    text = action.label,
    onClick = action.onClick,
    colors = LoggoutTheme.colors.help,
    modifier = modifier.semantics { contentDescription = action.spoken },
    icon = R.drawable.ic_get_help,
)

/** The small pill in the bar of inner screens. */
@Composable
internal fun GetHelpChip(action: GetHelpAction, modifier: Modifier = Modifier) = PillButton(
    text = action.label,
    onClick = action.onClick,
    colors = LoggoutTheme.colors.help,
    modifier = modifier.width(IntrinsicSize.Max).semantics { contentDescription = action.spoken },
    icon = R.drawable.ic_get_help,
    contentPadding = PaddingValues(horizontal = Spacing.m, vertical = Spacing.xs),
)

/** A text row in Ember, inside cards and on the block screen. */
@Composable
fun GetHelpLink(
    action: GetHelpAction,
    modifier: Modifier = Modifier,
    color: Color = LoggoutTheme.colors.help.fill,
    arrangement: Arrangement.Horizontal = Arrangement.Start,
) {
    Row(
        modifier
            .fillMaxWidth()
            .clip(LoggoutShapes.pill)
            .clickable(role = Role.Button, onClick = action.onClick)
            .semantics { contentDescription = action.spoken }
            .heightIn(min = Spacing.touch)
            .padding(horizontal = Spacing.m, vertical = Spacing.xs),
        horizontalArrangement = arrangement,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(painterResource(R.drawable.ic_get_help), null, Modifier.size(22.dp.withText()), tint = color)
        Text(
            action.label,
            Modifier.weight(1f, fill = false).padding(start = Spacing.xs),
            color = color,
            style = LoggoutType.headline,
        )
    }
}
