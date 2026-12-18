package ch.phish.ungoon.state

import ch.phish.ungoon.core.privacy.TamperEventKind
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.rules.ChangeGate
import ch.phish.ungoon.core.rules.ChangePolicy
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleEditClassifier
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.PendingChange
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.data.state.OpenWeakeningRequest
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

/** What became of 24-h changes since they were last looked at. Memory only. */
data class MaturedChanges(
    /** M8-Applied. */
    val applied: Map<ModuleSlot, PendingChange> = emptyMap(),
    /** Dropped, nothing got weaker: one line on M2. */
    val dropped: Set<ModuleSlot> = emptySet(),
)

/**
 * Every edit of a module (LV-9 … LV-12, MO-5). A screen asks [gate] first and shows what it names; after the gate it
 * calls one of [save] (passed, or nothing to pass), [startWaiting] (24 h) or [WeakeningRequests.ask].
 *
 * [save] checks the gate again: a stricter level or a lock period set meanwhile wins.
 */
class Modules internal constructor(
    private val device: DeviceState,
    private val people: PeopleState,
    private val sharing: Sharing,
    private val access: Access,
    /** "Ask partner" (M7). */
    val requests: WeakeningRequests,
    private val whyMedia: WhyMediaFiles,
) {
    private val mutableMatured = MutableStateFlow(MaturedChanges())
    val matured: StateFlow<MaturedChanges> = mutableMatured.asStateFlow()

    init {
        requests.apply = ::applyApproved
    }

    // Gates

    /** For a new module: only what makes it impossible (LV-12, invalid settings). */
    fun gate(proposed: Module, targetsRemoved: Int? = null): ChangeGate? {
        val snapshot = device.snapshot ?: return null
        val now = device.now()
        val calendar = device.calendar()
        val current = snapshot.module(proposed.id)
        return ChangePolicy.gate(
            from = current ?: proposed.copy(isEnabled = false),
            to = proposed,
            hasPartner = people.now.hasPartner,
            runtime = current?.let { snapshot.runtime(it.id, now, calendar) },
            now = now,
            calendar = calendar,
            targetsRemoved = targetsRemoved ?: current?.let { proposed.targets.removedSince(it.targets) },
        )
    }

    fun deleteGate(slot: ModuleSlot): ChangeGate? {
        val snapshot = device.snapshot ?: return null
        val now = device.now()
        val calendar = device.calendar()
        val module = snapshot.module(slot) ?: return null
        return ChangePolicy.deleteGate(module, people.now.hasPartner, snapshot.runtime(slot, now, calendar), now, calendar)
    }

    // Edits

    /**
     * Saves an edit whose gate is passed. [from] = the module the screen showed: if another edit came first, the
     * answer is [EditResult.REFUSED] and the screen starts again. [hasPassedGate]: the pause (Nudge) or the wait and
     * reason (Commit) is done; without it only edits that need no gate are taken. At Lockdown a weakening is never
     * taken here, only by [startWaiting] and the partner.
     */
    suspend fun save(module: Module, from: Module?, hasPassedGate: Boolean = false): EditResult {
        if (!device.isReadable) return EditResult.NOT_SAVED
        if (device.snapshot?.module(module.id) != from) return EditResult.REFUSED
        val isAllowed = when (gate(module)) {
            ChangeGate.ApplyNow -> true
            is ChangeGate.NudgePause, is ChangeGate.CommitWait -> hasPassedGate
            else -> false
        }
        return if (isAllowed) write(module, from) else EditResult.REFUSED
    }

    /** A module of the "add" flow when the permissions were refused: kept, but off, so nothing looks protected. */
    suspend fun saveAwaitingAccess(module: Module): EditResult = device.changeBlocking { snapshot, moment ->
        if (snapshot.module(module.id) != null) return@changeBlocking null
        val off = module.copy(isEnabled = false)
        snapshot.withModule(off).withRuntime(module.id, ModuleRuntime(off, moment.now, moment.calendar))
            .copy(awaitingAccessSlots = snapshot.awaitingAccessSlots + module.id)
    }

    /**
     * MO-5, after the gate of [deleteGate]. At Lockdown only the partner's yes deletes; the 24 h switch the module off
     * ([startWaiting] with `isEnabled = false`), and from there it can be deleted at once.
     */
    suspend fun delete(slot: ModuleSlot, hasPassedGate: Boolean): EditResult = when (deleteGate(slot)) {
        ChangeGate.ApplyNow -> remove(slot)
        is ChangeGate.NudgePause, is ChangeGate.CommitWait ->
            if (hasPassedGate) remove(slot) else EditResult.REFUSED
        else -> EditResult.REFUSED
    }

    /**
     * The one way an edit reaches the stored state. Tells the partner about a weakening (TA-4), applies and checks the
     * blocking, and uploads the new states.
     *
     * [matured] / [approved]: what allows the weakening. It must still be there at the moment of the change; the person
     * can cancel it while something else is on its way to the server.
     */
    private suspend fun write(
        module: Module,
        from: Module?,
        matured: PendingChange? = null,
        approved: OpenWeakeningRequest? = null,
    ): EditResult {
        var closed: OpenWeakeningRequest? = null
        val result = device.changeBlocking { snapshot, moment ->
            if (snapshot.module(module.id) != from) return@changeBlocking null
            if (matured != null && snapshot.pending.bySlot[module.id] != matured) return@changeBlocking null
            closed = snapshot.weakeningRequests[module.id]
            if (approved != null && closed?.id != approved.id) return@changeBlocking null
            val runtime = snapshot.runtimes[module.id] ?: ModuleRuntime(module, moment.now, moment.calendar)
            snapshot.withModule(module)
                .withRuntime(module.id, runtime.noteModuleState(module))
                .copy(
                    pending = snapshot.pending.moduleEdited(module.id),
                    weakeningRequests = snapshot.weakeningRequests - module.id,
                    awaitingAccessSlots = if (module.isEnabled || module.targets.packages.isNotEmpty()) {
                        snapshot.awaitingAccessSlots - module.id
                    } else {
                        snapshot.awaitingAccessSlots
                    },
                )
        }
        if (result == EditResult.REFUSED || result == EditResult.NOT_SAVED) return result
        if (approved == null) requests.withdraw(closed)
        if (from != null) {
            val edit = ModuleEditClassifier.classify(from, module, module.targets.removedSince(from.targets))
            TamperEventPayload.weakening(TamperEventKind.MODULE_WEAKENED, from, module, edit, device.now())
                ?.let { sharing.report(it) }
        }
        access.selfCheck(reportRepairs = false)
        sharing.publish()
        return result
    }

    /** The private notes about the module go with it (PR-4); other modules keep theirs. */
    private suspend fun remove(slot: ModuleSlot, approved: OpenWeakeningRequest? = null): EditResult {
        var before: DeviceSnapshot? = null
        val result = device.changeBlocking { snapshot, _ ->
            val live = snapshot.module(slot) ?: return@changeBlocking null
            val isApproved = approved == null ||
                live == approved.base && snapshot.weakeningRequests[slot]?.id == approved.id
            if (!isApproved) return@changeBlocking null
            before = snapshot
            snapshot.without(slot)
        }
        val gone = before?.takeIf { result == EditResult.DONE || result == EditResult.NOT_LIFTED } ?: return result
        if (approved == null) requests.withdraw(gone.weakeningRequests[slot])
        val media = gone.journal.whyMedia.filter { it.scope.slot == slot }.map { it.id }.toSet()
        if (media.isNotEmpty()) whyMedia.delete(media)
        if (gone.module(slot)?.isEnabled == true) {
            TamperEventPayload.weakening(
                TamperEventKind.MODULE_WEAKENED, WeakeningReason.DELETE_MODULE, slot, device.now(),
            ).valueOrNull?.let { sharing.report(it) }
        }
        sharing.publish()
        return result
    }

    // LV-11: 24 hours

    /** Starts the 24 h; an older waiting change of this module is replaced and begins anew. Null = not saved. */
    suspend fun startWaiting(proposed: Module): PendingChange? {
        var started: PendingChange? = null
        var closed: OpenWeakeningRequest? = null
        val result = device.changeBlocking { snapshot, moment ->
            val base = snapshot.module(proposed.id) ?: return@changeBlocking null
            val change = PendingChange(base, proposed, moment.now)
            started = change
            closed = snapshot.weakeningRequests[proposed.id]
            snapshot.copy(
                pending = snapshot.pending.submit(change),
                weakeningRequests = snapshot.weakeningRequests - proposed.id,
            )
        }
        val change = started?.takeIf { result == EditResult.DONE } ?: return null
        requests.withdraw(closed)
        report(TamperEventKind.WEAKENING_STARTED, change)
        return change
    }

    /** Always possible, at once. */
    suspend fun cancelWaiting(slot: ModuleSlot): EditResult {
        val change = device.snapshot?.pending?.bySlot?.get(slot) ?: return EditResult.REFUSED
        val result = device.changeBlocking { snapshot, _ ->
            snapshot.pending.cancel(slot).valueOrNull?.let { snapshot.copy(pending = it) }
        }
        if (result == EditResult.DONE) report(TamperEventKind.WEAKENING_CANCELLED, change)
        return result
    }

    /**
     * Applies what waited 24 h. While it is unknown whether there is a partner, a change that only fails for want of
     * one keeps waiting.
     */
    internal suspend fun applyMatured() {
        val snapshot = device.snapshot ?: return
        if (snapshot.pending.bySlot.isEmpty()) return
        val known = people.now
        val found = snapshot.pending.takeMatured(
            snapshot.modules.associateBy { it.id }, known.hasPartner, device.now(), known.isKnown,
        )
        for (change in found.apply) {
            val result = write(change.proposed, change.base, matured = change)
            if (result == EditResult.DONE || result == EditResult.NOT_LIFTED) {
                mutableMatured.update { it.copy(applied = it.applied + (change.slot to change)) }
            }
        }
        if (found.dropped.isEmpty()) return
        val gone = found.dropped.map { it.change }
        device.changeBlocking { it, _ ->
            it.copy(pending = gone.fold(it.pending) { all, change ->
                if (all.bySlot[change.slot] == change) all.moduleEdited(change.slot) else all
            })
        }
        mutableMatured.update { it.copy(dropped = it.dropped + gone.map { change -> change.slot }) }
    }

    fun maturedSeen(slot: ModuleSlot) =
        mutableMatured.update { MaturedChanges(it.applied - slot, it.dropped - slot) }

    /** P8: changes that could never apply once there is no partner (they would leave Lockdown without a way out). */
    internal fun waitingCancelledByUnpair(): List<ModuleSlot> {
        val snapshot = device.snapshot ?: return emptyList()
        return snapshot.pending.bySlot.values.filter { change ->
            val module = snapshot.module(change.slot) ?: return@filter false
            val at = maxOf(device.now(), change.appliesAt)
            change.validateForApply(module, hasPartner = false, now = at).errorOrNull ==
                RuleError.LockdownWithoutPartnerNeedsLockPeriod
        }.map { it.slot }.sorted()
    }

    internal suspend fun dropWaiting(slots: List<ModuleSlot>) {
        if (slots.isEmpty()) return
        device.changeBlocking { it, _ ->
            it.copy(pending = slots.fold(it.pending) { all, slot -> all.moduleEdited(slot) })
        }
    }

    /** The partner said yes. Only for the very module they were asked about. */
    private suspend fun applyApproved(open: OpenWeakeningRequest): EditResult {
        val result = if (open.isDelete) {
            remove(open.slot, approved = open)
        } else {
            write(open.proposed, open.base, approved = open)
        }
        // The module is another one now, so this yes can never be used. After NOT_SAVED it stays for the next try.
        if (result == EditResult.REFUSED) requests.forgetOne(open)
        return result
    }

    private suspend fun report(kind: TamperEventKind, change: PendingChange) {
        val edit = ModuleEditClassifier.classify(
            change.base, change.proposed, change.proposed.targets.removedSince(change.base.targets),
        )
        val effectiveAt = change.appliesAt.takeIf { kind == TamperEventKind.WEAKENING_STARTED }
        TamperEventPayload.weakening(kind, change.base, change.proposed, edit, device.now(), effectiveAt)
            ?.let { sharing.report(it) }
    }
}
