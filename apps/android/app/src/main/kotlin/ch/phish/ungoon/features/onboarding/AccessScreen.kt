package ch.phish.ungoon.features.onboarding

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.GetHelpAction
import ch.phish.ungoon.ui.components.InfoItem
import ch.phish.ungoon.ui.components.InfoList
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.ShieldMark
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.withText

/** What the phone is like, for the words of O2 / O3. */
data class AccessLook(
    /** The module being set up ("To block Gambling, …"); null = repair without a module. */
    val moduleName: String? = null,
    /** Installed from a file: Android may refuse the switch as a "Restricted setting". */
    val mayBeRestricted: Boolean = false,
    val maker: MakerHint? = null,
    /** Android 10 and 11 have only the list of battery optimisation. */
    val isOldBattery: Boolean = false,
    /** Android still shows its own question; otherwise the notification settings open. */
    val asksForNotifications: Boolean = true,
    /** The settings page of that step did not open on this phone. */
    val notOpened: AccessStep? = null,
)

/** Taps. [open] opens the step's settings page or Android's question. */
class AccessActions(
    val continueFromPreAlert: () -> Unit = {},
    val open: (AccessStep) -> Unit = {},
    val openAppInfo: () -> Unit = {},
    val notNow: () -> Unit = {},
    val tryAgain: () -> Unit = {},
    val backToHome: () -> Unit = {},
    val resume: () -> Unit = {},
    val leave: () -> Unit = {},
    val help: () -> Unit = {},
)

/** O2-PreAlert, the steps, O3-Denied, O3-Resume. "Get help" stays on every one of them (SO-1). */
@Composable
fun AccessScreen(phase: AccessPhase, look: AccessLook, actions: AccessActions) {
    val app = stringResource(R.string.app_name)
    val helpText = stringResource(R.string.common_get_help)
    val help = GetHelpAction(helpText, helpText, actions.help)
    val leave = LeaveAction(stringResource(R.string.common_back), onClick = actions.leave)
    val title = when (phase) {
        is AccessPhase.Step -> stepTitle(phase.step, app)
        AccessPhase.Denied -> stringResource(R.string.onboarding_a_permission_is_missing)
        AccessPhase.Resumed -> stringResource(R.string.common_the_permissions_are_on)
        else -> look.moduleName?.let { stringResource(R.string.onboarding_to_block_needs_two_permissions, it, app) }
            ?: stringResource(R.string.onboarding_to_block_apps_needs_two_permissions, app)
    }
    LoggoutScreen(title, help, leave = leave) {
        when (phase) {
            AccessPhase.PreAlert -> PreAlert(app, actions)
            is AccessPhase.Step -> StepPage(phase, look, app, actions)
            AccessPhase.Denied -> Denied(look, app, actions)
            AccessPhase.Resumed -> Resumed(look, actions)
            AccessPhase.Reading, is AccessPhase.Done -> LoadingRow(stringResource(R.string.onboarding_waiting_for_the_permission))
        }
    }
}

@Composable
private fun stepTitle(step: AccessStep, app: String) = when (step) {
    AccessStep.USAGE -> stringResource(R.string.android_usage_title)
    AccessStep.OVERLAY -> stringResource(R.string.android_overlay_title)
    AccessStep.NOTIFICATIONS -> stringResource(R.string.onboarding_notifications_title)
    AccessStep.BATTERY -> stringResource(R.string.android_battery_title, app)
}

/** Exactly one button, as on iPhone. The honesty text comes before anything is asked. */
@Composable
private fun ColumnScope.PreAlert(app: String, actions: AccessActions) {
    Box(Modifier.fillMaxWidth().clearAndSetSemantics {}, Alignment.Center) { ShieldMark(side = 64.dp) }
    Text(stringResource(R.string.onboarding_you_can_switch_them_off_in_settings, app))
    InfoList(
        listOf(
            InfoItem(stringResource(R.string.android_usage_title), R.drawable.ic_info),
            InfoItem(stringResource(R.string.android_overlay_title), R.drawable.ic_info),
        ),
    )
    PrimaryButton(stringResource(R.string.common_continue), actions.continueFromPreAlert)
}

