package ch.phish.ungoon.features.partner

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.PersistableBundle
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.data.partner.Invite
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.features.signin.SignInPanel
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.PrePromptTrigger
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CodeDisplay
import ch.phish.ungoon.ui.components.CompactButton
import ch.phish.ungoon.ui.components.CompactButtonRow
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import java.time.Duration
import java.time.Instant
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** The steps of "Invite a partner": P2 when signed out, P10-Ask (every time, PA-8 rule 5), then P3. */
internal sealed interface InviteStep {
    data object SignIn : InviteStep
    data object Kinds : InviteStep
    data object Creating : InviteStep
    data class Ready(val invite: Invite) : InviteStep
    data object Expired : InviteStep
    data object Offline : InviteStep
    data object Failed : InviteStep
}

/** P3-Expired while the screen is open (Gate 2 N5): a Ready invite past its end is Expired. */
internal fun InviteStep.at(now: Instant): InviteStep =
    if (this is InviteStep.Ready && invite.expiresAt <= now) InviteStep.Expired else this

/** How long to wait before looking again: until the end, at most a minute (the trusted clock may be corrected). */
internal fun InviteStep.nextLookIn(now: Instant): Duration? = (this as? InviteStep.Ready)?.let {
    Duration.between(now, it.invite.expiresAt).coerceIn(Duration.ZERO, Duration.ofMinutes(1))
}

/** Keeps the step over a rotation or process death; the code may be kept, the window is FLAG_SECURE. */
internal val InviteStepSaver = Saver<InviteStep, List<String>>(
    save = { step ->
        when (step) {
            InviteStep.SignIn -> arrayListOf("signIn")
            InviteStep.Kinds -> arrayListOf("kinds")
            InviteStep.Creating -> arrayListOf("creating")
            is InviteStep.Ready -> arrayListOf(
                "ready", step.invite.code, step.invite.link, step.invite.expiresAt.toEpochMilli().toString(),
            )
            InviteStep.Expired -> arrayListOf("expired")
            InviteStep.Offline -> arrayListOf("offline")
            InviteStep.Failed -> arrayListOf("failed")
        }
    },
    restore = { saved ->
        when (saved.first()) {
            "signIn" -> InviteStep.SignIn
            "creating" -> InviteStep.Creating
            "ready" -> InviteStep.Ready(Invite(saved[1], saved[2], Instant.ofEpochMilli(saved[3].toLong())))
            "expired" -> InviteStep.Expired
            "offline" -> InviteStep.Offline
            "failed" -> InviteStep.Failed
            else -> InviteStep.Kinds
        }
    },
)

