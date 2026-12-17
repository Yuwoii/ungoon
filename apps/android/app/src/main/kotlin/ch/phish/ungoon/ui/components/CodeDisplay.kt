package ch.phish.ungoon.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.sp
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing

/** An invite code, always on one line (it shrinks before it would break) and read letter by letter. */
@Composable
fun CodeDisplay(code: String, modifier: Modifier = Modifier) {
    Box(
        modifier
            .fillMaxWidth()
            .background(LoggoutTheme.colors.tint, LoggoutShapes.card)
            .clearAndSetSemantics { contentDescription = spokenCode(code) }
            .padding(Spacing.l),
        Alignment.Center,
    ) {
        Text(
            code,
            color = LoggoutTheme.colors.text,
            // Codes are Latin: the two halves must not swap places in a right-to-left layout.
            style = LoggoutType.largeTitle.copy(letterSpacing = 2.sp, textDirection = TextDirection.Ltr),
            maxLines = 1,
            softWrap = false,
            autoSize = TextAutoSize.StepBased(minFontSize = 12.sp, maxFontSize = LoggoutType.largeTitle.fontSize),
        )
    }
}

internal fun spokenCode(code: String): String = code.filter(Char::isLetterOrDigit).toList().joinToString(", ")
