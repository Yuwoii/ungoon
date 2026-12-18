package ch.phish.ungoon.features.onboarding

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** One page of O2: a permission or a setting, each asked with its reason. */
enum class AccessStep(val isRequired: Boolean) {
    USAGE(true),
    OVERLAY(true),

    /** Android 13 and later only; blocking works without it. */
    NOTIFICATIONS(false),

    /** Blocking works without it, but the phone may pause it. */
    BATTERY(false),
}

/** How the flow ended, for the screen that opened it. */
enum class AccessOutcome(val code: String) {
    /** Both permissions are on: go on with the module (M3). */
    APPROVED(BlockingAccess.APPROVED),

    /** A permission is still off: the module waits (M1-NeedsAccess). */
    DENIED(BlockingAccess.DENIED),

    /** Left before anything was asked: nothing is saved. */
    CANCELLED(BlockingAccess.CANCELLED),
}

/** O2 / O3 on Android (map-ios 3.1 [A]): `idle -> preAlert -> steps -> denied / resumed`. */
sealed interface AccessPhase {
    /** Reading what is on. Nothing to show yet. */
    data object Reading : AccessPhase

    /** O2-PreAlert: exactly one button. */
    data object PreAlert : AccessPhase

    /**
     * One step. [isOn] null = not looked at since it was opened; false after a return = "Still off".
     * [isChecking] = back from the settings, the settled read is running.
     */
    data class Step(
        val step: AccessStep,
        val number: Int,
        val count: Int,
        val isOn: Boolean? = null,
        val isChecking: Boolean = false,
    ) : AccessPhase

    /** O3-Denied. */
    data object Denied : AccessPhase

    /** O3-Resume: both permissions were turned on while O3 was up. */
    data object Resumed : AccessPhase

    data class Done(val outcome: AccessOutcome) : AccessPhase
}

/** What the phone says. Every read of a required permission is the adapter's settled one. */
interface AccessReader {
    /** Null = not clear. Only a clear true counts as on. */
    suspend fun isOn(step: AccessStep): Boolean?

    /** Whether this phone has the step at all (notifications: Android 13 and later). */
    fun applies(step: AccessStep): Boolean
}

/**
 * The just-in-time gate (FL-01b), with no Android in it, so all of it is tested. The screen calls [start] once, the
 * intents on taps, and [returned] in every `onResume`: whatever was switched in the settings is read again there, never
 * assumed. "Approved" means both required permissions are on.
 */
class AccessFlow(private val reader: AccessReader, private val restored: AccessMemory? = null) {
    private val mutable = MutableStateFlow<AccessPhase>(AccessPhase.Reading)
    val phase: StateFlow<AccessPhase> = mutable.asStateFlow()

    private var plan: List<AccessStep> = emptyList()
    private var isAway = false

    /** O3 appeared at least once. From then on leaving keeps the module waiting, never "cancelled". */
    var wasDeniedShown = false
        private set

    /**
     * Already approved: O3-Resume ("The permissions are on", "Continue with …"), never a question. On iPhone the gate
     * is invisible then because the host asks first; the opener here should do the same (`Access.state`), and this
     * page only covers a race or a repair that found nothing to repair.
     */
    suspend fun start() {
        if (mutable.value != AccessPhase.Reading) return
        if (restored != null) return restore(restored)
        mutable.value = if (requiredAreOn()) AccessPhase.Resumed else AccessPhase.PreAlert
    }

    /** O2-PreAlert "Continue": the steps that are still off, required first. */
    suspend fun continueFromPreAlert() {
        if (mutable.value != AccessPhase.PreAlert) return
        plan = AccessStep.entries.filter { reader.applies(it) && reader.isOn(it) != true }
        showFirstOff()
    }

    /** "Open the setting" (or Android's own question) was tapped: the next resume is a return. */
    fun leftForSettings() {
        isAway = true
    }

    /** Every `onResume`. Reads only after a visit to the settings, or while O3 waits for a change. */
    suspend fun returned() {
        when (val now = mutable.value) {
            is AccessPhase.Step -> {
                if (!isAway) return
                isAway = false
                mutable.value = now.copy(isChecking = true)
                val isOn = reader.isOn(now.step) == true
                if (mutable.value != now.copy(isChecking = true)) return
                if (isOn) next(now.step) else mutable.value = now.copy(isOn = false, isChecking = false)
            }
            AccessPhase.Denied -> if (requiredAreOn() && mutable.value == AccessPhase.Denied) {
                mutable.value = AccessPhase.Resumed
            }
            else -> Unit
        }
    }