/** P3 · Invite (PA-1): an 8-character code, once, for 24 h. Leaving it before P3 makes no invite. */
@Composable
internal fun InviteScreen(core: AppCore, nav: NavController) {
    PrivateScreen() // the code opens a pairing
    HoldQuestions(core)
    val context = LocalContext.current
    val people by core.people.collectAsStateWithLifecycle()
    val account = people.account
    // Saved: after a rotation P3 must still show the code, never ask P10 again (a new invite cancels this one).
    var step by rememberSaveable(stateSaver = InviteStepSaver) {
        mutableStateOf(if (account == null || account.needsName) InviteStep.SignIn else InviteStep.Kinds)
    }
    // Restored while the invite was being made: that coroutine set the old state. What the server has tells.
    var isRestoredCreating by remember { mutableStateOf(step == InviteStep.Creating) }
    LaunchedEffect(isRestoredCreating, people.partner) {
        if (!isRestoredCreating) return@LaunchedEffect
        val open = people.partner as? MyPartner.InviteOpen
        if (open != null) {
            step = if (open.invite.expiresAt <= core.device.now()) InviteStep.Expired else InviteStep.Ready(open.invite)
            isRestoredCreating = false
        } else {
            core.partners.refresh()
            if (core.people.value.partner !is MyPartner.InviteOpen) {
                step = InviteStep.Failed
                isRestoredCreating = false
            }
        }
    }

    fun create() {
        step = InviteStep.Creating
        core.services.scope.launch {
            val outcome = core.partners.invite()
            val invite = outcome.valueOrNull
            step = when {
                invite == null -> if (outcome.errorOrNull == PartnerError.Offline) InviteStep.Offline else InviteStep.Failed
                invite.expiresAt <= core.device.now() -> InviteStep.Expired
                else -> InviteStep.Ready(invite)
            }
            // O7-Pairing waits until this flow is closed (the presenter is held).
            if (invite != null) core.notifications.offerPrePrompt(PrePromptTrigger.PAIRING)
        }
    }

    // P3-Ready turns into P3-Expired at its end, also while the person is looking at it.
    LaunchedEffect(step) {
        while (true) {
            val wait = step.nextLookIn(core.device.now()) ?: return@LaunchedEffect
            delay(wait.toMillis())
            val next = step.at(core.device.now())
            if (next != step) {
                step = next
                return@LaunchedEffect
            }
        }
    }

    val isDone = step is InviteStep.Ready || step == InviteStep.Expired
    val leave = if (isDone) {
        LeaveAction(stringResource(R.string.common_done), isClose = true) { nav.popBackStack() }
    } else {
        closeAction(nav)
    }
    val title = if (step == InviteStep.SignIn) {
        stringResource(R.string.common_sign_in_to_pair)
    } else {
        stringResource(R.string.partner_invite_a_partner)
    }
    LoggoutScreen(title, helpAction(nav), leave = leave) {
        when (val now = step) {
            InviteStep.SignIn -> SignInPanel(core) { step = InviteStep.Kinds }
            InviteStep.Kinds -> KindsAskContent(core, partner = null, onStored = ::create)
            InviteStep.Creating -> LoadingRow(stringResource(R.string.common_making_your_invite))
            is InviteStep.Ready -> InviteReady(context, now.invite, account?.displayName)
            InviteStep.Expired -> {
                Text(stringResource(R.string.partner_this_invite_expired))
                PrimaryButton(stringResource(R.string.partner_make_a_new_invite), { step = InviteStep.Kinds })
            }
            InviteStep.Offline, InviteStep.Failed -> {
                StatusBanner(
                    BannerKind.Error,
                    stringResource(
                        if (now == InviteStep.Offline) {
                            R.string.partner_youre_offline_invites_need_a_connection
                        } else {
                            R.string.partner_couldnt_make_an_invite_try_again_in
                        },
                    ),
                )
                PrimaryButton(stringResource(R.string.common_try_again), ::create)
            }
        }
    }
}

/** P3-Ready. Links are not live yet, so only the code is shown and shared. */
@Composable
internal fun ColumnScope.InviteReady(context: Context, invite: Invite, from: String?) {
    var copied by remember { mutableStateOf(false) }
    Text(stringResource(R.string.partner_send_this_to_someone_you_trust))
    CodeDisplay(invite.displayCode)
    CompactButtonRow {
        CompactButton(
            if (copied) stringResource(R.string.squad_copied) else stringResource(R.string.common_copy_code),
            { copied = context.copyCode(invite.displayCode) },
        )
    }
    Text(
        stringResource(R.string.common_works_once_until, context.dayTime(invite.expiresAt)),
        color = LoggoutTheme.colors.textSecondary,
    )
    PrimaryButton(stringResource(R.string.partner_share_invite), { context.shareText(context.inviteMessage(invite, from)) })
    Text(stringResource(R.string.partner_a_new_invite_cancels_this_one), color = LoggoutTheme.colors.textSecondary)
}

/** Marked sensitive, so the keyboard's clipboard preview does not show it to someone looking on. */
private fun Context.copyCode(code: String): Boolean {
    val clipboard = getSystemService(ClipboardManager::class.java) ?: return false
    val clip = ClipData.newPlainText(getString(R.string.common_invite_code), code)
    clip.description.extras = PersistableBundle().apply { putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true) }
    clipboard.setPrimaryClip(clip)
    return true
}
