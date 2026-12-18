package ch.phish.ungoon.features.squad

import android.text.format.DateFormat
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadOverview
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

// The words of the squad screens: plain words for every state, never a raw code (wireframes 2.1).

/** "Alex's squad"; "Squad" while none is loaded (squads have no names, 11 Squads 1). */
@Composable
@ReadOnlyComposable
fun squadTitle(overview: SquadOverview?): String =
    overview?.ownerName?.let { stringResource(R.string.squad_s_squad, it) } ?: stringResource(R.string.common_squad)

@Composable
@ReadOnlyComposable
fun squadErrorText(error: SquadError, zone: ZoneId): String = when (error) {
    SquadError.Offline -> stringResource(R.string.squad_youre_offline_squads_need_a_connection)
    SquadError.NotSignedIn -> stringResource(R.string.squad_sign_in_first)
    SquadError.AlreadyInSquad -> stringResource(R.string.squad_youre_already_in_a_squad_leave_it)
    SquadError.SquadFull -> stringResource(R.string.squad_your_squad_is_full_8_people_counting)
    SquadError.InviteLimit -> stringResource(R.string.squad_your_squad_already_has_3_open_invites)
    SquadError.InvalidCode -> stringResource(R.string.common_that_code_doesnt_work_ask_for_a)
    is SquadError.RateLimited -> stringResource(R.string.common_too_many_tries_try_again_at, time(error.retryAt, zone))
    SquadError.InvalidWeek -> stringResource(R.string.squad_your_phones_date_looks_off_try_again)
    SquadError.CheerLimit -> stringResource(R.string.squad_no_more_cheers_today_try_again_tomorrow)
    SquadError.NotInSquad, SquadError.Server -> stringResource(R.string.common_that_didnt_work_try_again_in_a)
}

@Composable
@ReadOnlyComposable
fun moodName(mood: SquadWeekMood): String = stringResource(
    when (mood) {
        SquadWeekMood.GOOD -> R.string.squad_good
        SquadWeekMood.MIXED -> R.string.squad_mixed
        SquadWeekMood.ROUGH -> R.string.squad_rough
    },
)

/** For TalkBack: "good week". */
@Composable
@ReadOnlyComposable
fun moodSpoken(mood: SquadWeekMood): String = stringResource(
    when (mood) {
        SquadWeekMood.GOOD -> R.string.squad_good_week_2
        SquadWeekMood.MIXED -> R.string.squad_mixed_week_2
        SquadWeekMood.ROUGH -> R.string.squad_rough_week_2
    },
)

@Composable
@ReadOnlyComposable
fun answerTitle(answer: SquadCheckInAnswer): String =
    answer.mood?.let { moodName(it) } ?: stringResource(R.string.squad_just_checking_in)

/** "Good week, button" (wireframes K4). */
@Composable
@ReadOnlyComposable
fun answerSpoken(answer: SquadCheckInAnswer): String = stringResource(
    when (answer) {
        SquadCheckInAnswer.GOOD -> R.string.squad_good_week
        SquadCheckInAnswer.MIXED -> R.string.squad_mixed_week
        SquadCheckInAnswer.ROUGH -> R.string.squad_rough_week
        SquadCheckInAnswer.JUST_CHECKING_IN -> R.string.squad_just_checking_in
    },
)

/** "Alex (owner) · you". */
@Composable
@ReadOnlyComposable
fun rowName(row: MemberRow): String {
    var text = row.member.displayName
    if (row.isOwner) text = stringResource(R.string.squad_x_owner, text)
    if (row.member.isMe) text = stringResource(R.string.squad_x_you, text)
    return text
}

/** "Checked in" / "Good" / "Hidden" / "Not yet", then "· 12 d" or "· —". Null while Forming (SQ-4). */
@Composable
@ReadOnlyComposable
fun rowDetail(row: MemberRow): String? {
    if (!row.showsStats) return null
    val member = row.member
    val state = when {
        member.mood != null -> moodName(member.mood!!)
        row.isMoodHidden -> stringResource(R.string.squad_hidden)
        member.checkedIn == true -> stringResource(R.string.squad_checked_in)
        else -> stringResource(R.string.squad_not_yet)
    }
    val streak = member.overallStreak?.let { stringResource(R.string.common_x_d, it.toString()) } ?: "—"
    return "$state · $streak"
}

/** One TalkBack sentence: "Jo, member, checked in this week, good week, streak 12 days". */
@Composable
@ReadOnlyComposable
fun rowSpoken(row: MemberRow): String {
    val member = row.member
    val parts = mutableListOf(member.displayName)
    parts += stringResource(if (row.isOwner) R.string.squad_owner else R.string.squad_member)
    if (member.isMe) parts += stringResource(R.string.squad_you)
    if (row.showsStats) {
        parts += stringResource(
            if (member.checkedIn == true) R.string.squad_checked_in_this_week else R.string.squad_not_checked_in_yet,
        )
        val mood = member.mood
        if (mood != null) parts += moodSpoken(mood)
        if (row.isMoodHidden) parts += stringResource(R.string.squad_answer_hidden_until_you_check_in)
        val streak = member.overallStreak
        parts += if (streak != null) {
            pluralStringResource(R.plurals.squad_streak_days, streak, streak)
        } else {
            stringResource(R.string.squad_no_streak_shown)
        }
    }
    if (member.needsEncouragement) parts += stringResource(R.string.squad_could_use_some_encouragement_this_week_2)
    return parts.joinToString(", ")
}

@Composable
@ReadOnlyComposable
fun leaveTitle(overview: SquadOverview?): String = when {
    leaveOutcome(overview) != LeaveOutcome.Member -> stringResource(R.string.squad_leave_your_squad)
    overview?.ownerName != null -> stringResource(R.string.squad_leave_s_squad, overview.ownerName!!)
    else -> stringResource(R.string.squad_leave_the_squad_2)
}

@Composable
@ReadOnlyComposable
fun leaveMessage(overview: SquadOverview?): String = when (val outcome = leaveOutcome(overview)) {
    LeaveOutcome.Member -> stringResource(R.string.squad_you_can_rejoin_only_with_a_new)
    LeaveOutcome.Ends -> stringResource(R.string.squad_the_squad_ends)
    is LeaveOutcome.Handover -> outcome.nextOwner?.let { stringResource(R.string.squad_becomes_owner, it) }
        ?: stringResource(R.string.squad_the_member_who_joined_first_becomes_owner)
}

@Composable
@ReadOnlyComposable
private fun currentLocale() = LocalConfiguration.current.locales[0]

/** "14:02" or "2:02 PM", as the phone writes times. */
@Composable
@ReadOnlyComposable
fun time(instant: Instant, zone: ZoneId): String = format(instant, zone, "jm")

/** "Fri 18 Dec 14:02": the expiry of a code. */
@Composable
@ReadOnlyComposable
fun dayTime(instant: Instant, zone: ZoneId): String = format(instant, zone, "EEEdMMMjm")

@Composable
@ReadOnlyComposable
private fun format(instant: Instant, zone: ZoneId, skeleton: String): String {
    val locale = currentLocale()
    val pattern = DateFormat.getBestDateTimePattern(locale, skeleton)
    return DateTimeFormatter.ofPattern(pattern, locale).withZone(zone).format(instant)
}
