package ch.phish.ungoon.features.help

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import ch.phish.ungoon.ui.components.CompactButton
import ch.phish.ungoon.ui.components.CompactButtonRow
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.help.UrgeFeeling
import ch.phish.ungoon.core.help.UrgeMonthSummary
import ch.phish.ungoon.core.help.UrgeOutcome
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.state.Journal
import ch.phish.ungoon.state.UrgeTimer
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.BreathingCycle
import ch.phish.ungoon.ui.components.BreathingRing
import ch.phish.ungoon.ui.components.CountdownRing
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.launch
import java.time.Duration

/** The phases of X2 and X3, in place on one screen. */
internal sealed interface UrgePhase {
    data class Running(val timer: UrgeTimer) : UrgePhase
    data object Ask : UrgePhase
    data class Saved(val outcome: UrgeOutcome?, val month: UrgeMonthSummary) : UrgePhase
}

/**
 * Where the screen is, kept over a rotation or a process restart. After "Saved" the journal has no guide and no open
 * question, so without this a recreated screen would take itself for a new visit and start a new guide.
 */
internal enum class UrgeStep { START, RUNNING, ASK, SAVED }

/** X2, then X3 (SO-2). All of it stays on this phone: no session, answer or feeling is ever sent (PR-2, D7). */
@Composable
internal fun UrgeGuideScreen(context: FeatureContext) {
    PrivateScreen()
    val core = context.core
    val nav = context.nav
    val journal = core.journal
    val scope = rememberCoroutineScope()
    var step by rememberSaveable { mutableStateOf(UrgeStep.START) }
    var outcome by rememberSaveable { mutableStateOf<UrgeOutcome?>(null) }
    var timer by remember { mutableStateOf<UrgeTimer?>(null) }

    LaunchedEffect(step) {
        when (step) {
            // Only on the first visit: a guide is started here and nowhere else.
            UrgeStep.START -> {
                if (!journal.isUrgeOutcomePending && journal.urgeTimer() == null) journal.startUrgeTimer()
                step = if (journal.isUrgeOutcomePending) UrgeStep.ASK else UrgeStep.RUNNING
            }
            UrgeStep.RUNNING -> while (true) {
                // Dropped under us (an old guide at a return to the app): the question, not a frozen clock.
                val running = journal.urgeTimer()
                if (running == null) {
                    step = UrgeStep.ASK
                    break
                }
                timer = running
                kotlinx.coroutines.delay(1_000)
            }
            UrgeStep.ASK, UrgeStep.SAVED -> Unit
        }
    }
    fun finish() = scope.launch {
        step = UrgeStep.ASK
        journal.awaitUrgeOutcome()
    }
    fun save(answer: UrgeOutcome?, feeling: UrgeFeeling?) = scope.launch {
        journal.saveUrge(answer, feeling)
        outcome = answer
        step = UrgeStep.SAVED
    }

    // Back while the guide runs is "Stop": it still asks how it went, like the close button.
    BackHandler(step == UrgeStep.RUNNING) { finish() }
    val phase = when (step) {
        UrgeStep.START -> null
        UrgeStep.RUNNING -> timer?.let { UrgePhase.Running(it) }
        UrgeStep.ASK -> UrgePhase.Ask
        UrgeStep.SAVED -> UrgePhase.Saved(outcome, journal.urgeMonth())
    }
    when (phase) {
        null -> Unit
        is UrgePhase.Running -> LoggoutTheme(darkTheme = true) {
            GuideContent(phase.timer, hasWhy = hasWhy(journal), onStop = ::finish, onWhy = { nav.navigate(MyWhy) })
        }
        UrgePhase.Ask -> AskContent(onAnswer = { answer, feeling -> save(answer, feeling) }, onSkip = { save(null, null) })
        is UrgePhase.Saved -> SavedContent(phase, onDone = nav::closeHelp, onStillStrong = nav::leave)
    }
}

private fun hasWhy(journal: Journal) = journal.now.run { whyNote.isNotBlank() || moduleWhy.isNotEmpty() || whyMedia.isNotEmpty() }

/** One prompt per 2 minutes; they invite noticing and promise nothing (App Review 1.4.1). */
internal fun promptIndex(remaining: Duration): Int {
    val elapsed = Journal.guide.minus(remaining).seconds
    return (elapsed / 120).toInt().coerceIn(0, PROMPTS.size - 1)
}

private val PROMPTS = listOf(
    R.string.help_urges_usually_rise_and_fall_notice_where,
    R.string.help_you_dont_have_to_act_on_it,
    R.string.help_breathe_out_slowly_longer_out_than_in,
    R.string.help_notice_what_the_urge_is_doing_now,
    R.string.help_a_few_minutes_left_keep_breathing_slowly,
)

