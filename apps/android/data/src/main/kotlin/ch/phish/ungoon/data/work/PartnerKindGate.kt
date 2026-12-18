package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.privacy.PartnerKindConsent
import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.account.AccountService
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.state.DeviceStateStore
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.util.concurrent.atomic.AtomicInteger

/**
 * PA-8, the only writer of `partner_view` on this phone. Both promises fail closed:
 * 1. [storeView] opens the per-module view only for a yes that covers every kind, also those the server already has.
 * 2. [mayName] lets a kind out only when I agreed to it, or when the server has confirmed since the app started that it
 *    hides them. The phone notes a kind before it goes out.
 *
 * One write at a time, or a late "per module" could land on top of a newer "overall". Use one instance per process.
 *
 * [onOutdatedStates]: the server holds states of a kind the yes does not cover (of a deleted module, or from my other
 * phone), and they are in the way. Forget what was published, publish again, then call [storeView] again.
 */
class PartnerKindGate(
    private val store: DeviceStateStore,
    private val account: AccountService,
    private val onOutdatedStates: () -> Unit,
) {
    private val writing = Mutex()

    /** Counts [forget] calls: an answer from before confirms nothing afterwards. */
    private val era = AtomicInteger()

    /** The [era] in which the server confirmed the overall view; null = it did not, or another write has begun. */
    @Volatile
    private var overallConfirmedIn: Int? = null

    /** True: go ahead with exactly these [kinds]. False: keep it and ask again later. */
    suspend fun mayName(kinds: Set<ModuleKind>): Boolean = clear(kinds) is Outcome.Success

    /** The same, with the reason for a no: a person who waits for it must not be told "offline" when they are not. */
    suspend fun clear(kinds: Set<ModuleKind>): Outcome<Unit, PartnerError> {
        if (isCleared(kinds)) return Outcome.ok
        return writing.withLock {
            if (isCleared(kinds)) return@withLock Outcome.ok
            val error = if (change { it.willSend(kinds) }) write(PartnerView.OVERALL) else PartnerError.Server
            if (error == null && isCleared(kinds)) Outcome.ok else Outcome.Refused(error ?: PartnerError.Server)
        }
    }

    /**
     * Makes the server hold what my answer says now. Call it after every answer and at every refresh while one is not
     * stored. An answer that changes meanwhile is written after it: a "no" never waits for a lost "yes".
     */
    suspend fun storeView(): Outcome<Unit, PartnerError> = writing.withLock {
        while (true) {
            val view = wantedView() ?: return@withLock Outcome.Refused(PartnerError.Server)
            if (isStored(view)) break
            val error = write(view)
            if (error != null && view == wantedView()) return@withLock Outcome.Refused(error)
        }
        Outcome.ok
    }

    /** After signing in or out, after unpairing, and after the server was seen with another view. */
    fun forget() {
        era.incrementAndGet()
    }

    /** Null also when the answer changed under way and nothing was written: look again at what is wanted. */
    private suspend fun write(view: PartnerView): PartnerError? {
        val before = era.get()
        overallConfirmedIn = null
        // Until the server has answered, nobody knows which view it has.
        if (!change { if (it.storedView == view) it else it.willStoreView() }) return PartnerError.Server
        if (view == PartnerView.PER_MODULE) {
            val server = account.partnerSharing().getOrElse { return it }
            if (era.get() != before) return null
            // Kinds no question named (a reinstall, my other phone): the yes does not cover them.
            if (!change { it.noteOnServer(server.earlierKinds) }) return PartnerError.Server
            if (wantedView() != PartnerView.PER_MODULE) return null
            if (consent()?.agreedKinds?.containsAll(server.publishedKinds) != true) {
                onOutdatedStates()
                return PartnerError.Server
            }
        }
        account.setPartnerView(view).errorOrNull?.let { return it }
        if (view == PartnerView.OVERALL) overallConfirmedIn = before
        change { if (era.get() == before) it.didStore(view) else it }
        return null
    }

    private suspend fun change(work: (PartnerKindConsent) -> PartnerKindConsent): Boolean =
        store.update { it.copy(partnerConsent = work(it.partnerConsent)) }

    private fun consent(): PartnerKindConsent? = store.snapshot?.partnerConsent

    /** For every module I have, on or off: that is what is uploaded. Null while the state cannot be read. */
    private fun wantedView(): PartnerView? =
        store.snapshot?.let { state -> state.partnerConsent.view(state.modules.map { it.id.kind }.toSet()) }

    private val isOverallConfirmed: Boolean get() = overallConfirmedIn == era.get()

    /** An open view is not written again at every start: my "no" on another phone must not be undone by this one. */
    private fun isStored(view: PartnerView): Boolean =
        consent()?.storedView == view && (view == PartnerView.PER_MODULE || isOverallConfirmed)

    private fun isCleared(kinds: Set<ModuleKind>): Boolean {
        val consent = consent() ?: return false
        return consent.covers(kinds) || (
            isOverallConfirmed && consent.storedView == PartnerView.OVERALL &&
                (consent.agreedKinds + consent.unagreedSentKinds).containsAll(kinds)
            )
    }
}
