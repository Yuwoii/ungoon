package ch.phish.ungoon.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.ui.theme.FilledColors
import ch.phish.ungoon.ui.theme.LoggoutColors
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.withText

/**
 * The main action, full width. [loadingText] non-null = working: the button stays in place, shows a spinner, cannot be
 * pressed and TalkBack reads the text.
 */
@Composable
fun PrimaryButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    loadingText: String? = null,
) = PillButton(text, onClick, LoggoutTheme.colors.primary, modifier, enabled, loadingText)

@Composable
fun SecondaryButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    loadingText: String? = null,
) {
    val colors = LoggoutTheme.colors
    PillButton(text, onClick, FilledColors(colors.tint, colors.primary.fill), modifier, enabled, loadingText)
}

/** Deletes or ends something. [prominent] only for the last confirmation. */
@Composable
fun DestructiveButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    prominent: Boolean = false,
    enabled: Boolean = true,
    loadingText: String? = null,
) {
    val colors = LoggoutTheme.colors
    PillButton(text, onClick, if (prominent) colors.danger else colors.dangerSoft, modifier, enabled, loadingText)
}

/**
 * A button as wide as its text, for several next to each other in a [CompactButtonRow] ("Call", "Chat").
 *
 * @param spoken what TalkBack reads instead ("Call Pro Juventute 147"); keep the visible words in it for Voice Access
 * @param urgent the red of emergency calls (144, 112), nothing else
 */
@Composable
fun CompactButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    spoken: String? = null,
    urgent: Boolean = false,
    @DrawableRes icon: Int? = null,
) {
    val colors = LoggoutTheme.colors
    PillButton(
        text,
        onClick,
        if (urgent) colors.danger else FilledColors(colors.tint, colors.primary.fill),
        modifier.semantics { if (spoken != null) contentDescription = spoken },
        icon = icon,
        contentPadding = PaddingValues(horizontal = Spacing.m, vertical = Spacing.xs),
        fullWidth = false,
    )
}

/** [CompactButton]s side by side; those that do not fit continue on the next line. */
@Composable
fun CompactButtonRow(modifier: Modifier = Modifier, content: @Composable () -> Unit) = FlowRow(
    modifier.fillMaxWidth(),
    Arrangement.spacedBy(Spacing.xs),
    Arrangement.spacedBy(Spacing.xs),
) { content() }

/** A text button for the way out ("Not now"). As wide as its text unless [modifier] says otherwise. */
@Composable
fun QuietButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val colors = LoggoutTheme.colors
    Box(
        modifier
            .clip(LoggoutShapes.pill)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .heightIn(min = Spacing.touch)
            .padding(horizontal = Spacing.m, vertical = Spacing.xs),
        contentAlignment = Alignment.Center,
    ) {
        val color = if (enabled) colors.primary.fill else colors.textSecondary
        Text(text, color = color, style = LoggoutType.headline, textAlign = TextAlign.Center)
    }
}

/** An icon with a 48 dp target. [label] is what TalkBack reads. */
@Composable
fun IconAction(
    @DrawableRes icon: Int,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    tint: Color = LoggoutTheme.colors.primary.fill,
) {
    Box(
        modifier
            .clip(LoggoutShapes.pill)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label }
            .size(Spacing.touch),
        contentAlignment = Alignment.Center,
    ) {
        Icon(painterResource(icon), contentDescription = null, Modifier.size(26.dp), tint = tint)
    }
}

/** Outline of a disabled pill: the secondary text colour, which keeps >= 3:1 on every ground. */
internal fun disabledOutline(colors: LoggoutColors): Color = colors.textSecondary

@Composable
internal fun PillButton(
    text: String,
    onClick: () -> Unit,
    colors: FilledColors,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    loadingText: String? = null,
    @DrawableRes icon: Int? = null,
    border: BorderStroke? = null,
    contentPadding: PaddingValues = PaddingValues(horizontal = Spacing.l, vertical = Spacing.s),
    fullWidth: Boolean = true,
) {
    val isDisabled = !enabled && loadingText == null
    val shown = if (isDisabled) LoggoutTheme.colors.disabled else colors
    Surface(
        onClick = onClick,
        modifier = modifier
            .then(if (fullWidth) Modifier.fillMaxWidth() else Modifier)
            .semantics {
                role = Role.Button
                if (loadingText != null) stateDescription = loadingText
            },
        enabled = enabled && loadingText == null,
        shape = LoggoutShapes.pill,
        color = shown.fill,
        contentColor = shown.content,
        // A disabled pill is beige on a beige ground; the outline keeps its shape visible (graphic >= 3:1).
        border = border ?: if (isDisabled) BorderStroke(1.dp, disabledOutline(LoggoutTheme.colors)) else null,
    ) {
        Row(
            Modifier.heightIn(min = 52.dp).padding(contentPadding),
            horizontalArrangement = Arrangement.spacedBy(Spacing.xs, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (loadingText != null) {
                CircularProgressIndicator(Modifier.size(20.dp.withText()), color = shown.content, strokeWidth = 2.5.dp)
            } else if (icon != null) {
                Icon(painterResource(icon), contentDescription = null, Modifier.size(22.dp.withText()))
            }
            Text(
                text,
                Modifier.weight(1f, fill = false),
                style = LoggoutType.headline,
                textAlign = TextAlign.Center,
            )
        }
    }
}
