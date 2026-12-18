package ch.phish.ungoon.features.partner

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.SemanticsNodeInteractionsProvider
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UnlockCounts
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.data.partner.FriendModule
import ch.phish.ungoon.data.partner.FriendOverview
import ch.phish.ungoon.data.partner.FriendSharing
import ch.phish.ungoon.data.partner.Invite
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerAlert
import ch.phish.ungoon.data.partner.PartnerAlertKind
import ch.phish.ungoon.data.partner.PartnerBackRequest
import ch.phish.ungoon.data.partner.PartnerRequest
import ch.phish.ungoon.data.partner.PartnerRequestDetail
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.state.NotificationPermission
import ch.phish.ungoon.ui.screenshotOptions
import com.github.takahirom.roborazzi.captureRoboImage
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.Duration
import java.util.UUID

/** One partner screen in one state: how the fakes are set, where it starts, what is tapped first. */
class PartnerShot(
    val name: String,
    val setup: FakeApp.() -> Unit,
    val start: (FakeApp) -> Any,
    val tap: (SemanticsNodeInteractionsProvider.(android.content.Context) -> Unit)? = null,
    /** After the first read and before the screen opens: a connection that drops later, for instance. */
    val later: FakeApp.() -> Unit = {},
)

/** The partner screens as pictures (light, dark, German, German at 200 %). Record: `:app:recordRoborazziDebug`. */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "en-w360dp-h1400dp-hdpi", application = android.app.Application::class)
class PartnerScreenshotTest(private val shot: PartnerShot, private val look: String) {
    @get:Rule(order = 0) val looks = LookRule(german = look.startsWith("de"), fontScale = if (look == "de-200") 2f else 1f)

    @get:Rule(order = 1) val tall = object : org.junit.rules.ExternalResource() {
        override fun before() {
            if (look == "de-200") RuntimeEnvironment.setQualifiers("+h3000dp")
        }
    }

    @get:Rule(order = 2) val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun matchesTheReference() {
        val app = runBlocking {
            FakeApp().apply {
                shot.setup(this)
                seedModules()
                core.lifecycle.refresh()
                shot.later(this)
            }
        }
        compose.setContent { PartnerHost(app.core, shot.start(app), dark = look == "dark") }
        compose.waitForIdle()
        shot.tap?.invoke(compose, compose.activity)
        compose.waitForIdle()
        compose.onRoot().captureRoboImage("src/test/screenshots/partner/${shot.name}-$look.png", screenshotOptions)
    }

    companion object {
        private val looks = listOf("light", "dark", "de", "de-200")

        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}-{1}")
        fun shots(): List<Array<Any>> = partnerShots.flatMap { shot -> looks.map { arrayOf(shot, it) } }
    }
}

private fun FakeApp.friendJo() = befriend("Jo").also { jo ->
    partners.friendList = partners.friendList.map { if (it.id == jo.id) it.copy(openAlerts = 1) else it }
}

private fun FakeApp.joId() = partners.friendList.first { it.displayName == "Jo" }.id

private val requestId: UUID = UUID.fromString("7b0c3f7e-1a2b-4c3d-9e8f-0a1b2c3d4e5f")

private fun FakeApp.overview(jo: ch.phish.ungoon.data.partner.FriendSummary, lastCheckIn: Duration, sharing: FriendSharing) {
    partners.overviews[jo.id] = FriendOverview(jo, clock.wall - lastCheckIn, 36, sharing, null, UnlockCounts(2, 1, 0), 0)
}

