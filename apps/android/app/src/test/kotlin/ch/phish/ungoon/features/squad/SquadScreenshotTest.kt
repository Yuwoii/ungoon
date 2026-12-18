package ch.phish.ungoon.features.squad

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.squad.SquadError
import ch.phish.ungoon.data.squad.SquadInvite
import ch.phish.ungoon.data.squad.SquadMemberSummary
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.data.squad.SquadSharing
import ch.phish.ungoon.ui.FRAME_TAG
import ch.phish.ungoon.ui.GroundFrame
import ch.phish.ungoon.ui.PHONE
import ch.phish.ungoon.ui.screenshotOptions
import ch.phish.ungoon.ui.components.SheetContent
import ch.phish.ungoon.ui.theme.LoggoutTheme
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/**
 * The squad screens in their states, as pictures in src/test/screenshots/squad. Every drawn state in light, dark and
 * German at 200 % text; the busiest ones also in plain German. Record: `:app:recordRoborazziDebug --tests '…squad.*'`.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = PHONE)
class SquadScreenshotTest(private val shot: SquadShot) {
    @get:Rule(order = 0) val window = object : ExternalResource() {
        override fun before() {
            if (shot.look.german) RuntimeEnvironment.setQualifiers("+de")
            RuntimeEnvironment.setFontScale(shot.look.fontScale)
        }
    }

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun matchesTheReference() {
        compose.setContent { GroundFrame(shot.look.dark, fullScreen = true) { shot.sample.content() } }
        compose.onNodeWithTag(FRAME_TAG).captureRoboImage("src/test/screenshots/squad/$shot.png", screenshotOptions)
    }

    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun shots(): List<SquadShot> = samples.flatMap { sample ->
            // Every state also dark (contrast) and German at 200 % (reflow); the busiest ones in plain German too.
            val looks = if (sample.isKey) SquadLook.entries else listOf(SquadLook.Light, SquadLook.Dark, SquadLook.Large)
            looks.map { SquadShot(sample, it) }
        }
    }
}

enum class SquadLook(val suffix: String, val dark: Boolean = false, val german: Boolean = false, val fontScale: Float = 1f) {
    Light("light"),
    Dark("dark", dark = true),
    German("de", german = true),
    Large("de-200", german = true, fontScale = 2f),
}

class SquadSample(val name: String, val isKey: Boolean = false, val content: @Composable () -> Unit)

class SquadShot(val sample: SquadSample, val look: SquadLook) {
    override fun toString() = "${sample.name}-${look.suffix}"
}

private val zone = ZoneId.of("Europe/Zurich")
private val frame = SquadFrame.preview
private val ids = List(5) { UUID.fromString("00000000-0000-0000-0000-00000000000$it") }

private fun person(
    index: Int,
    name: String,
    isMe: Boolean = false,
    role: SquadRole = SquadRole.MEMBER,
    checkedIn: Boolean? = true,
    mood: SquadWeekMood? = null,
    streak: Int? = null,
    encourage: Boolean = false,
) = SquadMemberSummary(ids[index], name, role, isMe, checkedIn, mood, streak, encourage)

private val active = SquadOverview(
    SquadPhase.ACTIVE, SquadRole.OWNER, 4, streakWeeks = 3, bestStreakWeeks = 3,
    lastCompleteWeek = LocalDay(2026, 12, 7), nextOwnerId = ids[1],
    members = listOf(
        person(0, "Alex", isMe = true, role = SquadRole.OWNER, checkedIn = false, streak = 12),
        person(1, "Jo", mood = SquadWeekMood.GOOD, streak = 30),
        person(2, "Kim", checkedIn = false),
        person(3, "Sam", mood = SquadWeekMood.ROUGH, streak = 5, encourage = true),
    ),
)

/**
 * K1-WeekComplete: the card is about the week everyone checked in (SQ-7), so the picture shows that week's rows,
 * all in. Gate 2 found the old scene confusing: the card said "Everyone checked in" over "Not yet" rows of a new week.
 */
private val allIn = active.copy(
    members = listOf(
        person(0, "Alex", isMe = true, role = SquadRole.OWNER, mood = SquadWeekMood.MIXED, streak = 12),
        person(1, "Jo", mood = SquadWeekMood.GOOD, streak = 30),
        person(2, "Kim", mood = SquadWeekMood.MIXED),
        person(3, "Sam", mood = SquadWeekMood.ROUGH, streak = 5, encourage = true),
    ),
)

private val forming = SquadOverview(
    SquadPhase.FORMING, SquadRole.OWNER, 2, null, null, null, ids[1],
    listOf(person(0, "Alex", isMe = true, role = SquadRole.OWNER, checkedIn = null), person(1, "Sam", checkedIn = null)),
)