/** One step: its reason in full above the button, then how, then what the phone said after the return. */
@Composable
private fun ColumnScope.StepPage(phase: AccessPhase.Step, look: AccessLook, app: String, actions: AccessActions) {
    val step = phase.step
    Text(
        stringResource(R.string.android_access_step, phase.number, phase.count),
        color = LoggoutTheme.colors.textSecondary,
        style = LoggoutType.subhead,
    )
    for (line in reasons(step, app)) Text(line)
    if (step == AccessStep.BATTERY) look.maker?.let { Text(stringResource(it.text, app)) }
    howTo(step, look, app)?.let { Text(it, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.subhead) }
    when {
        phase.isChecking -> LoadingRow(stringResource(R.string.onboarding_waiting_for_the_permission))
        phase.isOn == false -> StatusBanner(
            BannerKind.Warning, stringResource(R.string.android_access_missing),
            message = missingText(step, app),
        )
    }
    if (look.notOpened == step) {
        StatusBanner(BannerKind.Error, stringResource(R.string.android_settings_not_opened, stepTitle(step, app)))
    }
    val usesQuestion = step == AccessStep.NOTIFICATIONS && look.asksForNotifications
    PrimaryButton(
        stringResource(if (usesQuestion) R.string.common_continue else R.string.android_access_open),
        { actions.open(step) },
        enabled = !phase.isChecking,
    )
    SecondaryButton(stringResource(R.string.common_not_now), actions.notNow, enabled = !phase.isChecking)
    if (look.mayBeRestricted && step.isRequired) Restricted(app, actions)
}

@Composable
private fun reasons(step: AccessStep, app: String): List<String> = when (step) {
    AccessStep.USAGE -> listOf(
        stringResource(R.string.android_usage_why, app), stringResource(R.string.android_access_private, app),
    )
    AccessStep.OVERLAY -> listOf(stringResource(R.string.android_overlay_why, app))
    AccessStep.NOTIFICATIONS -> listOf(stringResource(R.string.android_notifications_why))
    AccessStep.BATTERY -> listOf(
        stringResource(R.string.android_battery_why), stringResource(R.string.android_battery_optional, app),
    )
}

@Composable
private fun howTo(step: AccessStep, look: AccessLook, app: String): String? = when (step) {
    AccessStep.USAGE ->
        stringResource(R.string.android_usage_steps, app) + " " + stringResource(R.string.android_settings_names_differ)
    AccessStep.OVERLAY ->
        stringResource(R.string.android_overlay_steps, app) + " " + stringResource(R.string.android_settings_names_differ)
    AccessStep.NOTIFICATIONS ->
        if (look.asksForNotifications) stringResource(R.string.onboarding_notifications_steps) else null
    AccessStep.BATTERY -> stringResource(
        if (look.isOldBattery) R.string.android_battery_steps_api29_30 else R.string.android_battery_steps, app,
    )
}

@Composable
private fun missingText(step: AccessStep, app: String): String? = when (step) {
    AccessStep.USAGE -> stringResource(R.string.android_usage_off)
    AccessStep.OVERLAY -> stringResource(R.string.android_overlay_off)
    AccessStep.NOTIFICATIONS -> stringResource(R.string.android_notifications_denied, app)
    AccessStep.BATTERY -> null
}

