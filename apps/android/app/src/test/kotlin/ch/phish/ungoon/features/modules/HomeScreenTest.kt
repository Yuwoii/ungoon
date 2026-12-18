package ch.phish.ungoon.features.modules

import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import ch.phish.ungoon.R
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.ui.theme.LoggoutTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class HomeScreenTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val opened = mutableListOf<String>()
    private val actions = HomeActions(
        help = { opened += "help" },
        add = { opened += "add" },
        module = { opened += "module ${it.code}" },
        streak = {},
        pickApps = { opened += "pick ${it.code}" },
        access = { opened += "access" },
        protectionInfo = { opened += "info" },
        partnerTab = { opened += "partner" },
        friend = {},
        request = { opened += "request" },
        supporterStart = { opened += "supporter" },
    )

    private fun text(id: Int, vararg values: Any) = compose.activity.getString(id, *values)

    private fun show(app: FakeApp) {
        compose.mainClock.autoAdvance = false
        compose.setContent { LoggoutTheme { HomeScreen(app.core, actions) } }
        compose.mainClock.advanceTimeBy(200)
    }

    @Test fun protectedModulesSayIt() {
        show(FakeApp.standard())
        compose.onAllNodesWithText(text(R.string.common_protected), substring = true, useUnmergedTree = true)
            .fetchSemanticsNodes().let { assert(it.isNotEmpty()) }
    }

    @Test fun nothingSaysProtectedWhileTheEngineCannotCover() {
        val app = FakeApp.standard()
        app.blocking.setNotCovered(setOf(NotCoveredReason.NOT_WATCHING))
        show(app)
        compose.onAllNodesWithText(text(R.string.common_protected), useUnmergedTree = true).assertCountEquals(0)
        compose.onNodeWithText(text(R.string.android_not_covered_title)).assertExists()
        compose.onNodeWithText(
            text(R.string.modules_android_not_covered_not_watching, text(R.string.app_name)),
            substring = true,
        ).assertExists()
    }

    @Test fun noModulesShowsTheStart() {
        val app = FakeApp.standard()
        kotlinx.coroutines.runBlocking { app.seedModules(emptyList()) }
        show(app)
        compose.onNodeWithText(text(R.string.modules_start)).performClick()
        assertEquals(listOf("add"), opened)
    }

    @Test fun aRowOpensItsModule() {
        show(FakeApp.standard())
        // The row is read as one: name, level, streak, status.
        compose.onNodeWithContentDescription(text(R.string.common_gaming) + ",", substring = true)
            .performSemanticsAction(SemanticsActions.OnClick)
        compose.mainClock.advanceTimeBy(100)
        assertEquals(listOf("module ${ModuleSlot.GAMING.code}"), opened)
    }
}
