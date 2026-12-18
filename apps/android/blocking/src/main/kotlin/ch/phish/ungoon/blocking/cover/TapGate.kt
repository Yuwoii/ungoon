package ch.phish.ungoon.blocking.cover

import ch.phish.ungoon.blocking.api.BlockScreenTap

/**
 * Lets one tap per block screen through, whichever of the two windows it lands in. Two exceptions keep the person from
 * being locked in: "Close" always works, and a tap that led nowhere is forgotten after [RETRY_AFTER_MS].
 */
internal class TapGate {
    private var usedAt: Long? = null

    /** A new block screen. */
    fun reset() {
        usedAt = null
    }

    /**
     * [isObscured]: another app's window lies over the spot that was touched (tapjacking). Such a tap must not open
     * anything. Close and "Get help" still work: a screen dimmer also lies over everything, and nobody may be kept
     * from leaving or from getting help.
     */
    fun lets(tap: BlockScreenTap, isObscured: Boolean, now: Long): Boolean {
        if (isObscured && tap is BlockScreenTap.Second) return false
        val isUsed = usedAt?.let { now - it < RETRY_AFTER_MS } == true
        if (isUsed && tap !is BlockScreenTap.Close) return false
        usedAt = now
        return true
    }

    companion object {
        const val RETRY_AFTER_MS = 3_000L
    }
}
