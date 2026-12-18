package ch.phish.ungoon.features.partner

import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.annotation.StringRes
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.navigation.NavHostController
import ch.phish.ungoon.R
import ch.phish.ungoon.core.privacy.PartnerKindConsent
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UnlockCounts
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.data.fake.FakeSquadService
import ch.phish.ungoon.data.partner.FriendModule
import ch.phish.ungoon.data.partner.FriendOverview as Overview
import ch.phish.ungoon.data.partner.FriendSharing
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerRequest
import ch.phish.ungoon.data.partner.PartnerRequestDetail
import ch.phish.ungoon.fake.FakeApp
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.Duration
import java.util.UUID

/** One test per finding of the two partner reviews (2026-12-18). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class PartnerReviewFixesTest {
    @get:Rule(order = 0) val look = LookRule()

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var nav: NavHostController

    private fun app(setup: suspend FakeApp.() -> Unit = { seedModules() }): FakeApp = runBlocking {
        FakeApp().apply {
            setup()
            core.lifecycle.refresh()
        }
    }

    private fun show(app: FakeApp, start: Any) {
        compose.setContent { PartnerHost(app.core, start) { nav = it } }
        compose.waitForIdle()
    }

    private fun restorable(app: FakeApp, start: Any): StateRestorationTester =
        StateRestorationTester(compose).also { tester ->
            tester.setContent { PartnerHost(app.core, start) { nav = it } }
            compose.waitForIdle()
        }

    private fun text(@StringRes id: Int, vararg args: Any) = compose.activity.getString(id, *args)

    private fun node(value: String, substring: Boolean = false): SemanticsNodeInteraction =
        compose.onNodeWithText(value, substring = substring, useUnmergedTree = true).performScrollTo()

    private fun exists(value: String) =
        compose.onAllNodes(androidx.compose.ui.test.hasText(value), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun tap(value: String) {
        node(value).performClick()
        compose.waitForIdle()
    }

    private val isSecure: Boolean
        get() = compose.activity.window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE != 0

    // Finding 1: the yes covers exactly the listed rows.

    @Test fun inviteAgreesOnlyToTheListedKindsNeverAnOldOne() {
        val app = app {
            signIn()
            // Agreed with an earlier partner, then the Porn module was deleted.
            seed { it.copy(partnerConsent = PartnerKindConsent().agree(setOf(ModuleKind.PORN, ModuleKind.GAMING))) }
            seedModules(standardModules().filter { it.id != ModuleSlot.PORN })
        }
        show(app, InvitePartner)
        tap(text(R.string.partner_show_module_kinds))
        val consent = app.core.device.snapshot!!.partnerConsent
        assertEquals(app.core.consent.deviceKinds, consent.agreedKinds)
        assertFalse(ModuleKind.PORN in consent.agreedKinds)
        // Adding Porn again must ask (P10-NewKind).
        assertTrue(ModuleKind.PORN in consent.newKinds(app.core.consent.deviceKinds + ModuleKind.PORN))
    }

    // Finding 2: P4-Squad says what the squad sees before Join.

    private fun squadApp() = app {
        signIn()
        seedModules()
        squads.squadInvites["SQUADTE3"] = listOf(FakeSquadService.Person(UUID.randomUUID(), "Kim", joinedAt = clock.wall))
    }

    private fun openSquadConfirm(app: FakeApp) {
        show(app, AcceptInvite)
        compose.onNode(hasSetTextAction()).performTextInput("SQUADTE3")
        tap(text(R.string.common_continue))
    }

    @Test fun squadConfirmListsWhatTheSquadSees() {
        val app = squadApp()
        openSquadConfirm(app)
        node(text(R.string.squad_your_squad_will_see))
        node("· " + text(R.string.squad_your_weekly_check_in))
        node(text(R.string.squad_your_streak_can_show_that_a_relapse))
        node(text(R.string.squad_your_streak_is_shared_unless_you_turn))
        // One TalkBack element: "your name, …, 4 items".
        val spoken = listOf(
            R.string.squad_your_name, R.string.squad_your_weekly_check_in, R.string.squad_your_answer_if_you_share_it,
            R.string.squad_one_streak_number_if_shared,
        ).joinToString(", ") { text(it) } + ", " + compose.activity.resources.getQuantityString(R.plurals.squad_n_items, 4, 4)
        compose.onNode(hasContentDescription(spoken)).assertExists()
    }

    @Test fun squadJoinOfflineSaysSquadsNeedAConnection() {
        val app = squadApp()
        openSquadConfirm(app)
        app.squads.isOffline = true
        tap(text(R.string.squad_join))
        node(text(R.string.squad_youre_offline_squads_need_a_connection))
    }

    // Finding 3: P10-Ask as a sheet has no close button.

    @Test fun askBackSheetHasNoCloseButton() {
        val app = app {
            befriend("Jo")
            seedModules()
        }
        show(app, PartnerHub)
        tap(text(R.string.partner_ask_to_be_my_partner_too, "Jo"))
        node(text(R.string.partner_dont_show_kinds))
        compose.onNode(hasContentDescription(text(R.string.common_close))).assertDoesNotExist()
    }

    // Finding 4: a stale ask-back reads the partner state again.

    @Test fun askBackRefusedForOwnPartnerReadsThePartnerAgain() {
        val app = app {
            befriend("Jo")
            seedModules()
        }
        show(app, PartnerHub)
        // Paired on another phone meanwhile: this hub does not know yet.
        app.partners.partner = MyPartner.Paired("Sam", app.clock.wall, isMutual = false)
        tap(text(R.string.partner_ask_to_be_my_partner_too, "Jo"))
        tap(text(R.string.partner_dont_show_kinds))
        compose.waitForIdle()
        node("Sam · ", substring = true)
        assertFalse(exists(text(R.string.partner_ask_to_be_my_partner_too, "Jo")))
    }

    // Finding 5: state survives a rotation.

    @Test fun unpairDoneSurvivesARotation() {
        val app = app {
            pair("Sam")
            seedModules()
        }
        val tester = restorable(app, Unpair(MINE))
        tap(text(R.string.partner_unpair))
        node(text(R.string.partner_youre_no_longer_paired_with_they_were, "Sam"))
        tester.emulateSavedInstanceStateRestore()
        compose.waitForIdle()
        node(text(R.string.partner_youre_no_longer_paired_with_they_were, "Sam"))
        assertFalse(exists(text(R.string.partner_unpair_from_2, "Sam")))
    }

    @Test fun acceptConfirmSurvivesARotation() {
        val app = app {
            signIn()
            seedModules()
        }
        val tester = restorable(app, AcceptInvite)
        compose.onNode(hasSetTextAction()).performTextInput("K7P2XQ9M")
        tap(text(R.string.common_continue))
        node(text(R.string.partner_yes_im_in))
        tester.emulateSavedInstanceStateRestore()
        compose.waitForIdle()
        tap(text(R.string.partner_yes_im_in))
        assertTrue(app.partners.friendList.any { it.displayName == "Alex" })
    }

    @Test fun inviteCodeSurvivesARotationWithoutANewInvite() {
        val app = app {
            signIn()
            seedModules()
        }
        val tester = restorable(app, InvitePartner)
        tap(text(R.string.partner_dont_show_kinds))
        node("Q4ZK-8M2T")
        val invite = app.partners.partner
        tester.emulateSavedInstanceStateRestore()
        compose.waitForIdle()
        node("Q4ZK-8M2T")
        assertFalse(exists(text(R.string.partner_dont_show_kinds)))
        assertEquals(invite, app.partners.partner)
    }

    // Finding 6: every screen with a friend's kinds is private.

    private fun friendApp(): Pair<FakeApp, UUID> {
        lateinit var jo: UUID
        val app = app {
            jo = befriend("Jo").id
            seedModules()
            partners.overviews[jo] = Overview(
                partners.friendList.first(), clock.wall - Duration.ofHours(2), 36,
                FriendSharing.PerModule(listOf(FriendModule(ModuleSlot.GAMBLING, true, Level.LOCKDOWN, null, StreakSummary(4, 4)))),
                null, UnlockCounts(0, 0, 0), 0,
            )
        }
        return app to jo
    }

    @Test fun hubIsPrivate() {
        show(app { befriend("Jo"); seedModules() }, PartnerHub)
        assertTrue(isSecure)
    }

    @Test fun friendOverviewIsPrivate() {
        val (app, jo) = friendApp()
        show(app, FriendOverview(jo.toString()))
        assertTrue(isSecure)
    }

    @Test fun alertsArePrivate() {
        val (app, jo) = friendApp()
        show(app, FriendAlerts(jo.toString()))
        assertTrue(isSecure)
    }

    @Test fun answerIsPrivateAndReadsTheLevelChangeOnce() {
        val id = UUID.randomUUID()
        val app = app {
            befriend("Jo")
            seedModules()
            partners.requestsToMe += PartnerRequest(
                id, "Jo", ModuleSlot.GAMBLING, PartnerRequestDetail.Weakening(WeakeningReason.LOWER_LEVEL, Level.LOCKDOWN, Level.COMMIT),
                clock.wall, clock.wall + Duration.ofHours(24),
            )
        }
        show(app, AnswerRequest(id.toString()))
        assertTrue(isSecure)
        // Finding 7: one label, nothing else merged in.
        val spoken = "${compose.activity.levelName(Level.LOCKDOWN)} ${text(R.string.partner_to)} ${compose.activity.levelName(Level.COMMIT)}"
        val config = compose.onNode(hasContentDescription(spoken)).fetchSemanticsNode().config
        assertEquals(listOf(spoken), config[SemanticsProperties.ContentDescription])
        assertFalse(config.contains(SemanticsProperties.Text))
    }
}

/** Finding 8: "Letzter Check-in vor 2 Stunden", never "Vor". */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "de", application = android.app.Application::class)
class AgoInSentenceTest {
    @Test fun relativeTimeIsLowerCaseInsideASentence() {
        val context = org.robolectric.RuntimeEnvironment.getApplication()
        val now = java.time.Instant.parse("2026-12-16T12:00:00Z")
        val text = context.ago(now - Duration.ofHours(2), now)
        assertTrue(text, text.first().isLowerCase())
    }
}
