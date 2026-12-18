package ch.phish.ungoon.features.modules

import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.features.onboarding.BlockingAccess
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.util.UUID

/** Gate 2 fixes on Home: N1 (the O2/O3 answer goes on to M3) and N2 (a banner while an unlock request is out). */
class GateTwoHomeTest {
    private val now = Instant.parse("2026-12-18T10:00:00Z")

    private fun request(slot: ModuleSlot, sentMinutesAgo: Long, status: UnlockRequestStatus = UnlockRequestStatus.PENDING) =
        OutgoingUnlockRequest(UUID.randomUUID(), slot, 15, null, now.minusSeconds(sentMinutesAgo * 60), status = status)

    @Test fun onlyRequestsInFlightGetABannerNewestFirst() {
        val old = request(ModuleSlot.GAMING, sentMinutesAgo = 20)
        val fresh = request(ModuleSlot.SOCIAL, sentMinutesAgo = 2)
        val expired = request(ModuleSlot.PORN, sentMinutesAgo = 40)
        val denied = request(ModuleSlot.GAMBLING, sentMinutesAgo = 5, status = UnlockRequestStatus.DENIED)
        val banners = HomeRules.unlockBanners(listOf(old, expired, denied, fresh), now)
        assertEquals(listOf(fresh, old), banners.map { it.first })
        assertTrue(banners.all { it.second is UnlockRequestPhase.Waiting })
    }

    @Test fun anApprovedAccessAnswerOpensThePickerForTheWaitingModule() {
        val snapshot = DeviceSnapshot(awaitingAccessSlots = setOf(ModuleSlot.PORN, ModuleSlot.GAMING))
        assertEquals(ModuleSlot.GAMING, HomeRules.slotAfterAccess(BlockingAccess.APPROVED, snapshot))
        assertNull(HomeRules.slotAfterAccess(BlockingAccess.DENIED, snapshot))
        assertNull(HomeRules.slotAfterAccess(BlockingAccess.CANCELLED, snapshot))
        assertNull(HomeRules.slotAfterAccess(BlockingAccess.APPROVED, DeviceSnapshot()))
    }
}
