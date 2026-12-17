package ch.phish.ungoon.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.BasicAlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing

/** A sheet from the bottom, as tall as its content, with a title and a close button. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LoggoutSheet(
    title: String,
    closeLabel: String,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        modifier = modifier,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = LoggoutTheme.colors.ground,
        contentColor = LoggoutTheme.colors.text,
    ) {
        SheetContent(title, closeLabel, onDismiss, content)
    }
}

/** What is inside the sheet; on its own so it can be shown in a test or a pane. */
@Composable
fun SheetContent(title: String, closeLabel: String, onClose: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(start = Spacing.m, end = Spacing.m, bottom = Spacing.l),
        Arrangement.spacedBy(Spacing.m),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, Modifier.weight(1f).semantics { heading() }, style = LoggoutType.title)
            IconAction(R.drawable.ic_close, closeLabel, onClose)
        }
        content()
    }
}

/**
 * A question with a clear answer. The buttons are below each other, so long German labels fit. With [destructive] the
 * confirm button is red.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LoggoutDialog(
    title: String,
    message: String,
    confirm: UiAction,
    dismiss: UiAction,
    modifier: Modifier = Modifier,
    destructive: Boolean = false,
) {
    BasicAlertDialog(onDismissRequest = dismiss.onClick, modifier) {
        DialogContent(title, message, confirm, dismiss, destructive)
    }
}

@Composable
fun DialogContent(title: String, message: String, confirm: UiAction, dismiss: UiAction, destructive: Boolean) {
    Surface(shape = LoggoutShapes.card, color = LoggoutTheme.colors.card, contentColor = LoggoutTheme.colors.text) {
        Column(Modifier.padding(Spacing.l), Arrangement.spacedBy(Spacing.m)) {
            // The words scroll at very large text; the buttons stay.
            Column(
                Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()),
                Arrangement.spacedBy(Spacing.xs),
            ) {
                Text(title, Modifier.semantics { heading() }, style = LoggoutType.title)
                Text(message)
            }
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
                if (destructive) {
                    DestructiveButton(confirm.label, confirm.onClick, prominent = true)
                } else {
                    PrimaryButton(confirm.label, confirm.onClick)
                }
                SecondaryButton(dismiss.label, dismiss.onClick)
            }
        }
    }
}
