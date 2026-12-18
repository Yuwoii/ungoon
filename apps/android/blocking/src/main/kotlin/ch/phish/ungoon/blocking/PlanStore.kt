package ch.phish.ungoon.blocking

import ch.phish.ungoon.blocking.api.BlockingPlan
import ch.phish.ungoon.core.rules.DeviceClock

/**
 * The plan in force, and its copy on the disk. Any thread. The first use in a process reads the file and moves the
 * time reference over a reboot, so trusted time goes on without the app.
 */
internal class PlanStore(private val file: PlanFile, private val clock: DeviceClock) {
    private var held: BlockingPlan? = null

    val current: BlockingPlan
        @Synchronized get() = held ?: load()

    /** False = not on the disk; then the stricter of both plans is in force. */
    @Synchronized
    fun replace(next: BlockingPlan): Boolean {
        val before = current
        val isStored = file.write(next)
        held = if (isStored) next else before.strictestWith(next)
        return isStored
    }

    /** False = [change] answered null, or the disk failed. */
    @Synchronized
    fun change(change: (BlockingPlan) -> BlockingPlan?): Boolean = change(current)?.let(::replace) ?: false

    private fun load(): BlockingPlan {
        val stored = file.read() ?: return BlockingPlan().also { held = it }
        val observed = stored.copy(time = stored.time.observe(clock.read()))
        held = observed
        // A failure only means that the next start works this out again.
        if (observed.time != stored.time) file.write(observed)
        return observed
    }
}
