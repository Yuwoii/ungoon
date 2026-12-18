package ch.phish.ungoon.features.help

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.ExifInterface
import android.net.Uri
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavHostController
import androidx.navigation.compose.rememberNavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.LoggoutShell
import ch.phish.ungoon.core.notes.WhyMediaKind
import ch.phish.ungoon.core.notes.WhyMediaRef
import ch.phish.ungoon.core.notes.WhyMediaRules
import ch.phish.ungoon.core.notes.WhyMediaScope
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.ui.theme.LoggoutTheme
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.util.UUID

/** X4-Media, X4-ImportFailed, X4-Viewer and the X1 thumbnail (SO-3). */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], application = android.app.Application::class)
class WhyMediaTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private lateinit var nav: NavHostController

    private fun show(app: FakeApp, then: NavHostController.() -> Unit = {}) {
        compose.setContent {
            nav = rememberNavController()
            LoggoutTheme { LoggoutShell(app.core, askForNotifications = {}, nav) }
        }
        compose.waitForIdle()
        compose.runOnIdle { nav.then() }
        compose.waitForIdle()
    }

    private fun text(id: Int, vararg values: Any) = compose.activity.getString(id, *values)
    private val folder get() = whyMediaFolder(FakeApp.standard().core, compose.activity)

    /** A big photo with a place in its EXIF, as a camera writes it. */
    private fun cameraPhoto(): File {
        val file = File(compose.activity.cacheDir, "camera-${UUID.randomUUID()}.jpg")
        val bitmap = Bitmap.createBitmap(3000, 1000, Bitmap.Config.ARGB_8888)
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 80, it) }
        ExifInterface(file.path).apply {
            setAttribute(ExifInterface.TAG_GPS_LATITUDE, "47/1,33/1,0/1")
            setAttribute(ExifInterface.TAG_GPS_LATITUDE_REF, "N")
            saveAttributes()
        }
        check(ExifInterface(file.path).getAttribute(ExifInterface.TAG_GPS_LATITUDE) != null)
        return file
    }

    @Test fun theTypeDecidesPhotoOrVideo() {
        assertEquals(WhyMediaKind.PHOTO, mediaKindOf("image/heic"))
        assertEquals(WhyMediaKind.VIDEO, mediaKindOf("video/mp4"))
        assertNull(mediaKindOf("application/pdf"))
        assertNull(mediaKindOf(null))
        assertEquals(4, sampleSize(9000, 2048))
        assertEquals("0:24", videoLength(24.2))
        assertNull(videoLength(null))
    }

    @Test fun aPhotoIsStoredSmallerAndWithoutItsPlace() {
        val app = FakeApp.standard()
        val target = whyMediaFolder(app.core, compose.activity)
        val failure = runBlocking {
            WhyMediaImporter(app.core, compose.activity.contentResolver, target)
                .import(Uri.fromFile(cameraPhoto()), WhyMediaScope.general, "image/jpeg")
        }
        assertNull(failure)
        val ref = app.core.journal.now.whyMedia.single()
        val stored = mediaFile(target, ref)
        assertTrue(stored.exists())
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(stored.path, bounds)
        assertTrue(maxOf(bounds.outWidth, bounds.outHeight) <= WhyMediaRules.MAX_STILL_PIXELS)
        assertNull(ExifInterface(stored.path).getAttribute(ExifInterface.TAG_GPS_LATITUDE))
    }

    @Test fun aFullModuleRefusesAndKeepsNoFile() {
        val app = FakeApp.standard()
        val scope = WhyMediaScope(ModuleSlot.GAMING)
        runBlocking {
            repeat(WhyMediaRules.MODULE_LIMIT) {
                app.core.journal.addWhyMedia(WhyMediaRef(WhyMediaKind.PHOTO, scope, app.clock.wall), app.core.journal.era)
            }
        }
        val target = whyMediaFolder(app.core, compose.activity)
        val before = target.listFiles().orEmpty().size
        val failure = runBlocking {
            WhyMediaImporter(app.core, compose.activity.contentResolver, target).import(Uri.fromFile(cameraPhoto()), scope, "image/jpeg")
        }
        assertEquals(ImportFailure.LIMIT, failure)
        assertEquals(before, target.listFiles().orEmpty().size)
    }

    @Test fun aPdfIsRefusedAsAFileType() {
        val app = FakeApp.standard()
        val failure = runBlocking {
            WhyMediaImporter(app.core, compose.activity.contentResolver, folder).import(Uri.fromFile(cameraPhoto()), WhyMediaScope.general, "application/pdf")
        }
        assertEquals(ImportFailure.FILE_TYPE, failure)
        assertTrue(app.core.journal.now.whyMedia.isEmpty())
    }

    private fun appWithOnePhoto(): FakeApp {
        val app = FakeApp.standard(paired = false)
        runBlocking {
            WhyMediaImporter(app.core, compose.activity.contentResolver, whyMediaFolder(app.core, compose.activity))
                .import(Uri.fromFile(cameraPhoto()), WhyMediaScope.general, "image/jpeg")
        }
        return app
    }

    @Test fun theStripShowsTheItemTheCountAndTheAddTile() {
        val app = appWithOnePhoto()
        show(app) { navigate(MyWhy) }
        compose.onNodeWithContentDescription(text(R.string.help_photo_of, 1, 1)).performScrollTo()
        compose.onNodeWithText(text(R.string.common_n_of_n, 1, WhyMediaRules.GENERAL_LIMIT)).performScrollTo()
        // One add tile per why: the general one and one per module.
        assertEquals(5, compose.onAllNodesWithText(text(R.string.help_add_photo_or_video)).fetchSemanticsNodes().size)
    }

    @Test fun deleteFromTheMenuRemovesTheItem() {
        val app = appWithOnePhoto()
        show(app) { navigate(MyWhy) }
        compose.onNodeWithContentDescription(text(R.string.help_more_for_photo_of, 1, 1)).performScrollTo().performClick()
        compose.waitForIdle()
        compose.onNodeWithText(text(R.string.help_delete)).performClick()
        compose.waitForIdle()
        assertTrue(app.core.journal.now.whyMedia.isEmpty())
    }

    @Test fun getHelpShowsOneThumbnailThatOpensTheViewer() {
        val app = appWithOnePhoto()
        show(app) { navigate(GetHelp()) }
        compose.onNodeWithContentDescription(text(R.string.help_photo_of, 1, 1)).performScrollTo().performClick()
        compose.waitForIdle()
        assertTrue(nav.currentDestination!!.hasRoute(WhyViewer::class))
        compose.onNodeWithText(text(R.string.common_n_of_n, 1, 1)).assertExists()
        compose.onNodeWithContentDescription(text(R.string.common_close)).performClick()
        compose.waitForIdle()
        assertTrue(nav.currentDestination!!.hasRoute(GetHelp::class))
    }
}
