package ch.phish.ungoon.blocking

import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import ch.phish.ungoon.blocking.api.SettingsScreen

/** The settings pages we send people to; null where the phone has none. */
internal class SettingsIntents(private val context: Context) {
    private val packages = context.packageManager
    private val ownUri = Uri.fromParts("package", context.packageName, null)

    fun intent(screen: SettingsScreen): Intent? = candidates(screen)
        .firstOrNull { it.resolveActivity(packages) != null }
        ?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    private fun candidates(screen: SettingsScreen): List<Intent> = when (screen) {
        // Some phones open our own line with the address, the others only know the list.
        SettingsScreen.USAGE_ACCESS -> listOf(
            Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, ownUri),
            Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS),
        )
        SettingsScreen.OVERLAY -> listOf(
            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, ownUri),
            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION),
        )
        SettingsScreen.APP_INFO -> listOf(appInfo())
        // The one-tap question for an exemption is limited by Google Play, so only pages.
        SettingsScreen.BATTERY ->
            if (Build.VERSION.SDK_INT >= 31) {
                listOf(appInfo())
            } else {
                listOf(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS), appInfo())
            }
        SettingsScreen.NOTIFICATIONS -> listOf(
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName),
            appInfo(),
        )
    }

    private fun appInfo() = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ownUri)

    /** From Android 13 on such apps may be refused the two permissions. Older versions know no such rule. */
    fun wasInstalledFromFile(): Boolean = Build.VERSION.SDK_INT >= 33 && try {
        packages.getInstallSourceInfo(context.packageName).packageSource in fileSources
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    private companion object {
        val fileSources =
            setOf(PackageInstaller.PACKAGE_SOURCE_DOWNLOADED_FILE, PackageInstaller.PACKAGE_SOURCE_LOCAL_FILE)
    }
}
