package ch.phish.ungoon.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing

/**
 * One helpline. Texts are ready to show.
 *
 * @property title "SOS Spielsucht · 0800 040 080"
 * @property spokenTitle the same with the number digit by digit
 * @property audience "For children and teenagers", or null
 * @property hours "Every day, around the clock"
 * @property spokenHours the hours written out
 */
data class HelplineState(
    val title: String,
    val spokenTitle: String,
    val audience: String?,
    val purpose: String,
    val hours: String,
    val spokenHours: String,
    val channels: List<HelplineChannel>,
)

/** "Call", "Chat", "WhatsApp", "Write". [spoken] names the line as well. */
data class HelplineChannel(
    val label: String,
    val spoken: String,
    @param:DrawableRes val icon: Int? = null,
    val onClick: () -> Unit,
)

/** Name and number, what it is for, when, and its channels. [notice] shows up above the buttons ("cannot call here"). */
@Composable
fun HelplineRow(state: HelplineState, modifier: Modifier = Modifier, notice: @Composable () -> Unit = {}) {
    Column(modifier.fillMaxWidth(), Arrangement.spacedBy(Spacing.xs)) {
        Column(verticalArrangement = Arrangement.spacedBy(Spacing.xxs)) {
            Text(
                state.title,
                Modifier.semantics {
                    heading()
                    contentDescription = state.spokenTitle
                },
                style = LoggoutType.headline,
            )
            if (state.audience != null) Text(state.audience, style = LoggoutType.subhead)
            Text(state.purpose)
            Text(
                state.hours,
                Modifier.semantics { contentDescription = state.spokenHours },
                color = LoggoutTheme.colors.textSecondary,
                style = LoggoutType.subhead,
            )
        }
        notice()
        CompactButtonRow {
            for (channel in state.channels) {
                CompactButton(channel.label, channel.onClick, spoken = channel.spoken, icon = channel.icon)
            }
        }
    }
}
