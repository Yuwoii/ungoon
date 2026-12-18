package ch.phish.ungoon.blocking.phone

import android.app.ActivityManager
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.hardware.display.DisplayManager
import android.os.PowerManager
import android.os.SystemClock
import android.os.UserManager
import android.provider.Settings
import android.view.Display
import ch.phish.ungoon.blocking.api.BatteryStatus
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.DeviceClock
import java.time.Duration
import java.time.Instant

/** Plain questions to the phone, each answered now. An interface, so the loop can be tested without one. */
internal interface Phone : DeviceClock {
    /** The lock screen is not showing. */
    val isUnlocked: Boolean
    val isScreenOn: Boolean

    /** A second display is on, whoever made it. */
    val hasExtraDisplay: Boolean

    /** An app is pinned to the screen: nobody else can come to the front, not even the home screen. */
    val isPinned: Boolean
    val isUnlockedSinceBoot: Boolean
    val areNotificationsOn: Boolean
    val battery: BatteryStatus
}

internal class AndroidPhone(private val context: Context) : Phone {
    private val keyguard = context.getSystemService(KeyguardManager::class.java)
    private val power = context.getSystemService(PowerManager::class.java)
    private val displays = context.getSystemService(DisplayManager::class.java)
    private val activities = context.getSystemService(ActivityManager::class.java)
    private val users = context.getSystemService(UserManager::class.java)
    private val notifications = context.getSystemService(NotificationManager::class.java)

    /** Cannot change while we live. */
    private val bootId: String? by lazy {
        Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, -1).takeIf { it >= 0 }?.toString()
    }

    override fun read() = ClockReading(
        wall = Instant.ofEpochMilli(System.currentTimeMillis()),
        uptime = Duration.ofMillis(SystemClock.elapsedRealtime()),
        bootId = bootId,
    )

    override val isUnlocked get() = !keyguard.isKeyguardLocked
    override val isScreenOn get() = power.isInteractive
    override val hasExtraDisplay
        get() = displays.displays.any { it.displayId != Display.DEFAULT_DISPLAY && it.state != Display.STATE_OFF }
    override val isPinned get() = activities.lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE
    override val isUnlockedSinceBoot get() = users.isUserUnlocked
    override val areNotificationsOn get() = notifications.areNotificationsEnabled()
    override val battery
        get() = BatteryStatus(
            isExempt = power.isIgnoringBatteryOptimizations(context.packageName),
            isBackgroundRestricted = activities.isBackgroundRestricted,
        )
}
