package ch.phish.ungoon.state

import ch.phish.ungoon.core.rules.ModuleSlot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PresenterTest {
    private val presenter = Presenter()
    private val sheet = AppSheet.PrePrompt(PrePromptTrigger.PAIRING)

    @Test fun theSameWishTwiceIsTwoWishes() {
        presenter.go(AppRoute.GetHelp(ModuleSlot.SOCIAL))
        val first = presenter.state.value.route!!
        presenter.go(AppRoute.GetHelp(ModuleSlot.SOCIAL))
        val second = presenter.state.value.route!!
        assertTrue(first != second)
        // Late news about the first must not swallow the second.
        presenter.routeDone(first)
        assertEquals(second, presenter.state.value.route)
        presenter.routeDone(second)
        assertNull(presenter.state.value.route)
    }

    @Test fun onlyGetHelpComesOverT6() {
        presenter.go(AppRoute.Takeover)
        presenter.go(AppRoute.Home)
        assertEquals(AppRoute.Takeover, presenter.state.value.route?.route)
        presenter.go(AppRoute.GetHelp(null))
        assertEquals(AppRoute.GetHelp(null), presenter.state.value.route?.route)
    }

    @Test fun aQuestionNeedsAFreeScreen() {
        var free = 0
        presenter.onFree = { free += 1 }
        presenter.coverChanged(isOpen = true)
        assertFalse(presenter.offer(sheet))
        presenter.hold(this)
        presenter.coverChanged(isOpen = false)
        assertEquals(0, free)
        presenter.release(this)
        assertEquals(1, free)
        assertTrue(presenter.offer(sheet))
        assertFalse(presenter.offer(AppSheet.ConsentExistingPair))
    }

    @Test fun aWishTakesAQuestionOffTheScreen() {
        val taken = mutableListOf<AppSheet>()
        presenter.onSheetTakenAway = taken::add
        presenter.offer(sheet)
        presenter.go(AppRoute.Takeover)
        assertEquals(listOf<AppSheet>(sheet), taken)
        assertNull(presenter.state.value.sheet)
    }

    @Test fun t6ComesWhenGetHelpIsClosed() {
        presenter.go(AppRoute.Takeover)
        presenter.go(AppRoute.GetHelp(null))
        presenter.coverChanged(isOpen = false)
        assertEquals(AppRoute.GetHelp(null), presenter.state.value.route?.route)
        presenter.routeDone(presenter.state.value.route!!)
        presenter.coverChanged(isOpen = true, isHelp = true)
        assertNull(presenter.state.value.route)
        presenter.coverChanged(isOpen = false)
        assertEquals(AppRoute.Takeover, presenter.state.value.route?.route)
        presenter.routeDone(presenter.state.value.route!!)
        presenter.coverChanged(isOpen = true)
        presenter.coverChanged(isOpen = false)
        assertNull(presenter.state.value.route)
    }
}
