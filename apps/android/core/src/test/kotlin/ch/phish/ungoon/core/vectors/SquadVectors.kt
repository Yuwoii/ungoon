package ch.phish.ungoon.core.vectors

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadCheerRecord
import ch.phish.ungoon.core.squads.SquadInviteStatus
import ch.phish.ungoon.core.squads.SquadMember
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadRules
import ch.phish.ungoon.core.squads.SquadStreak
import ch.phish.ungoon.core.squads.SquadStreakRules
import ch.phish.ungoon.core.squads.SquadWeek
import ch.phish.ungoon.core.squads.SquadWeekCheckIn
import ch.phish.ungoon.core.rules.StreakSummary
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

fun answerSquadWeek(input: In): JsonElement {
    val now = input["now"].at
    val zone = input.zone
    val week = SquadWeek.start(now, zone)
    val previous = SquadWeek.previous(week)
    val answered = input["answered"].list.mapTo(mutableSetOf()) { it.day }
    val resends = listOf(week to null, week to week, previous to null, null to null, week to previous)
    return obj(
        "today" to SquadWeek.localDay(now, zone),
        "week" to week,
        "server" to SquadWeek.serverWeekStart(now),
        "accepted" to SquadWeek.serverAcceptedWeekStarts(now).sorted(),
        "ok" to listOf(-14, -7, -1, 0, 7).map { SquadWeek.isAcceptedByServer(week.adding(days = it), now) },
        "reminders" to SquadRules.reminderDays(answered, now, zone),
        "canChange" to listOf(week, previous).map { SquadRules.canChangeAnswer(it, now, zone) },
        "resend" to resends.map { (answer, sent) -> SquadRules.shouldResendAfterOptIn(answer, sent, now, zone) },
        "oldestKept" to SquadRules.oldestRetainedWeek(week),
    )
}

fun answerSquadRules(input: In): JsonElement = when (val ask = input["ask"].text) {
    "day" -> input["day"].day.let {
        obj(
            "number" to it.dayNumber,
            "valid" to it.isValidDate,
            "moved" to it.adding(days = input["plus"].int),
            "weekday" to it.isoWeekday,
            "week" to it.isoWeekStart,
            "isStart" to SquadWeek.isWeekStart(it),
        )
    }
    "phase" -> input["members"].int.let {
        obj("phase" to SquadRules.phase(it), "needed" to SquadRules.membersNeededToActivate(it))
    }
    "invite" -> {
        val now = input["now"].at
        val invites = input["invites"].list.map { SquadInviteStatus(it["expires"].at, it.opt("used")?.at) }
        obj(
            "check" to attempt(SquadRules.canCreateInvite(input["members"].int, invites, now)),
            "expires" to SquadRules.inviteExpiry(now),
        )
    }
    "rejoin" -> json(SquadRules.isRejoinBarred(input["removed"].day, input["today"].day))
    "join" -> input["inSquad"].bool.let {
        json(listOf(attempt(SquadRules.canStartJoin(it)), attempt(SquadRules.canCreateSquad(it))))
    }
    "leave" -> {
        val members = input["members"].list.map {
            val role = if (it["owner"].bool) SquadRole.OWNER else SquadRole.MEMBER
            SquadMember(user(it["user"].int), role, it["joined"].at, day(2026, 11, 30))
        }
        val actor = user(input["actor"].int)
        obj(
            "next" to SquadRules.ownerAfterLeave(members, actor)?.toString(),
            "remove" to attempt(SquadRules.canRemove(user(input["target"].int), actor, members)),
        )
    }
    "cheer" -> attempt(
        SquadRules.canCheer(
            sender = user(input["from"].int),
            recipient = user(input["to"].int),
            members = input["members"].list.mapTo(mutableSetOf()) { user(it.int) },
            sentToday = input["cheers"].list.map { it.list }
                .map { (from, to, day) -> SquadCheerRecord(user(from.int), user(to.int), day.day) },
            today = input["today"].day,
        ),
    )
    "mood" -> answerMood(input)
    "overall" -> {
        val overall = SquadRules.overallStreak(
            input["streaks"].list.map { it.list }.map { (current, best) -> StreakSummary(current.int, best.int) },
        )
        val phase = if (input["active"].bool) SquadPhase.ACTIVE else SquadPhase.FORMING
        obj(
            "overall" to json(overall),
            "shown" to SquadRules.displayedOverall(
                overall.current, input.opt("asOf")?.day, input["shares"].bool, phase, input["today"].day,
            ),
        )
    }
    else -> throw AssertionError("unknown question $ask")
}

private fun answerMood(input: In): JsonObject {
    val shares = input["shares"].bool
    val isPushed = input["pushed"].bool
    val answer = SquadCheckInAnswer.entries.single { it.camelName == input["answer"].text }
    val stored = SquadRules.storedMood(answer, shares)
    val week = day(2026, 12, 7)
    fun checkIn(days: Int) = SquadWeekCheckIn(week.adding(days = days), stored, isPushed)
    val viewers = listOf(true to true, true to false, false to true, false to false)
    return obj(
        "stored" to orNull(stored),
        "push" to SquadRules.roughSignalDue(checkIn(0), shares),
        "visible" to viewers.map { (isMe, hasAnswered) -> SquadRules.visibleMood(stored, isMe, hasAnswered) },
        "encourage" to viewers.map { (isMe, hasAnswered) ->
            SquadRules.showsNeedsEncouragement(stored, shares, isMe, hasAnswered)
        },
        "optOut" to SquadRules.applyOptOut(listOf(0, -7, -14, 7).map(::checkIn), week).map { it.mood },
    )
}

fun answerSquadStreak(input: In): JsonElement {
    var streak = SquadStreak.of(input["streak"].int, input["best"].int, input.opt("last")?.day)
    return steps(
        input["ops"].list.map { op ->
            val parts = op.list
            val week = parts[1].day
            var own = obj()
            when (val name = parts[0].text) {
                "complete" -> streak.recordComplete(week).let {
                    own = obj("new" to it?.streakWeeks)
                    streak = it ?: streak
                }
                "resume" -> streak = streak.resumeAfterForming(week)
                "week" -> {
                    val members = parts[2].list.mapIndexed { index, weeks ->
                        SquadMember(user(index + 1), SquadRole.MEMBER, TS.now, week.adding(days = 7 * weeks.int))
                    }
                    val checkedIn = parts[3].list.mapTo(mutableSetOf()) { user(it.int) }
                    val next = SquadStreakRules.evaluate(streak, week, members, checkedIn)
                    own = obj(
                        "required" to SquadStreakRules.requiredMembers(week, members).size,
                        "complete" to SquadStreakRules.isComplete(week, members, checkedIn),
                        "new" to next?.streakWeeks,
                    )
                    streak = next ?: streak
                }
                else -> throw AssertionError("unknown op $name")
            }
            JsonObject(
                own + obj(
                    "weeks" to streak.streakWeeks,
                    "best" to streak.bestStreakWeeks,
                    "last" to streak.lastCompleteWeek,
                    "shown" to (0..2).map { streak.displayed(week.adding(days = 7 * it), SquadPhase.ACTIVE) },
                ),
            )
        },
    )
}
