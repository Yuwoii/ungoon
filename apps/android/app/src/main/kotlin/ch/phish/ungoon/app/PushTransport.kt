package ch.phish.ungoon.app

import ch.phish.ungoon.data.account.PushAddress

/**
 * Where pushes come from. Firebase will implement this in a class of its own (owner decision still open); nothing else
 * in the app knows about Google. Its service then calls `AppGraph.pushArrived` (a message while the app is open) and
 * `AppGraph.pushAddressChanged`. A tap on a push that Android showed itself starts [ch.phish.ungoon.MainActivity] with
 * the message's data as extras, which is handled already.
 */
interface PushTransport {
    /** Null: no push on this phone, or no answer now. Asked only when there is somebody to hear from (ON-7). */
    suspend fun address(): PushAddress?
}

/** This build has no push. Answers are then found when the app is opened. */
object NoPush : PushTransport {
    override suspend fun address(): PushAddress? = null
}
