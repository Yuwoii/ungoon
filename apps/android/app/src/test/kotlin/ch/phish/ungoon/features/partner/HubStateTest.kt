package ch.phish.ungoon.features.partner

import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.account.SignInMethod
import ch.phish.ungoon.data.partner.FriendSummary
import ch.phish.ungoon.data.partner.Invite
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerBackRequest
import ch.phish.ungoon.state.People
import ch.phish.ungoon.state.RequestLists
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.util.UUID

class HubStateTest {
    private val now = Instant.parse("2026-12-16T12:00:00Z")
    private val me = Account("Alex", SignInMethod.GOOGLE, needsName = false)
    private val jo = FriendSummary(UUID.randomUUID(), "Jo", isMutual = false, modulesOn = 2, openAlerts = 0)
    private val sam = FriendSummary(UUID.randomUUID(), "Sam", isMutual = true, modulesOn = 1, openAlerts = 1)

    private fun hub(partner: MyPartner = MyPartner.None, friends: List<FriendSummary> = emptyList(), known: Boolean = true, lists: RequestLists = RequestLists()) =
        HubState(People(me, partner, friends, isKnown = known), lists, showsKinds = false)

    @Test fun variantsFollowMyPartner() {
        assertEquals(HubState.Variant.NO_PARTNER, hub().variant)
        assertEquals(HubState.Variant.INVITE_PENDING, hub(MyPartner.InviteOpen(Invite("K7P2XQ9M", "", now))).variant)
        assertEquals(HubState.Variant.PAIRED, hub(MyPartner.Paired("Sam", now, isMutual = false)).variant)
        assertEquals(HubState.Variant.MUTUAL, hub(MyPartner.Paired("Sam", now, isMutual = true)).variant)
    }

    @Test fun supporterVariantOffersTheCodeUnderTheFriends() {
        assertFalse(hub().isSupporter)
        assertFalse(hub().showsCodeUnderFriends)
        assertTrue(hub(friends = listOf(jo)).isSupporter)
        assertTrue(hub(friends = listOf(jo)).showsCodeUnderFriends)
    }

    @Test fun askBackOnlyWhenKnownUnpairedNotMutualAndNothingOpen() {
        assertEquals(listOf(jo), hub(friends = listOf(jo, sam)).askBackFriends)
        // "Not known" is not "no partner": never offer anything on it.
        assertEquals(emptyList<FriendSummary>(), hub(friends = listOf(jo), known = false).askBackFriends)
        assertEquals(emptyList<FriendSummary>(), hub(MyPartner.Paired("Kim", now, false), listOf(jo)).askBackFriends)
        val open = PartnerBackRequest(UUID.randomUUID(), PartnerBackRequest.Direction.OUTGOING, "Jo", now, now)
        assertEquals(emptyList<FriendSummary>(), hub(friends = listOf(jo), lists = RequestLists(partnerBack = listOf(open))).askBackFriends)
    }
}
