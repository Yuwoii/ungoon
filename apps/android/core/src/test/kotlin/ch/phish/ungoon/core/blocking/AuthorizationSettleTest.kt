package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.blocking.BlockingAuthorization.APPROVED
import ch.phish.ungoon.core.blocking.BlockingAuthorization.DENIED
import ch.phish.ungoon.core.blocking.BlockingAuthorization.NOT_DETERMINED
import ch.phish.ungoon.core.seconds
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Duration
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** Twin of Swift's `AuthorizationSettleTests`. Nothing here suspends for real, so no coroutine library is needed. */
class AuthorizationSettleTest {
    private class Probe(val answers: List<BlockingAuthorization>, val last: BlockingAuthorization) {
        var reads = 0
        val pauses = mutableListOf<Duration>()

        fun settle(rule: AuthorizationSettle = AuthorizationSettle.standard): BlockingAuthorization {
            var result: Result<BlockingAuthorization>? = null
            val run: suspend () -> BlockingAuthorization = {
                rule.settled(read = { answers.getOrElse(reads++) { last } }, pause = { pauses += it })
            }
            run.startCoroutine(Continuation(EmptyCoroutineContext) { result = it })
            return checkNotNull(result).getOrThrow()
        }
    }

    private val step = Duration.ofMillis(300)

    @Test
    fun approvedCountsAtOnce() {
        val probe = Probe(emptyList(), APPROVED)
        assertEquals(APPROVED, probe.settle())
        assertEquals(1, probe.reads)
        assertEquals(emptyList<Duration>(), probe.pauses)
    }

    @Test
    fun aNoIsReadAgainAndApprovedEndsIt() {
        for (first in listOf(NOT_DETERMINED, DENIED)) {
            val probe = Probe(listOf(first, first), APPROVED)
            assertEquals(APPROVED, probe.settle())
            assertEquals(listOf(step, step), probe.pauses)
        }
    }

    @Test
    fun aNoCountsOnlyAfterTheWholeWindow() {
        for (status in listOf(NOT_DETERMINED, DENIED)) {
            val probe = Probe(emptyList(), status)
            assertEquals(status, probe.settle())
            assertEquals(11, probe.reads)
            assertEquals(3.seconds, probe.pauses.reduce(Duration::plus))
        }
        assertEquals(APPROVED, Probe(List(10) { DENIED }, APPROVED).settle())
        assertEquals(DENIED, Probe(listOf(NOT_DETERMINED), DENIED).settle())
    }

    @Test
    fun oddWindows() {
        assertEquals(10, AuthorizationSettle.standard.rereadLimit)
        assertEquals(3, AuthorizationSettle(Duration.ofMillis(400), 1.seconds).rereadLimit)
        // Below a millisecond there is still no division by zero.
        assertEquals(4, AuthorizationSettle(Duration.ofNanos(300), Duration.ofNanos(1_000)).rereadLimit)
        for (rule in listOf(AuthorizationSettle(step, Duration.ZERO), AuthorizationSettle(Duration.ZERO, 3.seconds))) {
            val probe = Probe(emptyList(), DENIED)
            assertEquals(DENIED, probe.settle(rule))
            assertEquals(1, probe.reads)
        }
    }

    @Test
    fun bothPermissionsAreNeeded() {
        assertEquals(APPROVED, BlockingAuthorization.of(usageAccess = true, overlay = true, wasEverApproved = false))
        assertEquals(DENIED, BlockingAuthorization.of(usageAccess = true, overlay = false, wasEverApproved = true))
        assertEquals(DENIED, BlockingAuthorization.of(usageAccess = false, overlay = true, wasEverApproved = true))
        assertEquals(
            NOT_DETERMINED,
            BlockingAuthorization.of(usageAccess = false, overlay = true, wasEverApproved = false),
        )
    }
}