private fun home(name: String, phase: HomePhase, answered: Boolean = false, complete: LocalDay? = null) = SquadSample(
    "k1-$name",
    isKey = complete != null,
) { SquadHomeContent(SquadHomeView(phase, answered, complete), frame, SquadHomeActions()) }

@Composable
private fun Member(flow: MemberFlow) {
    // The sheet's own surface is the ground colour; here it lies on nothing.
    Box(Modifier.background(LoggoutTheme.colors.ground)) {
        SheetContent(memberSheetTitle(flow), stringResource(R.string.common_close), {}) {
            MemberSheetBody(flow, zone, MemberActions())
        }
    }
}

private val jo = active.members[1]
private val open = CheckInAccess.Open

/** The same squad seen by a member, not the owner: no "Remove", a plain leave. */
private val asMember = active.copy(
    myRole = SquadRole.MEMBER,
    nextOwnerId = null,
    members = active.members.map {
        when (it.id) {
            ids[0] -> it.copy(isMe = false)
            ids[2] -> it.copy(isMe = true)
            else -> it
        }
    },
)
private val invite = SquadInvite("K7P2XQ9M", Instant.parse("2026-12-17T13:02:00Z"))

private val samples = listOf(
    home("loading", HomePhase.Loading),
    home("none", HomePhase.None),
    home("removed", HomePhase.Removed),
    home("failed", HomePhase.Failed(SquadError.Server)),
    home("failed-offline", HomePhase.Failed(SquadError.Offline)),
    home("forming", HomePhase.InSquad(forming, isStale = false)),
    home("active", HomePhase.InSquad(active, isStale = false)),
    home("active-answered", HomePhase.InSquad(active, isStale = false), answered = true),
    home("active-complete", HomePhase.InSquad(allIn, isStale = false), answered = true, complete = LocalDay(2026, 12, 7)),
    SquadSample("k1-offline") { SquadHomeContent(SquadHomeView(HomePhase.InSquad(active, true), true), frame, SquadHomeActions()) },
    SquadSample("k2-explain", isKey = true) { StartSquadContent(StartFlow(null), true, zone, frame, {}, {}) },
    SquadSample("k2-creating") {
        StartSquadContent(StartFlow(null, StartFlow.Phase.Creating), true, zone, frame, {}, {})
    },
    SquadSample("k2-failed") {
        StartSquadContent(StartFlow(null, StartFlow.Phase.Failed(SquadError.Offline)), true, zone, frame, {}, {})
    },
    SquadSample("k2-needs-account") { StartSquadContent(StartFlow(null), false, zone, frame, {}, {}) },
    SquadSample("join-entry") { JoinSquadContent(JoinFlow(null, null), true, zone, frame, JoinActions()) },
    SquadSample("join-entry-typed") {
        JoinSquadContent(JoinFlow(null, null, code = "K7P2-XQ9M"), true, zone, frame, JoinActions())
    },
    SquadSample("join-in-squad") {
        JoinSquadContent(JoinFlow(null, null, JoinFlow.Phase.InSquad), true, zone, frame, JoinActions())
    },
    SquadSample("join-needs-account") { JoinSquadContent(JoinFlow(null, null), false, zone, frame, JoinActions()) },
    SquadSample("join-error") {
        val flow = JoinFlow(null, null, JoinFlow.Phase.Failed(SquadError.InvalidCode), "K7P2-XQ9M")
        JoinSquadContent(flow, true, zone, frame, JoinActions())
    },
    SquadSample("join-confirm", isKey = true) {
        JoinSquadContent(JoinFlow(null, null, JoinFlow.Phase.Confirm("Jo")), true, zone, frame, JoinActions())
    },
    SquadSample("join-partner-code") {
        JoinSquadContent(JoinFlow(null, null, JoinFlow.Phase.PartnerCode("Alex")), true, zone, frame, JoinActions())
    },
    SquadSample("k3-ready", isKey = true) {
        InviteContent(InviteFlow(null, null, InviteFlow.Phase.Ready(invite)), zone, frame, InviteActions())
    },
    SquadSample("k3-creating") { InviteContent(InviteFlow(null, null), zone, frame, InviteActions()) },
    SquadSample("k3-expired") {
        InviteContent(InviteFlow(null, null, InviteFlow.Phase.Expired), zone, frame, InviteActions())
    },
    SquadSample("k3-limit") { InviteContent(InviteFlow(null, null, InviteFlow.Phase.Limit), zone, frame, InviteActions()) },
    SquadSample("k3-error") { InviteContent(InviteFlow(null, null, InviteFlow.Phase.Error), zone, frame, InviteActions()) },
    SquadSample("k3-full") { InviteContent(InviteFlow(null, null, InviteFlow.Phase.Full), zone, frame, InviteActions()) },
    SquadSample("k3-offline") {
        InviteContent(InviteFlow(null, null, InviteFlow.Phase.Offline), zone, frame, InviteActions())
    },
    SquadSample("k4-ask") { CheckInContent(CheckInFlow(null, null), false, open, zone, frame, CheckInActions()) },
    SquadSample("k4-confirm-rough", isKey = true) {
        val flow = CheckInFlow(null, null, CheckInFlow.Phase.Confirm(SquadCheckInAnswer.ROUGH))
        CheckInContent(flow, true, open, zone, frame, CheckInActions())
    },
    SquadSample("k4-confirm-unshared") {
        val flow = CheckInFlow(null, null, CheckInFlow.Phase.Confirm(SquadCheckInAnswer.GOOD))
        CheckInContent(flow, false, open, zone, frame, CheckInActions())
    },
    SquadSample("k4-failed") {
        val flow = CheckInFlow(null, null, CheckInFlow.Phase.Failed(SquadCheckInAnswer.GOOD, SquadError.Offline))
        CheckInContent(flow, false, open, zone, frame, CheckInActions())
    },
    SquadSample("k4-done-offer") {
        val flow = CheckInFlow(null, null, CheckInFlow.Phase.Done(SquadCheckInAnswer.MIXED, offersShare = true))
        CheckInContent(flow, false, open, zone, frame, CheckInActions())
    },
    SquadSample("k4-done") {
        val flow = CheckInFlow(null, null, CheckInFlow.Phase.Done(SquadCheckInAnswer.GOOD, offersShare = false))
        CheckInContent(flow, true, open, zone, frame, CheckInActions())
    },
    SquadSample("k4-share-failed") {
        val flow = CheckInFlow(null, null, CheckInFlow.Phase.ShareFailed(SquadCheckInAnswer.MIXED, SquadError.Server))
        CheckInContent(flow, false, open, zone, frame, CheckInActions())
    },
    SquadSample("k4-not-open") {
        CheckInContent(CheckInFlow(null, null), false, CheckInAccess.NotOpen, zone, frame, CheckInActions())
    },
    SquadSample("k4-unreadable-offline", isKey = true) {
        val access = CheckInAccess.Unreadable(SquadError.Offline)
        CheckInContent(CheckInFlow(null, null), null, access, zone, frame, CheckInActions())
    },
    SquadSample("k5-default", isKey = true) { Member(MemberFlow(null, null, jo, active)) },
    SquadSample("k5-cheer-sent") { Member(MemberFlow(null, null, jo, active, notice = MemberFlow.Notice.CheerSent)) },
    SquadSample("k5-cheer-limit") { Member(MemberFlow(null, null, jo, active, notice = MemberFlow.Notice.CheerLimit)) },
    SquadSample("k5-confirm-remove") { Member(MemberFlow(null, null, jo, active, MemberFlow.Phase.ConfirmRemove)) },
    SquadSample("k5-blocked") { Member(MemberFlow(null, null, jo, active, MemberFlow.Phase.Blocked)) },
    SquadSample("k5-confirm-leave") { Member(MemberFlow(null, null, jo, asMember, MemberFlow.Phase.ConfirmLeave)) },
    SquadSample("k5-member-of-squad") { Member(MemberFlow(null, null, jo, asMember)) },
    SquadSample("k5-confirm-block") { Member(MemberFlow(null, null, jo, active, MemberFlow.Phase.ConfirmBlock)) },
    SquadSample("k6-default", isKey = true) {
        SquadSettingsContent(SettingsFlow(null), SquadSharing(true, false), active, zone, frame, SettingsActions())
    },
    SquadSample("k6-member") {
        SquadSettingsContent(SettingsFlow(null), SquadSharing(false, true), asMember, zone, frame, SettingsActions())
    },
    SquadSample("k6-confirm-leave") {
        val flow = SettingsFlow(null, SettingsFlow.Phase.ConfirmLeave)
        SquadSettingsContent(flow, SquadSharing(true, false), asMember, zone, frame, SettingsActions())
    },
    SquadSample("k6-confirm-leave-owner") {
        val flow = SettingsFlow(null, SettingsFlow.Phase.ConfirmLeave)
        SquadSettingsContent(flow, SquadSharing(true, false), active, zone, frame, SettingsActions())
    },
)
