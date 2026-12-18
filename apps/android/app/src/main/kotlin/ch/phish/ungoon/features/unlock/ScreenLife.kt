package ch.phish.ungoon.features.unlock

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.rememberUpdatedState
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import ch.phish.ungoon.state.AppCore
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import java.time.Instant

/** Carries one screen model in the ViewModelStore. Internal only because [rememberScreenModel] is inline. */
internal class ScreenModelHolder(val model: Any) : ViewModel()

/**
 * The screen's model, kept by its back-stack entry: a rotation, dark mode or a new font size rebuild the activity, but
 * the pause, the wait, an open that is Done and a request on its way stay (iOS keeps `@State` the same way). After the
 * process died it is made again from the stored state, which these screens already handle (`AppUnknown`).
 */
@Composable
internal inline fun <reified T : Any> rememberScreenModel(key: String, noinline create: () -> T): T =
    viewModel(key = "${T::class.java.name}:$key") { ScreenModelHolder(create()) }.model as T

/** [action] each time the screen comes to the front, the first show included; never while it is in the background. */
@Composable
internal fun OnEachResume(action: suspend () -> Unit) {
    val owner = LocalLifecycleOwner.current
    val latest by rememberUpdatedState(action)
    LaunchedEffect(owner) { owner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) { latest() } }
}

/**
 * The app's trusted clock, read when the screen starts and then every [everyMillis], but only while it is started
 * (visible). A screen left on the back stack or behind another app wakes nothing: the process lives on for the
 * blocking service, and a plain `LaunchedEffect` loop would go on in it.
 */
@Composable
internal fun rememberClock(core: AppCore, everyMillis: Long): Instant {
    var now by remember(core) { mutableStateOf(core.device.now()) }
    val owner = LocalLifecycleOwner.current
    LaunchedEffect(core, owner, everyMillis) {
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                now = core.device.now()
                delay(everyMillis)
            }
        }
    }
    return now
}

/**
 * [action] every [millis] while [enabled] and the screen is in front. A plain `LaunchedEffect` would go on in the
 * background (Compose pauses only drawing, not `delay`), so it stops at `onPause` and starts again at `onResume`.
 *
 * An [action] under way when [enabled] turns false finishes: its own result is often what ends the polling (S9: the
 * read that finds "approved" must still apply it). Only leaving the front, or the screen, stops it.
 */
@Composable
internal fun PollWhileResumed(enabled: Boolean, millis: Long, action: suspend () -> Unit) {
    val owner = LocalLifecycleOwner.current
    val latest by rememberUpdatedState(action)
    val isOn by rememberUpdatedState(enabled)
    LaunchedEffect(owner, millis) {
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                snapshotFlow { isOn }.first { it }
                delay(millis)
                if (isOn) latest()
            }
        }
    }
}