/** "Restricted setting": the way through for a build installed from a file (map-ios 3.1, second trap). */
@Composable
private fun Restricted(app: String, actions: AccessActions) {
    Disclosure(stringResource(R.string.android_restricted_title)) {
        Text(stringResource(R.string.android_restricted_intro, app))
        InfoList(
            listOf(
                InfoItem("1. " + stringResource(R.string.android_restricted_step_try), R.drawable.ic_info),
                InfoItem("2. " + stringResource(R.string.android_restricted_step_allow, app), R.drawable.ic_info),
                InfoItem("3. " + stringResource(R.string.android_restricted_step_back), R.drawable.ic_info),
            ),
        )
        Text(stringResource(R.string.android_restricted_no_menu), style = LoggoutType.subhead)
        Text(stringResource(R.string.android_restricted_trust), style = LoggoutType.subhead)
        SecondaryButton(stringResource(R.string.android_restricted_open_info), actions.openAppInfo)
    }
}

/** O3-Denied with "Try again" and "Back to Home"; the "Restricted setting" help when installed from a file. */
@Composable
private fun ColumnScope.Denied(look: AccessLook, app: String, actions: AccessActions) {
    Text(stringResource(R.string.onboarding_without_it_cant_put_anything_in_front, app))
    Text(stringResource(R.string.onboarding_still_works_without_it), style = LoggoutType.headline)
    InfoList(
        listOf(
            InfoItem(stringResource(R.string.onboarding_get_help_and_the_urge_timer), R.drawable.ic_get_help),
            InfoItem(stringResource(R.string.onboarding_your_why_note)),
            InfoItem(stringResource(R.string.onboarding_a_partner_and_pings), R.drawable.ic_people),
        ),
    )
    Disclosure(stringResource(R.string.onboarding_how_to_turn_them_on_in_settings)) {
        Text(stringResource(R.string.android_usage_steps, app))
        Text(stringResource(R.string.android_overlay_steps, app))
        Text(stringResource(R.string.android_settings_names_differ), style = LoggoutType.subhead)
    }
    // Installed from a file: the normal steps above end at a greyed-out switch, so the way through is here too.
    if (look.mayBeRestricted) Restricted(app, actions)
    PrimaryButton(stringResource(R.string.common_try_again), actions.tryAgain)
    SecondaryButton(stringResource(R.string.onboarding_back_to_home), actions.backToHome)
}

/** O3-Resume: two buttons by design, "Not now" is the visible way out. */
@Composable
private fun ColumnScope.Resumed(look: AccessLook, actions: AccessActions) {
    StatusBanner(BannerKind.Success, stringResource(R.string.common_the_permissions_are_on))
    Text(
        look.moduleName?.let { stringResource(R.string.common_both_permissions_are_on_lets_pick_what, it) }
            ?: stringResource(R.string.onboarding_both_permissions_are_on_lets_pick_what),
    )
    PrimaryButton(
        look.moduleName?.let { stringResource(R.string.common_continue_with, it) } ?: stringResource(R.string.common_continue),
        actions.resume,
    )
    SecondaryButton(stringResource(R.string.common_not_now), actions.backToHome)
}

/** A card that opens on tap; TalkBack hears "collapsed" or "expanded". */
@Composable
private fun Disclosure(title: String, content: @Composable ColumnScope.() -> Unit) {
    var isOpen by rememberSaveable { mutableStateOf(false) }
    val state = stringResource(if (isOpen) R.string.onboarding_expanded else R.string.onboarding_collapsed)
    LoggoutCard {
        Row(
            Modifier.fillMaxWidth().heightIn(min = Spacing.touch)
                .clickable(role = Role.Button) { isOpen = !isOpen }
                .semantics(mergeDescendants = true) { stateDescription = state; heading() },
            Arrangement.spacedBy(Spacing.s),
            Alignment.CenterVertically,
        ) {
            Text(title, Modifier.weight(1f), style = LoggoutType.headline)
            Icon(
                painterResource(if (isOpen) R.drawable.ic_close else R.drawable.ic_chevron), null,
                Modifier.size(22.dp.withText()), LoggoutTheme.colors.textSecondary,
            )
        }
        if (isOpen) content()
    }
}