/** X2-Running, X2-Resumed, X2-Done. Always the dark set. */
@Composable
internal fun GuideContent(timer: UrgeTimer, hasWhy: Boolean, onStop: () -> Unit, onWhy: () -> Unit) {
    val seconds = timer.remaining.seconds
    val isDone = seconds <= 0
    val leave = LeaveAction(stringResource(R.string.help_stop_the_guide), isClose = true, onClick = onStop)
    LoggoutScreen(stringResource(R.string.help_get_through_the_urge_10_min), help = null, leave = leave.takeUnless { isDone }) {
        val minutes = ((seconds + 59) / 60).toInt()
        val spoken = pluralStringResource(R.plurals.help_minutes_left, minutes, minutes)
        CountdownRing(
            minutesAndSeconds(seconds), seconds.toFloat() / Journal.guide.seconds, spoken, diameter = 200.dp,
        )
        // The minutes only: TalkBack hears a change at most once a minute.
        Box(Modifier.size(1.dp).semantics { liveRegion = LiveRegionMode.Polite; contentDescription = spoken })
        if (isDone) {
            Text(stringResource(R.string.help_ten_minutes_are_up), style = LoggoutType.title)
            PrimaryButton(stringResource(R.string.common_continue), onStop)
            return@LoggoutScreen
        }
        if (timer.isResumed) StatusBanner(BannerKind.Info, stringResource(R.string.help_welcome_back_the_timer_kept_going_while))
        val elapsedMillis = (Journal.guide - timer.remaining).toMillis()
        val isIn = BreathingCycle.isBreathingIn(elapsedMillis)
        val cue = stringResource(if (isIn) R.string.help_breathe_in else R.string.help_breathe_out)
        Box(Modifier.semantics(mergeDescendants = true) {}) {
            BreathingRing(isIn, cue, diameter = 140.dp)
        }
        Text(stringResource(PROMPTS[promptIndex(timer.remaining)]), style = LoggoutType.headline)
        if (hasWhy) QuietButton(stringResource(R.string.help_look_at_my_why), onWhy)
        SecondaryButton(stringResource(R.string.help_stop), onStop)
    }
}

/** X3-Ask. Tapping an outcome saves at once, so the optional feeling comes first. */
@Composable
internal fun AskContent(onAnswer: (UrgeOutcome, UrgeFeeling?) -> Unit, onSkip: () -> Unit) {
    var feeling by rememberSaveable { mutableStateOf<UrgeFeeling?>(null) }
    LoggoutScreen(stringResource(R.string.help_did_you_get_through_it), help = null) {
        Text(stringResource(R.string.help_the_urge_now_optional))
        FeelingChoice(feeling) { feeling = if (it == feeling) null else it }
        PrimaryButton(stringResource(R.string.help_yes_i_did), { onAnswer(UrgeOutcome.GOT_THROUGH, feeling) })
        SecondaryButton(stringResource(R.string.help_not_this_time), { onAnswer(UrgeOutcome.NOT_THIS_TIME, feeling) })
        Text(stringResource(R.string.help_only_you_see_this), color = LoggoutTheme.colors.textSecondary)
        QuietButton(stringResource(R.string.common_skip), onSkip)
    }
}

/** X3-Saved. No shame after "Not this time". */
@Composable
internal fun SavedContent(saved: UrgePhase.Saved, onDone: () -> Unit, onStillStrong: () -> Unit) {
    val month = saved.month
    val line = if (month.hasAnswers) {
        pluralStringResource(R.plurals.help_you_got_through_of_urges_this_month, month.answered, month.gotThrough, month.answered)
    } else {
        pluralStringResource(R.plurals.help_saved_you_used_the_guide_times_this, month.sessions, month.sessions)
    }
    LoggoutScreen(stringResource(R.string.common_done), help = null) {
        if (saved.outcome == UrgeOutcome.NOT_THIS_TIME) {
            StatusBanner(BannerKind.Info, stringResource(R.string.help_thats_okay_noticing_it_is_a_start), message = line)
        } else {
            StatusBanner(BannerKind.Success, line)
        }
        PrimaryButton(stringResource(R.string.common_done), onDone)
        SecondaryButton(stringResource(R.string.help_urge_still_strong_get_help), onStillStrong)
    }
}

/** "The urge now": three words, the picked one with a tick as well as the fill (never colour alone). */
@Composable
private fun FeelingChoice(picked: UrgeFeeling?, onPick: (UrgeFeeling) -> Unit) {
    CompactButtonRow {
        for (feeling in UrgeFeeling.entries) {
            val word = stringResource(
                when (feeling) {
                    UrgeFeeling.WEAKER -> R.string.help_weaker
                    UrgeFeeling.SAME -> R.string.help_about_the_same
                    UrgeFeeling.STRONGER -> R.string.help_stronger
                },
            )
            val isPicked = feeling == picked
            CompactButton(
                word,
                { onPick(feeling) },
                Modifier.semantics { selected = isPicked },
                spoken = stringResource(R.string.help_the_urge_now_optional_2, word),
                icon = if (isPicked) R.drawable.ic_check else null,
            )
        }
    }
}
