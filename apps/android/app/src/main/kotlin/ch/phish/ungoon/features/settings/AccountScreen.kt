package ch.phish.ungoon.features.settings

import android.content.Context
import android.content.Intent
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.account.AppleSignIn
import ch.phish.ungoon.data.account.SignInMethod
import ch.phish.ungoon.data.account.isDisplayName
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.partner.InvitePartner
import ch.phish.ungoon.state.DeletedAccount
import ch.phish.ungoon.state.People
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.DestructiveButton
import ch.phish.ungoon.ui.components.FieldCounter
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutDialog
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutSheet
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme
import kotlinx.coroutines.async
import kotlinx.coroutines.launch

/** What T2 shows over its rows. */
internal sealed interface AccountNotice {
    data object SignOutFailed : AccountNotice
    data object ExportFailed : AccountNotice
    data object DeleteFailed : AccountNotice
    data class Deleted(val result: DeletedAccount) : AccountNotice
}

/**
 * Keeps T2's banner over a rotation. Above all T2-Deleted: its warning that the notes on this phone are still there
 * (with Try again) must not vanish. Words and flags only.
 */
internal val AccountNoticeSaver = Saver<AccountNotice?, String>(
    save = { notice ->
        when (notice) {
            AccountNotice.SignOutFailed -> "signOut"
            AccountNotice.ExportFailed -> "export"
            AccountNotice.DeleteFailed -> "delete"
            is AccountNotice.Deleted -> "deleted:${notice.result.apple.name}:${notice.result.isJournalErased}"
            null -> null
        }
    },
    restore = { word ->
        when (word) {
            "signOut" -> AccountNotice.SignOutFailed
            "export" -> AccountNotice.ExportFailed
            "delete" -> AccountNotice.DeleteFailed
            else -> word.split(':').takeIf { it.size == 3 && it[0] == "deleted" }?.let { (_, apple, erased) ->
                AppleSignIn.entries.firstOrNull { it.name == apple }?.let { AccountNotice.Deleted(DeletedAccount(it, erased.toBoolean())) }
            }
        }
    },
)

/** The delete question, in the order of T2-ConfirmDelete; who is told depends on who there is. */
@Composable
internal fun deleteMessage(people: People): String {
    val app = stringResource(R.string.app_name)
    val parts = mutableListOf(stringResource(R.string.settings_your_account_pairing_requests_and_streak_counts))
    val partner = people.partnerName
    val supports = people.friends.isNotEmpty()
    when {
        partner != null -> {
            parts += stringResource(R.string.settings_is_told_you_left, partner)
            if (supports) parts += stringResource(R.string.settings_people_you_support_are_told_too)
        }
        supports -> parts += stringResource(R.string.settings_people_you_support_are_told_you_left)
    }
    parts += stringResource(R.string.settings_your_why_its_photos_and_videos_reasons, app)
    return parts.joinToString(" ")
}

/**
 * T2 · Account. Signing out or deleting never loosens a block (W-Q5). Android has no Apple sign-in to revoke, so the
 * iPhone's "revoke-apple answered 409 not_apple_user, go on" step cannot arise here: deletion never calls it.
 */
