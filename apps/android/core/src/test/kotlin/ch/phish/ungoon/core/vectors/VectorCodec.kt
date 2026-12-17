package ch.phish.ungoon.core.vectors

import ch.phish.ungoon.core.rules.ChangeClassification
import ch.phish.ungoon.core.rules.ChangeGate
import ch.phish.ungoon.core.rules.CommitSettings
import ch.phish.ungoon.core.rules.CooldownRun
import ch.phish.ungoon.core.rules.DayDetail
import ch.phish.ungoon.core.rules.DayOutcome
import ch.phish.ungoon.core.rules.DayUsage
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LockPeriod
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.NudgeSettings
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.PartnerRequestKind
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.Schedule
import ch.phish.ungoon.core.rules.ScheduleWindow
import ch.phish.ungoon.core.rules.ShieldTargetSet
import ch.phish.ungoon.core.rules.SnapshotJson
import ch.phish.ungoon.core.rules.StreakDay
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.TargetCounts
import ch.phish.ungoon.core.rules.TokenType
import ch.phish.ungoon.core.rules.UnlockDecision
import ch.phish.ungoon.core.rules.UnlockGrant
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.core.rules.UnlockRequestRecord
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.rules.WebFilterSetting
import ch.phish.ungoon.core.rules.Weekday
import ch.phish.ungoon.core.squads.SquadRefusal
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import java.time.Duration

// How rule types look in the shared vectors, the twin of `VectorCodecTests.swift`.

val In.slot: ModuleSlot get() = code(ModuleSlot.entries)
val In.level: Level get() = code(Level.entries)
val In.kinds: Set<ModuleKind> get() = list.mapTo(mutableSetOf()) { it.code(ModuleKind.entries) }

/** `[start, end]`, read like a stored period. */
val In.lock: LockPeriod
    get() = list.let { (start, end) ->
        SnapshotJson.decodeFromString(LockPeriod.serializer(), """{"start":"${start.at}","end":"${end.at}"}""")
    }

val In.schedule: Schedule
    get() = Schedule.Windows(
        list.map { window ->
            ScheduleWindow(
                weekdays = window["days"].list.mapTo(mutableSetOf()) { Weekday.entries[it.int - 1] },
                startMinute = window["from"].int,
                endMinute = window["to"].int,
            )
        },
    )

/** `[tag, apps, categories, sites]`; left out: `[1, 3, 1, 0]`. Tag 0 is an empty selection. */
private val In.targets: ShieldTargetSet
    get() {
        val (tag, apps, categories, sites) = list.map { it.int }
        val counts = TargetCounts(apps, categories, sites)
        return if (tag == 0) ShieldTargetSet.empty else ShieldTargetSet(setOf("com.example.t$tag"), counts)
    }
private val usualTargets = ShieldTargetSet(setOf("com.example.t1"), TargetCounts(3, 1, 0))

val In.module: Module
    get() {
        val slot = this["slot"].slot
        val web = opt("web")
        return Module(
            id = slot,
            isEnabled = opt("on")?.bool ?: true,
            level = opt("level")?.level ?: slot.kind.defaultLevel,
            schedule = opt("windows")?.schedule ?: Schedule.Always,
            targets = opt("targets")?.targets ?: usualTargets,
            webFilter = WebFilterSetting(
                adultFilter = web?.flag("adult") ?: false,
                gamblingList = web?.flag("gambling") ?: false,
                customDomains = web?.opt("own")?.list.orEmpty().mapTo(mutableSetOf()) { it.text },
            ),
            nudge = opt("nudge")?.let { NudgeSettings(it["pause"].int, it["cap"].int) } ?: NudgeSettings(),
            commit = opt("commit")?.let { CommitSettings(it["allowance"].int, it["base"].int, it["cap"].int) }
                ?: CommitSettings(),
            lockPeriod = opt("lock")?.lock,
            customLabel = opt("label")?.text,
        )
    }

val In.usage: DayUsage
    get() = DayUsage(
        day = this["day"].day,
        strictestLevel = this["strictest"].level,
        wasEnabled = opt("on")?.bool ?: true,
        nudgeOpens = count("nudgeOpens"),
        nudgeCloses = count("nudgeCloses"),
        nudgeCapReached = flag("capReached"),
        commitOpens = count("commitOpens"),
        allowanceUsedMinutes = count("allowanceUsed"),
        commitExtensions = count("extensions"),
        lockdownBypasses = count("bypasses"),
        approvedUnlocks = count("approved"),
        authorizationRevoked = flag("revoked"),
    )

