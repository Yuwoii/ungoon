package ch.phish.ungoon.features.signin

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.account.SignInMethod
import ch.phish.ungoon.data.net.SignInError
import ch.phish.ungoon.data.partner.PartnerError
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

private class Accounts : SignInCalls {
    var needsName = false
    var error: SignInError? = null
    var nameRefused = false
    var nameError: PartnerError? = null
    val log = mutableListOf<String>()

    private fun account() = Account(null, SignInMethod.GOOGLE, needsName)

    override suspend fun google(idToken: String, rawNonce: String): Outcome<Account, SignInError> {
        log += "google"
        return error?.let { Outcome.Refused(it) } ?: Outcome.Success(account())
    }

    override suspend fun sendCode(email: String): Outcome<Unit, SignInError> {
        log += "send"
        return error?.let { Outcome.Refused(it) } ?: Outcome.ok
    }

    override suspend fun withCode(email: String, code: String): Outcome<Account, SignInError> {
        log += "code $code"
        return error?.let { Outcome.Refused(it) } ?: Outcome.Success(account())
    }

    override suspend fun setName(name: String): Outcome<Account, PartnerError> = when {
        nameRefused -> Outcome.Refused(PartnerError.NameNotAllowed)
        nameError != null -> Outcome.Refused(nameError!!)
        else -> Outcome.Success(account())
    }
}

class SignInFlowTest {
    @Test fun googleTokenSignsInAndAsksForANameWhenNeeded() = runTest {
        val accounts = Accounts().apply { needsName = true }
        val flow = SignInFlow(accounts)
        flow.google(GoogleAnswer.Token("t"), Nonce.make())
        assertEquals(SignInStep.NAME, flow.state.value.step)
        flow.typeName("  ")
        assertFalse(flow.state.value.canSaveName)
        flow.typeName("Sam")
        flow.saveName()
        assertEquals(SignInStep.DONE, flow.state.value.step)
    }

    @Test fun googleCancelledCallsNothing() = runTest {
        val accounts = Accounts()
        val flow = SignInFlow(accounts)
        flow.google(GoogleAnswer.Cancelled, Nonce.make())
        assertEquals(SignInProblem.CANCELLED, flow.state.value.problem)
        assertEquals(SignInStep.CHOOSE, flow.state.value.step)
        assertTrue(accounts.log.isEmpty())
    }

    @Test fun notSetUpGoogleIsNeverASuccess() = runTest {
        assertFalse(GoogleNotSetUp.isSetUp)
    }

    @Test fun emailCodePath() = runTest {
        val accounts = Accounts()
        val flow = SignInFlow(accounts)
        flow.typeEmail("not-an-address")
        assertFalse(flow.state.value.canSendCode)
        flow.typeEmail("sam@example.com")
        flow.sendCode()
        assertEquals(SignInStep.CODE_SENT, flow.state.value.step)
        flow.typeCode("12 34 56")
        flow.signInWithCode()
        assertEquals(listOf("send", "code 123456"), accounts.log)
        assertEquals(SignInStep.DONE, flow.state.value.step)
    }

    @Test fun aRefusedCodeStaysWithTheReason() = runTest {
        val accounts = Accounts()
        val flow = SignInFlow(accounts)
        flow.typeEmail("sam@example.com")
        flow.sendCode()
        accounts.error = SignInError.CODE_REFUSED
        flow.typeCode("123456")
        flow.signInWithCode()
        assertEquals(SignInStep.CODE_SENT, flow.state.value.step)
        assertEquals(SignInProblem.CODE_REFUSED, flow.state.value.problem)
    }

    @Test fun onlyARefusedNameBlamesTheName() = runTest {
        val cases = listOf(
            PartnerError.NameNotAllowed to SignInProblem.NAME_REFUSED,
            PartnerError.Offline to SignInProblem.OFFLINE,
            PartnerError.InvalidCode to SignInProblem.FAILED,
        )
        for ((error, problem) in cases) {
            val accounts = Accounts().apply { needsName = true; nameError = error }
            val flow = SignInFlow(accounts)
            flow.google(GoogleAnswer.Token("t"), Nonce.make())
            flow.typeName("Sam")
            flow.saveName()
            assertEquals(error.toString(), problem, flow.state.value.problem)
            assertEquals(SignInStep.NAME, flow.state.value.step)
        }
    }

    @Test fun nonceIsHashedForGoogleAndNeverPrinted() {
        val nonce = Nonce.make()
        assertEquals(64, nonce.hashed.length)
        assertFalse(nonce.raw in nonce.toString())
        assertFalse("secret" in GoogleAnswer.Token("secret").toString())
    }

    /** Gate 2 P2-Error: "Try again" repeats the call that failed, and only for a failure that may pass. */
    @Test fun tryAgainRepeatsTheFailedCall() = runTest {
        val accounts = Accounts().apply { error = SignInError.OFFLINE }
        val flow = SignInFlow(accounts)
        flow.typeEmail("sam@example.com")
        flow.sendCode()
        val look = SignInLook(isGoogleSetUp = false, showsEmailCode = true)
        var sent = 0
        val actions = SignInActions(sendCode = { sent++ })
        assertTrue(flow.state.value.canRetry)
        retryAction(flow.state.value, look, actions)!!.invoke()
        assertEquals(1, sent)

        accounts.error = SignInError.CODE_REFUSED
        flow.sendCode()
        assertFalse(flow.state.value.canRetry)
        assertEquals(null, retryAction(flow.state.value, look, actions))
    }

    @Test fun googleCannotBeRetriedWhileItIsNotSetUp() = runTest {
        val flow = SignInFlow(Accounts())
        flow.googleStarted()
        flow.google(GoogleAnswer.Failed, Nonce.make())
        assertTrue(flow.state.value.canRetry)
        assertEquals(null, retryAction(flow.state.value, SignInLook(false, false), SignInActions()))
        assertTrue(retryAction(flow.state.value, SignInLook(true, false), SignInActions()) != null)
    }
}
