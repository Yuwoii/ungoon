package ch.phish.ungoon.features.help

import ch.phish.ungoon.state.Journal
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Duration

class HelpLogicTest {
    @Test fun aNewPromptEveryTwoMinutes() {
        assertEquals(0, promptIndex(Journal.guide))
        assertEquals(0, promptIndex(Journal.guide.minusSeconds(119)))
        assertEquals(1, promptIndex(Journal.guide.minusSeconds(120)))
        assertEquals(4, promptIndex(Duration.ofSeconds(30)))
        assertEquals(4, promptIndex(Duration.ZERO))
    }

    @Test fun waitsAreMinutesAndSeconds() {
        assertEquals("0:05", minutesAndSeconds(5))
        assertEquals("10:00", minutesAndSeconds(600))
    }

    @Test fun talkBackReadsNumbersDigitByDigit() {
        assertEquals("1 4 3", HelplineWords.digits("143"))
    }

    /** Gate 2 X4-Importing: the bar follows the copied part of the video, never outside 0..1. */
    @Test fun importProgressIsAShareOfTheLength() {
        assertEquals(0f, importProgress(5_000_000, 0), 0f)
        assertEquals(0.5f, importProgress(5_000_000, 10_000_000), 0.0001f)
        assertEquals(1f, importProgress(12_000_000, 10_000_000), 0f)
        assertEquals(0f, importProgress(-1, 10_000_000), 0f)
    }
}
