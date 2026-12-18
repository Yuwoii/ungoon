package ch.phish.ungoon.features.modules

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.text.format.DateUtils
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.blocking.api.SettingsScreen
import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.blocking.BlockingNotice
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.features.unlock.headline
import ch.phish.ungoon.features.unlock.time
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.state.module
import ch.phish.ungoon.state.runtime
import ch.phish.ungoon.state.streak
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.CardTone
import ch.phish.ungoon.ui.components.IconAction
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.ModuleRow
import ch.phish.ungoon.ui.components.ModuleRowState
import ch.phish.ungoon.ui.components.PersonRow
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.launch
import java.time.Instant

/** Where M1 leads. Routes carry slots only. */
internal class HomeActions(
    val help: () -> Unit,
    val add: () -> Unit,
    val module: (ModuleSlot) -> Unit,
    val streak: (ModuleSlot) -> Unit,
    val pickApps: (ModuleSlot) -> Unit,
    val access: (ModuleSlot?) -> Unit,
    val protectionInfo: () -> Unit,
    val partnerTab: () -> Unit,
    val friend: (String) -> Unit,
    /** P6 for an open request of a friend. */
    val request: (String) -> Unit,
    val supporterStart: () -> Unit,
    /** S9 for an own unlock request (the M1 banner). */
    val unlockStatus: (ModuleSlot) -> Unit = {},
    /** X4, from M1-NoAccess. */
    val why: () -> Unit = {},
)

/** M1 Home: notices, the modules (failing first), the partner line. Calm by order and tone; no sound, no red rows. */
@Composable
internal fun HomeScreen(core: AppCore, actions: HomeActions) {
    val stored by core.stored.collectAsStateWithLifecycle()
    val access by core.access.state.collectAsStateWithLifecycle()
    val notCovered by core.services.blocking.notCovered.collectAsStateWithLifecycle()
    val battery by core.services.blocking.battery.collectAsStateWithLifecycle()
    val people by core.people.collectAsStateWithLifecycle()
    val partnerNotices by core.partners.notices.state.collectAsStateWithLifecycle()
    val snapshot = (stored as? StoredState.Ready)?.snapshot
    val modules = snapshot?.modules.orEmpty()
    val now = rememberNow(core)
    PrivateIfCustom(modules.map { it.id })
    val layout = HomeRules.layout(
        modules.isNotEmpty(), people.friends.isNotEmpty(), accessOff = access.authorization == BlockingAuthorization.DENIED,
    )
    val statuses = modules.associate { it.id to HomeRules.rowStatus(core.access.protection(it), notCovered) }
    val notices = HomeRules.notices(
        HomeFacts(
            authorization = access.authorization,
            overlayOff = access.permissions.overlay == false && access.permissions.usageAccess != false,
            notice = access.notice,
            notCovered = notCovered,
            batteryRestricted = battery.isBackgroundRestricted,
            statuses = statuses,
            awaitingAccess = snapshot?.awaitingAccessSlots.orEmpty(),
            repaired = snapshot?.repairNotice?.takeIf { now < it.at.plusSeconds(REPAIR_SHOWN_SECONDS) }?.slots?.minOrNull(),
        ),
    )
    val addLabel = stringResource(R.string.modules_add_module)

    LoggoutScreen(
        title = stringResource(R.string.app_name),
        help = helpAction(actions.help),
        actions = { IconAction(R.drawable.ic_add, addLabel, actions.add) },
    ) {
        notices.forEach { NoticeBanner(core, it, actions) { slot -> moduleName(snapshot?.module(slot), slot) } }
        HomeRules.unlockBanners(snapshot?.unlockRequests?.values.orEmpty(), now).forEach { (request, phase) ->
            UnlockBanner(request, phase, moduleName(snapshot?.module(request.slot), request.slot), people.partnerName) {
                actions.unlockStatus(request.slot)
            }
        }
        partnerNotices.card?.let { card ->
            val scope = rememberCoroutineScope()
            val dates = rememberDates(core)
            // M1-UnpairedCard (PA-5): "{name} unpaired from you on {date, time}." and "Got it", which ends it for good.
            StatusBanner(
                BannerKind.Warning,
                stringResource(R.string.modules_unpaired_from_you_on_you_two_no, card.counterpartName, dates.dayTime(card.occurredAt)),
                action = UiAction(stringResource(R.string.common_got_it)) {
                    scope.launch { core.partners.notices.dismiss(card.id) }
                },
            )
        }
        when (layout) {
            HomeLayout.START -> StartCards(actions)
            HomeLayout.SUPPORTER -> SupporterBody(core, people.friends, actions, offerSetUp = true)
            // M1-NoAccess without modules: no module list, but "Your why ›" and the partner line stay.
            HomeLayout.NONE -> {
                WhyLink(actions.why)
                PartnerCard(core, people.partner, actions.partnerTab)
            }
            HomeLayout.MODULES -> {
                SectionLabel(stringResource(R.string.modules_your_modules))
                val order = core.access.homeOrder()
                val sorted = modules.sortedBy { order.indexOf(it.id).let { at -> if (at < 0) Int.MAX_VALUE else at } }
                val rows = sorted.map { module ->
                    val state = rowState(core, snapshot!!, module, statuses[module.id], now)
                    val more = UiAction(stringResource(R.string.modules_streak_history)) { actions.streak(module.id) }
                    val row: @Composable () -> Unit = { ModuleRow(state, { actions.module(module.id) }, more = more) }
                    row
                }
                CardList(rows)
                if (layout == HomeLayout.MODULES && access.authorization == BlockingAuthorization.DENIED) WhyLink(actions.why)
                PartnerCard(core, people.partner, actions.partnerTab)
                if (people.friends.isNotEmpty()) SupporterBody(core, people.friends, actions, offerSetUp = false)
            }
        }
    }
}

