package ch.phish.ungoon.core.vectors

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.help.HelplineFile
import ch.phish.ungoon.core.privacy.HeartbeatPayload
import ch.phish.ungoon.core.privacy.LevelCounts
import ch.phish.ungoon.core.privacy.LevelDrop
import ch.phish.ungoon.core.privacy.ModuleStatePayload
import ch.phish.ungoon.core.privacy.OutboundPayloadKeys
import ch.phish.ungoon.core.privacy.SquadAction
import ch.phish.ungoon.core.privacy.SquadCheckInPayload
import ch.phish.ungoon.core.privacy.SquadCheerPayload
import ch.phish.ungoon.core.privacy.SquadPayloadKeys
import ch.phish.ungoon.core.privacy.SquadStatsPayload
import ch.phish.ungoon.core.privacy.StreakCountPayload
import ch.phish.ungoon.core.privacy.TamperEventKind
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.privacy.UnlockRequestPayload
import ch.phish.ungoon.core.privacy.WeakeningRequestPayload
import ch.phish.ungoon.core.privacy.WireAuthStatus
import ch.phish.ungoon.core.privacy.WireJson
import ch.phish.ungoon.core.privacy.WireModule
import ch.phish.ungoon.core.privacy.WireWebBlockerState
import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.CommitOpenBlocker
import ch.phish.ungoon.core.rules.DayOutcome
import ch.phish.ungoon.core.rules.HistoryDayState
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleEditClassifier
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.PartnerRequestKind
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.core.rules.Weekday
import ch.phish.ungoon.core.rules.trimWhitespaceLikeSwift
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadLimits
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadWeekMood
import kotlinx.serialization.SerializationStrategy
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.JsonElement
import org.junit.Assert.assertEquals

// Payloads, texts and constants. The answer of a payload is the exact JSON text that is sent.

private fun <T> sent(outcome: Outcome<T, *>, serializer: SerializationStrategy<T>): JsonElement =
    attempt(outcome) { WireJson.encode(serializer, it) }

private fun sent(event: TamperEventPayload) = WireJson.encode(TamperEventPayload.serializer(), event)

fun answerPayload(input: In): JsonElement {
    val reason = input.opt("reason")?.code(UnlockPresetReason.entries)
    return when (val make = input["make"].text) {
        "heartbeat" -> heartbeat(input)
        "unlock" -> sent(
            UnlockRequestPayload.make(input["slot"].slot, input["level"].level, input["minutes"].int, reason),
            UnlockRequestPayload.serializer(),
        )
        "state" -> json(
            WireJson.encode(
                ListSerializer(ModuleStatePayload.serializer()),
                ModuleStatePayload.list(input["modules"].list.map { it.module }, input["at"].at),
            ),
        )
        "streak" -> sent(
            StreakCountPayload.make(user(12), input["slot"].slot, input.summary, input["day"].day),
            StreakCountPayload.serializer(),
        )
        "squadStats" ->
            sent(SquadStatsPayload.make(input.summary, input["day"].day), SquadStatsPayload.serializer())
        "report" -> sent(
            TamperEventPayload.weakening(
                kind = input["kind"].code(TamperEventKind.entries),
                change = input["change"].code(WeakeningReason.entries),
                slot = input["slot"].slot,
                at = input["at"].at,
                levels = input.opt("levels")?.list?.let { (from, to) -> LevelDrop(from.level, to.level) },
                effectiveAt = input.opt("effective")?.at,
            ),
            TamperEventPayload.serializer(),
        )
        "mismatch" -> sent(
            TamperEventPayload.selfcheckMismatch(input["count"].int, input["at"].at),
            TamperEventPayload.serializer(),
        )
        "revoked" -> json(sent(TamperEventPayload.authRevoked(input["at"].at)))
        "webBlockerOff" -> json(sent(TamperEventPayload.webBlockerOff(input["at"].at)))
        "weakening" -> sent(
            WeakeningRequestPayload.make(
                input["slot"].slot, input["level"].level, input["change"].code(WeakeningReason.entries),
                input.opt("to")?.level, reason,
            ),
            WeakeningRequestPayload.serializer(),
        )
        "weakened" -> weakened(input)
        "checkIn" -> sent(
            SquadCheckInPayload.make(
                SquadCheckInAnswer.entries.single { it.camelName == input["answer"].text }, input["shares"].bool,
                input["now"].at, input.zone,
            ),
            SquadCheckInPayload.serializer(),
        )
        "checkInWeek" -> sent(
            SquadCheckInPayload.make(input["week"].day, input["mood"].code(SquadWeekMood.entries), input["now"].at),
            SquadCheckInPayload.serializer(),
        )
        "cheer" -> sent(
            SquadCheerPayload.make(recipient = user(input["to"].int), sender = user(input["from"].int)),
            SquadCheerPayload.serializer(),
        )
        else -> throw AssertionError("unknown payload $make")
    }
}

