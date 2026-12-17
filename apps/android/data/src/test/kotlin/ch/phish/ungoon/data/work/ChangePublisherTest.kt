package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.partner.PartnerError
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class ChangePublisherTest {
    private val publisher = ChangePublisher<List<Int>>()
    private var value = listOf(1)
    private val sent = mutableListOf<List<Int>>()
    private var answer: suspend () -> Outcome<Unit, PartnerError> = { Outcome.ok }

    private suspend fun publish(isAllowed: Boolean = true) =
        publisher.publishIfNeeded({ isAllowed }, { value }) {
            sent += it
            answer()
        }

    @Test
    fun `sends only what changed`() = runTest {
        repeat(3) { publish() }
        value = listOf(1, 2)
        publish()
        publish(isAllowed = false)
        assertEquals(listOf(listOf(1), listOf(1, 2)), sent)
        assertEquals(listOf(1, 2), publisher.published)
    }

    @Test
    fun `nothing goes out while it is not allowed`() = runTest {
        publish(isAllowed = false)
        assertEquals(emptyList<Any>(), sent)
        publish()
        assertEquals(1, sent.size)
    }

    @Test
    fun `a failure is tried again at the next occasion, not at once`() = runTest {
        answer = { Outcome.Refused(PartnerError.Offline) }
        publish()
        assertEquals(1, sent.size)
        assertNull(publisher.published)
        answer = { Outcome.ok }
        publish()
        assertEquals(2, sent.size)
    }

    @Test
    fun `going back to the old value after a failure sends nothing`() = runTest {
        publish()
        value = listOf(2)
        answer = { Outcome.Refused(PartnerError.Server) }
        publish()
        value = listOf(1)
        publish()
        assertEquals(listOf(listOf(1), listOf(2)), sent)
    }

    @Test
    fun `a change while sending goes out afterwards, one upload at a time`() = runTest {
        val hold = CompletableDeferred<Unit>()
        answer = {
            hold.await()
            Outcome.ok
        }
        val first = launch { publish() }
        runCurrent()
        value = listOf(2)
        publish()
        value = listOf(3)
        publish()
        assertEquals(listOf(listOf(1)), sent)
        hold.complete(Unit)
        first.join()
        assertEquals(listOf(listOf(1), listOf(3)), sent)
    }

    @Test
    fun `an upload under way while unpairing does not count for the next partner`() = runTest {
        val hold = CompletableDeferred<Unit>()
        answer = {
            hold.await()
            Outcome.ok
        }
        val first = launch { publish() }
        runCurrent()
        publisher.forget()
        hold.complete(Unit)
        first.join()
        assertEquals("sent again for the next one", listOf(listOf(1), listOf(1)), sent)
        assertEquals(listOf(1), publisher.published)
    }

    // PA-8

    @Test
    fun `what was added while asking for permission is asked about before it goes out`() = runTest {
        val hold = CompletableDeferred<Unit>()
        val cleared = mutableListOf<List<Int>>()
        suspend fun publish() = publisher.publishIfNeeded(
            isAllowed = {
                cleared += it
                hold.await()
                true
            },
            current = { value },
            send = {
                assertEquals("only what was cleared", cleared.last(), it)
                sent += it
                Outcome.ok
            },
        )
        val first = launch { publish() }
        runCurrent()
        value = listOf(1, 2)
        publish()
        hold.complete(Unit)
        first.join()
        assertEquals(listOf(listOf(1), listOf(1, 2)), cleared)
        assertEquals(cleared, sent)
    }

    @Test
    fun `a permission from before the unpairing does not count afterwards`() = runTest {
        val hold = CompletableDeferred<Unit>()
        var hasPartner = true
        val first = launch {
            publisher.publishIfNeeded(
                isAllowed = { hasPartner.also { hold.await() } },
                current = { value },
                send = {
                    sent += it
                    Outcome.ok
                },
            )
        }
        runCurrent()
        hasPartner = false
        publisher.forget()
        hold.complete(Unit)
        first.join()
        assertEquals(emptyList<Any>(), sent)
    }

    @Test
    fun `a cancelled upload does not block the next one`() = runTest {
        answer = { CompletableDeferred<Outcome<Unit, PartnerError>>().await() }
        val first = launch { publish() }
        runCurrent()
        first.cancelAndJoin()
        answer = { Outcome.ok }
        publish()
        assertEquals(listOf(1), publisher.published)
    }
}
