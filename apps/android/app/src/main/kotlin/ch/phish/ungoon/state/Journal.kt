package ch.phish.ungoon.state

import ch.phish.ungoon.core.help.UrgeFeeling
import ch.phish.ungoon.core.help.UrgeMonthSummary
import ch.phish.ungoon.core.help.UrgeOutcome
import ch.phish.ungoon.core.notes.WhyMediaRef
import ch.phish.ungoon.core.notes.WhyMediaRules
import ch.phish.ungoon.core.notes.WhyMediaScope
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.state.PrivateJournal
import ch.phish.ungoon.data.state.UrgeRecord
import java.time.Duration
import java.time.Instant
import java.util.UUID

/** X2, X3: the running guide. */
data class UrgeTimer(val remaining: Duration, /** "Welcome back": the app was away meanwhile. */ val isResumed: Boolean)

/** X2, X3, X4, X5 and T7: what the person keeps for themselves. Never sent, not even as a count (PR-2, D7). */
class Journal internal constructor(private val services: Services, private val device: DeviceState) {
    val now: PrivateJournal get() = device.snapshot?.journal ?: PrivateJournal()

    // My why (X4, M9)

    suspend fun setWhy(text: String) = change { it.copy(whyNote = text.take(WHY_LIMIT)) }

    suspend fun setModuleWhy(slot: ModuleSlot, text: String) = change {
        val cut = text.take(WHY_LIMIT)
        it.copy(moduleWhy = if (cut.isBlank()) it.moduleWhy - slot else it.moduleWhy + (slot to cut))
    }

    /** X1 "Remember why": the module's own items, else the general ones. */
    fun whyMedia(preferring: ModuleSlot?): List<WhyMediaRef> {
        val all = now.whyMedia
        return all.filter { preferring != null && it.scope.slot == preferring }
            .ifEmpty { all.filter { it.scope.slot == null } }
    }

    /** Changes when the journal is erased. Read it before an import and hand it to [addWhyMedia]. */
    var era = 0
        private set

    /**
     * The file is already stored under the reference's id. False: the list is full, or the journal was erased during
     * the import; the file is deleted again.
     */
    suspend fun addWhyMedia(ref: WhyMediaRef, startedIn: Int): Boolean {
        var isAdded = false
        change { journal ->
            isAdded = startedIn == era &&
                (journal.whyMedia.any { it.id == ref.id } || WhyMediaRules.canAdd(ref.scope, journal.whyMedia))
            if (!isAdded || journal.whyMedia.any { it.id == ref.id }) return@change journal
            journal.copy(whyMedia = journal.whyMedia + ref)
        }
        if (!isAdded) services.whyMedia.delete(setOf(ref.id))
        return isAdded
    }

    fun canAddWhyMedia(scope: WhyMediaScope): Boolean = WhyMediaRules.canAdd(scope, now.whyMedia)

    suspend fun removeWhyMedia(id: UUID) {
        val isSaved = change { journal -> journal.copy(whyMedia = journal.whyMedia.filterNot { it.id == id }) }
        if (isSaved) services.whyMedia.delete(setOf(id))
    }

    suspend fun setCaption(id: UUID, text: String) = change { journal ->
        journal.copy(whyMedia = journal.whyMedia.map { if (it.id == id) it.withCaption(text) else it })
    }

    /** Once per start, only after the state was really read: with an empty list every file would be an orphan. */
    internal suspend fun sweepWhyMedia() {
        val snapshot = device.snapshot?.takeUnless { it.lostEarlierState } ?: return
        val sweep = WhyMediaRules.sweep(snapshot.journal.whyMedia, services.whyMedia.ids())
        // An item added while the folder was read is neither an orphan nor missing.
        val orphans = sweep.orphanFileIds - now.whyMedia.map { it.id }.toSet()
        if (orphans.isNotEmpty()) services.whyMedia.delete(orphans)
        if (sweep.changedReferences) change { it.copy(whyMedia = it.whyMedia - sweep.dropped.toSet()) }
    }

