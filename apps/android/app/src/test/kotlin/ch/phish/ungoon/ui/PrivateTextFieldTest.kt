package ch.phish.ungoon.ui

import android.view.View
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.performClick
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.theme.LoggoutTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Private words (reasons, notes, custom labels, app search) must not be learnt by the keyboard (D7). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = PHONE)
class PrivateTextFieldTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun imeOptionsOf(isPrivate: Boolean): Int {
        lateinit var view: View
        compose.setContent {
            view = LocalView.current
            LoggoutTheme { LoggoutTextField("", {}, "Reason", isPrivate = isPrivate) }
        }
        compose.onNode(hasSetTextAction()).performClick()
        compose.waitForIdle()
        return compose.runOnIdle {
            val info = EditorInfo()
            checkNotNull(view.onCreateInputConnection(info)) { "no input connection: the field has no focus" }
            info.imeOptions
        }
    }

    @Test fun aPrivateFieldStopsKeyboardLearning() {
        val learning = imeOptionsOf(isPrivate = true) and EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
        assertEquals(EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING, learning)
    }

    @Test fun anOrdinaryFieldLeavesTheKeyboardAlone() {
        assertEquals(0, imeOptionsOf(isPrivate = false) and EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING)
    }
}
