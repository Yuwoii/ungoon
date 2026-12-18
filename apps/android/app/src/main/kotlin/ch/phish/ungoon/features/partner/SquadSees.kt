package ch.phish.ungoon.features.partner

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing

/** What a squad sees (SQ-5, same allowlist as T7); iOS `SquadSharedData.items`. */
internal val squadSharedItems = listOf(
    R.string.squad_your_name,
    R.string.squad_your_weekly_check_in,
    R.string.squad_your_answer_if_you_share_it,
    R.string.squad_one_streak_number_if_shared,
)

/**
 * P4-Squad disclosure before joining (iOS `SquadSharedDataList` + relapse and shared-by-default lines, SQ-13,
 * App Review 5.1.2(i)): streak sharing starts on, so it is said before the Join button.
 */
@Composable
internal fun ColumnScope.SquadWillSee() {
    val items = squadSharedItems.map { stringResource(it) }
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
        Text(stringResource(R.string.squad_your_squad_will_see), Modifier.semantics { heading() }, style = LoggoutType.headline)
        // TalkBack reads the list as one element: "your name, …, 4 items".
        val spoken = items.joinToString(", ") + ", " + pluralStringResource(R.plurals.squad_n_items, items.size, items.size)
        Column(Modifier.clearAndSetSemantics { contentDescription = spoken }, Arrangement.spacedBy(Spacing.xxs)) {
            items.forEach { Text("· $it") }
        }
        Text(stringResource(R.string.squad_never_apps_sites_or_which_vice), fontWeight = FontWeight.Bold)
    }
    Text(stringResource(R.string.squad_everyone_in_your_squad_will_know_you, stringResource(R.string.app_name)))
    Text(stringResource(R.string.squad_your_streak_can_show_that_a_relapse))
    Text(stringResource(R.string.squad_your_streak_is_shared_unless_you_turn))
}
