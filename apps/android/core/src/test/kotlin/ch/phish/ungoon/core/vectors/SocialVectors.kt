package ch.phish.ungoon.core.vectors

import ch.phish.ungoon.core.help.Helpline
import ch.phish.ungoon.core.help.HelplineContext
import ch.phish.ungoon.core.help.HelplineFile
import ch.phish.ungoon.core.help.LocalizedText
import ch.phish.ungoon.core.privacy.PartnerKindConsent
import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.privacy.StreakCountSnapshot
import ch.phish.ungoon.core.rules.HistoryDay
import ch.phish.ungoon.core.rules.HistoryDayState
import ch.phish.ungoon.core.rules.HistoryTally
import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.PartnerRequestKind
import ch.phish.ungoon.core.rules.StreakCalculator
import ch.phish.ungoon.core.rules.StreakDay
import ch.phish.ungoon.core.rules.StreakHistoryBuilder
import ch.phish.ungoon.core.rules.UnlockRequestLimit
import ch.phish.ungoon.core.rules.UnlockRequestPolicy
import ch.phish.ungoon.core.rules.UnlockRequestRecord
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.rules.Weekday
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.core.value
import ch.phish.ungoon.data.partner.InviteCode
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import java.util.UUID

// Answers for the areas of `VectorSocialAreaTests.swift`, except squads and payloads.

/** People in the vectors are small numbers. */
fun user(number: Int): UUID = UUID.fromString("0000abcd-0000-4000-8000-00000000000" + number.toString(16))

private fun json(limit: UnlockRequestLimit): JsonObject = when (limit) {
    is UnlockRequestLimit.TooSoon -> obj("is" to "tooSoon", "at" to limit.retryAt)
    is UnlockRequestLimit.DailyLimit -> obj("is" to "dailyLimit", "at" to limit.retryAt)
}

fun answerRequests(input: In): JsonElement {
    val now = input["now"].at
    val minutes = input["minutes"].int
    val kind = input.opt("kind")?.code(PartnerRequestKind.entries) ?: PartnerRequestKind.UNLOCK
    val history = input["history"].list.map { it.record }
    val new = UnlockRequestRecord(input["slot"].slot, minutes, now, kind = kind)
    val replaced = UnlockRequestPolicy.replacing(history, new, now)
    val counts = UnlockRequestPolicy.counts(history, input["lastDays"].int, now)
    fun places(isFound: (Int) -> Boolean) = history.indices.filter(isFound).ifEmpty { null }
    return obj(
        "check" to attempt(UnlockRequestPolicy.validate(minutes, input["partner"].bool, history, now, kind)),
        "limit" to UnlockRequestPolicy.limit(history, now, kind)?.let(::json),
        "serverLimit" to input.opt("server")?.let { json(UnlockRequestPolicy.limit(history, now, it.at, kind)) },
        "expired" to places {
            history[it].status != UnlockRequestStatus.EXPIRED &&
                history[it].effectiveStatus(now) == UnlockRequestStatus.EXPIRED
        },
        "withdrawn" to places {
            history[it].status != replaced[it].status && replaced[it].status == UnlockRequestStatus.CANCELLED
        },
        "added" to (replaced.size == history.size + 1 && replaced.last() == new),
        "counts" to JsonObject(
            counts.entries.associate { (slot, it) -> slot.code to json(listOf(it.requests, it.approvals, it.denials)) },
        ),
    )
}

fun answerPhase(input: In): JsonElement {
    fun make(fields: In, id: Int) = OutgoingUnlockRequest(
        id = user(id),
        slot = input["slot"].slot,
        requestedMinutes = input["minutes"].int,
        reason = null,
        sentAt = input["sent"].at,
        expiresAt = input.opt("expires")?.at,
        status = fields["status"].code(UnlockRequestStatus.entries),
        grantedMinutes = fields.opt("granted")?.int,
        respondedAt = fields.opt("responded")?.at,
    )
    var request = make(input, id = 1)
    input.opt("servers")?.list?.forEach { request = request.updated(make(it, id = if (it.flag("other")) 2 else 1)) }
    val applied = input.opt("applied")?.at?.let { at ->
        val grant = request.pendingGrant ?: return@let json("nothing")
        val used = grant.apply(at).getOrElse { return@let obj("error" to name(it)) }
        val recorded = request.recordApplied(used)
        request = recorded.valueOrNull ?: request
        attempt(recorded)
    }
    input.opt("serversAfter")?.list?.forEach { request = request.updated(make(it, id = 1).also { _ -> it.flag("other") }) }
    return obj(
        "applied" to applied,
        "expires" to request.expiresAt,
        "minutes" to request.approvedMinutes,
        "status" to request.status,
        "phases" to steps(input["at"].list.map { json(request.phase(it.at)) }),
    )
}

