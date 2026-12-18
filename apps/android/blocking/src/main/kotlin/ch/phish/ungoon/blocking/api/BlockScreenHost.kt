package ch.phish.ungoon.blocking.api

import android.content.Intent
import androidx.compose.runtime.Composable
import ch.phish.ungoon.core.rules.ModuleSlot

/** What is being covered. */
data class BlockScreenRequest(
    val app: BlockedApp,
    /**
     * `BlockAction.OfferWayOut`: the app is pinned, so "Close" cannot work. Say how to unpin it.
     */
    val needsWayOut: Boolean = false,
)

/** A button on the block screen. Back is [Close]. */
sealed interface BlockScreenTap {
    val slot: ModuleSlot
    val pkg: String

    /** The safe main action: the engine goes to the home screen. */
    data class Close(override val slot: ModuleSlot, override val pkg: String) : BlockScreenTap {
        override fun toString() = "Close(slot=$slot)"
    }

    /** The second button. Its meaning is the app's (`ShieldButtonPolicy`): pause, reason, ask partner or Get help. */
    data class Second(override val slot: ModuleSlot, override val pkg: String) : BlockScreenTap {
        override fun toString() = "Second(slot=$slot)"
    }

    /** "Get help", always there. */
    data class GetHelp(override val slot: ModuleSlot, override val pkg: String) : BlockScreenTap {
        override fun toString() = "GetHelp(slot=$slot)"
    }
}

/**
 * The app's side of the block screen. `:app` implements it; the engine calls it, always on the main thread.
 *
 * The engine owns both windows (the overlay and the block activity), their life and the way home. The app owns every
 * word and what a button leads to.
 */
interface BlockScreenHost {
    /**
     * The whole screen. The same content is drawn **twice at the same moment**, in the overlay and in the activity, so
     * both must look identical:
     * - everything shown comes from [request] and the app's state; nothing is remembered per window, nothing is
     *   counted or started by drawing;
     * - no dialogs, no `BackHandler`, no view model, nothing that needs an activity: an overlay has none;
     * - it must be complete in the first frame. While the snapshot is still loading, show the text for
     *   `request.app.level` alone.
     *
     * The app may find a stricter module than the engine did (it also knows the counts): put **its** slot in the tap.
     */
    @Composable
    fun BlockScreen(request: BlockScreenRequest, onTap: (BlockScreenTap) -> Unit)

    /**
     * Called once per block screen, however often and in whichever window someone taps.
     *
     * Returns the app's own screen to open, or null for the home screen ([BlockScreenTap.Close] always goes home). The
     * engine starts it with `NEW_TASK` and keeps the overlay until that screen is in front, so the blocked app does
     * not flash up. The intent must name our own activity and must **not** carry [BlockScreenTap.pkg]: the system
     * keeps intents and writes them into its dumps. Keep the app in memory and hand over the slot.
     */
    fun onTap(tap: BlockScreenTap): Intent?
}

/**
 * Implemented by the `Application`. The system can start the service or the block activity before any screen of ours,
 * but never before `Application.onCreate`, so this is where the engine looks. Without it the engine shows a plain
 * cover with "Close" only: a missing host must never mean no cover.
 */
interface BlockScreenHostOwner {
    val blockScreenHost: BlockScreenHost
}
