package ch.phish.ungoon.blocking.phone

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.provider.Telephony
import androidx.core.graphics.drawable.toBitmap
import ch.phish.ungoon.blocking.api.AppGroup
import ch.phish.ungoon.blocking.api.InstalledApp
import ch.phish.ungoon.core.blocking.BlockPolicy
import ch.phish.ungoon.core.blocking.SystemFacts

/** The apps on this phone. Answers stay in memory: nothing here is stored or logged. Call it off the main thread. */
internal class AppCatalog(private val context: Context) {
    private val packages: PackageManager = context.packageManager

    fun blockable(facts: SystemFacts): Set<String> = BlockPolicy.blockable(withIcon().keys, facts)

    fun installedApps(facts: SystemFacts): List<InstalledApp> {
        val browsers = browsers()
        val sms = Telephony.Sms.getDefaultSmsPackage(context)
        return withIcon().filterKeys { !BlockPolicy.isNeverBlocked(it, facts) }.map { (pkg, info) ->
            InstalledApp(
                pkg = pkg,
                label = info.loadLabel(packages).toString(),
                group = group(info),
                isBrowser = pkg in browsers,
                isDefaultSms = pkg == sms,
            )
        }.sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.label })
    }

    fun label(pkg: String): String? = info(pkg)?.loadLabel(packages)?.toString()

    fun icon(pkg: String, sizePx: Int): Bitmap? = info(pkg)?.loadIcon(packages)?.toBitmap(sizePx, sizePx)

    fun launchIntent(pkg: String): Intent? =
        packages.getLaunchIntentForPackage(pkg)?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    /** When each of [pkgs] was installed, wall clock: before that moment the system withholds an app's events. */
    fun installTimes(pkgs: Set<String>): Map<String, Long> = pkgs.mapNotNull { pkg ->
        try {
            pkg to packages.getPackageInfo(pkg, 0).firstInstallTime
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }
    }.toMap()

    private fun withIcon(): Map<String, ApplicationInfo> =
        packages.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .associate { it.activityInfo.packageName to it.activityInfo.applicationInfo }

    /** Apps that only open certain sites do not answer for this address, which nobody owns. */
    private fun browsers(): Set<String> = packages.queryIntentActivities(
        Intent(Intent.ACTION_VIEW, Uri.parse("https://example.invalid")).addCategory(Intent.CATEGORY_BROWSABLE),
        PackageManager.MATCH_ALL,
    ).mapTo(mutableSetOf()) { it.activityInfo.packageName }

    private fun group(info: ApplicationInfo): AppGroup = when {
        info.category == ApplicationInfo.CATEGORY_GAME -> AppGroup.GAME
        @Suppress("DEPRECATION")
        (info.flags and ApplicationInfo.FLAG_IS_GAME != 0) -> AppGroup.GAME
        info.category == ApplicationInfo.CATEGORY_SOCIAL -> AppGroup.SOCIAL
        else -> AppGroup.OTHER
    }

    private fun info(pkg: String): ApplicationInfo? = try {
        packages.getApplicationInfo(pkg, 0)
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }
}
