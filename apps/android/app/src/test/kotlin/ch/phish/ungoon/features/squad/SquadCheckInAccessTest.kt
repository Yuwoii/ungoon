package ch.phish.ungoon.features.squad

import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.state.SquadState
import org.junit.Assert.assertEquals
import org.junit.Test

/** K4 says "not open" only when the squad is known to be missing or forming; a failed read says why it failed. */
class SquadCheckInAccessTest {
    private fun squad(phase: SquadPhase) = SquadOverview(phase, SquadRole.OWNER, 3, null, null, null, null, emptyList())

    @Test fun anUnreadSquadOfflineSaysOfflineNotNotOpen() {
        assertEquals(
            CheckInAccess.Unreadable(SquadError.Offline),
            checkInAccess(SquadState(isIn = null, overview = null, error = SquadError.Offline)),
        )
        assertEquals(
            CheckInAccess.Unreadable(SquadError.Server),
            checkInAccess(SquadState(isIn = true, overview = null, error = SquadError.Server)),
        )
    }

    @Test fun notOpenOnlyWhenKnown() {
        assertEquals(CheckInAccess.NotOpen, checkInAccess(SquadState(isIn = false)))
        assertEquals(CheckInAccess.NotOpen, checkInAccess(SquadState(isIn = true, overview = squad(SquadPhase.FORMING))))
        assertEquals(CheckInAccess.NotOpen, checkInAccess(SquadState(isIn = false, error = SquadError.NotSignedIn)))
    }

    @Test fun activeOrStillReadingAsks() {
        assertEquals(CheckInAccess.Open, checkInAccess(SquadState()))
        assertEquals(CheckInAccess.Open, checkInAccess(SquadState(isIn = true, overview = squad(SquadPhase.ACTIVE))))
        // A stale overview stays usable while offline (K1-Offline shows it too).
        assertEquals(
            CheckInAccess.Open,
            checkInAccess(SquadState(isIn = true, overview = squad(SquadPhase.ACTIVE), error = SquadError.Offline)),
        )
    }
}