/** How long M1 keeps "Protection repaired" (map-ios 5: one day). */
private const val REPAIR_SHOWN_SECONDS = 24 * 3600L

/** M1-NoAccess "Your why ›" (iPhone M1HomeView). */
@Composable
private fun WhyLink(open: () -> Unit) {
    LoggoutCard(onClick = open) { Text(stringResource(R.string.modules_android_your_why_link), style = LoggoutType.subhead) }
}

/** One own unlock request in flight or open: S9's headline and first line; "Details" opens S9. */
@Composable
private fun UnlockBanner(request: OutgoingUnlockRequest, phase: UnlockRequestPhase, module: String, partnerName: String?, open: () -> Unit) {
    val context = LocalContext.current
    val partner = partnerName ?: stringResource(R.string.common_your_partner)
    val message = when (phase) {
        is UnlockRequestPhase.Waiting ->
            stringResource(R.string.unlock_min_sent, module, request.requestedMinutes, context.time(request.sentAt))
        is UnlockRequestPhase.Approved -> stringResource(R.string.unlock_checking_with_the_server)
        is UnlockRequestPhase.Active -> stringResource(R.string.unlock_approved_min, partner, phase.minutes)
        else -> null
    }
    StatusBanner(
        if (phase is UnlockRequestPhase.Active) BannerKind.Success else BannerKind.Info,
        context.headline(phase, module, partner, isChecking = false),
        message = message,
        action = UiAction(stringResource(R.string.modules_details), open),
    )
}

@Composable
private fun PartnerCard(core: AppCore, partner: MyPartner, openTab: () -> Unit) {
    val line = when (partner) {
        is MyPartner.Paired -> stringResource(R.string.modules_partner_paired, partner.displayName)
        is MyPartner.InviteOpen -> stringResource(R.string.modules_partner_invite_sent)
        MyPartner.None -> stringResource(R.string.modules_partner_none_yet)
    }
    LoggoutCard(onClick = openTab) {
        Text(line, style = LoggoutType.subhead)
        if (partner is MyPartner.Paired) {
            // M1-Protected "last check-in 2 min ago": this phone's last check-in the server took (what the partner sees).
            val now = rememberNow(core)
            val last by produceState<Instant?>(null, core, now) { value = core.services.contexts.load()?.lastAccepted }
            Text(
                last?.let {
                    if (java.time.Duration.between(it, now) < java.time.Duration.ofMinutes(1)) {
                        return@let stringResource(R.string.modules_android_checked_in_just_now)
                    }
                    stringResource(
                        R.string.common_last_check_in,
                        DateUtils.getRelativeTimeSpanString(it.toEpochMilli(), now.toEpochMilli(), DateUtils.MINUTE_IN_MILLIS),
                    )
                } ?: stringResource(R.string.common_no_check_in_yet),
                color = LoggoutTheme.colors.textSecondary,
                style = LoggoutType.footnote,
            )
        }
        if (partner is MyPartner.None) {
            Text(
                stringResource(R.string.modules_add_in_the_partner_tab),
                color = LoggoutTheme.colors.textSecondary,
                style = LoggoutType.footnote,
            )
        }
    }
}

