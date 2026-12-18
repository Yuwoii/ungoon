package ch.phish.ungoon.blocking.phone

import android.app.usage.UsageEvents.Event
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ActivityInfo
import android.content.pm.ApplicationInfo
import android.provider.AlarmClock
import android.provider.Settings
import ch.phish.ungoon.core.blocking.BlockPolicy
import ch.phish.ungoon.core.blocking.visibility.SignalType
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class AndroidSystemFactsTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val source = AndroidSystemFacts(context)

    private fun install(pkg: String, action: String, category: String? = null, isSystem: Boolean = true) {
        val component = ComponentName(pkg, "$pkg.Main")
        val packages = shadowOf(context.packageManager)
        packages.addOrUpdateActivity(
            ActivityInfo().apply {
                packageName = pkg
                name = component.className
                exported = true
                applicationInfo = ApplicationInfo().apply {
                    packageName = pkg
                    flags = if (isSystem) ApplicationInfo.FLAG_SYSTEM else 0
                }
            },
        )
        packages.addIntentFilterForActivity(
            component,
            IntentFilter(action).apply {
                addCategory(Intent.CATEGORY_DEFAULT)
                category?.let(::addCategory)
            },
        )
    }

    @Test
    fun `every home screen is safe, also one that came from a store`() {
        install("com.example.home", Intent.ACTION_MAIN, Intent.CATEGORY_HOME)
        install("com.example.otherhome", Intent.ACTION_MAIN, Intent.CATEGORY_HOME, isSystem = false)
        assertEquals(setOf("com.example.home", "com.example.otherhome"), source.refresh().home)
    }

    @Test
    fun `settings and clock are found under whatever name`() {
        install("com.maker.settings", Settings.ACTION_SETTINGS)
        install("com.maker.clock", AlarmClock.ACTION_SHOW_ALARMS)
        val facts = source.refresh()
        assertTrue("com.maker.settings" in facts.settings)
        assertTrue("com.maker.clock" in facts.clock)
        assertTrue(BlockPolicy.isNeverBlocked("com.maker.settings", facts))
    }

    @Test
    fun `an ordinary app cannot make itself unblockable by answering for the settings`() {
        install("com.example.game", Settings.ACTION_SETTINGS, isSystem = false)
        assertFalse(BlockPolicy.isNeverBlocked("com.example.game", source.refresh()))
    }

    @Test
    fun `a look that finds nothing keeps the last home screen`() {
        install("com.example.home", Intent.ACTION_MAIN, Intent.CATEGORY_HOME)
        source.refresh()
        shadowOf(context.packageManager).removePackage("com.example.home")
        assertEquals(setOf("com.example.home"), source.refresh().home)
    }

    @Test
    fun `usage events keep their meaning`() {
        val expected = mapOf(
            1 to SignalType.RESUMED, 2 to SignalType.PAUSED, 23 to SignalType.STOPPED, 15 to SignalType.SCREEN_ON,
            16 to SignalType.SCREEN_OFF, 26 to SignalType.SHUTDOWN, 27 to SignalType.STARTUP,
        )
        assertEquals(expected, AndroidUsageReader.signalTypes)
        assertFalse(Event.CONFIGURATION_CHANGE in AndroidUsageReader.signalTypes)
    }
}
