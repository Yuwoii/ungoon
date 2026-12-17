package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.account.AccountService
import ch.phish.ungoon.data.account.PushAddress
import ch.phish.ungoon.data.state.DeviceStateStore
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.util.UUID

/**
 * Carries out what [PushRegistrar] plans, and makes the address move with the account.
 *
 * [requestAddress] asks Firebase; null = no answer (no Google services, or offline).
 */
class PushSync(
    private val store: DeviceStateStore,
    private val account: AccountService,
    private val requestAddress: suspend () -> PushAddress?,
) {
    private val registrar = PushRegistrar()
    private val turn = Mutex()

    /** At every start and return to the front, and after a change of sign-in, permission, partner, friend or squad. */
    suspend fun sync(situation: PushSituation) = turn.withLock {
        // At most: ask for the address, then upload it.
        repeat(2) {
            val device = deviceId() ?: return@withLock
            when (val action = registrar.plan(situation, device, store.snapshot?.pushMarker)) {
                PushAction.None -> return@withLock
                PushAction.RequestAddress -> {
                    registrar.noteRequested()
                    requestAddress()?.let(registrar::receive) ?: registrar.noteRequestFailed()
                }
                is PushAction.Upload -> {
                    if (account.registerPush(action.registration) is Outcome.Success) {
                        val marker = registrar.noteUploaded(action.registration)
                        store.update { it.copy(pushMarker = marker) }
                    }
                    return@withLock
                }
                PushAction.Remove -> {
                    remove(device)
                    return@withLock
                }
            }
        }
    }

    /** Firebase handed out a new address. Call [sync] next. */
    fun receive(address: PushAddress) = registrar.receive(address)

    /** After every sign-in, before [sync]: the account before loses this phone. */
    suspend fun signedIn() = turn.withLock {
        val device = deviceId() ?: return@withLock
        registrar.noteRemoved()
        account.claimDevice(device)
        Unit
    }

    /** Before the session ends. Offline the row stays until the next [signedIn] on this phone. */
    suspend fun willSignOut() = turn.withLock {
        val device = deviceId() ?: return@withLock
        if (store.snapshot?.pushMarker != null) account.unregisterPush(device)
        registrar.noteRemoved()
        store.update { it.copy(pushMarker = null) }
        Unit
    }

    private suspend fun remove(device: UUID) {
        if (account.unregisterPush(device) is Outcome.Refused) return
        registrar.noteRemoved()
        store.update { it.copy(pushMarker = null) }
    }

    /** Made at the first need and kept for as long as the app is installed. */
    private suspend fun deviceId(): UUID? {
        store.snapshot?.deviceId?.let { return it }
        store.update { if (it.deviceId == null) it.copy(deviceId = UUID.randomUUID()) else it }
        return store.snapshot?.deviceId
    }
}
