package ch.phish.ungoon.features.partner

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.platform.app.InstrumentationRegistry
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.theme.LoggoutTheme
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Gate 2 P4-Entry: "I don't have a code yet ›" says where a code comes from; the field stays for a later code. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class GateTwoPartnerTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun text(id: Int, vararg args: Any) = InstrumentationRegistry.getInstrumentation().targetContext.getString(id, *args)

    @Test fun noCodeShowsWhereTheCodeComesFrom() {
        compose.setContent {
            var shown by remember { mutableStateOf(false) }
            LoggoutTheme(darkTheme = false) {
                Column { CodeEntry("", null, false, {}, {}, {}, NoCode(shown) { shown = true }) }
            }
        }
        compose.onNodeWithText(text(R.string.partner_i_dont_have_a_code_yet) + " ›").performClick()
        val app = text(R.string.app_name)
        compose.onNodeWithText(text(R.string.onboarding_ask_your_friend_to_send_you_their, app)).assertExists()
        compose.onNodeWithText(text(R.string.common_invite_code_8_characters)).assertExists()
    }
}
