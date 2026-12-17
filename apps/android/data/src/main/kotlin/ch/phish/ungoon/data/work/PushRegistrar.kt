package ch.phish.ungoon.data.work

import ch.phish.ungoon.data.account.PushAddress
import ch.phish.ungoon.data.account.PushRegistration
import java.security.MessageDigest
import java.util.UUID

/** What to do about the push address on the server now. */
sealed interface PushAction {
    data object None : PushAction

    /** Ask Firebase (once per process). Only now is Firebase needed at all. */
    data object RequestAddress : PushAction
    data class Upload(val registration: PushRegistration) : PushAction

    /** `unregister_device_token`. */
    data object Remove : PushAction
}

data class PushSituation(
    val isSignedIn: Boolean,
    val isNotificationAllowed: Boolean,
    /** A partner, an open invite, a friend I support or a squad. Null = not known yet, e.g. after an offline start. */
    val hasRelationship: Boolean?,
)

/**
 * ON-7: the server gets an address only for somebody who is signed in, allowed notifications and has anybody to hear
 * from. The address itself stays in memory; the disk keeps a digest (`DeviceSnapshot.pushMarker`).
 */
class PushRegistrar {
    private var address: PushAddress? = null
    private var isRequested = false
    private var uploaded: PushAddress? = null

    /** [marker]: the stored one; null = the server has no address of this installation. */
    @Synchronized
    fun plan(situation: PushSituation, deviceId: UUID, marker: String?): PushAction {
        // Without a session nothing can be written or removed, so signing out removes it first.
        if (!situation.isSignedIn || situation.hasRelationship == null) return PushAction.None
        if (!situation.hasRelationship) return if (marker == null) PushAction.None else PushAction.Remove
        if (!situation.isNotificationAllowed) return PushAction.None
        val current = address ?: return if (isRequested) PushAction.None else PushAction.RequestAddress
        // Once per process even if unchanged: the server drops addresses Firebase calls dead.
        return if (uploaded == current) PushAction.None else PushAction.Upload(PushRegistration(deviceId, current))
    }

    @Synchronized
    fun noteRequested() {
        isRequested = true
    }

    /** Firebase did not answer; the next occasion may ask again. */
    @Synchronized
    fun noteRequestFailed() {
        isRequested = address != null
    }

    /** From the request, or whenever Firebase hands out a new one. */
    @Synchronized
    fun receive(address: PushAddress) {
        isRequested = true
        if (address.isValid) this.address = address
    }

    /** Returns the marker to store. */
    @Synchronized
    fun noteUploaded(registration: PushRegistration): String {
        uploaded = registration.address
        return marker(registration.address)
    }

    /** Removed, or signed out: the next account uploads it again. Store null as the marker. */
    @Synchronized
    fun noteRemoved() {
        uploaded = null
    }

    override fun toString(): String = "PushRegistrar(hasAddress=${address != null})"

    companion object {
        internal fun marker(address: PushAddress): String = MessageDigest.getInstance("SHA-256")
            .digest("${address.value}|${address.kind.name}".toByteArray())
            .joinToString("") { "%02x".format(it) }
    }
}
