package ch.phish.ungoon.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.withText

/** One of a few short options, side by side ("5 / 15 / 30 / 60 min"); below each other when one would not fit. */
@Composable
fun SegmentedChoice(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val measurer = rememberTextMeasurer()
    val frame = modifier
        .fillMaxWidth()
        .background(LoggoutTheme.colors.fill, LoggoutShapes.pill)
        .padding(Spacing.xxs)
        .selectableGroup()
    BoxWithConstraints(frame) {
        val widest = options.maxOf { measurer.measure(it, LoggoutType.headline, softWrap = false).size.width }
        val needed = with(LocalDensity.current) { widest.toDp() } + SEGMENT_PADDING * 2 + 2.dp
        if (needed * options.size <= maxWidth) {
            Row { options.forEachIndexed { index, text -> Segment(text, index == selected, Modifier.weight(1f)) { onSelect(index) } } }
        } else {
            Column {
                options.forEachIndexed { index, text ->
                    Segment(text, index == selected, Modifier.fillMaxWidth()) { onSelect(index) }
                }
            }
        }
    }
}

private val SEGMENT_PADDING = Spacing.xs

@Composable
private fun Segment(text: String, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val colors = LoggoutTheme.colors
    val look = if (selected) {
        Modifier.background(colors.card, LoggoutShapes.pill).border(2.dp, colors.primary.fill, LoggoutShapes.pill)
    } else {
        Modifier
    }
    Box(
        modifier
            .clip(LoggoutShapes.pill)
            .then(look)
            .selectable(selected, role = Role.RadioButton, onClick = onClick)
            .heightIn(min = Spacing.touch)
            .padding(horizontal = SEGMENT_PADDING, vertical = Spacing.xs),
        Alignment.Center,
    ) {
        Text(
            text,
            color = if (selected) colors.primary.fill else colors.textSecondary,
            style = LoggoutType.headline,
            textAlign = TextAlign.Center,
        )
    }
}

/** Wraps a set of [RadioCard]s so TalkBack says "1 of 3". */
@Composable
fun RadioCardGroup(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) =
    Column(modifier.selectableGroup(), Arrangement.spacedBy(Spacing.s), content = content)

/** A card that is one option: Sage border and check when chosen. [spoken] replaces what the content would read out. */
@Composable
fun RadioCard(
    selected: Boolean,
    onSelect: () -> Unit,
    modifier: Modifier = Modifier,
    spoken: String? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val colors = LoggoutTheme.colors
    val border = if (selected) BorderStroke(2.dp, colors.primary.fill) else BorderStroke(1.dp, colors.separator)
    val semantics = if (spoken == null) {
        Modifier.semantics(mergeDescendants = true) {}
    } else {
        Modifier.clearAndSetSemantics { contentDescription = spoken }
    }
    Surface(
        modifier
            .fillMaxWidth()
            .clip(LoggoutShapes.card)
            .selectable(selected, role = Role.RadioButton, onClick = onSelect)
            .then(semantics),
        LoggoutShapes.card,
        colors.card,
        colors.text,
        border = border,
    ) {
        Row(Modifier.heightIn(min = Spacing.touch).padding(Spacing.m), Arrangement.spacedBy(Spacing.s)) {
            Icon(
                painterResource(if (selected) R.drawable.ic_ok else R.drawable.ic_unselected),
                contentDescription = null,
                Modifier.size(24.dp.withText()),
                tint = if (selected) colors.primary.fill else colors.textSecondary,
            )
            Column(Modifier.weight(1f), Arrangement.spacedBy(Spacing.xxs), content = content)
        }
    }
}

/** A [RadioCard] with a title and one sentence. */
@Composable
fun RadioCard(title: String, text: String?, selected: Boolean, onSelect: () -> Unit, modifier: Modifier = Modifier) =
    RadioCard(selected, onSelect, modifier) {
        Text(title, style = LoggoutType.headline)
        if (text != null) Text(text, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.subhead)
    }

/**
 * One level in the level picker.
 *
 * @property note "(current)" or "(less strict)"
 * @property summary the sentence with the module's own numbers
 */
data class LevelCardState(
    val level: Level,
    val name: String,
    val description: String,
    val summary: String,
    val note: String?,
    val spoken: String,
)

@Composable
fun LevelCard(state: LevelCardState, selected: Boolean, onSelect: () -> Unit, modifier: Modifier = Modifier) {
    val colors = LoggoutTheme.colors
    RadioCard(selected, onSelect, modifier, spoken = state.spoken) {
        ReflowRow(
            leading = { LevelBadge(state.level, state.name, state.name) },
            trailing = {
                if (state.note != null) Text(state.note, color = colors.textSecondary, style = LoggoutType.footnote)
            },
        )
        Text(state.description, color = colors.textSecondary, style = LoggoutType.footnote)
        Text(state.summary, style = LoggoutType.subhead)
    }
}
