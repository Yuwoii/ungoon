package ch.phish.ungoon.blocking.phone

import android.Manifest
import android.app.AppOpsManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Process
import android.os.UserManager
import android.provider.Settings
import ch.phish.ungoon.blocking.api.BlockingPermissions

internal interface PermissionReader {
    fun read(): BlockingPermissions

    /** [onChange] on any thread, when **either** may have changed: the system mixes the two up, so read both again. */
    fun watch(onChange: () -> Unit)
}

internal class AndroidPermissionReader(private val context: Context) : PermissionReader {
    private val ops = context.getSystemService(AppOpsManager::class.java)
    private val users = context.getSystemService(UserManager::class.java)

    override fun read(): BlockingPermissions {
        // Before the first unlock the answers mean nothing.
        if (!users.isUserUnlocked) return BlockingPermissions(usageAccess = null, overlay = null)
        return BlockingPermissions(usageAccess = answer(::hasUsageAccess), overlay = answer(::canDrawOverlays))
    }

    override fun watch(onChange: () -> Unit) {
        val listener = AppOpsManager.OnOpChangedListener { _, _ -> onChange() }
        ops.startWatchingMode(AppOpsManager.OPSTR_GET_USAGE_STATS, context.packageName, listener)
        ops.startWatchingMode(AppOpsManager.OPSTR_SYSTEM_ALERT_WINDOW, context.packageName, listener)
    }

    private fun canDrawOverlays() = Settings.canDrawOverlays(context)

    private fun hasUsageAccess(): Boolean {
        val op = AppOpsManager.OPSTR_GET_USAGE_STATS
        val mode = if (Build.VERSION.SDK_INT >= 36) {
            ops.checkOpNoThrow(op, Process.myUid(), context.packageName)
        } else {
            @Suppress("DEPRECATION")
            ops.unsafeCheckOpNoThrow(op, Process.myUid(), context.packageName)
        }
        // "Default" means: ask the permission itself.
        return if (mode == AppOpsManager.MODE_DEFAULT) {
            context.checkSelfPermission(Manifest.permission.PACKAGE_USAGE_STATS) == PackageManager.PERMISSION_GRANTED
        } else {
            mode == AppOpsManager.MODE_ALLOWED
        }
    }

    private fun answer(ask: () -> Boolean): Boolean? = try {
        ask()
    } catch (_: RuntimeException) {
        null
    }
}
