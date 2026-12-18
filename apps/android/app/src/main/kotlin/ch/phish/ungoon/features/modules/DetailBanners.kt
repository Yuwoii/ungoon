package ch.phish.ungoon.features.modules

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.rules.ChangeGate
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.data.state.OpenWeakeningRequest
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.EditResult
import ch.phish.ungoon.state.People
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.EmptyState
import ch.phish.ungoon.ui.components.InlineError
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.components.icon
import kotlinx.coroutines.launch
import java.time.Instant

/** What M2's banners are drawn from. */
internal data class DetailFacts(
    val module: Module,
    val status: ProtectionStatus?,
    val snapshot: DeviceSnapshot,
    val people: People,
    /** M3-Saved: the count the picker saved, if it came back to this screen. */
    val savedCount: Int?,
    val now: Instant,
)

/** M2's variants (ModuleDetailStore.variant), first match wins. */
internal enum class DetailVariant { OFF, PENDING_CHANGE, LOCKED, ERROR, NEEDS_ACCESS, EMPTY, LOADED }

internal fun detailVariant(facts: DetailFacts): DetailVariant = when {
    !facts.module.isEnabled -> DetailVariant.OFF
    facts.snapshot.pending.bySlot.containsKey(facts.module.id) -> DetailVariant.PENDING_CHANGE
    facts.module.hasActiveLockPeriod(facts.now) -> DetailVariant.LOCKED
    facts.status == ProtectionStatus.NOT_PROTECTED || facts.status == ProtectionStatus.NEEDS_REPICK -> DetailVariant.ERROR
    facts.status == ProtectionStatus.NEEDS_ACCESS -> DetailVariant.NEEDS_ACCESS
    facts.status == ProtectionStatus.NO_TARGETS -> DetailVariant.EMPTY
    else -> DetailVariant.LOADED
}

/**
 * Lockdown with no partner and no running lock period (after an unpair, or a refused turn-on): it needs one, or a
 * lower level. Only once the partner state is known, so a missing connection never claims "no partner".
 */
internal fun needsLockPeriod(facts: DetailFacts): Boolean =
    facts.module.level == Level.LOCKDOWN && facts.people.isPaired == false && !facts.module.hasActiveLockPeriod(facts.now)