@Composable
internal fun AccountScreen(context: FeatureContext) {
    val core = context.core
    val nav = context.nav
    val android = LocalContext.current
    val people by core.people.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    var notice by rememberSaveable(stateSaver = AccountNoticeSaver) { mutableStateOf<AccountNotice?>(null) }
    var busy by remember { mutableStateOf<Int?>(null) }
    var asksDelete by rememberSaveable { mutableStateOf(false) }
    var editsName by rememberSaveable { mutableStateOf(false) }
    val app = stringResource(R.string.app_name)

    fun signOut() {
        busy = R.string.settings_sign_out
        val work = core.services.scope.async { core.accounts.signOut() }
        scope.launch {
            // False: the stored session is still there, so the person is not signed out yet. Say so and offer again.
            notice = if (work.await()) null else AccountNotice.SignOutFailed
            busy = null
        }
    }
    fun export() {
        busy = R.string.settings_collecting_what_our_server_holds_about_you
        notice = null
        val work = core.services.scope.async { core.accounts.export() }
        scope.launch {
            when (val result = work.await()) {
                is Outcome.Success -> android.shareJson(result.value)
                is Outcome.Refused -> notice = AccountNotice.ExportFailed
            }
            busy = null
        }
    }
    fun delete() {
        asksDelete = false
        busy = R.string.settings_delete_account
        notice = null
        val work = core.services.scope.async { core.accounts.delete() }
        scope.launch {
            notice = when (val result = work.await()) {
                is Outcome.Success -> AccountNotice.Deleted(result.value)
                is Outcome.Refused -> AccountNotice.DeleteFailed
            }
            busy = null
        }
    }

    val leave = LeaveAction(stringResource(R.string.common_back)) { nav.popBackStack() }
    LoggoutScreen(stringResource(R.string.settings_account), help = helpButton { nav.navigate(GetHelp()) }, leave = leave) {
        when (val shown = notice) {
            AccountNotice.SignOutFailed -> StatusBanner(
                BannerKind.Error, stringResource(R.string.settings_android_sign_out_failed),
                action = UiAction(stringResource(R.string.common_try_again), ::signOut),
            )
            AccountNotice.ExportFailed -> StatusBanner(
                BannerKind.Error, stringResource(R.string.settings_couldnt_export_try_again),
                action = UiAction(stringResource(R.string.common_try_again), ::export),
            )
            AccountNotice.DeleteFailed -> StatusBanner(
                BannerKind.Error, stringResource(R.string.settings_couldnt_delete_your_account_nothing_was_deleted),
                action = UiAction(stringResource(R.string.common_try_again), ::delete),
            )
            is AccountNotice.Deleted -> DeletedBanner(shown.result, app, onOk = { notice = null }) {
                scope.launch { if (core.journal.erase()) notice = AccountNotice.Deleted(shown.result.copy(isJournalErased = true)) }
            }
            null -> Unit
        }
        busy?.let { LoadingRow(stringResource(it)) }
        val account = people.account
        if (account == null) {
            Text(stringResource(R.string.settings_no_account_nothing_is_sent_to_you, app), color = LoggoutTheme.colors.textSecondary)
            // N6: signing in is the first step of P3 (P2 → P10-Ask → P3), so it continues to the invite.
            if (notice !is AccountNotice.Deleted) PrimaryButton(stringResource(R.string.common_sign_in_to_pair), { nav.navigate(InvitePartner) })
            return@LoggoutScreen
        }
        // No words for an account made with another phone's sign-in: Android has none to name, and guessing would mislead.
        val method = when (account.method) {
            SignInMethod.GOOGLE -> stringResource(R.string.android_google_signed_in)
            SignInMethod.EMAIL -> stringResource(R.string.settings_signed_in_with_email)
            SignInMethod.APPLE -> null
        }
        val name = account.displayName.orEmpty()
        CardList(
            listOfNotNull(
                { SettingRow(stringResource(R.string.common_name), value = name, onClick = { editsName = true }) },
                method?.let { words -> { SettingRow(words) } },
            ),
        )
        val idle = busy == null
        SecondaryButton(stringResource(R.string.settings_export_my_data), ::export, enabled = idle)
        Text(stringResource(R.string.settings_android_export_hint), color = LoggoutTheme.colors.textSecondary)
        SecondaryButton(stringResource(R.string.settings_sign_out), ::signOut, enabled = idle)
        DestructiveButton(stringResource(R.string.settings_delete_account), { asksDelete = true }, enabled = idle)
    }
    if (asksDelete) {
        LoggoutDialog(
            title = stringResource(R.string.settings_delete_account_2),
            message = deleteMessage(people),
            confirm = UiAction(stringResource(R.string.settings_delete_everything), ::delete),
            dismiss = UiAction(stringResource(R.string.common_cancel)) { asksDelete = false },
            destructive = true,
        )
    }
    if (editsName) {
        NameSheet(people.account?.displayName.orEmpty(), onDone = { editsName = false }) { name ->
            core.accounts.setDisplayName(name) is Outcome.Success
        }
    }
}

@Composable
private fun DeletedBanner(result: DeletedAccount, app: String, onOk: () -> Unit, onEraseAgain: () -> Unit) {
    // T2-Deleted ends with "OK" (wireframes); it closes the notice and shows the signed-out T2.
    StatusBanner(
        BannerKind.Success, stringResource(R.string.settings_your_account_is_being_deleted),
        message = stringResource(R.string.settings_youre_signed_out_keeps_working_on_this, app),
        action = UiAction(stringResource(R.string.common_ok), onOk),
    )
    if (!result.isJournalErased) {
        StatusBanner(
            BannerKind.Warning, stringResource(R.string.settings_your_notes_and_photos_on_this_phone),
            action = UiAction(stringResource(R.string.common_try_again), onEraseAgain),
        )
    }
    if (result.apple == AppleSignIn.REMOVE_BY_HAND) {
        StatusBanner(BannerKind.Info, stringResource(R.string.settings_android_other_sign_in_by_hand, app))
    }
}

/**
 * P2-style name field in a sheet: same rule as the server (1 to 30 characters, one line). The counter shows the rule;
 * Save stays off while the name breaks it, so "Couldn't save it" only ever means the save failed.
 */
@Composable
private fun NameSheet(current: String, onDone: () -> Unit, save: suspend (String) -> Boolean) {
    var name by rememberSaveable { mutableStateOf(current) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val trimmed = name.trim()
    val count = trimmed.codePointCount(0, trimmed.length)
    LoggoutSheet(stringResource(R.string.partner_your_name), stringResource(R.string.common_cancel), onDone) {
        Text(stringResource(R.string.partner_this_is_the_name_others_see_use), color = LoggoutTheme.colors.textSecondary)
        LoggoutTextField(
            name, { name = it; failed = false }, stringResource(R.string.common_name),
            counter = FieldCounter(
                stringResource(R.string.common_x_x_3, count.toString(), NAME_LIMIT.toString()),
                stringResource(R.string.common_of_characters, count, NAME_LIMIT),
            ),
            error = stringResource(R.string.common_couldnt_save_it_try_again).takeIf { failed },
        )
        PrimaryButton(
            stringResource(R.string.common_save),
            { scope.launch { if (save(trimmed)) onDone() else failed = true } },
            enabled = isDisplayName(trimmed),
        )
    }
}

/** P2: the server's limit, as the counter shows it. */
private const val NAME_LIMIT = 30

/** The export goes to an app the person picks; nothing is written to shared storage. */
private fun Context.shareJson(json: String) {
    val send = Intent(Intent.ACTION_SEND).setType("application/json").putExtra(Intent.EXTRA_TEXT, json)
    runCatching { startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}
