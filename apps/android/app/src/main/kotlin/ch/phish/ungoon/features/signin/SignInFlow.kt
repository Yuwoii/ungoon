package ch.phish.ungoon.features.signin

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.account.isDisplayName
import ch.phish.ungoon.data.net.SignInError
import ch.phish.ungoon.data.partner.PartnerError
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

/** `Accounts` as the sign-in needs it; tests hand in their own. */
interface SignInCalls {
    suspend fun google(idToken: String, rawNonce: String): Outcome<Account, SignInError>
    suspend fun sendCode(email: String): Outcome<Unit, SignInError>
    suspend fun withCode(email: String, code: String): Outcome<Account, SignInError>
    suspend fun setName(name: String): Outcome<Account, PartnerError>
}

/** P2 on Android: Choose (Google; email code in debug builds only), CodeSent, DisplayName, Done. */
enum class SignInStep { CHOOSE, CODE_SENT, NAME, DONE }

/** Why the last try did not work, as the screen says it. */
enum class SignInProblem { CANCELLED, NO_ACCOUNT, GOOGLE_UNAVAILABLE, GOOGLE_FAILED, OFFLINE, CODE_REFUSED, TOO_MANY, FAILED, NAME_REFUSED }

/** Which call the last try made, so P2-Error's "Try again" repeats that one. */
enum class SignInTry { GOOGLE, SEND_CODE, CODE, NAME }

data class SignInState(
    val step: SignInStep = SignInStep.CHOOSE,
    val email: String = "",
    val code: String = "",
    val name: String = "",
    val problem: SignInProblem? = null,
    val isWorking: Boolean = false,
    val lastTry: SignInTry? = null,
) {
    /** P2-Error: a lost connection or a failure on the other side can simply be tried again; a refusal cannot. */
    val canRetry: Boolean
        get() = !isWorking && lastTry != null && problem in RETRYABLE
    val canSendCode: Boolean get() = !isWorking && email.trim().let { '@' in it && '.' in it.substringAfter('@') }
    val canSignInWithCode: Boolean get() = !isWorking && code.trim().length >= MIN_CODE
    val canSaveName: Boolean get() = !isWorking && isDisplayName(name.trim())

    /** Email, code and name are typed text: never printed. */
    override fun toString(): String = "SignInState(step=$step, problem=$problem, isWorking=$isWorking)"

    private companion object {
        const val MIN_CODE = 6
        val RETRYABLE = setOf(
            SignInProblem.OFFLINE, SignInProblem.FAILED, SignInProblem.GOOGLE_UNAVAILABLE, SignInProblem.GOOGLE_FAILED,
        )
    }
}

/**
 * P2, the one sign-in of the app: the supporter path (FL-09b) and the partner feature (P3, P4, its `SignIn` route) both
 * use it. [start]: an account that is signed in but has no name yet begins at [SignInStep.NAME] ([startFor]).
 */
class SignInFlow(private val calls: SignInCalls, start: SignInState = SignInState()) {
    private val mutable = MutableStateFlow(start)
    val state: StateFlow<SignInState> = mutable.asStateFlow()

    fun typeEmail(text: String) = mutable.update { it.copy(email = text, problem = null) }

    fun typeCode(text: String) = mutable.update { it.copy(code = text.filter(Char::isDigit), problem = null) }

    fun typeName(text: String) = mutable.update { it.copy(name = text, problem = null) }

    /** Google's sheet answered. */
    suspend fun google(answer: GoogleAnswer, nonce: Nonce) {
        val problem = when (answer) {
            is GoogleAnswer.Token -> null
            GoogleAnswer.Cancelled -> SignInProblem.CANCELLED
            GoogleAnswer.NoAccount -> SignInProblem.NO_ACCOUNT
            GoogleAnswer.Unavailable -> SignInProblem.GOOGLE_UNAVAILABLE
            GoogleAnswer.Failed -> SignInProblem.GOOGLE_FAILED
        }
        if (answer !is GoogleAnswer.Token) {
            return mutable.update { it.copy(problem = problem, isWorking = false, lastTry = SignInTry.GOOGLE) }
        }
        working(SignInTry.GOOGLE)
        signedIn(calls.google(answer.idToken, nonce.raw))
    }

    fun googleStarted() = working(SignInTry.GOOGLE)

    suspend fun sendCode() {
        if (!state.value.canSendCode) return
        working(SignInTry.SEND_CODE)
        when (val answer = calls.sendCode(state.value.email.trim())) {
            is Outcome.Success -> mutable.update { it.copy(step = SignInStep.CODE_SENT, isWorking = false) }
            is Outcome.Refused -> failed(answer.error)
        }
    }

    suspend fun signInWithCode() {
        if (!state.value.canSignInWithCode) return
        working(SignInTry.CODE)
        signedIn(calls.withCode(state.value.email.trim(), state.value.code.trim()))
    }

    /** "Wrong address?": back to the field. */
    fun changeEmail() = mutable.update { it.copy(step = SignInStep.CHOOSE, code = "", problem = null) }

    suspend fun saveName() {
        if (!state.value.canSaveName) return
        working(SignInTry.NAME)
        when (val answer = calls.setName(state.value.name.trim())) {
            is Outcome.Success -> mutable.update { it.copy(step = SignInStep.DONE, isWorking = false) }
            is Outcome.Refused -> mutable.update { it.copy(problem = nameProblem(answer.error), isWorking = false) }
        }
    }

    /** As on iPhone: only a refused name blames the name; a lost connection or a server error says so. */
    private fun nameProblem(error: PartnerError) = when (error) {
        PartnerError.NameNotAllowed -> SignInProblem.NAME_REFUSED
        PartnerError.Offline -> SignInProblem.OFFLINE
        else -> SignInProblem.FAILED
    }

    private fun working(attempt: SignInTry) = mutable.update { it.copy(isWorking = true, problem = null, lastTry = attempt) }

    private fun signedIn(answer: Outcome<Account, SignInError>) = when (answer) {
        is Outcome.Success -> mutable.update {
            it.copy(step = if (answer.value.needsName) SignInStep.NAME else SignInStep.DONE, isWorking = false, code = "")
        }
        is Outcome.Refused -> failed(answer.error)
    }

    private fun failed(error: SignInError) = mutable.update {
        val problem = when (error) {
            SignInError.OFFLINE -> SignInProblem.OFFLINE
            SignInError.CODE_REFUSED -> SignInProblem.CODE_REFUSED
            SignInError.TOO_MANY_TRIES -> SignInProblem.TOO_MANY
            SignInError.FAILED -> SignInProblem.FAILED
        }
        it.copy(problem = problem, isWorking = false)
    }
}

/** Where P2 begins for [account]: signed in without a name = the name step, with what is known already. */
fun startFor(account: Account?): SignInState = when {
    account?.needsName == true -> SignInState(step = SignInStep.NAME, name = account.displayName.orEmpty())
    else -> SignInState()
}
