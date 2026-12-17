package ch.phish.ungoon.ui.components

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing

/** Amber = needs attention, red = a fault (not protected, error), green = done. Red is never used for a level. */
enum class CardTone { Normal, Amber, Red, Green }

@Composable
fun LoggoutCard(
    modifier: Modifier = Modifier,
    tone: CardTone = CardTone.Normal,
    padding: Dp = Spacing.m,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val colors = LoggoutTheme.colors
    val fill = when (tone) {
        CardTone.Normal -> colors.card
        CardTone.Amber -> colors.warnStatus.fill
        CardTone.Red -> colors.faultStatus.fill
        CardTone.Green -> colors.okStatus.fill
    }
    CardSurface(fill, modifier.fillMaxWidth(), onClick) {
        Column(Modifier.padding(padding), Arrangement.spacedBy(Spacing.xs), content = content)
    }
}

@Composable
private fun CardSurface(fill: Color, modifier: Modifier, onClick: (() -> Unit)?, content: @Composable () -> Unit) {
    val text = LoggoutTheme.colors.text
    if (onClick == null) {
        Surface(modifier, LoggoutShapes.card, fill, text, content = content)
    } else {
        Surface(onClick, modifier.semantics { role = Role.Button }, true, LoggoutShapes.card, fill, text, content = content)
    }
}

/** Rows in one card with a line between them ("Your modules", settings). */
@Composable
fun CardList(rows: List<@Composable () -> Unit>, modifier: Modifier = Modifier) {
    LoggoutCard(modifier, padding = Dp.Hairline) {
        Column {
            rows.forEachIndexed { index, row ->
                if (index > 0) {
                    HorizontalDivider(Modifier.padding(horizontal = Spacing.m), color = LoggoutTheme.colors.separator)
                }
                row()
            }
        }
    }
}

/** The quiet heading above a card. Sentence case. */
@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        modifier.padding(start = Spacing.m, end = Spacing.m, top = Spacing.xs).semantics { heading() },
        color = LoggoutTheme.colors.textSecondary,
        style = LoggoutType.footnote,
    )
}
