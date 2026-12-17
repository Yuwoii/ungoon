package ch.phish.ungoon.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.withText

/** Both parts on one line, [trailing] at the end; when they do not fit, [trailing] moves under [leading]. */
@Composable
fun ReflowRow(
    leading: @Composable () -> Unit,
    trailing: @Composable () -> Unit,
    modifier: Modifier = Modifier,
) {
    FlowRow(
        modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalArrangement = Arrangement.spacedBy(Spacing.xxs),
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.padding(end = Spacing.s)) { leading() }
        trailing()
    }
}

/** A settings row. With [onClick] it opens something (arrow); without, it only shows a value (no arrow). */
@Composable
fun SettingRow(
    title: String,
    modifier: Modifier = Modifier,
    value: String? = null,
    description: String? = null,
    @DrawableRes icon: Int? = null,
    destructive: Boolean = false,
    onClick: (() -> Unit)? = null,
) {
    val colors = LoggoutTheme.colors
    val tap = if (onClick == null) {
        Modifier.semantics(mergeDescendants = true) {}
    } else {
        Modifier.clickable(role = Role.Button, onClick = onClick)
    }
    RowFrame(modifier.then(tap)) {
        if (icon != null) Icon(painterResource(icon), null, Modifier.size(24.dp.withText()), colors.primary.fill)
        Column(Modifier.weight(1f), Arrangement.spacedBy(Spacing.xxs)) {
            ReflowRow(
                leading = { Text(title, color = if (destructive) colors.errorText else colors.text) },
                trailing = { if (value != null) Text(value, color = colors.textSecondary) },
            )
            if (description != null) Description(description)
        }
        if (onClick != null && !destructive) Chevron()
    }
}

/** The whole row is the switch, read as one: title, description, on or off. */
@Composable
fun SwitchRow(
    title: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    description: String? = null,
    enabled: Boolean = true,
) {
    val colors = LoggoutTheme.colors
    RowFrame(modifier.toggleable(checked, enabled, Role.Switch, onValueChange = onCheckedChange)) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(Spacing.xxs)) {
            Text(title, color = if (enabled) colors.text else colors.textSecondary)
            if (description != null) Description(description)
        }
        Switch(
            checked,
            onCheckedChange = null,
            enabled = enabled,
            colors = SwitchDefaults.colors(
                checkedThumbColor = colors.primary.content,
                checkedTrackColor = colors.primary.fill,
                uncheckedThumbColor = colors.textSecondary,
                uncheckedTrackColor = colors.card,
                uncheckedBorderColor = colors.textSecondary,
            ),
        )
    }
}

/**
 * One of several things to choose from ("Which apps?"). The whole row is the checkbox. [icon] is a slot because an
 * app's own symbol is a bitmap; it stays silent, the title names it.
 */
@Composable
fun CheckRow(
    title: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    description: String? = null,
    enabled: Boolean = true,
    icon: (@Composable () -> Unit)? = null,
) {
    val colors = LoggoutTheme.colors
    RowFrame(modifier.toggleable(checked, enabled, Role.Checkbox, onValueChange = onCheckedChange)) {
        if (icon != null) Box(Modifier.size(40.dp).clearAndSetSemantics {}, Alignment.Center) { icon() }
        Column(Modifier.weight(1f), Arrangement.spacedBy(Spacing.xxs)) {
            Text(title, color = if (enabled) colors.text else colors.textSecondary)
            if (description != null) Description(description)
        }
        Checkbox(
            checked,
            onCheckedChange = null,
            enabled = enabled,
            colors = CheckboxDefaults.colors(
                checkedColor = colors.primary.fill,
                checkmarkColor = colors.primary.content,
                uncheckedColor = colors.textSecondary,
                disabledCheckedColor = colors.textSecondary,
                disabledUncheckedColor = colors.textSecondary,
            ),
        )
    }
}

/** A person: initials, name, one quiet line ("last check-in 2 min ago") and optionally a status. */
@Composable
fun PersonRow(
    name: String,
    detail: String?,
    modifier: Modifier = Modifier,
    look: ProtectionLook? = null,
    lookText: String? = null,
    onClick: (() -> Unit)? = null,
) {
    val colors = LoggoutTheme.colors
    val tap = if (onClick == null) {
        Modifier.semantics(mergeDescendants = true) {}
    } else {
        Modifier.clickable(role = Role.Button, onClick = onClick)
    }
    RowFrame(modifier.then(tap)) {
        Avatar(name)
        Column(Modifier.weight(1f), Arrangement.spacedBy(Spacing.xxs)) {
            Text(name, style = LoggoutType.headline)
            if (detail != null) Text(detail, color = colors.textSecondary, style = LoggoutType.subhead)
            if (look != null && lookText != null) ProtectionLabel(look, lookText)
        }
        if (onClick != null) Chevron()
    }
}

/** Initials on a Mist circle, silent: the name stands next to it. */
@Composable
fun Avatar(name: String, modifier: Modifier = Modifier, side: Dp = 44.dp) {
    val colors = LoggoutTheme.colors
    val diameter = side.withText()
    // A share of the circle, not sp: large font sizes grow small text more than the circle. Wide pairs ("WW") shrink.
    val largest = with(LocalDensity.current) { (diameter * 0.39f).toSp() }
    Box(
        modifier.size(diameter).clip(CircleShape).background(colors.tint).clearAndSetSemantics {},
        Alignment.Center,
    ) {
        Text(
            initials(name),
            Modifier.padding(horizontal = diameter * 0.1f),
            color = colors.primary.fill,
            style = LoggoutType.headline.copy(fontSize = largest, lineHeight = TextUnit.Unspecified),
            maxLines = 1,
            softWrap = false,
            autoSize = TextAutoSize.StepBased(largest / 2, largest),
        )
    }
}

/** A list of facts ("What your partner sees"). Each line is read as one. */
@Composable
fun InfoList(items: List<InfoItem>, modifier: Modifier = Modifier) {
    val colors = LoggoutTheme.colors
    Column(modifier.fillMaxWidth(), Arrangement.spacedBy(Spacing.s)) {
        for (item in items) {
            Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(Spacing.s)) {
                Icon(painterResource(item.icon), null, Modifier.size(22.dp.withText()), colors.primary.fill)
                Column(Modifier.weight(1f)) {
                    Text(item.text)
                    if (item.detail != null) Description(item.detail)
                }
            }
        }
    }
}

data class InfoItem(val text: String, @param:DrawableRes val icon: Int = R.drawable.ic_check, val detail: String? = null)

@Composable
private fun RowFrame(modifier: Modifier, content: @Composable RowScope.() -> Unit) = Row(
    modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = Spacing.m, vertical = Spacing.s),
    Arrangement.spacedBy(Spacing.s),
    Alignment.CenterVertically,
    content,
)

@Composable
private fun Description(text: String) =
    Text(text, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)

@Composable
private fun Chevron() =
    Icon(painterResource(R.drawable.ic_chevron), null, Modifier.size(22.dp), LoggoutTheme.colors.textSecondary)
