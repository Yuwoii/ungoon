package ch.phish.ungoon.features.onboarding

import android.os.Build
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import ch.phish.ungoon.BuildConfig
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.map
import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.net.SignInError
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.state.FirstRunIntent
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.NotificationPermission
import ch.phish.ungoon.state.PrePromptTrigger
import kotlinx.coroutines.launch

/**
 * The phone through the app core. Usage access and overlay come from the adapter's settled read (a "no" must last
 * about 3 s), shared by both steps when they are asked together, so the page does not wait twice.
 */
internal class AppAccessReader(private val core: AppCore, private val sdk: Int = Build.VERSION.SDK_INT) : AccessReader {
    private var settled: BlockingPermissions? = null
    private var settledAt = 0L

    override suspend fun isOn(step: AccessStep): Boolean? = when (step) {
        AccessStep.USAGE -> permissions().usageAccess
        AccessStep.OVERLAY -> permissions().overlay
        AccessStep.NOTIFICATIONS -> {
            core.notifications.permissionMayHaveChanged()
            core.notifications.permission.value?.let { it == NotificationPermission.ALLOWED }
        }
        AccessStep.BATTERY -> core.services.blocking.battery.value.isExempt
    }

    override fun applies(step: AccessStep) = step != AccessStep.NOTIFICATIONS || sdk >= NOTIFICATION_QUESTION_SDK

    private suspend fun permissions(): BlockingPermissions {
        val now = System.nanoTime()
        settled?.takeIf { now - settledAt < SHARED_NANOS }?.let { return it }
        return core.services.blocking.settledPermissions().also {
            settled = it
            settledAt = System.nanoTime()
        }
    }

    /** A visit to the settings makes the last answer old. */
    fun forget() {
        settled = null
    }

    private companion object {
        const val NOTIFICATION_QUESTION_SDK = 33
        const val SHARED_NANOS = 1_000_000_000L
    }
}

/**
 * O2 / O3; lives as long as its screen in the back stack, so a rotation keeps the step. The page and "O3 was shown"
 * also go into [handle], because Android may end the process while the person is in the settings.
 */
internal class AccessHolder(val core: AppCore, handle: SavedStateHandle) : ViewModel() {
    val reader = AppAccessReader(core)
    val flow = AccessFlow(reader, AccessMemory.decode(handle[ACCESS_MEMORY]))

    init {
        viewModelScope.launch { flow.phase.collect { handle[ACCESS_MEMORY] = flow.memory?.encode() } }
    }

    private companion object {
        const val ACCESS_MEMORY = "access_memory"
    }
}

/** FL-09b with P2 inside. Typed text stays in here, never in a route or saved state. */
internal class SupporterHolder(private val core: AppCore) : ViewModel() {
    val supporter = SupporterFlow(
        object : SupporterCalls {
            override val isSignedIn: Boolean get() = core.people.value.isSignedIn

            override suspend fun lookUp(code: String) = core.services.partners.lookUpInvite(code)

            override suspend fun accept(code: String): Outcome<Unit, PartnerError> = core.partners.accept(code).map { }

            override suspend fun finish(): Boolean {
                val isStored = core.lifecycle.finishOnboarding(FirstRunIntent.SUPPORT)
                // O7-Partner at the end of the supporter path; it waits until this screen is gone.
                if (isStored) core.notifications.offerPrePrompt(PrePromptTrigger.SUPPORTER)
                return isStored
            }

            override suspend fun skip(): Boolean = core.lifecycle.finishOnboarding(FirstRunIntent.SKIPPED)
        },
    )
    val signIn = SignInFlow(AccountCalls(core))

    /** Debug builds on the local test stack only (map-ios conflict 5). */
    val showsEmailCode: Boolean get() = BuildConfig.DEBUG && core.accounts.supportsEmailCode
}

internal class AccountCalls(private val core: AppCore) : SignInCalls {
    override suspend fun google(idToken: String, rawNonce: String): Outcome<Account, SignInError> =
        core.accounts.signInWithGoogle(idToken, rawNonce)

    override suspend fun sendCode(email: String) = core.accounts.sendEmailCode(email)

    override suspend fun withCode(email: String, code: String) = core.accounts.signInWithEmailCode(email, code)

    override suspend fun setName(name: String) = core.accounts.setDisplayName(name)
}