/** Android says which platform it is; apart from that one field the bytes must be the same. */
private fun heartbeat(input: In): JsonElement {
    val (nudge, commit, lockdown) = input["enabled"].list.map { it.int }
    val payload = HeartbeatPayload.make(
        deviceId = user(11),
        sentAt = input["at"].at,
        authStatus = input["auth"].code(WireAuthStatus.entries),
        shieldsExpected = input["expected"].int,
        shieldsApplied = input["applied"].int,
        enabled = LevelCounts(nudge, commit, lockdown),
        appVersion = input["version"].text,
        webBlockerState = input.opt("web")?.code(WireWebBlockerState.entries),
    )
    return attempt(payload) {
        val text = WireJson.encode(HeartbeatPayload.serializer(), it)
        val platform = """"platform":"android","""
        assertEquals("one platform in $text", 2, text.split(platform).size)
        text.replace(platform, "")
    }
}

private fun weakened(input: In): JsonElement {
    val from = input["from"].module
    val to = input["from"].applying(input["to"]).module
    val changes = ModuleEditClassifier.classify(from, to)
    val report = TamperEventPayload.weakening(TamperEventKind.MODULE_WEAKENED, from, to, changes, input["at"].at)
    return obj(
        "report" to report?.let(::sent),
        "request" to sent(WeakeningRequestPayload.make(from, to, changes), WeakeningRequestPayload.serializer()),
    )
}

fun answerText(input: In): JsonElement {
    input.opt("codepoints")?.int?.let { last ->
        val cut = (0..last).filter { !Character.isSurrogate(it.toChar()) }
            .filter { it.toChar().toString().trimWhitespaceLikeSwift().isEmpty() }
        return json(cut)
    }
    val text = input["text"].text
    val blockers = ModuleRuntime(day(2026, 12, 3), Level.COMMIT).commitOpenBlockers(text, TS.now)
    return obj(
        "reason" to blockers.none { it is CommitOpenBlocker.ReasonTooShort },
        "label" to attempt(Module(ModuleSlot.CUSTOM_1, customLabel = text).validate()),
    )
}

fun answerConstants(input: In): JsonElement = when (val name = input.text) {
    "codes" -> codes()
    "numbers" -> obj(*(ruleNumbers() + otherNumbers()).toTypedArray())
    "defaults" -> json(
        ModuleSlot.entries.map { json(Module(it)) },
    )
    "keys" -> {
        assertEquals("Android's own field", true, "platform" in OutboundPayloadKeys.allowlist)
        obj(
            "allowed" to (OutboundPayloadKeys.allowlist - "platform").sorted(),
            "squad" to SquadPayloadKeys.allowlist.sorted(),
        )
    }
    else -> throw AssertionError("unknown constants $name")
}

private fun codes(): JsonElement {
    fun sorted(codes: List<Coded>) = codes.map { it.code }.sorted()
    fun names(cases: List<Enum<*>>) = cases.map { it.camelName }.sorted()
    return obj(
        "levels" to Level.entries.sorted(),
        "slots" to ModuleSlot.entries,
        "kinds" to ModuleKind.entries,
        "slotKinds" to ModuleSlot.entries.map { it.kind },
        "slotNumbers" to ModuleSlot.entries.map { WireModule(it).number },
        "changes" to WeakeningReason.entries,
        "reasons" to sorted(UnlockPresetReason.entries),
        "requestStatus" to sorted(UnlockRequestStatus.entries),
        "requestKinds" to sorted(PartnerRequestKind.entries),
        "outcomes" to sorted(DayOutcome.entries),
        "historyStates" to names(HistoryDayState.entries),
        "auth" to sorted(WireAuthStatus.entries),
        "webBlocker" to sorted(WireWebBlockerState.entries),
        "reports" to sorted(TamperEventKind.entries),
        "squadActions" to sorted(SquadAction.entries),
        "squadMoods" to sorted(SquadWeekMood.entries),
        "squadAnswers" to names(SquadCheckInAnswer.entries),
        "squadPhases" to sorted(SquadPhase.entries),
        "squadRoles" to sorted(SquadRole.entries),
        "weekdays" to Weekday.entries.map { it.number },
    )
}

