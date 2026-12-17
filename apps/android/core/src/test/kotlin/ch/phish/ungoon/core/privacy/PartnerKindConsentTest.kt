package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.SnapshotJson
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

/**
 * PA-8: anything that is not an explicit yes to every kind is the overall view. Twin of Swift
 * `PartnerKindConsentTests`.
 */
class PartnerKindConsentTest {
    private val since = Instant.ofEpochSecond(1_780_000_000)
    private val none = emptySet<ModuleKind>()
    private val gambling = setOf(ModuleKind.GAMBLING)
    private val gaming = setOf(ModuleKind.GAMING)
    private val porn = setOf(ModuleKind.PORN)
    private val empty = PartnerKindConsent()
    private val agreed = empty.agree(gambling)

    private fun assertOverall(consent: PartnerKindConsent, vararg kinds: Set<ModuleKind>) {
        for (kind in kinds) assertEquals("$kind", PartnerView.OVERALL, consent.view(kind))
    }

    private fun assertPerModule(consent: PartnerKindConsent, kinds: Set<ModuleKind>) =
        assertEquals(PartnerView.PER_MODULE, consent.view(kinds))

    @Test
    fun noRecordShowsNothing() {
        assertOverall(empty, none, gambling)
        assertEquals(none, empty.newKinds(gambling))
        assertFalse("nobody is asked without a partner", empty.asksExistingPair)
    }

    @Test
    fun yesCoversTheListedKindsOnly() {
        val consent = empty.agree(gambling + porn)
        assertPerModule(consent, gambling + porn)
        assertPerModule(consent, gambling)
        assertOverall(consent, gambling + gaming)
        assertEquals(gaming, consent.newKinds(gambling + gaming))
    }

    @Test
    fun yesWithoutModulesAsksBeforeTheFirstOne() {
        val consent = empty.agree(none)
        assertEquals(porn, consent.newKinds(porn))
        assertOverall(consent, porn)
    }

    @Test
    fun refusingHidesEveryKind() {
        val consent = agreed.refuse()
        assertEquals(PartnerKindConsent.Answer.NO, consent.answer)
        assertOverall(consent, gambling, none)
        assertEquals("a no is not asked again", none, consent.newKinds(gambling + gaming))
    }

    @Test
    fun newKindThenShow() {
        val sent = agreed.willSend(gambling + gaming)
        assertEquals(gaming, sent.unagreedSentKinds)
        val shown = sent.agreeAlso(gaming)
        assertPerModule(shown, gambling + gaming)
        assertEquals(none, shown.unagreedSentKinds)
    }

    /** Its requests and alerts are still on the server. */
    @Test
    fun deletingAnUnansweredKindDoesNotReopenTheView() {
        val consent = agreed.willSend(gaming)
        assertOverall(consent, gambling)
        assertEquals(gaming, consent.newKinds(gambling))
    }

    @Test
    fun agreeAlsoNeedsAnEarlierYes() {
        assertOverall(empty.agreeAlso(gaming), gaming)
        assertOverall(empty.agreeAlso(gaming).refuse().agreeAlso(gaming), gaming)
    }

    @Test
    fun yesNeverCoversAKindThatWasNotListed() {
        val refused = empty.refuse().willSend(porn)
        assertEquals("P10-Ask has to name it", porn, refused.earlierKinds(besides = gaming))
        val consent = refused.agree(gaming)
        assertEquals(gaming, consent.agreedKinds)
        assertEquals(porn, consent.unagreedSentKinds)
        assertOverall(consent, gaming)
        assertEquals(porn, consent.newKinds(gaming))
        assertPerModule(consent.agree(gaming + porn), gaming)
    }

    @Test
    fun yesToAnEmptyListCoversNothing() {
        val consent = empty.refuse().willSend(porn).agree(none)
        assertOverall(consent, none, porn)
        assertEquals(porn, consent.newKinds(none))
    }

    /** Rows about the first kind may still be on the server. */
    @Test
    fun aSecondYesDropsWhatItDoesNotList() {
        val consent = agreed.agree(gaming)
        assertOverall(consent, gaming)
        assertEquals(gambling, consent.earlierKinds(besides = gaming))
    }

    @Test
    fun kindsFoundOnTheServerNeedAYesToo() {
        val known = agreed.noteOnServer(gambling)
        assertPerModule(known, gambling)
        val found = known.noteOnServer(gambling + porn)
        assertOverall(found, gambling)
        assertEquals(porn, found.newKinds(gambling))
    }

    @Test
    fun theAnswerBelongsToOnePairing() {
        val waiting = agreed.pairingIsGone()
        assertEquals("given while inviting", PartnerKindConsent.Answer.YES, waiting.answer)
        val bound = waiting.bind(since).bind(since.plusMillis(400))
        assertPerModule(bound, gambling)

        val other = bound.bind(since + 1.hours)
        assertNull(other.answer)
        assertOverall(other, gambling)
        assertTrue(other.asksExistingPair)

        assertEquals(empty, bound.pairingIsGone())
    }

    @Test
    fun existingPairIsAskedOnce() {
        val bound = empty.bind(since)
        assertTrue(bound.asksExistingPair)
        val asked = bound.markAskedWhilePaired()
        assertFalse(asked.asksExistingPair)
        assertOverall(asked, gambling)
        val again = asked.askAgainWhilePaired()
        assertTrue(again.asksExistingPair)
        assertFalse("answered: never asked again", again.refuse().asksExistingPair)
    }

    @Test
    fun storedViewIsUnknownWhileWriting() {
        val stored = agreed.didStore(PartnerView.PER_MODULE)
        assertEquals(PartnerView.PER_MODULE, stored.storedView)
        assertNull(stored.willStoreView().storedView)
    }

    @Test
    fun codingRoundTrip() {
        val consent = agreed.bind(since).willSend(setOf(ModuleKind.CUSTOM)).didStore(PartnerView.OVERALL)
        val text = SnapshotJson.encodeToString(PartnerKindConsent.serializer(), consent)
        assertEquals(consent, SnapshotJson.decodeFromString(PartnerKindConsent.serializer(), text))
    }

    @Test
    fun anUnreadableRecordIsNoRecord() {
        val rest = """"unagreedSentKinds":[],"wasAskedWhilePaired":true"""
        val records = listOf(
            "{}", "[]", "\"yes\"", """{"answer":"yes"}""",
            """{"answer":"maybe","agreedKinds":["porn"],$rest}""",
            """{"answer":"yes","agreedKinds":["unknown_kind"],$rest}""",
        )
        for (record in records) {
            val consent = SnapshotJson.decodeFromString(PartnerKindConsent.serializer(), record)
            assertEquals(record, empty, consent)
            assertOverall(consent, none)
        }
    }
}
