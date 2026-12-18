package ch.phish.ungoon.state

import ch.phish.ungoon.core.privacy.PartnerKindConsent
import ch.phish.ungoon.core.privacy.PartnerView
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.getOrElse
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerError
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Instant

/**
 * PA-8, P10: "may my partner see which kinds of module I use". The rules are in `PartnerKindConsent`, the writing in
 * `PartnerKindGate`; here are the questions and what follows from an answer.
 */
class Consent internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
    private val sharing: Sharing,
    private val presenter: Presenter,
) {
    init {
        // Get help or T6 took the question off the screen before it was answered: it comes back.
        presenter.onSheetTakenAway = { sheet ->
            if (sheet == AppSheet.ConsentExistingPair) {
                services.scope.launch { change { it.askAgainWhilePaired() } }
            }
        }
    }

    private var saving: Job? = null

    private val consent: PartnerKindConsent get() = device.snapshot?.partnerConsent ?: PartnerKindConsent()

    /** Every module I have, on or off: that is what is uploaded. */
    val deviceKinds: Set<ModuleKind> get() = device.snapshot?.moduleKinds.orEmpty()

    /** P10 names these too: no module here any more, but maybe still in old requests on the server. */
    val earlierKinds: Set<ModuleKind> get() = consent.earlierKinds(deviceKinds)

    /** What my partner gets right now, for my own screens. "Not sure" is no. */
    val showsKinds: Boolean get() = consent.covers(deviceKinds) && consent.storedView == PartnerView.PER_MODULE

    /** T7 "Not saved yet": I said no and the server does not have it. */
    val isRefusalUnsaved: Boolean
        get() = consent.answer == PartnerKindConsent.Answer.NO && consent.storedView != PartnerView.OVERALL

    // Answers

    /**
     * P10 before an invite or "ask back". [listed]: the kinds the sheet named, null = "Don't show kinds". Stored on the
     * server first: on a failure nothing changed, and **no invite may be made**.
     */
    suspend fun answerBeforePairing(listed: Set<ModuleKind>?): Outcome<Unit, PartnerError> {
        val before = consent
        // No partner: nothing was sent that the next one could read, so every invite starts from its own sheet.
        val startsOver = people.now.isKnown && !people.now.hasPartner
        val isSaved = change {
            val base = if (startsOver) PartnerKindConsent() else it
            if (listed != null) base.agree(listed) else base.refuse()
        }
        val error = if (isSaved) sharing.gate.storeView().errorOrNull else PartnerError.Server
        if (error == null) return Outcome.ok
        // The failed write may have arrived all the same: which view the server has is not known.
        change { before.willStoreView() }
        sharing.gate.forget()
        return Outcome.Refused(error)
    }

    /** P10 to an existing pair, and T7. Counts here at once; the server gets it now or at the next refresh. */
    suspend fun show(listed: Set<ModuleKind>) = answerWhilePaired { it.agree(listed) }

    /** P10-NewKind "Show". */
    suspend fun showAlso(listed: Set<ModuleKind>) = answerWhilePaired { it.agreeAlso(listed) }

    /** "Don't show kinds", "Stop showing kinds". From now on nothing with a kind leaves until the server hides them. */
    suspend fun hide() = answerWhilePaired { it.refuse() }

    private suspend fun answerWhilePaired(answer: (PartnerKindConsent) -> PartnerKindConsent) {
        change(answer)
        presenter.dropSheet { it.isConsent }
        saving?.cancel()
        saving = services.scope.launch {
            var isSaved = save()
            for (seconds in retryAfterSeconds) {
                if (isSaved) break
                delay(seconds * 1_000L)
                isSaved = save()
            }
            if (!isSaved) return@launch
            sharing.flushReports()
            if (people.now.hasPartner) sharing.publish()
            offer()
        }
    }

    private suspend fun save(): Boolean {
        if (sharing.gate.storeView() is Outcome.Success) return true
        // Old module states may be in the way of a yes: replaced now.
        if (people.now.hasPartner && consent.answer == PartnerKindConsent.Answer.YES) sharing.publish()
        return false
    }

    // Questions

    /** At the end of every refresh, and whenever nothing covers the screen any more. */
    internal suspend fun offer() {
        val snapshot = device.snapshot ?: return
        val known = people.now
        if (!snapshot.onboardingComplete || !known.isKnown || !known.hasPartner || !presenter.isFree) return
        val new = consent.newKinds(deviceKinds)
        if (new.isNotEmpty()) {
            presenter.offer(AppSheet.ConsentNewKinds(ModuleKind.entries.filter { it in new }))
        } else if (consent.asksExistingPair) {
            presenter.offer(AppSheet.ConsentExistingPair)
        }
    }

    /** The question really is on screen: it does not come back by itself. */
    suspend fun shown(sheet: AppSheet) {
        if (sheet == AppSheet.ConsentExistingPair && people.now.hasPartner) change { it.markAskedWhilePaired() }
    }

    /** Swiped away without an answer. */
    fun dismiss(sheet: AppSheet) = presenter.close(sheet)

    // Pairing

    /** After every read of the partner: the answer belongs to this pairing, or to none. */
    internal suspend fun bind() {
        val known = people.now
        if (!known.isKnown || !known.isSignedIn) return
        val since: Instant? = (known.partner as? MyPartner.Paired)?.since
        val before = consent
        val after = if (since != null) before.bind(since) else before.pairingIsGone()
        if (before.answer != null && after.answer == null) {
            forget()
            if (since != null) {
                change { it.bind(since) }
                // Another pairing than the one this phone knew: its partner needs everything.
                sharing.forgetPublished()
            }
        } else if (after != before) {
            change { if (since != null) it.bind(since) else it.pairingIsGone() }
        }
        if (since == null) presenter.dropSheet { it.isConsent }
    }

    /**
     * While paired, at every refresh: what the server holds. Hidden there although this phone stored "show" = I
     * withdrew it on another phone, and that counts here too. Shown there although I need it hidden = closed again.
     */
    internal suspend fun checkServer() {
        if (!people.now.isKnown || !people.now.hasPartner || !device.isReadable) return
        val before = consent
        val server = services.accounts.partnerSharing().getOrElse { return }
        // Answered meanwhile: this is older.
        if (consent != before) return
        change { it.noteOnServer(server.earlierKinds) }
        if (server.view == PartnerView.OVERALL && consent.storedView == PartnerView.PER_MODULE) {
            change { it.refuse().didStore(PartnerView.OVERALL) }
        } else if (server.view == PartnerView.PER_MODULE) {
            sharing.gate.forget()
        }
        sharing.gate.storeView()
    }

    /**
     * Unpaired or signed out: nothing of the answer stays, nor do reports for that partner, except those kept for
     * after a sign-in ([keepReports], see `DeviceSnapshot.keepsReportsSignedOut`).
     */
    internal suspend fun forget(keepReports: Boolean = false) {
        saving?.cancel()
        sharing.gate.forget()
        presenter.dropSheet { it.isConsent }
        change { PartnerKindConsent() }
        if (!keepReports) sharing.reports.clear()
    }

    /** It may be another account. An answer bound to a pairing is checked against it at the next refresh. */
    internal suspend fun signedIn() {
        sharing.gate.forget()
        if (consent.pairedSince == null) forget(keepReports = device.snapshot?.keepsReportsSignedOut == true)
    }

    private suspend fun change(work: (PartnerKindConsent) -> PartnerKindConsent): Boolean {
        if (!device.isReadable) return false
        return device.update { it.copy(partnerConsent = work(it.partnerConsent)) }
    }

    private val AppSheet.isConsent get() = this !is AppSheet.PrePrompt

    private companion object {
        val retryAfterSeconds = listOf(2, 6, 20)
    }
}
