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
}
