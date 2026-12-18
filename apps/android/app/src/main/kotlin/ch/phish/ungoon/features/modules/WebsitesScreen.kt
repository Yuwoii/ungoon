package ch.phish.ungoon.features.modules

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.IconLine
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType

/**
 * M9 on Android: guidance only. Single websites cannot be blocked here, so this page says so and offers to block the
 * browsers as apps; it never claims that a site is blocked.
 */
@Composable
internal fun WebsitesScreen(core: AppCore, slot: ModuleSlot, onHelp: () -> Unit, onPickBrowsers: () -> Unit, onBack: () -> Unit) {
    PrivateIfCustom(listOf(slot))
    val stored by core.stored.collectAsStateWithLifecycle()
    val module = (stored as? StoredState.Ready)?.snapshot?.module(slot)
    LoggoutScreen(
        title = stringResource(R.string.android_websites_title),
        help = helpAction(onHelp),
        leave = LeaveAction(stringResource(R.string.common_back), onClick = onBack),
    ) {
        Text(moduleName(module, slot), color = LoggoutTheme.colors.textSecondary, style = LoggoutType.headline)
        Text(stringResource(R.string.android_websites_note, stringResource(R.string.app_name)))
        IconLine(R.drawable.ic_info, stringResource(R.string.android_websites_inside_apps))
        IconLine(R.drawable.ic_info, stringResource(R.string.android_websites_new_browser))
        IconLine(R.drawable.ic_warning, stringResource(R.string.android_picker_all_browsers_warning))
        PrimaryButton(stringResource(R.string.modules_pick_browsers), onPickBrowsers, enabled = module != null)
    }
}
