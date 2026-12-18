package ch.phish.ungoon.blocking

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import ch.phish.ungoon.blocking.cover.BlockActivity
import ch.phish.ungoon.blocking.cover.SmallWindowEnder
import ch.phish.ungoon.blocking.phone.AndroidSystemFacts
import ch.phish.ungoon.blocking.service.RestartReceiver
import ch.phish.ungoon.blocking.service.WatchService
import ch.phish.ungoon.blocking.service.Watchdog
import ch.phish.ungoon.blocking.service.WatchdogReceiver
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

@RunWith(RobolectricTestRunner::class)
class EngineManifestTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val packages = context.packageManager
    private val source = File("src/main/AndroidManifest.xml").readText()

    @Test
    fun `no other app can start the block screen, the service or the receivers`() {
        for (screen in listOf(BlockActivity::class.java, SmallWindowEnder::class.java)) {
            assertFalse(packages.getActivityInfo(ComponentName(context, screen), 0).exported)
        }
        assertFalse(packages.getServiceInfo(ComponentName(context, WatchService::class.java), 0).exported)
        for (receiver in listOf(RestartReceiver::class.java, WatchdogReceiver::class.java)) {
            assertFalse(packages.getReceiverInfo(ComponentName(context, receiver), 0).exported)
        }
        assertFalse(source.contains("exported=\"true\""))
    }

    @Test
    fun `the service has its type and says why`() {
        val info = packages.getServiceInfo(ComponentName(context, WatchService::class.java), 0)
        assertEquals(ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE, info.foregroundServiceType)
        assertTrue(source.contains("android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"))
    }

    @Test
    fun `nothing that the owner or Google Play rules out`() {
        val requested = packages.getPackageInfo(context.packageName, PackageManager.GET_PERMISSIONS)
            .requestedPermissions.orEmpty().toSet()
        val banned = listOf(
            "QUERY_ALL_PACKAGES", "BIND_ACCESSIBILITY_SERVICE", "BIND_VPN_SERVICE", "USE_FULL_SCREEN_INTENT",
            "SCHEDULE_EXACT_ALARM", "USE_EXACT_ALARM", "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS", "WAKE_LOCK",
        ).map { "android.permission.$it" }
        assertEquals(emptyList<String>(), banned.filter { it in requested })
    }

    @Test
    fun `the makers' apps are visible to us`() {
        val document = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(source.byteInputStream())
        val queries = document.getElementsByTagName("package")
        val named = (0 until queries.length)
            .mapTo(mutableSetOf()) { queries.item(it).attributes.getNamedItem("android:name").nodeValue }
        assertEquals(AndroidSystemFacts.makerSecurityApps.toSet(), named)
    }

    @Test
    fun `a receiver that is named directly still checks the action`() {
        // Neither may touch the engine: this application has none of its parts, and nothing is started.
        RestartReceiver().onReceive(context, Intent("com.example.OTHER"))
        WatchdogReceiver().onReceive(context, Intent("com.example.OTHER"))
        assertEquals(setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED), RestartReceiver.actions)
        assertTrue(Watchdog.ACTION.startsWith("ch.phish.ungoon."))
    }
}
