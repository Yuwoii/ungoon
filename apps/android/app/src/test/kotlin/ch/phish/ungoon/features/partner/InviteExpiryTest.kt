package ch.phish.ungoon.features.partner

import ch.phish.ungoon.data.partner.Invite
import ch.phish.ungoon.features.squad.SquadHome
import ch.phish.ungoon.features.squad.StartSquad
import ch.phish.ungoon.state.SquadState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.Duration
import java.time.Instant

/** Gate 2 P3-Expired (N5): an open P3-Ready turns into P3-Expired at the invite's end. */
class InviteExpiryTest {
    private val now = Instant.parse("2026-12-18T10:00:00Z")
    private val ready = InviteStep.Ready(Invite("K7P2XQ9M", "", now.plusSeconds(90)))

    @Test fun readyExpiresAtItsEnd() {
        assertEquals(ready, ready.at(now))
        assertEquals(InviteStep.Expired, ready.at(now.plusSeconds(90)))
        assertEquals(InviteStep.Kinds, InviteStep.Kinds.at(now.plusSeconds(999)))
    }

    @Test fun itLooksAgainAtMostEveryMinute() {
        assertEquals(Duration.ofMinutes(1), ready.nextLookIn(now))
        assertEquals(Duration.ofSeconds(30), ready.nextLookIn(now.plusSeconds(60)))
        assertEquals(Duration.ZERO, ready.nextLookIn(now.plusSeconds(200)))
        assertNull(InviteStep.Expired.nextLookIn(now))
    }

    /** Gate 2 N7: P1's squad entries show K1-Removed first while a removal is unseen, as on the iPhone. */
    @Test fun squadEntriesGoThroughK1WhileARemovalIsUnseen() {
        assertEquals(SquadHome, squadEntry(SquadState(wasRemoved = true), StartSquad))
        assertEquals(StartSquad, squadEntry(SquadState(), StartSquad))
        assertEquals(AcceptInvite, squadEntry(SquadState(), AcceptInvite))
    }
}
