package ch.phish.ungoon.core.vectors

import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.rules.ChangePolicy
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.CommitCooldown
import ch.phish.ungoon.core.rules.CommitOpenBlocker
import ch.phish.ungoon.core.rules.CooldownRun
import ch.phish.ungoon.core.rules.DayUsage
import ch.phish.ungoon.core.rules.DecisionContext
import ch.phish.ungoon.core.rules.LockPeriod
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleEditClassifier
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ModuleState
import ch.phish.ungoon.core.rules.PendingChange
import ch.phish.ungoon.core.rules.PendingChanges
import ch.phish.ungoon.core.rules.PendingDropReason
import ch.phish.ungoon.core.rules.RuleOutcome
import ch.phish.ungoon.core.rules.Schedule
import ch.phish.ungoon.core.rules.TimeReference
import ch.phish.ungoon.core.rules.TokenLimit
import ch.phish.ungoon.core.rules.UnlockEngine
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import org.junit.Assert.assertEquals
import java.time.Duration

// Answers for the areas of `VectorRuleAreaTests.swift`: opening, editing, waits, clocks and lock periods.

fun answerUnlock(input: In): JsonElement {
    val context = DecisionContext(input["now"].at, input.calendar, input["partner"].bool)
    val entries = input["modules"].list.map { ModuleState(it["module"].module, it["state"].runtime) }
    val each = entries.map { json(UnlockEngine.decide(it.module, it.runtime, context)) }
    val exempt = entries.map { it.runtime.exemptUntil(context.now) }
    return obj(
        "each" to each,
        "exempt" to exempt.takeIf { times -> times.any { it != null } },
        "winner" to UnlockEngine.decide(entries, context)?.let { shown ->
            val place = entries.indexOfFirst { it.module.id == shown.slot }
            assertEquals("the screen shows the winner's own decision", each[place], json(shown.decision))
            place
        },
    )
}

/** Vectors use Apple's cap of 50 targets per type; Android has none. */
fun answerGate(input: In): JsonElement {
    val from = input["from"].module
    val to = input["from"].applying(input["to"]).module
    val now = input["now"].at
    val calendar = input.calendar
    val hasPartner = input["partner"].bool
    val removed = input.opt("removed")?.int
    val runtime = ModuleRuntime(DayUsage(LOCAL_DAY, from.level, true, commitOpens = input.count("opens")))
    return obj(
        "gate" to json(ChangePolicy.gate(from, to, hasPartner, runtime, now, calendar, removed, TokenLimit.apple)),
        "delete" to ifTrue(input.flag("delete"))
            ?.let { json(ChangePolicy.deleteGate(from, hasPartner, runtime, now, calendar)) },
        "changes" to json(ModuleEditClassifier.classify(from, to, removed)),
        "unpairLeaves" to ChangePolicy.lockdownSlotsLeftByUnpair(listOf(from, to), now).ifEmpty { null },
    )
}

private val LOCAL_DAY = day(2026, 12, 3)

fun answerPending(input: In): JsonElement {
    val now = input["now"].at
    val hasPartner = input["partner"].bool
    var pending = PendingChanges()
    val live = mutableMapOf<ModuleSlot, Module>()
    for (change in input["changes"].list) {
        val base = change["base"]
        pending = pending.submit(PendingChange(base.module, base.applying(change["to"]).module, change["at"].at))
        change.opt("live")?.let { edit -> base.applying(edit).module.let { live[it.id] = it } }
    }
    val slots = pending.bySlot.keys.sorted()
    val result = pending.takeMatured(live, hasPartner, now, isPartnerStateKnown = input["known"].bool)
    return obj(
        "apply" to result.apply.map { it.slot },
        "dropped" to result.dropped.map { (change, reason) ->
            val why = when (reason) {
                PendingDropReason.ModuleMissing -> "missing"
                PendingDropReason.ModuleChanged -> "changed"
                is PendingDropReason.NoLongerValid -> name(reason.error)
            }
            listOf(change.slot, why)
        },
        "waiting" to result.remaining.bySlot.entries.sortedBy { it.key }.map { (slot, it) -> listOf(slot, it.appliesAt) },
        "approved" to slots.map { slot ->
            val current = live[slot] ?: return@map "gone"
            attempt(pending.approve(slot, current, hasPartner, now).outcome) { json(it) }
        },
    )
}

fun answerCooldown(input: In): JsonElement {
    input.opt("index")?.let { return json(CommitCooldown.cooldown(it.int, input["base"].int, input["cap"].int)) }
    var run = CooldownRun(input["step"].int, input["duration"].int, input["start"].at)
    return steps(
        input["ops"].list.map { op ->
            val now = op.list[1].at
            run = when (val name = op.list[0].text) {
                "leave" -> run.leave(now)
                "resume" -> run.resume(now)
                "look" -> run
                else -> throw AssertionError("unknown op $name")
            }
            obj(
                "run" to json(run),
                "elapsed" to run.elapsed(now).toMillis(),
                "left" to run.remainingSeconds(now),
                "finished" to run.isFinished(now),
                "restarts" to run.restartsOnReturn(now),
                "ready" to run.readyAt(now),
            )
        },
    )
}

