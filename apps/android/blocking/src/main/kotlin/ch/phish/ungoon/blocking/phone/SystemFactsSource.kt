package ch.phish.ungoon.blocking.phone

import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.AlarmClock
import android.provider.Settings
import android.telecom.TelecomManager
import android.view.accessibility.AccessibilityManager
import android.view.inputmethod.InputMethodManager
import ch.phish.ungoon.core.blocking.SystemFacts

/** Who the phone's own apps are right now. `BlockPolicy` never lets them be covered. Thread-safe. */
internal interface SystemFactsSource {
    /** The last look; looks itself the first time. */
    val known: SystemFacts

    /** Looks at everything again. For a change of the installed apps, a start, and now and then. */
    fun refresh(): SystemFacts

    /**
     * Only what can change without an app being installed: the phone app, keyboards, accessibility services. Quick
     * enough to ask right before every cover.
     */
    fun refreshDefaults(): SystemFacts
}

internal class AndroidSystemFacts(private val context: Context) : SystemFactsSource {
    private val packages = context.packageManager
    private val telecom = context.getSystemService(TelecomManager::class.java)
    private val keyboards = context.getSystemService(InputMethodManager::class.java)
    private val accessibility = context.getSystemService(AccessibilityManager::class.java)
    private var last: SystemFacts? = null

    override val known: SystemFacts
        @Synchronized get() = last ?: refresh()

    @Synchronized
    override fun refresh(): SystemFacts = withDefaults(
        SystemFacts(
            ownPackage = context.packageName,
            // Every app that could be the home screen, so a newly chosen one is safe at once.
            home = handlers(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)),
            settings = settingsActions.flatMapTo(mutableSetOf()) { systemHandlers(Intent(it)) } +
                systemHandlers(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ownUri)) +
                makerSecurityApps.filter(::isInstalled),
            installers = systemHandlers(Intent(Intent.ACTION_DELETE, ownUri)) +
                systemHandlers(Intent(Intent.ACTION_INSTALL_PACKAGE).setData(Uri.parse("content://x/y.apk"))),
            clock = clockActions.flatMapTo(mutableSetOf()) { systemHandlers(Intent(it)) + default(Intent(it)) },
        ),
    ).orLastKnown(last).also { last = it }

    @Synchronized
    override fun refreshDefaults(): SystemFacts =
        (last?.let(::withDefaults) ?: refresh()).orLastKnown(last).also { last = it }

    private fun withDefaults(facts: SystemFacts) = facts.copy(
        phone = quietly {
            setOfNotNull(telecom?.defaultDialerPackage, telecom?.systemDialerPackage) +
                systemHandlers(Intent(Intent.ACTION_DIAL))
        },
        inputMethods = quietly { keyboards?.enabledInputMethodList.orEmpty().mapTo(mutableSetOf()) { it.packageName } },
        accessibility = quietly {
            accessibility?.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK).orEmpty()
                .mapNotNullTo(mutableSetOf()) { it.resolveInfo?.serviceInfo?.packageName }
        },
    )

    private val ownUri = Uri.fromParts("package", context.packageName, null)

    private fun handlers(intent: Intent): Set<String> = quietly {
        packages.queryIntentActivities(intent, 0).mapTo(mutableSetOf()) { it.activityInfo.packageName }
    }

    /** Only apps that came with the phone: an ordinary app must not become unblockable by answering such a call. */
    private fun systemHandlers(intent: Intent): Set<String> = quietly {
        packages.queryIntentActivities(intent, 0)
            .filter { (it.activityInfo.applicationInfo?.flags ?: 0) and ApplicationInfo.FLAG_SYSTEM != 0 }
            .mapTo(mutableSetOf()) { it.activityInfo.packageName }
    }

    /** The one the person chose. "android" is the system's own "which app?" screen. */
    private fun default(intent: Intent): Set<String> = quietly {
        setOfNotNull(
            packages.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY)?.activityInfo?.packageName,
        ) - "android"
    }

    private fun isInstalled(pkg: String) = try {
        packages.getApplicationInfo(pkg, 0)
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    /** A dead system service right after boot must not stop the rest; `orLastKnown` fills the gap. */
    private fun quietly(ask: () -> Set<String>): Set<String> = try {
        ask()
    } catch (_: RuntimeException) {
        emptySet()
    }

    internal companion object {
        val settingsActions = listOf(
            Settings.ACTION_SETTINGS,
            Settings.ACTION_USAGE_ACCESS_SETTINGS,
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS,
            Settings.ACTION_WIFI_SETTINGS,
        )
        val clockActions = listOf(AlarmClock.ACTION_SHOW_ALARMS, AlarmClock.ACTION_SET_ALARM)

        /** Battery and autostart pages live in these on some phones. Also listed in the manifest's `queries`. */
        val makerSecurityApps = listOf(
            "com.samsung.android.lool",
            "com.samsung.android.sm",
            "com.miui.securitycenter",
            "com.huawei.systemmanager",
            "com.hihonor.systemmanager",
            "com.coloros.safecenter",
            "com.oplus.safecenter",
            "com.oplus.battery",
            "com.oneplus.security",
            "com.vivo.permissionmanager",
            "com.iqoo.secure",
        )
    }
}
