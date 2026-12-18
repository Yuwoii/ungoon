package ch.phish.ungoon.state

import ch.phish.ungoon.core.rules.Outcome
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** O7, T4, PR-5: the permission, when we ask for it, and how much a notification may say. */
class Notifications internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
    private val presenter: Presenter,
    private val squads: Squads,
    private val sharing: Sharing,
) {
    /** Null = not read yet. */
    private val mutable = MutableStateFlow<NotificationPermission?>(null)
    val permission: StateFlow<NotificationPermission?> = mutable.asStateFlow()

    internal var syncPush: suspend () -> Unit = {}

    /** A trigger that fired while something else was open. Not stored: only a shown one is used up. */
    private var waiting: PrePromptTrigger? = null
    private var isPrivacySynced = false

    /**
     * At each of the moments of O7. Shows our explanation once per moment, and only while Android would still ask.
     * While a sheet is open it waits for [Presenter.release].
     */
    suspend fun offerPrePrompt(trigger: PrePromptTrigger) {
        val snapshot = device.snapshot ?: return
        val isOpen = (permission.value ?: read()) == NotificationPermission.NOT_ASKED
        if (!isOpen || trigger.shownKey in snapshot.shownPrePrompts) return
        if (!presenter.offer(AppSheet.PrePrompt(trigger))) {
            waiting = trigger
            return
        }
        waiting = null
        device.update { it.copy(shownPrePrompts = it.shownPrePrompts + trigger.shownKey) }
    }

    /** True: something waited and is on screen now. */
    internal suspend fun offerWaiting(): Boolean {
        val trigger = waiting ?: return false
        waiting = null
        offerPrePrompt(trigger)
        return presenter.state.value.sheet is AppSheet.PrePrompt
    }

    /** After Android's question, and whenever the app comes back: the person may have been in the settings. */
    suspend fun permissionMayHaveChanged() {
        val before = permission.value
        if (read() == before) return
        squads.planReminder()
        sharing.planReminders()
        syncPush()
    }

    internal suspend fun read(): NotificationPermission =
        services.phone.notificationPermission().also { mutable.value = it }

    /** PR-5: on this phone at once; the server words my partner's pushes by it and gets it now or at a refresh. */
    suspend fun setDiscreet(on: Boolean) {
        device.update { it.copy(discreetNotifications = on) }
        isPrivacySynced = false
        squads.planReminder()
        syncPrivacy()
    }

    /** Once per start too: a reinstall must not leave the server on an old value. */
    internal suspend fun syncPrivacy() {
        val on = device.snapshot?.discreetNotifications ?: return
        if (!people.now.isSignedIn || isPrivacySynced) return
        isPrivacySynced = services.accounts.setDiscreetNotifications(on) is Outcome.Success &&
            device.snapshot?.discreetNotifications == on
    }

    internal fun forgetPrivacySync() {
        isPrivacySynced = false
    }
}