    /** "Not now" on a step: an optional one is skipped, a required one leads to O3. */
    suspend fun notNow() {
        val now = mutable.value as? AccessPhase.Step ?: return
        if (now.step.isRequired) showDenied() else next(now.step)
    }

    /** O3 "Try again": the first required permission that is still off. */
    suspend fun tryAgain() {
        if (mutable.value != AccessPhase.Denied) return
        plan = AccessStep.entries.filter { it.isRequired }
        showFirstOff()
    }

    /** O3 "Back to Home", O3-Resume "Not now". Without an O3 before, nothing was refused: nothing to keep waiting. */
    fun backToHome() = finish(if (wasDeniedShown) AccessOutcome.DENIED else AccessOutcome.CANCELLED)

    /** O3-Resume "Continue with …". */
    fun resume() {
        if (mutable.value == AccessPhase.Resumed) finish(AccessOutcome.APPROVED)
    }

    /**
     * System Back: the same exit as "Not now" / "Back to Home" (wireframe O3-Resume). Before O3 nothing was refused;
     * after it the module keeps waiting.
     */
    fun leave() = backToHome()

    /** What to keep for a new process, or null when there is nothing worth keeping (nothing asked yet, or done). */
    val memory: AccessMemory?
        get() = when (val now = mutable.value) {
            is AccessPhase.Step -> AccessMemory(now.step.name, plan, wasDeniedShown)
            AccessPhase.Denied -> AccessMemory(AccessMemory.DENIED, plan, wasDeniedShown)
            AccessPhase.Resumed -> AccessMemory(AccessMemory.RESUMED, plan, wasDeniedShown)
            else -> null
        }

    /**
     * Android often ends the process while the person is in the settings. The page comes back where it was, with
     * "O3 was shown" intact, so a Back afterwards can never turn a stored "denied" into "cancelled". Whatever the
     * settings say now is read again at once, never assumed.
     */
    private suspend fun restore(memory: AccessMemory) {
        plan = memory.plan
        wasDeniedShown = memory.wasDeniedShown
        val step = AccessStep.entries.firstOrNull { it.name == memory.at }
        when {
            step != null && step in plan -> {
                show(step)
                isAway = true
                returned()
            }
            memory.at == AccessMemory.DENIED -> {
                mutable.value = AccessPhase.Denied
                returned()
            }
            requiredAreOn() -> mutable.value = AccessPhase.Resumed
            wasDeniedShown -> mutable.value = AccessPhase.Denied
            else -> mutable.value = AccessPhase.PreAlert
        }
    }

    private suspend fun next(after: AccessStep) {
        val rest = plan.dropWhile { it != after }.drop(1)
        val nextOff = rest.firstOrNull { reader.isOn(it) != true }
        if (nextOff != null) show(nextOff) else finishSteps()
    }

    private suspend fun showFirstOff() {
        val first = plan.firstOrNull { reader.isOn(it) != true }
        if (first != null) show(first) else finishSteps()
    }

    private fun show(step: AccessStep) {
        mutable.value = AccessPhase.Step(step, plan.indexOf(step) + 1, plan.size)
    }

    private suspend fun finishSteps() {
        if (requiredAreOn()) finish(AccessOutcome.APPROVED) else showDenied()
    }

    private fun showDenied() {
        wasDeniedShown = true
        mutable.value = AccessPhase.Denied
    }

    private suspend fun requiredAreOn() =
        AccessStep.entries.filter { it.isRequired }.all { reader.isOn(it) == true }

    private fun finish(outcome: AccessOutcome) {
        if (mutable.value !is AccessPhase.Done) mutable.value = AccessPhase.Done(outcome)
    }
}

/**
 * The part of [AccessFlow] that must outlive the process: which page ([at]: a step's name, [DENIED] or [RESUMED]),
 * the steps planned, and whether O3 was shown. Only names of steps, never anything about other apps.
 */
data class AccessMemory(val at: String, val plan: List<AccessStep>, val wasDeniedShown: Boolean) {
    fun encode(): String = listOf(at, plan.joinToString(",") { it.name }, if (wasDeniedShown) "1" else "0").joinToString("|")

    companion object {
        const val DENIED = "DENIED"
        const val RESUMED = "RESUMED"

        /** Null for nothing or anything unreadable: then the gate simply starts again. */
        fun decode(text: String?): AccessMemory? {
            val parts = text?.split("|")?.takeIf { it.size == 3 } ?: return null
            val plan = parts[1].split(",").filter { it.isNotEmpty() }.map { name ->
                AccessStep.entries.firstOrNull { it.name == name } ?: return null
            }
            val shown = when (parts[2]) {
                "1" -> true
                "0" -> false
                else -> return null
            }
            return AccessMemory(parts[0], plan, shown)
        }
    }
}