fun answerStreaks(input: In): JsonElement {
    input.opt("usage")?.usage?.let {
        val closed = StreakDay(closing = it)
        return obj("closed" to json(closed), "counts" to closed.outcome.countsTowardStreak)
    }
    val now = input["now"].at
    val calendar = LocalCalendar(input.zone, Weekday.entries[input["firstWeekday"].int - 1])
    val open = input["open"].day
    val length = input["length"].int
    val baseline = input["baseline"].summary
    val records = input["days"].list.map { it.streakDay }
    val requests = input["requests"].list.map { it.record }
    val today = input["today"].int
    val history = StreakHistoryBuilder.build(records, open, calendar, baseline, length)
    val trimmed = StreakHistoryBuilder.trim(records, baseline, open, length)
    val tally = HistoryTally.of(history.days)
    fun counts(days: Int) = StreakHistoryBuilder
        .counts(days, ModuleSlot.PORN, records, today, requests, open, now)
        .let { listOf(it.requests, it.approvals, it.denials, it.extensions) }
    return obj(
        "summary" to json(StreakCalculator.summary(records)),
        "withBaseline" to json(history.summary),
        "weeks" to history.weeks.map { listOf(it.start, it.cells.joinToString("", transform = ::letter)) },
        "shownWeeks" to history.shownWeeks.size,
        "empty" to history.isEmpty,
        "tally" to listOf(tally.clean, tally.assisted, tally.broken, tally.off, tally.noRecord),
        "firstDay" to StreakHistoryBuilder.window(open, length).firstOrNull(),
        "windowStart" to StreakHistoryBuilder.windowStart(open, calendar, length),
        "kept" to ends(trimmed.kept),
        "keptBaseline" to json(trimmed.baseline),
        "last5" to ends(StreakCalculator.history(records, 5)),
        "counts7" to counts(7),
        "counts30" to counts(30),
        "asOf" to StreakCountSnapshot.asOfDay(records, open),
    )
}

/** How many, the first and the last day. */
private fun ends(days: List<StreakDay>): List<Any> =
    listOf(days.size) + listOfNotNull(days.firstOrNull()?.day, days.lastOrNull()?.day)

/** One letter per day; a day with more to tell is written out after it. */
private fun letter(cell: HistoryDay?): String {
    val letter = when (cell?.state ?: return "_") {
        HistoryDayState.CLEAN -> "c"
        HistoryDayState.ASSISTED -> "a"
        HistoryDayState.BROKEN -> "b"
        HistoryDayState.OFF -> "o"
        HistoryDayState.NO_RECORD -> "."
    }
    val hasMore = cell.extensions + cell.approvedUnlocks > 0 || cell.protectionWasOff
    val off = if (cell.protectionWasOff) ",off" else ""
    return if (hasMore) "$letter(${cell.extensions},${cell.approvedUnlocks}$off)" else letter
}

fun answerConsent(input: In): JsonElement {
    var consent = PartnerKindConsent()
    val shown = input["shown"].kinds
    fun sorted(kinds: Set<ModuleKind>) = kinds.sorted()
    return steps(
        input["ops"].list.map { op ->
            fun argument() = op.list[1]
            consent = when (val name = op.list[0].text) {
                "agree" -> consent.agree(argument().kinds)
                "agreeAlso" -> consent.agreeAlso(argument().kinds)
                "refuse" -> consent.refuse()
                "willSend" -> consent.willSend(argument().kinds)
                "onServer" -> consent.noteOnServer(argument().kinds)
                "asked" -> consent.markAskedWhilePaired()
                "askAgain" -> consent.askAgainWhilePaired()
                "willStore" -> consent.willStoreView()
                "stored" -> consent.didStore(argument().code(PartnerView.entries))
                "bind" -> consent.bind(argument().at)
                "gone" -> consent.pairingIsGone()
                else -> throw AssertionError("unknown op $name")
            }
            obj(
                "answer" to consent.answer,
                "agreed" to sorted(consent.agreedKinds),
                "unagreed" to sorted(consent.unagreedSentKinds),
                "stored" to consent.storedView,
                "since" to consent.pairedSince,
                "view" to consent.view(shown),
                "covers" to consent.covers(shown),
                "new" to sorted(consent.newKinds(shown)),
                "earlier" to sorted(consent.earlierKinds(shown)),
                "asks" to consent.asksExistingPair,
            )
        },
    )
}

fun answerHelplines(input: In): JsonElement {
    input.opt("checked")?.let {
        val now = input["now"].at
        val file = HelplineFile(HelplineFile.SUPPORTED_VERSION, it.text, emptyList())
        return obj(
            "days" to file.daysSinceChecked(now, input.calendar),
            "stale" to file.isStale(now, input.calendar),
        )
    }
    val kind = input.opt("kind")?.code(ModuleKind.entries)
    val file = input.opt("lines")?.let { lines ->
        HelplineFile(HelplineFile.SUPPORTED_VERSION, "2026-12-01", lines.list.map(::helpline))
    } ?: HelplineFile.decode(Vectors.repo.resolve("apps/ios/App/Resources/helplines.json").readText()).value
    return json(file.ordered(kind).map { it.id })
}

private fun helpline(line: In): Helpline {
    val text = LocalizedText(emptyMap())
    return Helpline(
        id = line["id"].text,
        name = line["id"].text,
        purpose = text,
        modules = line["modules"].list.map { it.code(ModuleKind.entries) },
        primaryFor = line["first"].list.map { first -> HelplineContext.entries.single { it.code == first.text } },
        channels = emptyList(),
        hours = text,
        free = true,
        anonymous = true,
        languages = emptyList(),
    )
}

fun answerInvite(input: In): JsonElement = input["text"].text.let {
    obj("extract" to InviteCode.extract(it), "typed" to InviteCode.normalise(it))
}
