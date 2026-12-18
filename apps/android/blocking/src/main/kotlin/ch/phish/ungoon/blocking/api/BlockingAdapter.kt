package ch.phish.ungoon.blocking.api

import android.content.Intent
import android.graphics.Bitmap
import ch.phish.ungoon.core.blocking.BlockingFacts
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.TimeReference
import kotlinx.coroutines.flow.StateFlow

/**
 * The only way the app touches blocking; the Android twin of `ScreenTimeAdapter` (ADR-0001). `:blocking` has the real
 * one, [FakeBlockingAdapter] serves tests and debug builds. One instance per process, any thread. Nothing here throws
 * for an expected failure, and nothing logs a package name, a label or an icon.
 *
 * # Who owns what
 * - **The snapshot in `:data` is the truth**: modules, runtimes (counts, `sessionUntil`, partner grant), `sessions`,
 *   time reference. The app alone writes it.
 * - **The engine holds a [BlockingPlan]**, derived from it, in its own small file. The service, the boot receiver and
 *   the watchdog run from that file alone; they never read the snapshot and never wait for the app.
 * - The engine changes nothing in the plan by itself, except its time reference: `observe` after a reboot. An open
 *   ends because trusted time passes its end, not because someone removes it.
 * - Counting, waits, reasons and gates are the app's. The engine does not know them.
 *
 * # Write order
 * There are two files and a crash can come between them. The rule: **tighten the engine first, loosen it last**, so the
 * engine is never more open than the truth. [change] does it for any change; use it for everything that edits the
 * snapshot's modules, runtimes' opens or grants, or sessions.
 *
 * | Change | 1st | 2nd | Crash in between |
 * |---|---|---|---|
 * | looser: an open, a partner's approval, remove apps, switch off | snapshot | engine | still blocked (a) |
 * | stricter: add apps, raise a level, switch on, end an open | engine | snapshot | blocked more strictly (b) |
 * | both at once | engine: [BlockingPlan.strictestWith] | snapshot, then engine | blocked more strictly |
 *
 * (a) The next start opens what is stored and still running. (b) The next start goes back to the stored settings;
 * nobody was told "saved".
 *
 * The iPhone lifts first and counts afterwards. Here the open is counted first; when the engine then does not lift
 * ([ChangeResult.NOT_LIFTED]), take the count back, so that a failed lift still costs nothing.
 *
 * # On every process start, also without a screen
 * The service and the app share one process, so `Application.onCreate` runs in every restart (after a crash, a reboot,
 * an update). Load the snapshot there and [apply] its plan:
 * - `StoredState.Unreadable`: do **not** apply. The engine goes on with its own plan.
 * - `lostEarlierState`: apply only after the person was told. Until then the old plan keeps blocking.
 * - otherwise `observe` the clock, apply `BlockingPlan.of(...)`, then run [selfCheck].
 *
 * # Opening an app after a gate
 * ```
 * reading = clock.read(); now = time.trustedNow(reading)
 * runtime' = recordNudgeOpen / completeCommitOpen;  sessions' = sessions.adding(SessionRequest(slot, pkg, until, kind))
 * time' = time.movedUpTo(reading)                   // or a reboot would make the open longer
 * change(BlockingPlan.of(…'…)) { store.update { it.copy(runtimes', sessions', time') } }
 * DONE -> startActivity(launchIntent(pkg));  NOT_LIFTED -> take the count and the session back in the snapshot
 * ```
 *
 * # Rules for the real one
 * - The plan is on the disk before a call answers true, and in force for the next look of the service.
 * - A plan that cannot be written: use `current.strictestWith(plan)` in memory and answer false. A full disk may make
 *   blocking stricter, never weaker.
 * - Never blocked apps are asked for again right before every cover (`BlockPolicy`), not only here.
 * - The plan file stays out of backups (`noBackupFilesDir`); `PlanFile` does both.
 */
interface BlockingAdapter {
    // Permissions

    /** Follows changes while the process lives. May be unclear for a moment after a start. */
    val permissions: StateFlow<BlockingPermissions>

    /**
     * Reads again now, and believes a "no" only if it lasts about 3 s (`AuthorizationSettle.standard`). Call it on
     * every return to the app. For telling a partner it is not enough: that needs `BlockingHealth`'s second check.
     */
    suspend fun settledPermissions(): BlockingPermissions

    /**
     * Installed from a file, and a permission is missing: Android may refuse the switch as a "Restricted setting"
     * (texts `android_restricted_*`). A guess from the install source; the system does not say it.
     */
    suspend fun mayBeRestrictedSetting(): Boolean

    /** Opens that page for our app, or null when this phone has none (`android_settings_not_opened`). */
    fun settingsIntent(screen: SettingsScreen): Intent?

    // Apps

    /** Apps with a launcher icon that may be blocked, sorted by label. Never blocked ones are missing (map 7.1). */
    suspend fun installedApps(): List<InstalledApp>

    /** Null when it is not installed (any more). Show it, never store or send it. */
    suspend fun label(pkg: String): String?

    /** Square, [sizePx] wide. Null when it is not installed. */
    suspend fun icon(pkg: String, sizePx: Int): Bitmap?

    /** Opens that app's main screen. Null when there is none. */
    fun launchIntent(pkg: String): Intent?

    // Blocking

    /**
     * Replaces the whole plan. Repeating it does no harm. Starts the service when there is something to block and
     * stops it when there is not. True = on the disk and in force. **Not** a promise that apps are covered: without a
     * permission or a running service nothing is, and [state] and [health] say so.
     */
    suspend fun apply(plan: BlockingPlan): Boolean

    /**
     * Adds one open to the plan and changes nothing else; a partner's approval is a `PARTNER_GRANT` without a target.
     * **The snapshot must already have it** (write order). [time] = the reference stored with it ([movedUpTo]).
     * False = nothing was opened: not on the disk, or the plan does not block that app in that module
     * ([BlockingPlan.opening]).
     */
    suspend fun startSession(request: SessionRequest, time: TimeReference): Boolean

    /**
     * Ends an open early; if its app is in front it is covered at the next look. [target] null = the partner's
     * approval. **Before** the snapshot. False = only in memory, not on the disk. True also when there was none.
     */
    suspend fun endSession(slot: ModuleSlot, target: String?): Boolean

    /** What the engine holds now. [selfCheck] compares it with the truth. */
    suspend fun state(): EngineState

    // Health

    /**
     * The input of `BlockingHealth.evaluate`, which decides what is shown and what a partner hears. The engine cannot
     * know `wasEverApproved`: fill it from the snapshot. `isAutostartOff` is always null (no phone tells).
     */
    val health: StateFlow<BlockingFacts>

    /** "Blocking was repaired after a force stop" was shown: `wasForceStopped` goes back to false. */
    fun forceStopShown()

    /**
     * Why something that should be blocked is not (`BlockLoop.notCovered`): never say "protected" while this is not
     * empty. Reasons only, no app.
     */
    val notCovered: StateFlow<Set<NotCoveredReason>>

    val battery: StateFlow<BatteryStatus>
}
