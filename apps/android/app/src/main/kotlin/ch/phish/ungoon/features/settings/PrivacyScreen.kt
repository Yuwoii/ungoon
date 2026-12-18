package ch.phish.ungoon.features.settings

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.semantics
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.core.privacy.OutboundPayloadKeys
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.DestructiveButton
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.LoggoutDialog
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.SwitchRow
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.async
import kotlinx.coroutines.launch

/** Opens the person's mail app with the address filled in; nothing is sent by this app. */
private fun Context.mailTo(address: String) {
    val mail = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:$address")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    runCatching { startActivity(mail) }
}

/** The exact field names that may leave the phone, from the same list the privacy test checks. */
internal fun exactFields(): List<String> = OutboundPayloadKeys.allowlist.sorted()

/** T7-Erased / T7-EraseFailed. */
private enum class EraseResult { ERASED, FAILED }

/**
 * T7 · Privacy and about: what leaves the phone (with the exact field list), what never does, the partner kind switch,
 * erasing the private notes, the contact address, licences. No privacy policy row: the Android build has no address
 * for it yet (the iPhone shows it only once the build carries one, R2-12).
 */
@Composable
internal fun PrivacyScreen(context: FeatureContext) {
    val core = context.core
    val nav = context.nav
    val scope = rememberCoroutineScope()
    val people by core.people.collectAsStateWithLifecycle()
    var showsFields by rememberSaveable { mutableStateOf(false) }
    var asksShow by rememberSaveable { mutableStateOf(false) }
    var asksErase by rememberSaveable { mutableStateOf(false) }
    var erased by rememberSaveable { mutableStateOf<EraseResult?>(null) }
    var showsKinds by remember { mutableStateOf(core.consent.showsKinds) }
    val app = stringResource(R.string.app_name)

    fun erase() {
        asksErase = false
        // In the long-lived scope: erasing half way because the screen closed would be worse than either answer.
        val work = core.services.scope.async { core.journal.erase() }
        scope.launch { erased = if (work.await()) EraseResult.ERASED else EraseResult.FAILED }
    }

    val leave = LeaveAction(stringResource(R.string.common_back)) { nav.popBackStack() }
    LoggoutScreen(stringResource(R.string.settings_privacy_and_about), help = helpButton { nav.navigate(GetHelp()) }, leave = leave) {
        SectionLabel(stringResource(R.string.settings_privacy))
        LoggoutCard {
            Text(stringResource(R.string.settings_leaves_this_phone_if_signed_in), style = LoggoutType.headline)
            Text(stringResource(R.string.settings_name_module_kinds_levels_states_streak_counts))
        }
        val state = stringResource(if (showsFields) R.string.settings_expanded else R.string.settings_collapsed)
        CardList(
            listOf {
                SettingRow(
                    stringResource(R.string.settings_exact_fields),
                    Modifier.semantics { stateDescription = state },
                    onClick = { showsFields = !showsFields },
                )
            },
        )
        if (showsFields) {
            Text(exactFields().joinToString("\n"), color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
        }
        LoggoutCard {
            Text(stringResource(R.string.settings_never_sent_to, app), style = LoggoutType.headline)
            Text(stringResource(R.string.settings_apps_sites_your_why_and_its_photos))
            Text(stringResource(R.string.settings_no_ads_no_analytics_sdks), color = LoggoutTheme.colors.textSecondary)
        }
        val partner = people.partnerName
        if (partner != null) {
            CardList(
                listOf {
                    SwitchRow(
                        stringResource(R.string.partner_show_module_kinds_to, partner), showsKinds,
                        { on ->
                            if (on) {
                                asksShow = true
                            } else {
                                showsKinds = false
                                core.services.scope.launch { core.consent.hide() }
                            }
                        },
                        description = stringResource(R.string.partner_off_sees_only_an_overall_state_alerts, partner),
                    )
                },
            )
            if (core.consent.isRefusalUnsaved) {
                StatusBanner(BannerKind.Warning, stringResource(R.string.partner_not_saved_yet_until_youre_online_may, partner))
            }
        }
        when (erased) {
            EraseResult.ERASED -> StatusBanner(
                BannerKind.Success, stringResource(R.string.settings_erased_from_this_phone),
                message = stringResource(R.string.settings_your_why_is_empty_now),
            )
            EraseResult.FAILED -> StatusBanner(
                BannerKind.Error, stringResource(R.string.settings_couldnt_erase_it_try_again),
                action = UiAction(stringResource(R.string.common_try_again), ::erase),
            )
            null -> Unit
        }
        DestructiveButton(stringResource(R.string.settings_erase_notes_and_photos_on_this_phone), { asksErase = true })
        Text(stringResource(R.string.settings_cant_be_undone), color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
        val address = stringResource(R.string.settings_android_contact_address)
        val android = LocalContext.current
        // The published contact, for everyone (iPhone T7, App Review 1.2 / 1.5). The mail app the person picks sends it.
        CardList(listOf { SettingRow(stringResource(R.string.settings_contact), value = address, onClick = { android.mailTo(address) }) })
        SectionLabel(stringResource(R.string.settings_licences))
        CardList(listOf { SettingRow(stringResource(R.string.settings_licence_texts), onClick = { nav.navigate(Licences) }) })
    }
    val name = people.partnerName
    if (asksShow && name != null) {
        LoggoutDialog(
            title = stringResource(R.string.partner_show_your_module_kinds_to, name),
            message = stringResource(R.string.partner_a_modules_kind_can_show_what_youre),
            confirm = UiAction(stringResource(R.string.partner_show_module_kinds)) {
                asksShow = false
                showsKinds = true
                val kinds = core.consent.deviceKinds
                core.services.scope.launch { core.consent.show(kinds) }
            },
            dismiss = UiAction(stringResource(R.string.partner_dont_show_kinds)) { asksShow = false },
        )
    }
    if (asksErase) {
        LoggoutDialog(
            title = stringResource(R.string.settings_erase_from_this_phone),
            message = listOf(
                stringResource(R.string.settings_this_erases_from_this_phone_your_why),
                stringResource(R.string.settings_stays_modules_levels_streaks_your_account),
                stringResource(R.string.settings_this_cant_be_undone),
            ).joinToString(" "),
            confirm = UiAction(stringResource(R.string.settings_erase), ::erase),
            dismiss = UiAction(stringResource(R.string.common_cancel)) { asksErase = false },
            destructive = true,
        )
    }
}