private val partnerShots = listOf(
    PartnerShot("p1-invite-pending", {
        signIn()
        partners.partner = MyPartner.InviteOpen(Invite("Q4ZK8M2T", "", clock.wall + Duration.ofHours(23)))
    }, { PartnerHub }),
    PartnerShot("p1-mutual", {
        signIn()
        partners.partner = MyPartner.Paired("Sam", clock.wall - Duration.ofDays(20), isMutual = true)
        befriend("Sam").also { sam -> partners.friendList = partners.friendList.map { it.copy(isMutual = it.id == sam.id) } }
    }, { PartnerHub }),
    PartnerShot("p1-notifications-off-asked-back", {
        friendJo()
        phone.permission = NotificationPermission.DENIED
        partners.backRequests += PartnerBackRequest(
            UUID(0, 8), PartnerBackRequest.Direction.OUTGOING, "Jo", clock.wall - Duration.ofHours(1), clock.wall + Duration.ofDays(6),
        )
    }, { PartnerHub }),
    PartnerShot("p2-sign-in", {}, { SignIn }),
    PartnerShot("p4-confirm", { signIn() }, { AcceptInvite }, { context ->
        onNode(hasSetTextAction()).performTextInput("K7P2XQ9M")
        onNodeWithText(context.getString(R.string.common_continue)).performScrollTo().performClick()
    }),
    PartnerShot("p5-overall-only", {
        overview(friendJo(), Duration.ofHours(3), FriendSharing.OverallOnly(isProtected = true, modulesOn = 3, bestStreak = 12))
    }, { FriendOverview(it.joId().toString()) }),
    PartnerShot("p5-stale", {
        overview(
            friendJo(), Duration.ofHours(40),
            FriendSharing.PerModule(listOf(FriendModule(ModuleSlot.GAMING, true, Level.COMMIT, null, StreakSummary(3, 21)))),
        )
    }, { FriendOverview(it.joId().toString()) }),
    PartnerShot("p6-expired", { friendJo() }, { AnswerRequest(requestId.toString()) }),
    PartnerShot("p7-empty", { friendJo() }, { FriendAlerts(it.joId().toString()) }),
    PartnerShot("p8-done", { pair("Sam") }, { Unpair(MINE) }, { context ->
        onNodeWithText(context.getString(R.string.partner_unpair)).performScrollTo().performClick()
    }),
    PartnerShot("p9-empty", { pair("Sam") }, { Requests }),
    PartnerShot("p9-offline", {
        friendJo()
        partners.requestsToMe += PartnerRequest(
            requestId, "Jo", ModuleSlot.GAMING, PartnerRequestDetail.Unlock(15, null),
            clock.wall, clock.wall + Duration.ofMinutes(30),
        )
    }, { Requests }, later = {
        runBlocking { core.requests.refresh() }
        partners.isOffline = true
    }),
    PartnerShot("p1-no-partner", { signIn() }, { PartnerHub }),
    PartnerShot("p1-paired", {
        pair("Sam")
        friendJo()
    }, { PartnerHub }),
    PartnerShot("p1-supporter", { friendJo() }, { PartnerHub }),
    PartnerShot("p10-ask", { signIn() }, { InvitePartner }),
    PartnerShot("p3-ready", { signIn() }, { InvitePartner }, { context ->
        onNodeWithText(context.getString(R.string.partner_dont_show_kinds)).performClick()
    }),
    PartnerShot("p4-entry", { signIn() }, { AcceptInvite }),
    PartnerShot("p4-squad", {
        signIn()
        squads.squadInvites["SQUADTE3"] = listOf(
            ch.phish.ungoon.data.fake.FakeSquadService.Person(UUID(0, 7), "Kim", joinedAt = clock.wall),
        )
    }, { AcceptInvite }, { context ->
        onNode(hasSetTextAction()).performTextInput("SQUADTE3")
        onNodeWithText(context.getString(R.string.common_continue)).performScrollTo().performClick()
    }),
    PartnerShot("p5-loaded", {
        val jo = friendJo()
        partners.overviews[jo.id] = FriendOverview(
            jo, clock.wall - Duration.ofHours(2), 36,
            FriendSharing.PerModule(
                listOf(
                    FriendModule(ModuleSlot.GAMBLING, true, Level.LOCKDOWN, clock.wall + Duration.ofDays(77), StreakSummary(41, 41)),
                    FriendModule(ModuleSlot.GAMING, true, Level.COMMIT, null, StreakSummary(3, 21)),
                    FriendModule(ModuleSlot.CUSTOM_1, true, Level.NUDGE, null, StreakSummary(9, 9)),
                    FriendModule(ModuleSlot.SOCIAL, false, Level.NUDGE, null, StreakSummary()),
                ),
            ),
            null, UnlockCounts(2, 1, 0), 3,
        )
    }, { FriendOverview(it.joId().toString()) }),
    PartnerShot("p6-unlock", {
        friendJo()
        partners.requestsToMe += PartnerRequest(
            requestId, "Jo", ModuleSlot.GAMING, PartnerRequestDetail.Unlock(15, UnlockPresetReason.WORK),
            clock.wall, clock.wall + Duration.ofMinutes(30),
        )
    }, { AnswerRequest(requestId.toString()) }),
    PartnerShot("p6-weakening", {
        friendJo()
        partners.requestsToMe += PartnerRequest(
            requestId, "Jo", ModuleSlot.GAMBLING,
            PartnerRequestDetail.Weakening(WeakeningReason.LOWER_LEVEL, Level.LOCKDOWN, Level.COMMIT),
            clock.wall, clock.wall + Duration.ofHours(24),
        )
    }, { AnswerRequest(requestId.toString()) }),
    PartnerShot("p7-alerts", {
        val jo = friendJo()
        val at = clock.wall
        partners.alertFeed[jo.id] = listOf(
            PartnerAlert(UUID(0, 1), "Jo", PartnerAlertKind.HardMoment, at - Duration.ofHours(1)),
            PartnerAlert(UUID(0, 2), "Jo", PartnerAlertKind.Weakened(ModuleSlot.GAMBLING, Level.LOCKDOWN, Level.COMMIT), at - Duration.ofHours(5)),
            PartnerAlert(UUID(0, 3), "Jo", PartnerAlertKind.WeakenedUndisclosed, at - Duration.ofHours(9)),
            PartnerAlert(UUID(0, 4), "Jo", PartnerAlertKind.BackOnline, at - Duration.ofDays(1)),
        )
    }, { FriendAlerts(it.joId().toString()) }),
    PartnerShot("p8-lockdown", { pair("Sam") }, { Unpair(MINE) }),
    PartnerShot("p9-list", {
        friendJo()
        partners.requestsToMe += PartnerRequest(
            requestId, "Jo", ModuleSlot.GAMING, PartnerRequestDetail.Unlock(15, null),
            clock.wall, clock.wall + Duration.ofMinutes(30),
        )
        partners.backRequests += PartnerBackRequest(
            UUID(0, 9), PartnerBackRequest.Direction.INCOMING, "Jo", clock.wall, clock.wall + Duration.ofDays(7),
        )
    }, { Requests }),
)
