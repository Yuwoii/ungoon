package ch.phish.ungoon.blocking.api

import ch.phish.ungoon.core.blocking.AuthorizationSettle
import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.rules.ModuleSlot
import java.time.Duration

/** The two permissions the blocking needs. Null = the system gave no clear answer. */
data class BlockingPermissions(val usageAccess: Boolean?, val overlay: Boolean?) {
    val isApproved: Boolean get() = usageAccess == true && overlay == true

    /**
     * For `ProtectionResolver` and the heartbeat. **Null = unclear: keep the last value**, never treat it as denied.
     * [wasEverApproved] = `DeviceSnapshot.everApproved`.
     */
    fun authorization(wasEverApproved: Boolean): BlockingAuthorization? = when {
        usageAccess == false || overlay == false -> BlockingAuthorization.of(false, false, wasEverApproved)
        isApproved -> BlockingAuthorization.APPROVED
        else -> null
    }
}

/** `AuthorizationSettle` for both permissions: approved at once, anything else only if it lasts. Asks for nothing. */
suspend fun AuthorizationSettle.settledPermissions(
    read: suspend () -> BlockingPermissions,
    pause: suspend (Duration) -> Unit,
): BlockingPermissions {
    var last = BlockingPermissions(usageAccess = null, overlay = null)
    settled(
        read = {
            last = read()
            if (last.isApproved) BlockingAuthorization.APPROVED else BlockingAuthorization.DENIED
        },
        pause = pause,
    )
    return last
}

/** What the app's developer says it is. Good enough to group and suggest, never to claim that a category is blocked. */
enum class AppGroup { GAME, SOCIAL, OTHER }

/** An app the picker may offer. */
data class InstalledApp(
    /** Never leaves the phone, like [label]. */
    val pkg: String,
    val label: String,
    val group: AppGroup = AppGroup.OTHER,
    /** Opens any web address. */
    val isBrowser: Boolean = false,
    /** Blocking it also hides text messages: worth one line of warning. */
    val isDefaultSms: Boolean = false,
) {
    override fun toString(): String = "InstalledApp(group=$group)"
}

data class BatteryStatus(
    /** "Unrestricted": also allows restarting the service from the background. Helpful, not required. */
    val isExempt: Boolean,
    /** "Restricted": the system ends the service after about a minute. */
    val isBackgroundRestricted: Boolean,
)

/** A settings screen the app sends people to. */
enum class SettingsScreen {
    USAGE_ACCESS,
    OVERLAY,

    /** Also where "Allow restricted settings" is. */
    APP_INFO,

    /** App info from Android 12 on, the battery optimisation list before (`android_battery_steps`). */
    BATTERY,
    NOTIFICATIONS,
}

/** What the engine holds right now, for the self-check. */
data class EngineState(
    /** Empty when nothing was applied yet or the plan file was damaged. */
    val plan: BlockingPlan,
    /** The apps really watched for, per module. **Empty while the service does not run**, whatever [plan] says. */
    val held: Map<ModuleSlot, Set<String>>,
    /** Installed apps that may be blocked (`ProtectionResolver.status`, `ShieldSelfCheck.expectedShields`). */
    val blockableInstalled: Set<String>,
) {
    override fun toString(): String =
        "EngineState($plan, held=${held.mapValues { it.value.size }}, installed=${blockableInstalled.size})"
}