/** The banners of M2 between the status line and the settings, the most pressing first. */
@Composable
internal fun ColumnScope.DetailBanners(
    core: AppCore,
    facts: DetailFacts,
    name: String,
    actions: DetailActions,
    edit: (Module) -> Unit,
    openGate: (GateRequest) -> Unit,
) {
    val module = facts.module
    val slot = module.id
    val matured by core.modules.matured.collectAsStateWithLifecycle()
    val dates = rememberDates(core)
    val scope = rememberCoroutineScope()
    var failed by remember { mutableStateOf(false) }
    var isRetrying by remember { mutableStateOf(false) }
    val count = module.targets.packages.size

    if (facts.savedCount != null && facts.savedCount == count && count > 0) {
        // Only while it is still true: a later change of the picks takes it away.
        StatusBanner(
            BannerKind.Success,
            stringResource(R.string.modules_saved_now_covers, name, pluralStringResource(R.plurals.modules_n_apps, count, count)),
        )
    }
    matured.applied[slot]?.let {
        StatusBanner(
            BannerKind.Success,
            stringResource(R.string.modules_is_now_at, name, levelName(it.proposed.level)),
            action = UiAction(stringResource(R.string.common_ok)) { core.modules.maturedSeen(slot) },
        )
    }
    if (slot in matured.dropped) {
        // map-ios conflict 9 (LV-11): a matured change that no longer fit was dropped; say so once.
        StatusBanner(
            BannerKind.Info,
            stringResource(R.string.modules_android_change_dropped, name),
            action = UiAction(stringResource(R.string.common_ok)) { core.modules.maturedSeen(slot) },
        )
    }
    if (needsLockPeriod(facts)) {
        StatusBanner(
            BannerKind.Warning,
            stringResource(R.string.modules_lockdown_without_a_partner_needs_a_lock),
            message = stringResource(R.string.modules_or_add_a_partner_they_approve_unlocks),
        )
        SecondaryButton(stringResource(R.string.modules_set_lock_period), actions.lockPeriod)
        SecondaryButton(stringResource(R.string.common_lower_the_level), actions.level)
    }
    facts.snapshot.weakeningRequests[slot]?.let { request -> RequestBanner(core, facts, request, name, openGate) }

    when (detailVariant(facts)) {
        DetailVariant.OFF -> {
            StatusBanner(BannerKind.Info, stringResource(R.string.modules_is_off_nothing_is_shielded_and_the, name))
            PrimaryButton(stringResource(R.string.modules_turn_on_again), { edit(module.copy(isEnabled = true)) })
        }
        DetailVariant.PENDING_CHANGE -> {
            val change = facts.snapshot.pending.bySlot.getValue(slot)
            StatusBanner(
                BannerKind.Warning,
                stringResource(R.string.modules_pending_change),
                message = listOfNotNull(
                    stringResource(R.string.modules_applies_x, dates.dayTime(change.appliesAt)),
                    stringResource(R.string.modules_your_partner_was_told).takeIf { facts.people.hasPartner },
                ).joinToString("\n"),
                action = UiAction(stringResource(R.string.modules_view), actions.pending),
            )
            SecondaryButton(stringResource(R.string.modules_cancel_change), {
                scope.launch { failed = core.modules.cancelWaiting(slot) != EditResult.DONE }
            })
        }
        DetailVariant.LOCKED -> module.lockPeriod?.let { lock ->
            StatusBanner(
                BannerKind.Info,
                stringResource(R.string.common_locked_until, dates.dayYearTime(lock.end)),
                message = stringResource(R.string.modules_you_can_make_it_stronger_not_weaker),
            )
        }
        DetailVariant.ERROR -> {
            StatusBanner(
                BannerKind.Error,
                stringResource(R.string.modules_this_module_isnt_protected),
                message = stringResource(
                    if (facts.status == ProtectionStatus.NEEDS_REPICK) R.string.android_apps_none_left
                    else R.string.modules_blocking_didnt_start,
                ),
                action = UiAction(stringResource(R.string.modules_details), actions.protectionInfo),
            )
            SecondaryButton(stringResource(R.string.modules_android_status_repick), actions.pickApps)
            // M2-Error "Try again": the plan to the engine again, then the self-check (TA-5).
            SecondaryButton(
                stringResource(R.string.common_try_again),
                {
                    isRetrying = true
                    core.inApp {
                        core.access.applyPlan()
                        core.access.selfCheck(reportRepairs = true)
                        isRetrying = false
                    }
                },
                loadingText = stringResource(R.string.modules_android_checking).takeIf { isRetrying },
            )
        }
        DetailVariant.NEEDS_ACCESS -> StatusBanner(
            BannerKind.Error,
            stringResource(R.string.modules_this_module_isnt_protected),
            action = UiAction(stringResource(R.string.modules_fix), actions.protectionInfo),
        )
        DetailVariant.EMPTY -> EmptyState(
            kindIcon(module),
            stringResource(R.string.modules_nothing_picked_yet),
            stringResource(R.string.modules_android_pick_apps_message),
            action = UiAction(stringResource(R.string.modules_pick_apps), actions.pickApps),
        )
        DetailVariant.LOADED -> Unit
    }
    if (failed) InlineError(stringResource(R.string.common_couldnt_save_it_try_again))
}

/** M2-RequestSent / -Denied / -Expired: "View" opens M7 again; a waiting request can be withdrawn. */
@Composable
private fun RequestBanner(
    core: AppCore,
    facts: DetailFacts,
    request: OpenWeakeningRequest,
    name: String,
    openGate: (GateRequest) -> Unit,
) {
    val dates = rememberDates(core)
    val scope = rememberCoroutineScope()
    val module = facts.module
    val partner = facts.people.partnerName ?: stringResource(R.string.common_your_partner)
    StatusBanner(
        if (request.state == OpenWeakeningRequest.State.DENIED) BannerKind.Warning else BannerKind.Info,
        when (request.state) {
            OpenWeakeningRequest.State.PENDING -> stringResource(R.string.modules_asked_at, partner, dates.time(request.sentAt))
            OpenWeakeningRequest.State.DENIED ->
                stringResource(R.string.modules_said_no_stays_at, partner, name, levelName(module.level))
            OpenWeakeningRequest.State.EXPIRED ->
                stringResource(R.string.modules_no_answer_from_within_24_h_nothing, partner)
        },
        message = stringResource(R.string.modules_stays_at_until_they_answer, name, levelName(request.base.level))
            .takeIf { request.state == OpenWeakeningRequest.State.PENDING },
        action = UiAction(stringResource(R.string.modules_view)) {
            val again = if (request.isDelete) core.modules.deleteGate(module.id) else core.modules.gate(request.proposed)
            openGate(GateRequest(module, request.proposed, again ?: ChangeGate.ApplyNow, request.isDelete))
        },
    )
    if (request.state == OpenWeakeningRequest.State.PENDING) {
        SecondaryButton(stringResource(R.string.modules_withdraw_request), {
            scope.launch { core.modules.requests.close(module.id) }
        })
    }
}

private fun kindIcon(module: Module): Int = module.kind.icon
