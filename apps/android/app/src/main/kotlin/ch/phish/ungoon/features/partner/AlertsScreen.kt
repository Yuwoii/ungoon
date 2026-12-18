package ch.phish.ungoon.features.partner

import android.content.Context
import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.data.partner.PartnerAlert
import ch.phish.ungoon.data.partner.PartnerAlertKind
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.withText
import java.util.UUID

/** P7 · Alerts feed (TA-1, TA-3, TA-6, SO-4): name, event, kind, level change and time only. */
@Composable
internal fun AlertsScreen(core: AppCore, nav: NavController, friendId: UUID?) {
    PrivateScreen() // alerts name a friend's kinds and levels
    val context = LocalContext.current
    var alerts by remember { mutableStateOf<List<PartnerAlert>?>(null) }
    var error by remember { mutableStateOf<PartnerError?>(null) }
    // A failed read keeps what was shown and says why above it.
    suspend fun load() {
        if (friendId == null) return
        val outcome = core.requests.alerts(friendId)
        alerts = outcome.valueOrNull?.sortedByDescending { it.at } ?: alerts
        error = outcome.errorOrNull
    }
    LaunchedEffect(friendId) { load() }
    RefreshingScreen(stringResource(R.string.partner_alerts), helpAction(nav), ::load, backAction(nav)) {
        error?.let { StatusBanner(BannerKind.Error, context.partnerErrorText(it)) }
        val shown = alerts
        when {
            shown == null -> if (error == null) LoadingRow(stringResource(R.string.partner_loading))
            shown.isEmpty() -> Text(stringResource(R.string.partner_no_alerts_quiet_is_good), color = LoggoutTheme.colors.textSecondary)
            else -> shown.forEach { AlertItem(it) }
        }
    }
}

@Composable
private fun AlertItem(alert: PartnerAlert) {
    val context = LocalContext.current
    val resources = LocalResources.current
    val sentence = context.alertSentence(alert)
    val time = context.dayTime(alert.at)
    LoggoutCard {
        Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(Spacing.s)) {
            Icon(painterResource(alert.kind.icon), null, Modifier.size(22.dp.withText()), LoggoutTheme.colors.primary.fill)
            Column(Modifier.weight(1f), Arrangement.spacedBy(Spacing.xxs)) {
                Text(sentence)
                Text(time, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
            }
        }
        if (alert.kind.offersMessage) {
            val label = stringResource(R.string.common_message_x, alert.friendName)
            val send = { context.shareText(resources.getString(R.string.partner_hey_saw_the_alert_all_ok)); Unit }
            // P7-SOS: a hard moment is the one item whose "Message" is the main button.
            if (alert.kind == PartnerAlertKind.HardMoment) PrimaryButton(label, send) else SecondaryButton(label, send)
        }
    }
}

/** Not after good news: nothing to ask about. */
internal val PartnerAlertKind.offersMessage: Boolean
    get() = this != PartnerAlertKind.BackOnline && this != PartnerAlertKind.Restored

@get:DrawableRes
private val PartnerAlertKind.icon: Int
    get() = when (this) {
        PartnerAlertKind.BackOnline, PartnerAlertKind.Restored -> R.drawable.ic_ok
        is PartnerAlertKind.WeakeningStarted, is PartnerAlertKind.WeakeningStartedChange,
        is PartnerAlertKind.WeakeningStartedUndisclosed -> R.drawable.ic_pending
        PartnerAlertKind.HardMoment -> R.drawable.ic_get_help
        else -> R.drawable.ic_warning
    }

/** The event sentence (TA-6). Without the friend's consent the server sends no kind, and none is shown (PA-8). */
internal fun Context.alertSentence(alert: PartnerAlert): String {
    val name = alert.friendName
    return when (val kind = alert.kind) {
        PartnerAlertKind.Revoked -> getString(R.string.partner_s_protection_was_switched_off, name)
        is PartnerAlertKind.Silent -> getString(R.string.partner_s_phone_hasnt_checked_in_for_h, name, kind.hours.toString())
        PartnerAlertKind.BackOnline -> getString(R.string.partner_is_back_online, name)
        PartnerAlertKind.Restored -> getString(R.string.partner_s_protection_is_back_on, name)
        is PartnerAlertKind.Weakened -> getString(
            R.string.partner_made_less_strict_to, name, friendModule(kind.slot), levelName(kind.from), levelName(kind.to),
        )
        is PartnerAlertKind.WeakenedChange -> kind.change
            ?.let { getString(R.string.partner_made_less_strict_2, name, friendModule(kind.slot), madeChange(it)) }
            ?: getString(R.string.partner_made_less_strict, name, friendModule(kind.slot))
        PartnerAlertKind.WeakenedUndisclosed -> getString(R.string.partner_made_a_module_less_strict, name)
        is PartnerAlertKind.WeakeningStarted -> getString(
            R.string.partner_started_a_24_h_change_to_applies_3, name, friendModule(kind.slot), levelName(kind.from),
            levelName(kind.to), dayTime(kind.appliesAt),
        )
        is PartnerAlertKind.WeakeningStartedChange -> kind.change
            ?.let {
                getString(
                    R.string.partner_started_a_24_h_change_to_applies_2, name, friendModule(kind.slot), madeChange(it),
                    dayTime(kind.appliesAt),
                )
            }
            ?: getString(R.string.partner_started_a_24_h_change_to_applies, name, friendModule(kind.slot), dayTime(kind.appliesAt))
        is PartnerAlertKind.WeakeningStartedUndisclosed ->
            getString(R.string.partner_started_a_24_h_change_to_a, name, dayTime(kind.appliesAt))
        PartnerAlertKind.HardMoment -> getString(R.string.partner_is_having_a_hard_moment, name)
        // map-ios 3.5 [A]: the friend may have an iPhone; this names their Safari list, never a site.
        PartnerAlertKind.WebBlockerOff -> getString(R.string.partner_s_safari_website_list_was_switched_off, name)
    }
}