@Composable
private fun NoticeBanner(core: AppCore, notice: HomeNotice, actions: HomeActions, nameOf: @Composable (ModuleSlot) -> String) {
    val app = stringResource(R.string.app_name)
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val people by core.people.collectAsStateWithLifecycle()
    // Paused and "not covered" never reach the partner (BlockingHealth): say so, so nobody counts on it.
    val notTold = stringResource(R.string.android_paused_partner_not_told, RuleConstants.HEARTBEAT_THRESHOLD_HOURS)
        .takeIf { people.hasPartner }
    when (notice) {
        is HomeNotice.AccessOff -> StatusBanner(
            BannerKind.Error,
            stringResource(if (notice.overlay) R.string.android_overlay_off else R.string.android_usage_off),
            // T6 opens through the presenter, which also brings it back after a restart.
            action = UiAction(stringResource(R.string.common_turn_back_on), core.access::openTakeover),
        )
        is HomeNotice.NeedsAccess -> StatusBanner(
            BannerKind.Warning,
            stringResource(R.string.modules_blocking_needs_two_permissions),
            message = stringResource(R.string.modules_nothing_is_blocked),
            action = UiAction(stringResource(R.string.modules_allow)) { actions.access(notice.slot) },
        )
        is HomeNotice.Paused -> StatusBanner(
            BannerKind.Warning,
            stringResource(R.string.android_paused_title),
            message = listOfNotNull(stringResource(R.string.android_paused_by_system, app), notTold).joinToString("\n"),
            action = UiAction(stringResource(R.string.android_paused_resume)) {
                scope.launch {
                    val isBack = core.access.confirmPermissions()
                    // A phone that keeps stopping the app in the background needs the user's own switch.
                    if (!isBack || notice.batteryRestricted) {
                        context.open(core.services.blocking.settingsIntent(SettingsScreen.BATTERY))
                    }
                }
            },
        )
        is HomeNotice.NotCovered -> {
            val refused = NotCoveredReason.BLOCK_SCREEN_REFUSED in notice.reasons
            StatusBanner(
                BannerKind.Warning,
                stringResource(R.string.android_not_covered_title),
                message = (notice.reasons.map { notCoveredText(it, app) } +
                    stringResource(R.string.modules_android_not_covered_no_protected) + listOfNotNull(notTold))
                    .joinToString("\n"),
                action = if (refused) {
                    UiAction(stringResource(R.string.modules_android_open_app_info)) {
                        context.open(core.services.blocking.settingsIntent(SettingsScreen.APP_INFO))
                    }
                } else {
                    UiAction(stringResource(R.string.modules_details), actions.protectionInfo)
                },
            )
        }
        is HomeNotice.NotProtected -> StatusBanner(
            BannerKind.Error,
            stringResource(R.string.common_isnt_protected, nameOf(notice.slot)),
            message = stringResource(R.string.modules_blocking_didnt_start),
            action = UiAction(stringResource(R.string.modules_fix), actions.protectionInfo),
        )
        is HomeNotice.Repick -> StatusBanner(
            BannerKind.Warning,
            stringResource(R.string.modules_android_needs_apps_again, nameOf(notice.slot)),
            message = stringResource(R.string.android_apps_none_left),
            action = UiAction(stringResource(R.string.modules_android_repick_name, nameOf(notice.slot))) {
                actions.pickApps(notice.slot)
            },
        )
        is HomeNotice.Resume -> StatusBanner(
            BannerKind.Info,
            stringResource(R.string.common_the_permissions_are_on),
            message = stringResource(R.string.modules_android_resume_message),
            action = UiAction(stringResource(R.string.common_continue_with, nameOf(notice.slot))) {
                actions.pickApps(notice.slot)
            },
        )
        HomeNotice.RestartedAfterStop -> StatusBanner(
            BannerKind.Success,
            stringResource(R.string.android_paused_was_stopped, app),
            action = UiAction(stringResource(R.string.modules_dismiss)) { core.access.dismissStoppedNotice() },
        )
        is HomeNotice.Repaired -> StatusBanner(
            BannerKind.Success,
            stringResource(R.string.modules_protection_repaired_s_shield_was_missing_and, nameOf(notice.slot)),
            // "Details" opens T5-Repaired; tapping it also ends the notice (wireframes M1-Repaired, TA-5).
            action = UiAction(stringResource(R.string.modules_details)) {
                scope.launch { core.access.dismissRepairNotice() }
                actions.protectionInfo()
            },
        )
    }
}

