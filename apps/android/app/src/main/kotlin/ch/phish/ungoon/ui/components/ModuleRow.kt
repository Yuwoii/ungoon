package ch.phish.ungoon.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.ui.theme.LoggoutColors
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.isLargeText
import ch.phish.ungoon.ui.theme.withText

/** How a protection status looks. The word always stands next to it; red only for "Not protected". */
enum class ProtectionLook(@param:DrawableRes val icon: Int) {
    Protected(R.drawable.ic_ok),
    NotProtected(R.drawable.ic_warning),
    Repick(R.drawable.ic_repick),
    NothingChosen(R.drawable.ic_unselected),
    Off(R.drawable.ic_off),
    ChangePending(R.drawable.ic_pending),
}

internal fun ProtectionLook.color(colors: LoggoutColors): Color = when (this) {
    ProtectionLook.Protected -> colors.okStatus
    ProtectionLook.NotProtected -> colors.faultStatus
    ProtectionLook.Repick, ProtectionLook.ChangePending -> colors.warnStatus
    ProtectionLook.NothingChosen, ProtectionLook.Off -> colors.neutralStatus
}.symbol

@Composable
fun ProtectionLabel(look: ProtectionLook, text: String, modifier: Modifier = Modifier) {
    Row(modifier, Arrangement.spacedBy(Spacing.xxs), Alignment.CenterVertically) {
        Icon(painterResource(look.icon), null, Modifier.size(16.dp.withText()), look.color(LoggoutTheme.colors))
        Text(text, Modifier.weight(1f, fill = false), color = LoggoutTheme.colors.text, style = LoggoutType.caption)
    }
}

/** A quiet line with a small symbol: "Locked until 3 Mar 2027" with the calendar (never a lock symbol). */
@Composable
fun IconLine(@DrawableRes icon: Int, text: String, modifier: Modifier = Modifier) {
    val color = LoggoutTheme.colors.textSecondary
    Row(modifier, Arrangement.spacedBy(Spacing.xxs), Alignment.CenterVertically) {
        Icon(painterResource(icon), null, Modifier.size(18.dp.withText()), color)
        Text(text, Modifier.weight(1f, fill = false), color = color, style = LoggoutType.subhead)
    }
}

/**
 * One module on Home. Texts are ready to show.
 *
 * @property level null for a module that is switched off: no badge
 * @property streak "12 d"
 * @property detail "18 of 30 min left"
 * @property lockedUntil "Locked until 3 Mar 2027"
 * @property spoken the whole row as one phrase: name, level, streak in days, status
 * @property spokenDetail what follows it: allowance or the lock's end date written out
 */
data class ModuleRowState(
    val kind: ModuleKind,
    val name: String,
    val level: Level?,
    val levelName: String,
    val levelDescription: String?,
    val streak: String?,
    val look: ProtectionLook,
    val lookText: String,
    val detail: String?,
    val lockedUntil: String?,
    val spoken: String,
    val spokenDetail: String?,
)

/** [more] is a second action ("Streak history"): by long press, and by name in TalkBack's actions menu. */
@Composable
fun ModuleRow(state: ModuleRowState, onClick: () -> Unit, modifier: Modifier = Modifier, more: UiAction? = null) {
    val row = modifier
        .fillMaxWidth()
        .combinedClickable(
            role = Role.Button,
            onLongClickLabel = more?.label,
            onLongClick = more?.onClick,
            onClick = onClick,
        )
        .clearAndSetSemantics {
            contentDescription = state.spoken
            if (state.spokenDetail != null) stateDescription = state.spokenDetail
            if (more != null) {
                customActions = listOf(
                    CustomAccessibilityAction(more.label) {
                        more.onClick()
                        true
                    },
                )
            }
        }
        .heightIn(min = Spacing.touch)
        .padding(Spacing.m)
    if (isLargeText()) {
        Column(row, Arrangement.spacedBy(Spacing.xs)) {
            KindIcon(state.kind)
            ModuleNameAndLevel(state)
            ModuleStreak(state)
            ProtectionLabel(state.look, state.lookText)
            ModuleDetails(state)
        }
    } else {
        Row(row, Arrangement.spacedBy(Spacing.s)) {
            KindIcon(state.kind)
            Column(Modifier.weight(1f), Arrangement.spacedBy(Spacing.xxs)) {
                ModuleHeader(state)
                ModuleDetails(state)
            }
        }
    }
}

/**
 * Name and level with streak and status at the end of the line. When the level badge or the longest word of the name
 * would not fit next to them, streak and status go below instead: measured, because it depends on the phone, the
 * font size and the language together.
 */
@Composable
private fun ModuleHeader(state: ModuleRowState) = Layout(
    contents = listOf(
        { ModuleNameAndLevel(state) },
        { ModuleStreak(state) },
        { ProtectionLabel(state.look, state.lookText) },
    ),
) { (names, streaks, labels), constraints ->
    val name = names.single()
    val label = labels.single()
    val lineGap = Spacing.xxs.roundToPx()
    val unlimited = Constraints.Infinity
    val labelWidth = label.maxIntrinsicWidth(unlimited)
        .coerceAtMost(maxOf(STATUS_WIDTH.roundToPx(), label.minIntrinsicWidth(unlimited)))
    val endWidth = maxOf(labelWidth, streaks.maxOfOrNull { it.maxIntrinsicWidth(unlimited) } ?: 0)
    val nameRoom = constraints.maxWidth - Spacing.s.roundToPx() - endWidth
    val sideBySide = name.minIntrinsicWidth(unlimited) <= nameRoom

    val loose = constraints.copy(minWidth = 0, minHeight = 0)
    val namePart = name.measure(if (sideBySide) loose.copy(maxWidth = nameRoom) else loose)
    val endParts = (streaks + label).map { it.measure(if (sideBySide) loose.copy(maxWidth = endWidth) else loose) }
    val endHeight = endParts.sumOf { it.height } + lineGap * (endParts.size - 1)
    val height = if (sideBySide) maxOf(namePart.height, endHeight) else namePart.height + lineGap + endHeight
    layout(constraints.maxWidth, height) {
        namePart.placeRelative(0, 0)
        var y = if (sideBySide) 0 else namePart.height + lineGap
        for (part in endParts) {
            part.placeRelative(if (sideBySide) constraints.maxWidth - part.width else 0, y)
            y += part.height + lineGap
        }
    }
}

/** A longer status wraps between words rather than taking the room of the name. */
private val STATUS_WIDTH = 120.dp

@Composable
private fun ModuleNameAndLevel(state: ModuleRowState) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.xxs)) {
        Text(state.name, color = LoggoutTheme.colors.text, style = LoggoutType.headline)
        if (state.level != null) {
            LevelBadge(state.level, state.levelName, state.levelName)
        }
    }
}

@Composable
private fun ModuleStreak(state: ModuleRowState) {
    if (state.streak != null) {
        Text(state.streak, color = LoggoutTheme.colors.primary.fill, style = LoggoutType.headline)
    }
}

@Composable
private fun ModuleDetails(state: ModuleRowState) {
    if (state.level != null && state.levelDescription != null) {
        Text(state.levelDescription, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
    }
    if (state.detail != null) {
        Text(state.detail, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.subhead)
    }
    if (state.lockedUntil != null) IconLine(R.drawable.ic_calendar, state.lockedUntil)
}