    /** T7. False = not done (the disk is full, the file cannot be read): say so and offer it again. */
    suspend fun erase(): Boolean {
        era += 1
        if (!device.eraseJournal()) return false
        services.whyMedia.delete(services.whyMedia.ids())
        return true
    }

    // The guide (X2): 10 minutes, and up to an hour later it goes on

    private var isResumed = false

    /** Null = none is running. Ask again every second. */
    fun urgeTimer(): UrgeTimer? {
        val start = now.urgeStartedAt?.takeIf { it.isWithin(guide + grace) } ?: return null
        val left = guide - Duration.between(start, device.now())
        return UrgeTimer(left.coerceIn(Duration.ZERO, guide), isResumed)
    }

    suspend fun startUrgeTimer() {
        val at = device.now()
        isResumed = false
        change { journal ->
            // The last one was never answered: it counts as a skipped one.
            val settled = journal.settled()
            val isRunning = settled.urgeStartedAt?.isWithin(guide + grace) == true
            if (isRunning) settled else settled.copy(urgeStartedAt = at)
        }
    }

    suspend fun endUrgeTimer() = change { it.copy(urgeStartedAt = null) }

    /** X3-Ask: the guide is over, the question is open. It survives a restart of the app. */
    suspend fun awaitUrgeOutcome() {
        val at = device.now()
        change { it.copy(urgeStartedAt = null, urgeOutcomePendingSince = at) }
    }

    val isUrgeOutcomePending: Boolean get() = now.urgeOutcomePendingSince?.isWithin(grace) == true

    /** Null [outcome] = skipped. The time is when the guide ended, not when it was answered. */
    suspend fun saveUrge(outcome: UrgeOutcome?, feeling: UrgeFeeling?) {
        val at = device.now()
        change {
            val record = UrgeRecord(it.urgeOutcomePendingSince ?: at, outcome, feeling)
            it.copy(urgeRecords = it.urgeRecords + record, urgeOutcomePendingSince = null, urgeStartedAt = null)
        }
    }

    fun urgeMonth(): UrgeMonthSummary = UrgeMonthSummary.of(
        now.urgeRecords.map { UrgeMonthSummary.Entry(it.endedAt, it.outcome) }, device.now(), device.calendar(),
    )

    /** At every return to the app, but never under an open Get help: it would lose its clock or its question. */
    internal suspend fun settleOldUrge(wasAway: Boolean) {
        val journal = now
        if (journal.urgeStartedAt != null && urgeTimer() == null) endUrgeTimer()
        if (journal.urgeOutcomePendingSince != null && !isUrgeOutcomePending) change { it.settled() }
        if (wasAway && now.urgeStartedAt != null) isResumed = true
    }

    private fun PrivateJournal.settled(): PrivateJournal {
        val since = urgeOutcomePendingSince ?: return this
        return copy(urgeRecords = urgeRecords + UrgeRecord(since), urgeOutcomePendingSince = null)
    }

    private fun Instant.isWithin(length: Duration) = Duration.between(this, device.now()) < length

    private suspend fun change(work: (PrivateJournal) -> PrivateJournal): Boolean =
        device.update { it.copy(journal = work(it.journal)) }

    companion object {
        const val WHY_LIMIT = 1_000
        val guide: Duration = Duration.ofMinutes(10)
        private val grace: Duration = Duration.ofHours(1)
    }
}

/** X5. Nothing is kept to be sent later: "offline" means not sent, and the screen says so. */
sealed interface HardMomentResult {
    data object Sent : HardMomentResult
    data object Offline : HardMomentResult
    data class TooSoon(val retryAt: Instant) : HardMomentResult
    data object Failed : HardMomentResult
}

/** X5: my partner hears who and when, nothing else (SO-4). */
suspend fun Services.sendHardMoment(): HardMomentResult {
    partners.sendHardMoment().getOrElse { error ->
        return when (error) {
            PartnerError.Offline -> HardMomentResult.Offline
            is PartnerError.RateLimited -> HardMomentResult.TooSoon(error.retryAt)
            else -> HardMomentResult.Failed
        }
    }
    return HardMomentResult.Sent
}
