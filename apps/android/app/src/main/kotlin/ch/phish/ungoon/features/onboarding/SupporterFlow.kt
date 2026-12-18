package ch.phish.ungoon.features.onboarding

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.partner.InviteCode
import ch.phish.ungoon.data.partner.PartnerError
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

/** What FL-09b needs from the app core; the screen hands in the real calls, tests their own. */
interface SupporterCalls {
    val isSignedIn: Boolean

    /** The inviter's name, or why not. */
    suspend fun lookUp(code: String): Outcome<String, PartnerError>

    /** I become their partner. */
    suspend fun accept(code: String): Outcome<Unit, PartnerError>

    /** The first run ends without a supporter role ("No code yet?" -> Home); false = not stored. */
    suspend fun skip(): Boolean

    /** The first run ends as "support"; false = not stored. */
    suspend fun finish(): Boolean
}

/** FL-09b: P4-Entry -> P2 (only when signed out) -> P4-Confirm -> Home (M1-Supporter). Never Android permissions. */
enum class SupporterStep { ENTRY, NO_CODE, SIGN_IN, CONFIRM, DONE }

/**
 * [code] is typed text: it lives here and in no route. [inviter] is shown on P4-Confirm only. [error] is the last
 * refusal; [notStored] = paired, but the end of the first run could not be written ("Couldn't save it").
 */
data class SupporterState(
    val step: SupporterStep = SupporterStep.ENTRY,
    val code: String = "",
    val inviter: String? = null,
    val error: PartnerError? = null,
    val isWorking: Boolean = false,
    val notStored: Boolean = false,
) {
    val canContinue: Boolean get() = InviteCode.isComplete(code) && !isWorking

    override fun toString(): String = "SupporterState(step=$step, isWorking=$isWorking)"
}

class SupporterFlow(private val calls: SupporterCalls) {
    private val mutable = MutableStateFlow(SupporterState())
    val state: StateFlow<SupporterState> = mutable.asStateFlow()

    /** Typing keeps only the characters a code can have, as on iPhone. */
    fun type(text: String) = mutable.update { it.copy(code = InviteCode.normalise(text), error = null) }

    /** Paste: a whole message works, the code is found inside it. Read only on the tap. */
    fun paste(text: String?) {
        if (text != null) mutable.update { it.copy(code = InviteCode.extract(text), error = null) }
    }

    fun noCode() = mutable.update { it.copy(step = SupporterStep.NO_CODE, notStored = false) }

    /**
     * "No code yet?" -> "Back to Home". The path starts inside the first run, so Home means ending the first run (as
     * "Skip" does), not going back to O1. DONE takes the shell to Home; not stored stays here and says so.
     */
    suspend fun backToHome() {
        if (state.value.isWorking) return
        mutable.update { it.copy(isWorking = true, notStored = false) }
        val isStored = calls.skip()
        mutable.update {
            if (isStored) it.copy(step = SupporterStep.DONE, isWorking = false, code = "")
            else it.copy(isWorking = false, notStored = true)
        }
    }

    fun haveCodeNow() = mutable.update { it.copy(step = SupporterStep.ENTRY) }

    /** P4-Entry "Continue": sign in first if needed, then look the code up. */
    suspend fun continueFromEntry() {
        if (!state.value.canContinue) return
        if (!calls.isSignedIn) {
            mutable.update { it.copy(step = SupporterStep.SIGN_IN) }
            return
        }
        lookUp()
    }

    /** P2 finished: on to P4-Confirm with the code typed before. */
    suspend fun signedIn() = lookUp()

    /** P2 left without signing in. */
    fun signInCancelled() = mutable.update { it.copy(step = SupporterStep.ENTRY) }

    /** P4-Confirm "No": back to the field, nothing sent. */
    fun decline() = mutable.update { SupporterState() }

    /** P4-Confirm "Yes, I'm in". */
    suspend fun accept() {
        val now = state.value
        if (now.step != SupporterStep.CONFIRM || now.isWorking) return
        mutable.update { it.copy(isWorking = true, error = null, notStored = false) }
        when (val answer = calls.accept(now.code)) {
            is Outcome.Success -> finish()
            is Outcome.Refused -> mutable.update {
                it.copy(step = SupporterStep.ENTRY, isWorking = false, error = answer.error)
            }
        }
    }

    /** After "Couldn't save it": only the first run is stored again; the pairing is done already. */
    suspend fun finish() {
        mutable.update { it.copy(isWorking = true) }
        val isStored = calls.finish()
        mutable.update {
            if (isStored) it.copy(step = SupporterStep.DONE, isWorking = false, code = "")
            else it.copy(isWorking = false, notStored = true)
        }
    }

    private suspend fun lookUp() {
        mutable.update { it.copy(step = SupporterStep.ENTRY, isWorking = true, error = null) }
        when (val answer = calls.lookUp(state.value.code)) {
            is Outcome.Success -> mutable.update {
                it.copy(step = SupporterStep.CONFIRM, inviter = answer.value, isWorking = false)
            }
            is Outcome.Refused -> mutable.update { it.copy(isWorking = false, error = answer.error) }
        }
    }
}