@Composable
internal fun notCoveredText(reason: NotCoveredReason, app: String): String = when (reason) {
    NotCoveredReason.OTHER_DISPLAY -> stringResource(R.string.android_not_covered_display)
    NotCoveredReason.UNKNOWN_APP -> stringResource(R.string.android_not_covered_profile)
    NotCoveredReason.SMALL_WINDOW -> stringResource(R.string.modules_android_not_covered_window)
    NotCoveredReason.CLOCK -> stringResource(R.string.modules_android_not_covered_clock)
    NotCoveredReason.NOT_WATCHING -> stringResource(R.string.modules_android_not_covered_not_watching, app)
    NotCoveredReason.BLOCK_SCREEN_REFUSED -> stringResource(R.string.modules_android_not_covered_refused, app)
}

/** A settings page of the system. Some phones have none of a kind: then nothing happens, nothing crashes. */
internal fun Context.open(intent: Intent?) {
    if (intent == null) return
    try {
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    } catch (_: ActivityNotFoundException) {
        // Nothing to open on this phone.
    }
}

/** One row of M1 with its numbers of today. The name is a custom label only on this phone. */
@Composable
private fun rowState(
    core: AppCore,
    snapshot: DeviceSnapshot,
    module: Module,
    status: ProtectionStatus?,
    now: Instant,
): ModuleRowState {
    val dates = rememberDates(core)
    val name = moduleName(module, module.id)
    val level = levelName(module.level)
    val lookText = stringResource(status.textRes())
    val streak = snapshot.streak(module.id).current
    val runtime = snapshot.runtime(module.id, now, core.device.calendar())
    val active = module.isEnabled && status != ProtectionStatus.OFF
    val detail = when {
        !active -> null
        module.level == Level.COMMIT -> stringResource(
            R.string.modules_of_min_left,
            "${runtime.allowanceRemainingMinutes(module)}",
            "${module.commit.allowanceMinutes}",
        )
        module.level == Level.NUDGE -> stringResource(
            R.string.modules_of_opens_used, "${runtime.usage.nudgeOpens}", "${module.nudge.openCap}",
        )
        else -> null
    }
    val lockedUntil = module.lockPeriod?.takeIf { module.hasActiveLockPeriod(now) }
        ?.let { stringResource(R.string.common_locked_until, dates.day(it.end)) }
    return ModuleRowState(
        kind = module.id.kind,
        name = name,
        level = module.level,
        levelName = level,
        levelDescription = null,
        streak = stringResource(R.string.modules_streak_d, "$streak"),
        look = status.look(),
        lookText = lookText,
        detail = detail,
        lockedUntil = lockedUntil,
        spoken = pluralStringResource(R.plurals.modules_streak_days, streak, name, level, streak, lookText),
        spokenDetail = listOfNotNull(detail, lockedUntil).joinToString(". ").ifEmpty { null },
    )
}