fun answerTime(input: In): JsonElement {
    var reference = TimeReference()
    return steps(
        input["ops"].list.map { op ->
            val reading = ClockReading(op["wall"].at, op.opt("up")?.let { Duration.ofMillis(it.long) }, op.opt("boot")?.text)
            reference = when (val name = op["op"].text) {
                "observe" -> reference.observe(reading)
                "server" -> reference.recordServerTime(reading.wall, reading.uptime!!, reading.bootId)
                "look" -> reference
                else -> throw AssertionError("unknown op $name")
            }
            obj(
                "trusted" to reference.trustedNow(reading),
                "ahead" to reference.deviceClockOffset(reading).toMillis(),
                "confirm" to reference.needsTimeConfirmation(reading),
                "anchor" to reference.anchor?.let {
                    obj("time" to it.time, "up" to it.uptime.toMillis(), "boot" to it.bootId, "server" to it.isServerTime)
                },
            )
        },
    )
}

fun answerRuntime(input: In): JsonElement {
    val module = input["module"].module
    val start = input["start"].at
    val first = if (input.flag("calendarless")) {
        ModuleRuntime(input.calendar.day(start), module.level, module.isEnabled)
    } else {
        ModuleRuntime(module, start, input.calendar)
    }
    var runtime = first
    val results = input["ops"].list.map { op ->
        val step = RuntimeStep(module, runtime, op, input)
        runtime = step.after
        step.json()
    }
    return obj("begun" to json(first), "steps" to steps(results))
}

/** One operation on a module's day. */
private class RuntimeStep(private val module: Module, private val before: ModuleRuntime, op: In, input: In) {
    private val now = op["at"].at
    private var closed: List<DayUsage> = emptyList()
    private var blockers: List<String>? = null
    private var refusal: JsonElement? = null
    val after: ModuleRuntime = when (val name = op["op"].text) {
        "roll" -> {
            val calendar = if (op.opt("zone") == null) input.calendar else op.calendar
            before.rollOver(module, now, calendar).also { closed = it.closed }.runtime
        }
        "open" -> before.recordNudgeOpen(module, now).let { (state, outcome) ->
            refusal = refusal(outcome)
            state
        }
        "close" -> before.recordNudgeClose()
        "useAll" -> before.useAllNudgeOpens(module)
        "wait" -> before.startCommitCooldown(module, now)
        "leave" -> before.leaveCommitCooldown(now)
        "complete" -> {
            val reason = op["reason"].text
            blockers = before.commitOpenBlockers(reason, now).map { name(it) }
            take(before.completeCommitOpen(module, reason, now))
        }
        "weaken" -> take(before.completeWeakeningCooldown(module, op["reason"].text, now))
        "used" -> before.recordAllowanceUsed(op["minutes"].int)
        "revoked" -> before.noteAuthorizationRevoked()
        "bypass" -> before.noteLockdownBypass()
        "strict" -> before.noteModuleState(module.copy(level = op["level"].level))
        "grant" -> take(before.receiveGrant(op["grant"].grant, module))
        "apply" -> take(before.applyGrant(module, now))
        else -> throw AssertionError("unknown op $name")
    }

    private fun take(outcome: RuleOutcome<ModuleRuntime>): ModuleRuntime {
        refusal = refusal(outcome)
        return outcome.valueOrNull ?: before
    }

    private fun name(blocker: CommitOpenBlocker) = when (blocker) {
        CommitOpenBlocker.WaitNotStarted -> "notStarted"
        is CommitOpenBlocker.WaitRunning -> "running:${blocker.remainingSeconds}"
        is CommitOpenBlocker.ReasonTooShort -> "reason:${blocker.minimum}"
    }

    fun json(): JsonObject = obj(
        "refused" to refusal,
        "blockers" to blockers,
        "state" to json(after),
        "keepsReason" to ifTrue(after.keepsCommitReasonDraft(after.usage.commitOpens, now)),
        "closed" to closed.take(4).map { json(it) }.ifEmpty { null },
        "closedCount" to closed.size.takeIf { it > 0 },
        "closedLast" to closed.lastOrNull()?.let { json(it) },
    )
}

fun answerLock(input: In): JsonElement {
    val calendar = input.calendar
    val start = input["start"].at
    val now = input["now"].at
    val outcome = input.opt("days")?.let { LockPeriod.make(start, it.int, calendar) }
        ?: LockPeriod.make(start, input["end"].at, calendar)
    val extendTo = input.opt("extendTo")?.at
    val made = outcome.valueOrNull ?: return obj("made" to attempt(outcome))
    return obj(
        "made" to made.end,
        // `LockPeriod` checks this when it is made, so there is no implausible one to ask.
        "plausible" to true,
        "new" to attempt(made.validateNew(now, calendar)),
        "extended" to extendTo?.let { to -> attempt(made.extended(to, now, calendar)) { it.end } },
        "locks" to listOf(0L, 125L, -125L).map { made.isActive(made.end.plusMillis(it)) },
    )
}

fun answerDays(input: In): JsonElement {
    val calendar = input.calendar
    val at = input["at"].at
    val plus = input["plus"].int
    val day = calendar.day(at)
    val schedule = input.opt("windows")?.schedule ?: Schedule.Always
    return obj(
        "day" to day,
        "start" to calendar.start(day),
        "next" to day.next(),
        "nextStart" to calendar.start(day.next()),
        "previous" to day.previous(),
        "moved" to day.adding(days = plus),
        "later" to calendar.plusDays(at, plus),
        "weekday" to calendar.weekday(at).number,
        "minute" to calendar.minuteOfDay(at),
        "active" to schedule.isActive(at, calendar),
        "covered" to schedule.weeklyCoverage.cardinality(),
    )
}
