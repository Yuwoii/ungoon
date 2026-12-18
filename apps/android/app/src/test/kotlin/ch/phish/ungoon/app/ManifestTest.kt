package ch.phish.ungoon.app

import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import androidx.test.core.app.ApplicationProvider
import ch.phish.ungoon.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.xmlpull.v1.XmlPullParser

/** The promises that stand in the manifest. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class ManifestTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val info = context.packageManager.getPackageInfo(
        context.packageName,
        PackageManager.GET_PERMISSIONS or PackageManager.GET_SERVICES or PackageManager.GET_RECEIVERS,
    )

    @Test fun nothingForbiddenIsAsked() {
        val asked = info.requestedPermissions.orEmpty().toSet()
        val forbidden = listOf(
            "QUERY_ALL_PACKAGES", "USE_FULL_SCREEN_INTENT", "BIND_ACCESSIBILITY_SERVICE", "BIND_VPN_SERVICE",
            "SCHEDULE_EXACT_ALARM", "USE_EXACT_ALARM", "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS", "READ_EXTERNAL_STORAGE",
        )
        assertEquals(emptyList<String>(), forbidden.filter { "android.permission.$it" in asked })
        val guarded = info.services.orEmpty().mapNotNull { it.permission }
        assertTrue("$guarded", guarded.none { "ACCESSIBILITY" in it || "VPN" in it })
    }

    @Test fun ourReceiversAreNotExported() {
        info.receivers.orEmpty().filter { it.name.startsWith("ch.phish") }.forEach { assertEquals(it.name, false, it.exported) }
    }

    @Test fun nothingIsBackedUpOrMoved() {
        assertEquals(0, context.applicationInfo.flags and ApplicationInfo.FLAG_ALLOW_BACKUP)
        val domains = setOf(
            "root", "file", "database", "sharedpref", "external",
            "device_root", "device_file", "device_database", "device_sharedpref",
        )
        val found = mutableMapOf<String, MutableSet<String>>()
        listOf(R.xml.data_extraction_rules, R.xml.full_backup_content).forEach { file ->
            val xml = context.resources.getXml(file)
            var section = ""
            while (xml.next() != XmlPullParser.END_DOCUMENT) {
                if (xml.eventType != XmlPullParser.START_TAG) continue
                if (xml.name == "exclude") {
                    assertEquals(".", xml.getAttributeValue(null, "path"))
                    found.getOrPut(section) { mutableSetOf() } += xml.getAttributeValue(null, "domain")
                } else {
                    section = xml.name
                }
            }
        }
        assertEquals(setOf("cloud-backup", "device-transfer", "full-backup-content"), found.keys)
        found.values.forEach { assertEquals(domains, it) }
    }

    @Test fun ourFilesLieWhereAndroidNeverBacksUp() {
        val folder = PrivateFolder(context)
        listOf(folder.state, folder.checkIn, folder.session, folder.whyMedia).forEach {
            assertTrue(it.path, it.startsWith(context.noBackupFilesDir))
        }
    }
}
