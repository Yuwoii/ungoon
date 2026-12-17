package ch.phish.ungoon.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.error
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.withText

/** "12 / 15" under a field and how TalkBack says it ("12 of at least 15 characters"). */
data class FieldCounter(val text: String, val spoken: String)

/**
 * A text field with its label above it. [minLines] > 1 makes it a box for a longer text. [error] is shown under the
 * field with a symbol and read out; the frame turns red.
 */
@Composable
fun LoggoutTextField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    placeholder: String? = null,
    counter: FieldCounter? = null,
    error: String? = null,
    enabled: Boolean = true,
    minLines: Int = 1,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
) {
    val colors = LoggoutTheme.colors
    val source = remember { MutableInteractionSource() }
    val focused by source.collectIsFocusedAsState()
    val frame = when {
        error != null -> colors.errorText
        focused -> colors.primary.fill
        else -> colors.textSecondary
    }
    Column(modifier.fillMaxWidth(), Arrangement.spacedBy(Spacing.xxs)) {
        BasicTextField(
            value,
            onValueChange,
            Modifier.fillMaxWidth().semantics { if (error != null) error(error) },
            enabled,
            textStyle = LoggoutType.body.copy(color = colors.text),
            keyboardOptions = keyboardOptions,
            keyboardActions = keyboardActions,
            singleLine = minLines == 1,
            minLines = minLines,
            interactionSource = source,
            cursorBrush = SolidColor(colors.primary.fill),
        ) { input ->
            // The label sits inside the field's own node, so it is read together with the text.
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.xxs)) {
                Text(label, style = LoggoutType.headline)
                Box(
                    Modifier
                        .fillMaxWidth()
                        .heightIn(min = 52.dp)
                        .background(if (enabled) colors.card else colors.fill, LoggoutShapes.medium)
                        .border(if (focused || error != null) 2.dp else 1.dp, frame, LoggoutShapes.medium)
                        .padding(Spacing.s),
                    if (minLines == 1) Alignment.CenterStart else Alignment.TopStart,
                ) {
                    if (value.isEmpty() && placeholder != null) Text(placeholder, color = colors.textSecondary)
                    input()
                }
            }
        }
        if (error != null) InlineError(error)
        if (counter != null) {
            Text(
                counter.text,
                Modifier.align(Alignment.End).semantics { contentDescription = counter.spoken },
                color = colors.textSecondary,
                style = LoggoutType.footnote,
            )
        }
    }
}

/** A red cross with text in the normal colour; read out when it appears. */
@Composable
fun InlineError(text: String, modifier: Modifier = Modifier) {
    Row(
        modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
        Arrangement.spacedBy(Spacing.xs),
    ) {
        Icon(painterResource(R.drawable.ic_error), null, Modifier.size(20.dp.withText()), LoggoutTheme.colors.errorText)
        Text(text, style = LoggoutType.subhead)
    }
}
