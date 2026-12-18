package ch.phish.ungoon.features.squad

import androidx.compose.runtime.Composable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel

/**
 * Holds a screen's step machine for as long as its destination is on the back stack. A plain `remember` lives only as
 * long as the composition, which Android drops on rotation and Navigation drops on any trip to another destination
 * ("Get help"): K2 came back on Explain while the squad was being made, a typed code was gone, and so on.
 */
internal class RetainedFlow<T : Any>(val flow: T, private val whenClosed: (T) -> Unit) : ViewModel() {
    /** The destination left the back stack for good (back, close, done): not on rotation. */
    override fun onCleared() = whenClosed(flow)
}

/**
 * One [T] per destination (the key is its class, so one route can hold several). [whenClosed] runs once, when the
 * screen is closed for good. Process death still starts over; nothing here may rely on surviving it.
 */
@Composable
internal inline fun <reified T : Any> rememberRetainedFlow(
    noinline whenClosed: (T) -> Unit = {},
    noinline create: () -> T,
): T = viewModel<RetainedFlow<T>>(key = T::class.java.name) { RetainedFlow(create(), whenClosed) }.flow
