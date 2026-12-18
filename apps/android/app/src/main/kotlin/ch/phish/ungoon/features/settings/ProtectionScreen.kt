package ch.phish.ungoon.features.settings

import android.os.Build
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.Row
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.blocking.api.BatteryStatus
import ch.phish.ungoon.blocking.api.SettingsScreen
import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.blocking.SelfCheckResult
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.help.clock
import ch.phish.ungoon.features.help.moduleName
import ch.phish.ungoon.features.modules.ModuleDetail
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.InfoItem
import ch.phish.ungoon.ui.components.InfoList
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.ProtectionLabel
import ch.phish.ungoon.ui.components.ProtectionLook
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import kotlinx.coroutines.launch

/** The word and look of a module's status. Never colour alone: the word is always there. */
internal fun ProtectionStatus.look(): Pair<ProtectionLook, Int> = when (this) {
    ProtectionStatus.PROTECTED -> ProtectionLook.Protected to R.string.common_protected
    ProtectionStatus.NOT_PROTECTED -> ProtectionLook.NotProtected to R.string.common_not_protected
    ProtectionStatus.NEEDS_REPICK -> ProtectionLook.Repick to R.string.settings_android_pick_again
    ProtectionStatus.NO_TARGETS -> ProtectionLook.NothingChosen to R.string.modules_nothing_picked
    ProtectionStatus.OFF -> ProtectionLook.Off to R.string.common_off
    ProtectionStatus.CHANGE_PENDING -> ProtectionLook.ChangePending to R.string.common_change_pending
    ProtectionStatus.NEEDS_ACCESS -> ProtectionLook.NotProtected to R.string.common_needs_access
}

/** The first module the last check put back, by its name on this phone; null when it repaired nothing. */
@Composable
internal fun repairedName(result: SelfCheckResult, modules: List<Module>): String? {
    val slot = result.repairedSlots.firstOrNull() ?: return null
    return modules.firstOrNull { it.id == slot }?.let { moduleName(it) }
}

/** The summary line of T5: what the last check found. */
@Composable
internal fun checkSummary(result: SelfCheckResult?, failing: List<String>): String? {
    result ?: return null
    val repaired = result.repairedSlots.size
    return when {
        failing.isNotEmpty() -> stringResource(R.string.common_isnt_protected, failing.first())
        repaired > 0 -> pluralStringResource(R.plurals.settings_repaired_modules, repaired, repaired)
        else -> pluralStringResource(R.plurals.settings_all_modules_protected, result.after.expectedShieldCount, result.after.expectedShieldCount)
    }
}

/**
 * T5 · Protection status: per module, the last self-check (Check now), and the Android permissions and battery
 * setting that the blocking needs, each with the settings page that changes it. Honest about what is not covered.
 */
@Composable
internal fun ProtectionScreen(context: FeatureContext) {
    val core = context.core
    val nav = context.nav
    val scope = rememberCoroutineScope()
    val access by core.access.state.collectAsStateWithLifecycle()
    val stored by core.stored.collectAsStateWithLifecycle()
    val battery by core.services.blocking.battery.collectAsStateWithLifecycle()
    val notCovered by core.services.blocking.notCovered.collectAsStateWithLifecycle()
    val settings = rememberSystemSettings(core)
    val android = LocalContext.current
    // Back from the Android settings: read the permissions again (not at every return, it also checks in).
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { if (settings.cameBack()) scope.launch { core.access.confirmPermissions() } }
    val modules = (stored as? StoredState.Ready)?.snapshot?.modules.orEmpty()
    val app = stringResource(R.string.app_name)

    val leave = LeaveAction(stringResource(R.string.common_back)) { nav.popBackStack() }
    LoggoutScreen(stringResource(R.string.settings_protection_status), help = helpButton { nav.navigate(GetHelp()) }, leave = leave) {
        if (access.authorization != null && access.authorization != BlockingAuthorization.APPROVED) {
            StatusBanner(BannerKind.Error, stringResource(R.string.settings_protection_is_off))
        }
        val rows = modules.map { module -> module to core.access.protection(module) }
        val names = rows.map { (module, _) -> moduleName(module) }
        val failing = rows.mapIndexedNotNull { index, (_, status) -> names[index].takeIf { status?.isFailing == true } }
        val firstFailing = rows.firstOrNull { (_, status) -> status?.isFailing == true }?.first
        checkSummary(access.lastCheck, failing)?.let { summary ->
            // T5-Repaired: "{Module} was off at hh:mm and was put back." for the module the check put back.
            val repairedLine = access.lastCheck?.takeIf { failing.isEmpty() }?.let { check ->
                repairedName(check, modules)?.let { name ->
                    stringResource(R.string.settings_s_shield_was_missing_at_and_was, name, android.clock(check.at))
                }
            }
            StatusBanner(
                if (failing.isEmpty()) BannerKind.Success else BannerKind.Error, summary,
                message = repairedLine ?: access.lastCheck?.let { stringResource(R.string.common_checked_x, android.clock(it.at)) },
            )
            if (firstFailing != null) {
                // On Android the apps are picked again on the module's page (map-ios 5), also an app that was removed.
                FailedSteps(app, failing.first())
                SecondaryButton(
                    stringResource(R.string.settings_android_repick_button, failing.first()),
                    { nav.navigate(ModuleDetail(firstFailing.id)) },
                )
            }
        }
        if (rows.isNotEmpty()) {
            SectionLabel(stringResource(R.string.settings_protection))
            CardList(rows.mapIndexed { index, (module, status) -> { ModuleStatusRow(names[index], status) } })
        }
        if (access.isChecking) {
            LoadingRow(stringResource(R.string.settings_checking_shields))
        } else {
            SecondaryButton(
                stringResource(if (access.lastCheck == null) R.string.settings_check_now else R.string.settings_check_again),
                { core.services.scope.launch { core.access.selfCheck(reportRepairs = true) } },
            )
        }
        // Hidden at 0 (T5; iOS repairsThisMonthLine): "Repairs this month: 0" says nothing.
        val repairs = core.access.repairsThisMonth()
        if (repairs > 0) {
            Text(
                stringResource(R.string.settings_repairs_this_month, repairs.toString()),
                color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote,
            )
        }
        SectionLabel(stringResource(R.string.settings_android_permissions))
        NotOpenedBanner(settings)
        CardList(
            listOf(
                { PermissionRow(stringResource(R.string.android_usage_title), access.permissions.usageAccess) { settings.open(SettingsScreen.USAGE_ACCESS) } },
                { PermissionRow(stringResource(R.string.android_overlay_title), access.permissions.overlay) { settings.open(SettingsScreen.OVERLAY) } },
                { BatteryRow(battery, app) { settings.open(SettingsScreen.BATTERY) } },
                { SettingRow(stringResource(R.string.settings_notifications), onClick = { nav.navigate(NotificationSettings) }) },
            ),
        )
        Text(
            stringResource(if (Build.VERSION.SDK_INT >= 31) R.string.android_battery_steps else R.string.android_battery_steps_api29_30, app),
            color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote,
        )
        Honesty(app, notCovered)
    }
}

