package ch.phish.ungoon.app

import android.content.Context
import android.content.Intent
import android.text.format.DateFormat
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import ch.phish.ungoon.MainActivity
import ch.phish.ungoon.R
import ch.phish.ungoon.blocking.api.BlockScreenHost
import ch.phish.ungoon.blocking.api.BlockScreenRequest
import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.core.blocking.ShieldPlainSubtitle
import ch.phish.ungoon.core.blocking.ShieldSecondaryButton
import ch.phish.ungoon.core.blocking.ShieldSubtitleState
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.BlockScreenFacts
import ch.phish.ungoon.ui.components.BlockScreenContent
import ch.phish.ungoon.ui.components.BlockScreenState
import ch.phish.ungoon.ui.components.GetHelpAction
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** S1 … S3: our words on the engine's windows. */
class LoggoutBlockScreenHost(private val context: Context, private val core: AppCore) : BlockScreenHost {
    @Composable
    override fun BlockScreen(request: BlockScreenRequest, onTap: (BlockScreenTap) -> Unit) {
        // Drawn again when the state or the partner is known; the first frame is complete without both.
        val stored by core.stored.collectAsState()
        val people by core.people.collectAsState()
        val facts = remember(request, stored, people) { core.blockScreens.facts(request.app) }
        val pkg = request.app.pkg
        LoggoutTheme(darkTheme = false) {
            BlockScreenContent(
                LocalContext.current.words(facts, request.needsWayOut).let { words ->
                    BlockScreenState(
                        title = words.title,
                        subtitle = words.subtitle,
                        close = UiAction(words.close) { onTap(BlockScreenTap.Close(facts.slot, pkg)) },
                        secondary = UiAction(words.second) { onTap(BlockScreenTap.Second(facts.slot, pkg)) },
                        help = GetHelpAction(words.help, words.help) { onTap(BlockScreenTap.GetHelp(facts.slot, pkg)) },
                    )
                },
            )
        }
    }

    /** The way in is in memory (`Presenter`); the intent says only "open Loggout". */
    override fun onTap(tap: BlockScreenTap): Intent? =
        if (core.blockScreens.tapped(tap)) Intent(context, MainActivity::class.java) else null
}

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