private fun ruleNumbers(): List<Pair<String, Any?>> = with(RuleConstants) {
    listOf(
        "maxCustomModules" to MAX_CUSTOM_MODULES,
        "customLabelLength" to customLabelLength,
        "nudgePauseDefault" to NUDGE_PAUSE_DEFAULT_SECONDS,
        "nudgePauseRange" to nudgePauseRange,
        "nudgeSessionMinutes" to NUDGE_SESSION_MINUTES,
        "openCapDefault" to NUDGE_OPEN_CAP_DEFAULT,
        "openCapRange" to nudgeOpenCapRange,
        "cooldownBase" to COMMIT_COOLDOWN_BASE_SECONDS,
        "cooldownCap" to COMMIT_COOLDOWN_CAP_SECONDS,
        "cooldownGrowth" to COMMIT_COOLDOWN_GROWTH,
        "cooldownBaseRange" to commitCooldownBaseRange,
        "cooldownCapRange" to commitCooldownCapRange,
        "cooldownResume" to commitCooldownResumeWindow.seconds,
        "reasonMinimum" to COMMIT_REASON_MINIMUM_CHARACTERS,
        "extensionMinutes" to COMMIT_EXTENSION_MINUTES,
        "commitSessionMax" to COMMIT_SESSION_MAX_MINUTES,
        "allowanceRange" to allowanceRangeMinutes,
        "allowanceStep" to ALLOWANCE_STEP_MINUTES,
        "allowanceDefault" to ALLOWANCE_DEFAULT_MINUTES,
        "allowanceWarning" to ALLOWANCE_WARNING_MINUTES,
        "lockMinDays" to LOCK_PERIOD_MINIMUM_DAYS,
        "lockMaxDays" to LOCK_PERIOD_MAXIMUM_DAYS,
        "lockSanityDays" to LOCK_PERIOD_SANITY_MAXIMUM_DAYS,
        "lockPresets" to lockPeriodPresetDays,
        "lockStartTolerance" to lockPeriodStartTolerance.seconds,
        "weakeningDelay" to lockdownWeakeningDelay.seconds,
        "minimumDay" to minimumLocalDay.seconds,
        "maxSkippedDays" to MAX_SKIPPED_DAYS_FILLED,
        "maxWindows" to MAX_SCHEDULE_WINDOWS,
        "unlockMinutes" to unlockDurationsMinutes,
        "unlockDefault" to UNLOCK_DEFAULT_MINUTES,
        "approvalSkew" to unlockApprovalMaxSkew.seconds,
        "requestExpiry" to unlockRequestExpiry.seconds,
        "applyWindow" to unlockApprovalApplyWindow.seconds,
        "requestsPerDay" to UNLOCK_REQUESTS_PER_DAY,
        "requestWindow" to unlockRequestWindow.seconds,
        "requestGap" to unlockRequestMinimumGap.seconds,
        "heartbeatHours" to HEARTBEAT_THRESHOLD_HOURS,
        "checkInReminderHours" to CHECK_IN_REMINDER_OFFSET_HOURS,
        "backgroundHeartbeatHours" to BACKGROUND_HEARTBEAT_EARLIEST_HOURS,
        "historyDays" to STREAK_HISTORY_DAYS,
        "ownSites" to CUSTOM_DOMAIN_CAP,
    )
}

private fun otherNumbers(): List<Pair<String, Any?>> = with(SquadLimits) {
    listOf(
        "helplineMaxAge" to HelplineFile.MAX_AGE_DAYS,
        "helplineVersion" to HelplineFile.SUPPORTED_VERSION,
        "squadMin" to MIN_ACTIVE_MEMBERS,
        "squadMax" to MAX_MEMBERS,
        "squadInvites" to MAX_OPEN_INVITES,
        "squadInviteLife" to inviteLifetime.seconds,
        "cheersPair" to CHEERS_PER_PAIR_PER_DAY,
        "cheersSquad" to CHEERS_PER_SQUAD_PER_DAY,
        "squadStaleDays" to STATS_STALE_AFTER_DAYS,
        "rejoinDays" to REJOIN_BAR_DAYS,
        "checkInKeepDays" to CHECK_IN_RETENTION_DAYS,
        "squadStreakMax" to MAX_STREAK_WEEKS,
        "overallStreak" to overallStreakRange,
        "squadReminderHour" to REMINDER_HOUR,
        "squadRemindersAhead" to REMINDERS_AHEAD,
    )
}
