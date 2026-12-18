package ch.phish.ungoon.features.modules

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.rules.ChangeGate
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.EditResult
import ch.phish.ungoon.state.module
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.ProtectionLabel
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.ReflowRow
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** O6 for one module (FL-01b steps 7-9). */
internal sealed interface ApplyPhase {
    data object Applying : ApplyPhase

    /** O6-Protected. */
    data object Protected : ApplyPhase

    /** O6-Partial: saved, but the engine does not block it (yet). Null = no answer from the check. */
    data class Partial(val status: ProtectionStatus?) : ApplyPhase

    /** Nothing was saved: the phone could not write. "Try again" runs it once more. */
    data object NotSaved : ApplyPhase

    /** The rules refuse this module now (LV-12, or the state moved on); nothing was saved. */
    data class Rejected(val error: RuleError?) : ApplyPhase
}

/**
 * O6 (FirstProtectionApplyStore): only now, after the apps are picked, the module is saved; `Modules.save` applies it
 * and runs the self-check, and the result decides between Protected and Partial. Never "protected" while the check or
 * the engine says otherwise ([HomeRules.rowStatus]).
 */
@Stable
internal class FirstProtection(private val core: AppCore, val proposed: Module, private val from: Module?) {
    var phase: ApplyPhase by mutableStateOf(ApplyPhase.Applying)
        private set
    private var isRunning = false

    val canRetry: Boolean
        get() = (phase as? ApplyPhase.Partial)?.status != ProtectionStatus.NO_TARGETS && phase is ApplyPhase.Partial

    /** O6-Partial "Re-pick {X} apps": only for a module that was saved, so M3 has something to edit. */
    val canRepick: Boolean
        get() = phase is ApplyPhase.Partial && core.device.snapshot?.module(proposed.id) != null

    /** Saves + applies + checks. Runs in the app's scope: it must finish even if the screen goes away meanwhile. */
    suspend fun run() {
        if (isRunning) return
        isRunning = true
        phase = ApplyPhase.Applying
        try {
            phase = when (val gate = core.modules.gate(proposed)) {
                // A new module can only be refused, never weakened.
                ChangeGate.ApplyNow -> when (core.modules.save(proposed, from)) {
                    EditResult.DONE, EditResult.NOT_LIFTED -> settled()
                    EditResult.NOT_SAVED -> ApplyPhase.NotSaved
                    EditResult.REFUSED -> ApplyPhase.Rejected(null)
                }
                is ChangeGate.Rejected -> ApplyPhase.Rejected(gate.error)
                else -> ApplyPhase.Rejected(null)
            }
        } finally {
            isRunning = false
        }
    }

    /** O6-Partial "Try again": hand the plan to the engine again, then the self-check. */
    suspend fun retry() {
        if (phase !is ApplyPhase.Partial) return
        phase = ApplyPhase.Applying
        core.access.applyPlan()
        core.access.selfCheck(reportRepairs = false)
        phase = settled()
    }

    private fun settled(): ApplyPhase {
        val saved = core.device.snapshot?.module(proposed.id) ?: return ApplyPhase.Partial(ProtectionStatus.OFF)
        val status = HomeRules.rowStatus(core.access.protection(saved), core.services.blocking.notCovered.value)
        val isOn = status == ProtectionStatus.PROTECTED || status == ProtectionStatus.CHANGE_PENDING
        return if (isOn) ApplyPhase.Protected else ApplyPhase.Partial(status)
    }
}

/** What O6 can lead to besides Home. [hasPartner] hides O6-Protected's "Add one ›" line. */
internal class FirstProtectionLinks(
    val hasPartner: Boolean,
    val addPartner: () -> Unit,
    val repick: () -> Unit,
)

/** O6-Applying, -Protected, -Partial. [onHome] = "Go to Home". */
@Composable
internal fun ColumnScope.FirstProtectionContent(
    core: AppCore,
    model: FirstProtection,
    name: String,
    onHome: () -> Unit,
    links: FirstProtectionLinks,
) {
    when (val phase = model.phase) {
        ApplyPhase.Applying -> {
            Text(stringResource(R.string.modules_applying_protection), style = LoggoutType.title)
            LoadingRow(stringResource(R.string.modules_android_checking_blocking))
        }
        ApplyPhase.Protected -> {
            StatusBanner(BannerKind.Success, stringResource(R.string.modules_is_protected, name))
            Text(stringResource(R.string.modules_try_opening_one_of_its_apps_to))
            PrimaryButton(stringResource(R.string.common_go_to_home), onHome)
            if (!links.hasPartner) {
                Text(stringResource(R.string.modules_android_partner_no_lock_period), color = LoggoutTheme.colors.textSecondary)
                QuietButton(stringResource(R.string.modules_android_add_partner_link), links.addPartner)
            }
        }
        is ApplyPhase.Partial -> {
            StatusBanner(
                BannerKind.Warning,
                stringResource(R.string.modules_isnt_protected_yet, name),
                message = if (phase.status == ProtectionStatus.NO_TARGETS) {
                    stringResource(R.string.modules_nothing_is_picked_for_yet_pick_its, name)
                } else {
                    stringResource(R.string.modules_blocking_didnt_start_for_try_again_or, name)
                },
            )
            // One row per module of this flow (one module here), as the O6 progress rows.
            ReflowRow(
                leading = { Text(name) },
                trailing = { ProtectionLabel(phase.status.look(), stringResource(phase.status.textRes())) },
            )
            if (model.canRetry) PrimaryButton(stringResource(R.string.common_try_again), { core.inApp { model.retry() } })
            if (model.canRepick) {
                SecondaryButton(stringResource(R.string.settings_android_repick_button, name), links.repick)
            }
            SecondaryButton(stringResource(R.string.common_go_to_home), onHome)
        }
        ApplyPhase.NotSaved -> {
            StatusBanner(BannerKind.Error, stringResource(R.string.common_couldnt_save_it_try_again))
            PrimaryButton(stringResource(R.string.common_try_again), { core.inApp { model.run() } })
            SecondaryButton(stringResource(R.string.common_go_to_home), onHome)
        }
        is ApplyPhase.Rejected -> {
            StatusBanner(
                BannerKind.Error,
                phase.error?.let { ruleErrorText(it, rememberDates(core)) }
                    ?: stringResource(R.string.modules_that_change_isnt_possible_right_now),
            )
            SecondaryButton(stringResource(R.string.common_go_to_home), onHome)
        }
    }
}

/** Work that must outlive the screen (a save, an engine call): the app's own scope, never the screen's. */
internal fun AppCore.inApp(work: suspend CoroutineScope.() -> Unit) {
    services.scope.launch(block = work)
}
