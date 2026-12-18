package ch.phish.ungoon.features.partner

import androidx.activity.ComponentActivity
import androidx.annotation.StringRes
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavHostController
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerBackRequest
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerRequest
import ch.phish.ungoon.data.partner.PartnerRequestDetail
import ch.phish.ungoon.data.partner.RequestAnswer
import ch.phish.ungoon.fake.FakeApp
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.Duration
import java.util.UUID

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class PartnerFlowsTest {
    @get:Rule(order = 0) val look = LookRule()

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var nav: NavHostController

    private fun app(setup: FakeApp.() -> Unit = {}): FakeApp = runBlocking {
        FakeApp().apply {
            setup()
            seedModules()
            core.lifecycle.refresh()
        }
    }

    private fun show(app: FakeApp, start: Any) {
        compose.setContent { PartnerHost(app.core, start) { nav = it } }
        compose.waitForIdle()
    }

    private fun text(@StringRes id: Int, vararg args: Any) = compose.activity.getString(id, *args)

    private fun node(value: String, substring: Boolean = false): SemanticsNodeInteraction =
        compose.onNodeWithText(value, substring = substring, useUnmergedTree = true).performScrollTo()

    private fun tap(value: String) {
        node(value).performClick()
        compose.waitForIdle()
    }

    @Test fun inviteAsksKindsFirstThenShowsTheCode() {
        val app = app { signIn() }
        show(app, PartnerHub)
        tap(text(R.string.partner_invite_a_partner))
        node(text(R.string.partner_show_your_module_kinds_to_your_partner))
        tap(text(R.string.partner_dont_show_kinds))
        node("Q4ZK-8M2T")
        assertTrue(app.partners.partner is MyPartner.InviteOpen)
    }

    @Test fun noInviteWhileTheAnswerIsNotStored() {
        val app = app { signIn() }
        show(app, InvitePartner)
        app.accounts.isOffline = true
        tap(text(R.string.partner_show_module_kinds))
        node(text(R.string.common_couldnt_save_it_try_again))
        assertEquals(MyPartner.None, app.partners.partner)
    }

    @Test fun offlineAndOtherFailuresAreWordedApart() {
        val app = app { signIn() }
        show(app, InvitePartner)
        app.partners.nextError = PartnerError.Offline
        tap(text(R.string.partner_dont_show_kinds))
        node(text(R.string.partner_youre_offline_invites_need_a_connection))
        app.partners.nextError = PartnerError.Server
        tap(text(R.string.common_try_again))
        node(text(R.string.partner_couldnt_make_an_invite_try_again_in))
    }

    @Test fun signedOutInviteStartsWithSignIn() {
        show(app(), InvitePartner)
        node(text(R.string.partner_pairing_needs_an_account_so_your_partner))
    }

    @Test fun acceptingACodeMakesMeTheirPartner() {
        val app = app { signIn() }
        show(app, AcceptInvite)
        compose.onNode(hasSetTextAction()).performTextInput("k7p2 xq9m")
        tap(text(R.string.common_continue))
        node(text(R.string.partner_yes_im_in))
        tap(text(R.string.partner_yes_im_in))
        assertTrue(app.partners.friendList.any { it.displayName == "Alex" })
    }

    @Test fun aWrongCodeSaysOneThing() {
        show(app { signIn() }, AcceptInvite)
        compose.onNode(hasSetTextAction()).performTextInput("AAAAAAAA")
        tap(text(R.string.common_continue))
        node(text(R.string.common_that_code_doesnt_work_ask_for_a))
    }

    @Test fun approvingAnUnlockSendsTheAskedMinutes() {
        val id = UUID.randomUUID()
        val app = app { befriend("Jo") }
        app.partners.requestsToMe += PartnerRequest(
            id, "Jo", ModuleSlot.GAMING, PartnerRequestDetail.Unlock(15, UnlockPresetReason.WORK),
            app.clock.wall, app.clock.wall + Duration.ofMinutes(30),
        )
        show(app, AnswerRequest(id.toString()))
        node(text(R.string.partner_for_min_2, "Gaming", "15", "Work"))
        tap(text(R.string.partner_approve_min, "15"))
        assertEquals(RequestAnswer.Approve(null), app.partners.answers[id])
        node(text(R.string.partner_you_approved_min_at, "15", "").removeSuffix("."), substring = true)
    }

    @Test fun aGoneRequestSaysNothingToDo() {
        show(app { befriend("Jo") }, AnswerRequest(UUID.randomUUID().toString()))
        node(text(R.string.common_this_was_already_answered_withdrawn_or_expired))
    }

    @Test fun unpairIsNeverGatedAndSaysItWasTold() {
        val app = app { pair("Sam") }
        show(app, Unpair(MINE))
        node(text(R.string.partner_will_be_told_that_you_unpaired_they, "Sam"))
        tap(text(R.string.partner_unpair))
        node(text(R.string.partner_youre_no_longer_paired_with_they_were, "Sam"))
        assertEquals(MyPartner.None, app.partners.partner)
    }

    @Test fun partnerBackCanBeAcceptedFromTheList() {
        val app = app { befriend("Jo") }
        app.partners.backRequests += PartnerBackRequest(
            UUID.randomUUID(), PartnerBackRequest.Direction.INCOMING, "Jo", app.clock.wall, app.clock.wall + Duration.ofDays(7),
        )
        show(app, Requests)
        node(text(R.string.partner_asks_you_to_be_their_partner_too, "Jo"))
        tap(text(R.string.common_accept))
        assertTrue(app.partners.backRequests.isEmpty())
    }

    @Test fun hubListsPartnerAndFriendsAndOpensAFriend() {
        val app = app {
            pair("Sam")
            befriend("Jo")
        }
        show(app, PartnerHub)
        node("Sam · ", substring = true)
        node(text(R.string.partner_unpair))
        tap("Jo")
        assertTrue(nav.currentDestination!!.hasRoute(FriendOverview::class))
    }
    @Test fun cancellingTheOpenInviteFromTheHubEndsIt() {
        val app = app { signIn() }
        show(app, PartnerHub)
        tap(text(R.string.partner_invite_a_partner))
        tap(text(R.string.partner_dont_show_kinds))
        nav.popBackStack()
        compose.waitForIdle()
        tap(text(R.string.common_cancel))
        assertEquals(MyPartner.None, app.partners.partner)
        node(text(R.string.partner_invite_a_partner))
    }

    @Test fun requestsOfflineKeepTheListAndSaySo() {
        val id = UUID.randomUUID()
        val app = app { befriend("Jo") }
        app.partners.requestsToMe += PartnerRequest(
            id, "Jo", ModuleSlot.GAMING, PartnerRequestDetail.Unlock(15, null), app.clock.wall, app.clock.wall + Duration.ofMinutes(30),
        )
        runBlocking { app.core.requests.refresh() }
        app.partners.isOffline = true
        show(app, Requests)
        node(text(R.string.partner_youre_offline_this_list_may_be_out))
        assertEquals(listOf(id), app.core.requests.state.value.incoming.map { it.id })
    }

    @Test fun acceptFailuresSayOfflineOnlyWithoutAConnection() {
        val app = app { signIn() }
        show(app, AcceptInvite)
        compose.onNode(hasSetTextAction()).performTextInput("K7P2XQ9M")
        tap(text(R.string.common_continue))
        app.partners.nextError = PartnerError.Server
        tap(text(R.string.partner_yes_im_in))
        node(text(R.string.common_that_didnt_work_try_again_in_a))
        app.partners.nextError = PartnerError.Offline
        tap(text(R.string.partner_yes_im_in))
        node(text(R.string.common_youre_offline_partner_features_need_a_connection))
        assertTrue(app.partners.friendList.isEmpty())
    }
}
