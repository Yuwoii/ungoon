package ch.phish.ungoon.data.partner

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class InviteCodeTest {
    @Test
    fun `typing leaves only what a code can hold`() {
        assertEquals("K7P2XQ9M", InviteCode.normalise("k7p2-xq9m"))
        assertEquals("K7P2", InviteCode.normalise(" k7 p2 01OIL"))
        assertEquals("K7P2XQ9M", InviteCode.normalise("K7P2XQ9MABC"))
        assertEquals("K7P2-XQ9M", InviteCode.display("K7P2XQ9M"))
        assertEquals("K7P2", InviteCode.display("K7P2"))
        assertTrue(InviteCode.isComplete("K7P2XQ9M"))
        assertFalse(InviteCode.isComplete("K7P2XQ9"))
        assertFalse(InviteCode.isComplete("K7P2XQ90"))
    }

    @Test
    fun `a pasted message or link gives its code`() {
        val texts = listOf(
            "K7P2XQ9M", " k7p2-xq9m\n", "Be my partner on Loggout. My code: K7P2-XQ9M (24 hours)",
            "https://example.org/i/K7P2XQ9M", "Open https://example.org/i/k7p2-xq9m?x=1 please",
        )
        texts.forEach { assertEquals(it, "K7P2XQ9M", InviteCode.extract(it)) }
    }

    /** The same answers as Swift's `extract`; more cases are in `testvectors/invite.json`. */
    @Test
    fun `the code is found by words`() {
        assertEquals("T8TFP99U", InviteCode.extract("https://example.org/i/ t8tfp99u"))
        assertEquals("K7P2XQ9M", InviteCode.extract("-K7P2 - code: K7P2-XQ9M."))
        // A letter outside A-Z belongs to the word, also when its accent is a character of its own.
        assertEquals("MYCDECNX", InviteCode.extract("my code CNXX-94KG\u00FC"))
        assertEquals("MYCDECNX", InviteCode.extract("my code CNXX-94KGu\u0308"))
    }

    @Test
    fun `text without a code is taken as typed`() {
        assertEquals("K7P2", InviteCode.extract("K7P2"))
        assertEquals("", InviteCode.extract(""))
    }
}
