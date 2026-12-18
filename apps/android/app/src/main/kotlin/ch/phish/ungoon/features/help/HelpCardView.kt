package ch.phish.ungoon.features.help

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.ShieldTopCard
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType

/** What the buttons of block 0 do. The screen decides where they lead. */
internal interface HelpCardActions {
    fun pause()
    fun startWait()
    fun askPartner()
    fun lowerLevel()
    fun backToGate()

    /** M7 with a partner: Get help closes and M7, which knows the proposed level, sends the request (LV-11). */
    fun askFromGate()
    fun repick()
    fun openToo()
}

/** The words of block 0 (X1-Shield-*, "X1 from M7"). [partner] null = no partner name known. */
@Composable
internal fun HelpCardView(
    card: HelpCard,
    moduleName: String,
    partner: String?,
    actions: HelpCardActions,
    modifier: Modifier = Modifier,
    isOpening: Boolean = false,
    error: String? = null,
) {
    val context = context()
    val title: String
    var detail: String? = null
    var note: String? = null
    var primary: Pair<String, () -> Unit>? = null
    var secondary: Pair<String, () -> Unit>? = null
    var third: Pair<String, () -> Unit>? = null
    val askTitle = if (card is HelpCard.Shield && card.hasRequestOut) {
        stringResource(R.string.help_see_your_request)
    } else {
        partner?.let { stringResource(R.string.help_ask_to_open_it, it) }
            ?: stringResource(R.string.help_ask_your_partner_to_open_it)
    }
    when (card) {
        is HelpCard.Shield -> when (val top = card.card) {
            is ShieldTopCard.Nudge -> {
                title = stringResource(R.string.help_open_after_a_pause, moduleName)
                primary = stringResource(R.string.help_pause_then_open) to actions::pause
                note = pluralStringResource(R.plurals.help_opens_left_today_2, top.opensRemaining, top.opensRemaining)
            }
            ShieldTopCard.CapReached -> {
                title = stringResource(R.string.help_no_opens_left_today)
                detail = stringResource(R.string.help_it_resets_at_midnight)
                if (card.canAsk) secondary = askTitle to actions::askPartner
            }
            is ShieldTopCard.Commit -> {
                title = stringResource(R.string.help_open_after_a_wait, moduleName)
                val minutes = if (top.allowanceRemainingMinutes > 0) {
                    minOf(top.allowanceRemainingMinutes, RuleConstants.COMMIT_SESSION_MAX_MINUTES)
                } else {
                    RuleConstants.COMMIT_EXTENSION_MINUTES
                }
                detail = if (top.waitSeconds > 0) {
                    stringResource(R.string.help_wait_and_write_a_reason_then_it, waitText(top.waitSeconds), minutes)
                } else {
                    stringResource(R.string.help_the_wait_is_over_write_one_sentence, minutes)
                }
                primary = if (top.waitSeconds > 0) {
                    stringResource(R.string.help_start_wait, waitText(top.waitSeconds)) to actions::startWait
                } else {
                    stringResource(R.string.help_write_one_sentence) to actions::startWait
                }
                if (card.canAsk) secondary = askTitle to actions::askPartner
            }
            is ShieldTopCard.LockdownPaired -> {
                title = stringResource(R.string.common_is_locked, moduleName)
                detail = top.lockedUntil?.let { stringResource(R.string.common_locked_until, context.dayAndClock(it)) }
                secondary = askTitle to actions::askPartner
            }
            ShieldTopCard.LockdownSolo -> {
                title = stringResource(R.string.common_is_locked, moduleName)
                detail = stringResource(R.string.help_no_partner_and_no_lock_period)
                secondary = stringResource(R.string.common_lower_the_level_24_h_wait) to actions::lowerLevel
            }
            is ShieldTopCard.LockActive -> {
                title = stringResource(R.string.common_is_locked, moduleName)
                detail = stringResource(R.string.help_locked_until_there_is_no_way_to, context.dayAndClock(top.until))
            }
            is ShieldTopCard.Open -> {
                val until = top.until
                title = if (until == null) {
                    stringResource(R.string.help_isnt_blocked_right_now, moduleName)
                } else {
                    stringResource(R.string.help_is_open_until, moduleName, context.clock(until))
                }
                val openToo = card.openTooUntil
                if (openToo != null) {
                    detail = stringResource(R.string.help_this_one_is_still_blocked_you_can)
                    primary = stringResource(R.string.help_open_it_too_until, context.clock(openToo)) to actions::openToo
                } else if (until != null) {
                    detail = stringResource(R.string.help_android_open_from_home_screen)
                }
            }
            ShieldTopCard.Generic -> {
                title = stringResource(R.string.help_android_block_needs_refresh)
                secondary = stringResource(R.string.help_android_repick_in, appName()) to actions::repick
            }
        }
        is HelpCard.LowerLevel -> {
            title = stringResource(R.string.help_lower_s_level, moduleName)
            when (val path = card.path) {
                is HelpCard.Path.Locked ->
                    detail = stringResource(R.string.help_is_locked_until_no_level_changes_until, moduleName, context.dayAndClock(path.until))
                is HelpCard.Path.WaitOrAsk -> {
                    detail = stringResource(R.string.help_lowering_takes_a_24_h_wait, moduleName)
                    secondary = stringResource(R.string.help_wait_24_h_then_it_changes) to actions::backToGate
                    if (path.canAsk) {
                        val name = partner ?: stringResource(R.string.common_your_partner)
                        third = stringResource(R.string.common_ask_x, name) to actions::askFromGate
                    }
                }
                is HelpCard.Path.Gate -> {
                    detail = stringResource(
                        if (path.level == Level.NUDGE) R.string.help_lowering_takes_a_short_pause_first else R.string.help_lowering_takes_a_wait_and_one_sentence,
                        moduleName,
                    )
                    secondary = stringResource(R.string.common_lower_the_level) to actions::backToGate
                }
            }
        }
    }
    LoggoutCard(modifier) {
        Text(title, Modifier.semantics { heading() }, style = LoggoutType.title)
        detail?.let { Text(it, color = LoggoutTheme.colors.textSecondary) }
        primary?.let { (label, onClick) ->
            PrimaryButton(label, onClick, loadingText = if (isOpening) label else null)
        }
        secondary?.let { (label, onClick) -> SecondaryButton(label, onClick) }
        third?.let { (label, onClick) -> SecondaryButton(label, onClick) }
        error?.let { StatusBanner(BannerKind.Error, it) }
        note?.let { Text(it, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote) }
    }
}
