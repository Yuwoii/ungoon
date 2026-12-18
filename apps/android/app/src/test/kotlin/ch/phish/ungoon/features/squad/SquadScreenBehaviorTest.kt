package ch.phish.ungoon.features.squad

import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.assertHasNoClickAction
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.core.squads.SquadWeekMood
import ch.phish.ungoon.data.squad.SquadMemberSummary
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.ui.theme.LoggoutTheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.onNodeWithText
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.data.squad.SquadError
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.util.UUID

/** TalkBack and touch on K1 (wireframes K1 VoiceOver, 48 dp targets). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class SquadScreenBehaviorTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val me = SquadMemberSummary(UUID.randomUUID(), "Alex", SquadRole.OWNER, true, true, null, 12, false)
    private val jo = SquadMemberSummary(UUID.randomUUID(), "Jo", SquadRole.MEMBER, false, true, SquadWeekMood.GOOD, 12, false)
    private val kim = SquadMemberSummary(UUID.randomUUID(), "Kim", SquadRole.MEMBER, false, true, null, null, false)
    private val squad = SquadOverview(SquadPhase.ACTIVE, SquadRole.OWNER, 3, 2, 2, null, null, listOf(me, jo, kim))

    @Test fun aRowReadsAsOneSentenceAndOpensItsSheet() {
        var opened: SquadMemberSummary? = null
        compose.setContent {
            LoggoutTheme {
                SquadHomeContent(
                    SquadHomeView(HomePhase.InSquad(squad, false), answered = true),
                    SquadFrame.preview,
                    SquadHomeActions(member = { opened = it }),
                )
            }
        }
        compose.onNodeWithContentDescription("Jo, member, checked in this week, good week, streak 12 days")
            .assertHasClickAction()
            .assertHeightIsAtLeast(48.dp)
            .assert(SemanticsMatcher("hint") { it.config[SemanticsActions.OnClick].label == "Opens cheer, report and block" })
            .performClick()
        assertEquals(jo, opened)
        // My own row opens nothing.
        compose.onNodeWithContentDescription("Alex, owner, you, checked in this week, streak 12 days").assertHasNoClickAction()
        compose.onNodeWithContentDescription("Kim, member, checked in this week, no streak shown").assertHasClickAction()
    }

    @Test fun beforeIAnswerOthersMoodsAreHiddenAndTheCardIsThere() {
        val hidden = jo.copy(mood = null)
        val notYet = squad.copy(members = listOf(me.copy(checkedIn = false), hidden))
        compose.setContent {
            LoggoutTheme {
                SquadHomeContent(SquadHomeView(HomePhase.InSquad(notYet, false)), SquadFrame.preview, SquadHomeActions())
            }
        }
        compose.onNodeWithContentDescription(
            "Jo, member, checked in this week, answer hidden until you check in, streak 12 days",
        ).assertHasClickAction()
        compose.onNodeWithText("Do your Weekly check-in").assertHeightIsAtLeast(20.dp)
    }

    @Test fun k4OfflineWithoutASquadReadSaysOfflineAndRetries() {
        var retried = 0
        compose.setContent {
            LoggoutTheme {
                CheckInContent(
                    CheckInFlow(null, null),
                    null,
                    checkInAccess(ch.phish.ungoon.state.SquadState(error = SquadError.Offline)),
                    java.time.ZoneId.of("Europe/Zurich"),
                    SquadFrame.preview,
                    CheckInActions(retry = { retried++ }),
                )
            }
        }
        compose.onNodeWithText("You're offline. Squads need a connection.").assertExists()
        compose.onNodeWithText("The Weekly check-in is for a squad of 3 or more. Open your squad to see where it stands.")
            .assertDoesNotExist()
        compose.onNodeWithText("Try again").assertHeightIsAtLeast(48.dp).performClick()
        assertEquals(1, retried)
    }

    /** K6 and K5 mail support under the iPhone's subject, not "Report a problem". */
    @Test fun k6AndK5ReportUnderTheSquadReportSubject() {
        assertEquals("Squad report", compose.activity.getString(SquadReport.SUBJECT))
    }

    /** Leaving the composition (rotation, a trip to "Get help") keeps the step; a plain remember lost it. */
    @Test fun aRetainedFlowOutlivesItsComposition() {
        var shown by mutableStateOf(true)
        val seen = mutableListOf<CheckInFlow>()
        compose.setContent {
            if (shown) seen += rememberRetainedFlow { CheckInFlow(null, null) }
        }
        compose.runOnIdle { seen.last().choose(SquadCheckInAnswer.GOOD) }
        compose.runOnIdle { shown = false }
        compose.runOnIdle { shown = true }
        compose.waitForIdle()
        assertSame(seen.first(), seen.last())
        assertEquals(CheckInFlow.Phase.Confirm(SquadCheckInAnswer.GOOD), seen.last().phase)
    }
}