val In.grant: UnlockGrant
    get() {
        val applied = opt("applied")?.let { ""","appliedAt":"${it.at}"""" }.orEmpty()
        val fields = """"slot":"${this["slot"].slot.code}","approvedAt":"${this["approved"].at}""""
        return SnapshotJson.decodeFromString(
            UnlockGrant.serializer(),
            """{$fields,"minutes":${this["minutes"].int}$applied}""",
        )
    }

val In.runtime: ModuleRuntime
    get() = ModuleRuntime(
        usage = usage,
        sessionUntil = opt("session")?.at,
        cooldown = opt("wait")?.let { run ->
            CooldownRun(
                step = run["step"].int,
                duration = run["duration"].int,
                elapsedBeforeSegment = Duration.ofMillis(run.count("waited").toLong()),
                runningSince = run.opt("since")?.at,
                leftAt = run.opt("left")?.at,
            )
        },
        grant = opt("grant")?.grant,
        dayEndsAt = opt("dayEnds")?.at,
    )

/** `[slot, sent, status, kind]` */
val In.record: UnlockRequestRecord
    get() = list.let { (slot, sent, status, kind) ->
        UnlockRequestRecord(
            slot.slot, 15, sent.at, status.code(UnlockRequestStatus.entries), kind.code(PartnerRequestKind.entries),
        )
    }

val In.summary: StreakSummary get() = StreakSummary(this["current"].int, this["best"].int)

/** `[day, outcome, detail?]` */
val In.streakDay: StreakDay
    get() = StreakDay(
        day = list[0].day,
        outcome = list[1].code(DayOutcome.entries),
        detail = list.getOrNull(2)?.let { DayDetail(it.count("extensions"), it.count("approved"), it.flag("off")) },
    )

private fun nonZero(value: Int) = value.takeIf { it != 0 }
fun ifTrue(value: Boolean) = value.takeIf { it }

fun json(module: Module): JsonObject {
    val counts = module.targets.counts
    val tag = module.targets.packages.singleOrNull()?.removePrefix("com.example.t")?.toInt() ?: 0
    val targets = listOf(tag, counts.applications, counts.categories, counts.webDomains)
    val web = module.webFilter
    return obj(
        "slot" to module.id,
        "on" to module.isEnabled.takeIf { !it },
        "level" to module.level,
        "windows" to (module.schedule as? Schedule.Windows)?.windows?.map { window ->
            obj(
                "days" to window.weekdays.sorted().map { it.number },
                "from" to window.startMinute,
                "to" to window.endMinute,
            )
        },
        "targets" to targets.takeIf { it != listOf(1, 3, 1, 0) },
        "web" to obj(
            "adult" to ifTrue(web.adultFilter),
            "gambling" to ifTrue(web.gamblingList),
            "own" to web.customDomains.sorted().ifEmpty { null },
        ).takeIf { it.isNotEmpty() },
        "nudge" to module.nudge.takeIf { it != NudgeSettings() }
            ?.let { obj("pause" to it.pauseSeconds, "cap" to it.openCap) },
        "commit" to module.commit.takeIf { it != CommitSettings() }?.let {
            obj("allowance" to it.allowanceMinutes, "base" to it.cooldownBaseSeconds, "cap" to it.cooldownCapSeconds)
        },
        "lock" to module.lockPeriod?.let { listOf(it.start, it.end) },
        "label" to module.customLabel,
    )
}

fun json(usage: DayUsage): JsonObject = obj(
    "day" to usage.day,
    "strictest" to usage.strictestLevel,
    "on" to usage.wasEnabled.takeIf { !it },
    "nudgeOpens" to nonZero(usage.nudgeOpens),
    "nudgeCloses" to nonZero(usage.nudgeCloses),
    "capReached" to ifTrue(usage.nudgeCapReached),
    "commitOpens" to nonZero(usage.commitOpens),
    "allowanceUsed" to nonZero(usage.allowanceUsedMinutes),
    "extensions" to nonZero(usage.commitExtensions),
    "bypasses" to nonZero(usage.lockdownBypasses),
    "approved" to nonZero(usage.approvedUnlocks),
    "revoked" to ifTrue(usage.authorizationRevoked),
)

fun json(run: CooldownRun): JsonObject = obj(
    "step" to run.step,
    "duration" to run.duration,
    "waited" to nonZero(run.elapsedBeforeSegment.toMillis().toInt()),
    "since" to run.runningSince,
    "left" to run.leftAt,
)

fun json(runtime: ModuleRuntime): JsonObject = JsonObject(
    json(runtime.usage) + obj(
        "session" to runtime.sessionUntil,
        "dayEnds" to runtime.dayEndsAt,
        "wait" to runtime.cooldown?.let(::json),
        "grant" to runtime.grant?.let {
            obj("slot" to it.slot, "approved" to it.approvedAt, "minutes" to it.minutes, "applied" to it.appliedAt)
        },
    ),
)

fun json(summary: StreakSummary): JsonObject = obj("current" to summary.current, "best" to summary.best)

fun json(day: StreakDay): JsonArray {
    val detail = day.detail?.let {
        obj(
            "extensions" to nonZero(it.extensions),
            "approved" to nonZero(it.approvedUnlocks),
            "off" to ifTrue(it.protectionOff),
        )
    }
    return JsonArray(listOfNotNull(json(day.day), json(day.outcome), detail))
}

fun json(changes: ChangeClassification): JsonObject =
    obj("weaker" to changes.weakenings.ifEmpty { null }, "stricter" to ifTrue(changes.strengthens))

fun json(decision: UnlockDecision): JsonObject {
    val fields = when (decision) {
        is UnlockDecision.Open ->
            obj("is" to "open", "until" to decision.until, "reason" to decision.reason.camelName)
        is UnlockDecision.Pause ->
            obj("is" to "pause", "seconds" to decision.seconds, "opensLeft" to decision.opensRemaining)
        is UnlockDecision.DailyLimitReached -> obj("is" to "dailyLimit")
        is UnlockDecision.Cooldown -> obj(
            "is" to "wait",
            "seconds" to decision.remainingSeconds,
            "step" to decision.step,
            "allowance" to decision.allowanceRemainingMinutes,
        )
        is UnlockDecision.ReasonRequired -> obj(
            "is" to "reason",
            "minimum" to decision.minimumCharacters,
            "allowance" to decision.allowanceRemainingMinutes,
        )
        is UnlockDecision.LockedRequestPartner -> obj("is" to "askPartner", "until" to decision.lockedUntil)
        is UnlockDecision.LockedNoPartner -> obj("is" to "locked", "until" to decision.lockedUntil)
    }
    return JsonObject(fields + obj("canAsk" to ifTrue(decision.canRequestPartner)))
}

fun json(gate: ChangeGate): JsonObject = when (gate) {
    ChangeGate.ApplyNow -> obj("is" to "applyNow")
    is ChangeGate.NudgePause -> obj("is" to "pause", "seconds" to gate.seconds)
    is ChangeGate.CommitWait ->
        obj("is" to "wait", "seconds" to gate.seconds, "minimum" to gate.reasonMinimumCharacters)
    is ChangeGate.PartnerApprovalOrDelay -> obj("is" to "askOrDelay", "until" to gate.delayUntil)
    is ChangeGate.DelayOnly -> obj("is" to "delay", "until" to gate.delayUntil)
    is ChangeGate.Rejected -> obj("is" to "rejected", "error" to name(gate.error))
}

fun json(phase: UnlockRequestPhase): JsonObject {
    val fields = when (phase) {
        is UnlockRequestPhase.Waiting -> obj("at" to phase.expiresAt)
        is UnlockRequestPhase.Approved -> obj("minutes" to phase.minutes, "at" to phase.applyBy)
        is UnlockRequestPhase.Active -> obj("minutes" to phase.minutes, "at" to phase.until)
        is UnlockRequestPhase.Ended -> obj("at" to phase.at)
        is UnlockRequestPhase.ApprovalStale -> obj("at" to phase.approvedAt)
        UnlockRequestPhase.Denied, UnlockRequestPhase.NoAnswer, UnlockRequestPhase.Withdrawn -> obj()
    }
    val over = if (phase.isFinished) "yes" else if (phase.isInFlight) "inFlight" else "no"
    return JsonObject(fields + obj("is" to phase.stateId, "over" to over))
}

/** The Swift case name; a value the error carries follows after a colon. */
fun name(error: RuleError): String {
    val detail = when (error) {
        is RuleError.LockPeriodActive -> ":${error.until.toEpochMilli()}"
        is RuleError.TokenLimitExceeded -> TokenType.entries.joinToString(",", ":") { "${error.excess[it] ?: 0}" }
        is RuleError.CooldownNotFinished -> ":${error.remainingSeconds}"
        is RuleError.ReasonTooShort -> ":${error.minimum}"
        is RuleError.UnlockRequestTooSoon -> ":${error.retryAt.toEpochMilli()}"
        else -> ""
    }
    return error::class.simpleName!!.replaceFirstChar(Char::lowercase) + detail
}

/** The value of an answer, or `{"error": …}`. */
fun <T> attempt(outcome: Outcome<T, *>, value: (T) -> Any? = { "ok" }): JsonElement = when (outcome) {
    is Outcome.Success -> json(value(outcome.value))
    is Outcome.Refused -> obj(
        "error" to when (val error = outcome.error) {
            is RuleError -> name(error)
            is SquadRefusal -> error.camelName
            else -> throw AssertionError("unknown error $error")
        },
    )
}

fun refusal(outcome: Outcome<*, RuleError>): JsonElement? = outcome.errorOrNull?.let { json(name(it)) }

fun orNull(value: Any?): JsonElement = value?.let(::json) ?: JsonNull
