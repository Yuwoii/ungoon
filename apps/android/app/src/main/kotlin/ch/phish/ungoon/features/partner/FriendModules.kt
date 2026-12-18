package ch.phish.ungoon.features.partner

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.data.partner.FriendModule
import ch.phish.ungoon.data.partner.FriendSharing
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.LevelBadge
import ch.phish.ungoon.ui.components.ReflowRow
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing

/** P5 rows: kind, level, lock end, streak (best). The last known state is greyed while the phone is silent. */
@Composable
internal fun ColumnScope.FriendModules(sharing: FriendSharing.PerModule, isStale: Boolean) {
    if (isStale) SectionLabel(stringResource(R.string.partner_last_known_state))
    CardList(sharing.modules.map { module -> @Composable { FriendModuleRow(module, isStale) } })
}

/** One element for TalkBack: "Gambling, Lockdown, until 3 Mar, 41 d (41)". */
@Composable
private fun FriendModuleRow(module: FriendModule, isStale: Boolean) {
    val context = LocalContext.current
    val name = context.friendModule(module.slot)
    val level = context.levelName(module.level)
    val until = module.lockedUntil?.let { stringResource(R.string.partner_until_x, context.day(it)) }
    val streak = stringResource(R.string.partner_x_d_x, module.streak.current.toString(), module.streak.best.toString())
    val off = stringResource(R.string.common_off_2)
    val spoken = listOfNotNull(name, if (module.isEnabled) level else off, until, streak.takeIf { module.isEnabled })
        .joinToString(", ")
    val text = if (isStale) LoggoutTheme.colors.textSecondary else LoggoutTheme.colors.text
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = Spacing.m, vertical = Spacing.s)
            .clearAndSetSemantics { contentDescription = spoken },
    ) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(Spacing.xxs)) {
            ReflowRow(
                leading = { Text(name, color = text, style = LoggoutType.headline) },
                trailing = {
                    if (module.isEnabled) LevelBadge(module.level, level, level) else Text(off, color = LoggoutTheme.colors.textSecondary)
                },
            )
            if (until != null) Text(until, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.subhead)
            if (module.isEnabled) Text(streak, color = text)
        }
    }
}
