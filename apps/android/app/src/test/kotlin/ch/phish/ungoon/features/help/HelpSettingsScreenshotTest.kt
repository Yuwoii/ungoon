package ch.phish.ungoon.features.help

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.navigation.NavHostController
import androidx.navigation.compose.rememberNavController
import ch.phish.ungoon.app.LoggoutShell
import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.features.settings.Account
import ch.phish.ungoon.features.settings.NotificationSettings
import ch.phish.ungoon.features.settings.PrivacyInfo
import ch.phish.ungoon.features.settings.ProtectionStatusInfo
import ch.phish.ungoon.features.settings.SettingsHome
import ch.phish.ungoon.ui.FRAME_TAG
import ch.phish.ungoon.ui.GroundFrame
import ch.phish.ungoon.ui.PHONE
import com.github.takahirom.roborazzi.RoborazziOptions
import com.github.takahirom.roborazzi.RoborazziTaskType
import com.github.takahirom.roborazzi.captureRoboImage
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** How a picture is taken: light, dark, German, German at 200 %. */
enum class ScreenLook(val suffix: String, val dark: Boolean = false, val german: Boolean = false, val fontScale: Float = 1f) {
    Light("light"),
    Dark("dark", dark = true),
    German("de", german = true),
    Large("de-200", german = true, fontScale = 2f),
}

/** One screen of help or settings in a given state. */
class ScreenCase(val name: String, val prepare: (FakeApp) -> Unit = {}, val open: (FakeApp, NavHostController) -> Unit) {
    override fun toString() = name
}

private val cases = listOf(
    ScreenCase("x1-get-help") { _, nav -> nav.navigate(GetHelp()) },
    ScreenCase("x1-from-block-screen") { app, _ ->
        app.core.blockScreens.tapped(BlockScreenTap.GetHelp(ModuleSlot.SOCIAL, "com.example.photos"))
    },
    ScreenCase("s10-pause") { app, _ -> app.core.blockScreens.tapped(BlockScreenTap.Second(ModuleSlot.SOCIAL, "com.example.photos")) },
    ScreenCase("x2-guide") { _, nav -> nav.navigate(UrgeGuide) },
    ScreenCase("x4-why", prepare = { app -> kotlinx.coroutines.runBlocking { app.core.journal.setWhy("For my evenings with Mia.") } }) { _, nav ->
        nav.navigate(MyWhy)
    },
    ScreenCase("x4-media", prepare = ::seedMedia) { _, nav -> nav.navigate(MyWhy) },
    ScreenCase("x1-with-thumbnail", prepare = ::seedMedia) { _, nav -> nav.navigate(GetHelp()) },
    ScreenCase("x4-viewer", prepare = ::seedMedia) { app, nav -> nav.navigate(WhyViewer(app.core.journal.now.whyMedia.first().id.toString())) },
    ScreenCase("x1-from-m7") { _, nav ->
        nav.navigate(ch.phish.ungoon.features.modules.ModuleDetail(ModuleSlot.PORN))
        nav.navigate(GetHelp(ModuleSlot.PORN.code, isGate = true))
    },
    ScreenCase("t1-settings") { _, nav -> nav.navigate(SettingsHome) },
    ScreenCase("t2-account") { _, nav -> nav.navigate(Account) },
    ScreenCase("t4-notifications") { _, nav -> nav.navigate(NotificationSettings) },
    ScreenCase("t5-protection") { _, nav -> nav.navigate(ProtectionStatusInfo) },
    ScreenCase("t6-access-lost", prepare = { it.blocking.setPermissions(BlockingPermissions(usageAccess = false, overlay = true)) }) { app, _ ->
        app.core.access.openTakeover()
    },
    ScreenCase("t7-privacy") { _, nav -> nav.navigate(PrivacyInfo) },
)

/** One photo in the general why, imported the real way. */
private fun seedMedia(app: FakeApp) {
    val context = RuntimeEnvironment.getApplication()
    val file = java.io.File(context.cacheDir, "seed.jpg")
    val bitmap = android.graphics.Bitmap.createBitmap(600, 400, android.graphics.Bitmap.Config.ARGB_8888)
    android.graphics.Canvas(bitmap).drawColor(android.graphics.Color.rgb(120, 150, 110))
    file.outputStream().use { bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 90, it) }
    kotlinx.coroutines.runBlocking {
        app.core.journal.setWhy("For my evenings with Mia.")
        WhyMediaImporter(app.core, context.contentResolver, whyMediaFolder(app.core, context))
            .import(android.net.Uri.fromFile(file), ch.phish.ungoon.core.notes.WhyMediaScope.general, "image/jpeg")
    }
}

/**
 * Pictures of the help and settings screens for review, written to build/outputs/help-settings (recorded on every
 * run, not compared: the shared reference folder belongs to the component gallery).
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = PHONE, application = android.app.Application::class)
class HelpSettingsScreenshotTest(private val case: ScreenCase, private val look: ScreenLook) {
    @get:Rule(order = 0) val window = object : ExternalResource() {
        override fun before() {
            if (look.german) RuntimeEnvironment.setQualifiers("de")
            RuntimeEnvironment.setQualifiers("+h1600dp")
            RuntimeEnvironment.setFontScale(look.fontScale)
        }
    }

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun picture() {
        val app = FakeApp.standard()
        case.prepare(app)
        lateinit var nav: NavHostController
        compose.setContent {
            nav = rememberNavController()
            GroundFrame(look.dark, fullScreen = true) { LoggoutShell(app.core, askForNotifications = {}, nav) }
        }
        compose.waitForIdle()
        compose.runOnIdle {
            // The consent sheet of the standard pair would cover every screen.
            app.core.presenter.state.value.sheet?.let { kotlinx.coroutines.runBlocking { app.core.consent.hide() } }
            case.open(app, nav)
        }
        compose.waitForIdle()
        compose.onNodeWithTag(FRAME_TAG).captureRoboImage(
            "build/outputs/help-settings/${case.name}-${look.suffix}.png",
            RoborazziOptions(taskType = RoborazziTaskType.Record),
        )
    }

    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}-{1}")
        fun shots(): List<Array<Any>> = cases.flatMap { case -> ScreenLook.entries.map { arrayOf<Any>(case, it) } }
    }
}
