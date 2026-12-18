package ch.phish.ungoon.features.partner

import android.content.Context
import android.icu.text.ListFormatter
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.DestructiveButton
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import kotlinx.coroutines.launch

private enum class UnpairPhase { CONFIRM, WORKING, DONE, FAILED }

/**
 * P8 · Unpair (PA-5, LV-12). Never gated, at once, at any level (owner 2026-12-04). What stays at Lockdown and which
 * waiting change ends is said before and after: information, never a gate.
 */
@Composable
internal fun UnpairScreen(core: AppCore, nav: NavController) {
    PrivateScreen() // my own module names, Custom labels included
    HoldQuestions(core)
    val context = LocalContext.current
    // Saved, not only remembered: after unpairing the state no longer says who it was or what it cancelled, and a
    // rotation must not bring back an active Unpair button for a partner that is gone.
    val name = rememberSaveable { core.people.value.partnerName.orEmpty() }.ifEmpty { stringResource(R.string.common_your_partner) }
    val lockdown = rememberSaveable(saver = SlotsSaver) { core.partners.lockdownLeftByUnpair }
    val cancelled = rememberSaveable(saver = SlotsSaver) { core.partners.waitingCancelledByUnpair }
    val hadPartner = rememberSaveable { core.people.value.hasPartner }
    // WORKING is saved as CONFIRM: its coroutine sets the old state, so the people state below tells what happened.
    var phase by rememberSaveable(stateSaver = PhaseSaver) { mutableStateOf(UnpairPhase.CONFIRM) }
    val people by core.people.collectAsStateWithLifecycle()
    LaunchedEffect(people.isKnown, people.hasPartner) {
        if (hadPartner && people.isKnown && !people.hasPartner && phase != UnpairPhase.WORKING) phase = UnpairPhase.DONE
    }

    val title = if (phase == UnpairPhase.DONE) {
        stringResource(R.string.common_partner)
    } else {
        stringResource(R.string.partner_unpair_from_2, name)
    }
    LoggoutScreen(title, helpAction(nav), leave = closeAction(nav)) {
        if (phase == UnpairPhase.DONE) {
            StatusBanner(BannerKind.Success, stringResource(R.string.partner_youre_no_longer_paired_with_they_were, name))
        } else {
            Text(stringResource(R.string.partner_will_be_told_that_you_unpaired_they, name))
        }
        context.lockdownNotice(core, lockdown)?.let { notice ->
            StatusBanner(
                BannerKind.Info, notice,
                message = stringResource(R.string.partner_without_a_partner_nobody_can_approve_an),
            )
        }
        context.pendingNotice(core, cancelled)?.let { StatusBanner(BannerKind.Info, it) }
        when (phase) {
            UnpairPhase.DONE -> PrimaryButton(stringResource(R.string.partner_invite_a_partner), {
                nav.navigate(InvitePartner) { popUpTo<Unpair> { inclusive = true } }
            })
            else -> {
                if (phase == UnpairPhase.FAILED) StatusBanner(BannerKind.Error, stringResource(R.string.partner_couldnt_unpair_try_again))
                val working = if (phase == UnpairPhase.WORKING) stringResource(R.string.partner_saving) else null
                DestructiveButton(
                    stringResource(R.string.partner_unpair), {
                        phase = UnpairPhase.WORKING
                        core.services.scope.launch {
                            phase = if (core.partners.unpair().errorOrNull == null) UnpairPhase.DONE else UnpairPhase.FAILED
                        }
                    },
                    prominent = true, enabled = phase != UnpairPhase.WORKING, loadingText = working,
                )
            }
        }
    }
}

private val PhaseSaver = Saver<UnpairPhase, String>(
    save = { if (it == UnpairPhase.WORKING) UnpairPhase.CONFIRM.name else it.name },
    restore = { UnpairPhase.valueOf(it) },
)

private val SlotsSaver = Saver<List<ModuleSlot>, ArrayList<String>>(
    save = { slots -> ArrayList(slots.map { it.name }) },
    restore = { names -> names.map(ModuleSlot::valueOf) },
)

private fun Context.names(core: AppCore, slots: List<ModuleSlot>): List<String> {
    val modules = core.device.snapshot?.modules.orEmpty()
    return slots.map { slot -> ownModule(slot, modules.firstOrNull { it.id == slot }?.customLabel) }
}

private fun Context.list(names: List<String>): String =
    ListFormatter.getInstance(resources.configuration.locales[0]).format(names)

/** "Porn stays at Lockdown." / "Porn and Gambling stay at Lockdown." */
private fun Context.lockdownNotice(core: AppCore, slots: List<ModuleSlot>): String? {
    val names = names(core, slots)
    return when (names.size) {
        0 -> null
        1 -> getString(R.string.common_stays_at_lockdown, names.single())
        else -> getString(R.string.partner_stay_at_lockdown, list(names))
    }
}

/** LV-11: a waiting 24 h change that could never apply without a partner ends with the pairing. */
private fun Context.pendingNotice(core: AppCore, slots: List<ModuleSlot>): String? {
    val names = names(core, slots)
    return when (names.size) {
        0 -> null
        1 -> getString(R.string.partner_unpairing_cancels_the_pending_change_to, names.single())
        else -> getString(R.string.partner_unpairing_cancels_the_pending_changes_to, list(names))
    }
}