@Composable
private fun ModuleStatusRow(name: String, status: ProtectionStatus?) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = Spacing.m, vertical = Spacing.s)
            .semantics(mergeDescendants = true) {},
        Arrangement.spacedBy(Spacing.s),
        Alignment.CenterVertically,
    ) {
        Text(name, Modifier.weight(1f))
        if (status != null) {
            val (look, word) = status.look()
            ProtectionLabel(look, stringResource(word))
        }
    }
}

/** A permission: On / Still off, and a tap opens its page. Null = not read yet: no word rather than a wrong one. */
@Composable
private fun PermissionRow(title: String, isOn: Boolean?, onOpen: () -> Unit) {
    val value = when (isOn) {
        true -> stringResource(R.string.android_access_on)
        false -> stringResource(R.string.android_access_missing)
        null -> null
    }
    SettingRow(title, value = value, icon = if (isOn == false) R.drawable.ic_warning else null, onClick = onOpen)
}

@Composable
private fun BatteryRow(battery: BatteryStatus, app: String, onOpen: () -> Unit) {
    val value = when {
        battery.isBackgroundRestricted -> stringResource(R.string.settings_android_battery_restricted)
        battery.isExempt -> stringResource(R.string.settings_android_battery_unrestricted)
        else -> stringResource(R.string.settings_android_battery_optimised)
    }
    val description = if (battery.isBackgroundRestricted) {
        stringResource(R.string.android_battery_why)
    } else if (!battery.isExempt) {
        stringResource(R.string.android_battery_optional, app)
    } else {
        null
    }
    SettingRow(
        stringResource(R.string.android_battery_title, app), value = value, description = description,
        icon = if (battery.isBackgroundRestricted) R.drawable.ic_warning else null, onClick = onOpen,
    )
}

/** T5-Failed: what the person can try; nothing here promises a fix. */
@Composable
private fun FailedSteps(app: String, failingName: String) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
        Text(stringResource(R.string.settings_try_these), style = LoggoutType.headline)
        InfoList(
            listOf(
                InfoItem(stringResource(R.string.settings_android_repick_step, failingName), R.drawable.ic_repick),
                InfoItem(stringResource(R.string.settings_close_and_open_it_again, app), R.drawable.ic_retry),
                InfoItem(stringResource(R.string.settings_android_check_permissions), R.drawable.ic_settings),
            ),
        )
    }
}

/** What Android blocking cannot do (map 7): said plainly, never hidden. */
@Composable
private fun Honesty(app: String, notCovered: Set<NotCoveredReason>) {
    SectionLabel(stringResource(R.string.android_not_covered_title))
    val items = buildList {
        add(InfoItem(stringResource(R.string.android_not_covered_profile), R.drawable.ic_info))
        add(InfoItem(stringResource(R.string.android_not_covered_display), R.drawable.ic_info))
        add(InfoItem(stringResource(R.string.android_honest_glimpse), R.drawable.ic_info))
        add(InfoItem(stringResource(R.string.android_honest_force_stop, app), R.drawable.ic_info))
        add(InfoItem(stringResource(R.string.android_honest_uninstall, app), R.drawable.ic_info))
        add(InfoItem(stringResource(R.string.android_honest_silence, app, RuleConstants.HEARTBEAT_THRESHOLD_HOURS), R.drawable.ic_info))
        add(InfoItem(stringResource(R.string.android_honest_erased), R.drawable.ic_info))
    }
    if (notCovered.isNotEmpty()) {
        StatusBanner(BannerKind.Warning, stringResource(R.string.settings_android_something_not_covered))
    }
    InfoList(items)
}
