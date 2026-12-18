package ch.phish.ungoon.app

import android.content.Context
import android.text.format.DateFormat
import androidx.annotation.StringRes
import ch.phish.ungoon.R
import ch.phish.ungoon.core.blocking.ShieldPlainSubtitle
import ch.phish.ungoon.core.blocking.ShieldSecondaryButton
import ch.phish.ungoon.core.blocking.ShieldSubtitleState
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.state.BlockScreenFacts
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** S1 … S3: our words on the engine's windows (drawn by `features.unlock.UnlockBlockScreenHost`). */
internal data class BlockWords(
    val title: String,
    val subtitle: String,
    val close: String,
    val second: String,
    val help: String,
)

internal fun Context.words(facts: BlockScreenFacts, needsWayOut: Boolean): BlockWords {
    val app = getString(R.string.app_name)
    val module = getString(facts.slot.title)
    return BlockWords(
        title = when (facts.level) {
            Level.NUDGE -> getString(R.string.block_pause_first, module)
            Level.COMMIT -> getString(R.string.block_wait_then_say_why, module)
            Level.LOCKDOWN -> getString(R.string.block_is_locked, module)
        },
        subtitle = if (needsWayOut) getString(R.string.android_pinned) else subtitle(facts, app),
        close = getString(R.string.block_close),
        second = when (val button = facts.button) {
            is ShieldSecondaryButton.OpenAfterPause -> getString(R.string.block_open_after_seconds, button.seconds)
            ShieldSecondaryButton.GiveReason -> getString(R.string.block_give_a_reason_to_open)
            ShieldSecondaryButton.AskPartner -> getString(R.string.block_ask_partner_to_open)
            ShieldSecondaryButton.OpenApp -> getString(R.string.block_open_x, app)
        },
        help = getString(R.string.common_get_help),
    )
}

private fun Context.subtitle(facts: BlockScreenFacts, app: String): String = when (val state = facts.state) {
    is ShieldSubtitleState.CapReached -> getString(R.string.block_no_opens_left_today)
    is ShieldSubtitleState.AllowanceUsed -> getString(R.string.block_todays_minutes_are_used)
    is ShieldSubtitleState.LockedUntil -> getString(R.string.block_locked_until, format(state.until, "dMMMjm"))
    is ShieldSubtitleState.RequestPending -> getString(R.string.block_request_sent_at, format(state.sentAt, "jm"))
    ShieldSubtitleState.Plain -> when (val plain = facts.plain) {
        is ShieldPlainSubtitle.OpensAfterPause ->
            getString(R.string.block_opens_for_min_after_an_second_pause, plain.sessionMinutes, plain.seconds)
        is ShieldPlainSubtitle.ReasonWhileWaiting ->
            getString(R.string.block_write_a_reason_while_you_wait_then, plain.sessionMinutes)
        ShieldPlainSubtitle.PartnerOnly -> getString(R.string.block_only_your_partner_can_open_it)
        ShieldPlainSubtitle.OpenAppForHelp -> getString(R.string.block_open_for_help_with_the_urge, app)
    }
}

/** [skeleton]: which parts; the order and 12 or 24 hours follow the phone. */
internal fun Context.format(instant: Instant, skeleton: String): String {
    val locale: Locale = resources.configuration.locales[0]
    val hours = if (DateFormat.is24HourFormat(this)) "H" else "h"
    val pattern = DateFormat.getBestDateTimePattern(locale, skeleton.replace("j", hours))
    return DateTimeFormatter.ofPattern(pattern, locale).withZone(ZoneId.systemDefault()).format(instant)
}

/** The name on the block screen: never the person's own label, which others could read over their shoulder. */
@get:StringRes
internal val ModuleSlot.title: Int
    get() = when (this) {
        ModuleSlot.SOCIAL -> R.string.block_social
        ModuleSlot.GAMING -> R.string.block_gaming
        ModuleSlot.GAMBLING -> R.string.block_gambling
        ModuleSlot.PORN -> R.string.block_porn
        ModuleSlot.CUSTOM_1 -> R.string.block_custom_1
        ModuleSlot.CUSTOM_2 -> R.string.block_custom_2
        ModuleSlot.CUSTOM_3 -> R.string.block_custom_3
    }

@get:StringRes
internal val ModuleKind.title: Int
    get() = when (this) {
        ModuleKind.SOCIAL -> R.string.common_social
        ModuleKind.GAMING -> R.string.common_gaming
        ModuleKind.GAMBLING -> R.string.common_gambling
        ModuleKind.PORN -> R.string.common_porn
        ModuleKind.CUSTOM -> R.string.common_custom
    }

@get:StringRes
internal val Level.title: Int
    get() = when (this) {
        Level.NUDGE -> R.string.common_pause_first
        Level.COMMIT -> R.string.common_commit
        Level.LOCKDOWN -> R.string.common_lockdown
    }
