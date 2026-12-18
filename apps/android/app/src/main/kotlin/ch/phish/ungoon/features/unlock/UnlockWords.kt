package ch.phish.ungoon.features.unlock

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.app.format
import ch.phish.ungoon.app.title
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.GetHelpAction
import kotlinx.coroutines.delay
import java.time.Instant

/**
 * The module as this phone names it: a Custom label may show here (MO-4), so screens that use it call
 * `PrivateScreen()`. Never the app.
 */
internal fun Context.moduleName(module: Module?, slot: ModuleSlot?): String =
    module?.customLabel?.takeIf { it.isNotBlank() }
        ?: slot?.let { partnerFacingName(it) }
        ?: getString(R.string.unlock_this_module)

/** What partners may read: the kind, or "Custom 1 … 3", never a label. */
internal fun Context.partnerFacingName(slot: ModuleSlot): String = when (slot) {
    ModuleSlot.CUSTOM_1 -> getString(R.string.common_custom_1)
    ModuleSlot.CUSTOM_2 -> getString(R.string.common_custom_2)
    ModuleSlot.CUSTOM_3 -> getString(R.string.common_custom_3)
    else -> getString(slot.kind.title)
}

/** "14:12" or "2:12 PM", as the phone is set. */
internal fun Context.time(instant: Instant): String = format(instant, "jm")

/** "3 Dec, 14:12": for a time that is not today. */
internal fun Context.dayTime(instant: Instant): String = format(instant, "dMMMjm")

/** "1:42": the countdown as it is shown. */
internal fun clock(seconds: Int): String {
    val left = seconds.coerceAtLeast(0)
    return "%d:%02d".format(left / 60, left % 60)
}

/** "1 minute, 5 seconds left": TalkBack reads what the screen shows, not a rounded number. */
internal fun Context.spokenTimeLeft(seconds: Int): String {
    val left = seconds.coerceAtLeast(0)
    val minutes = left / 60
    val rest = left % 60
    val parts = buildList {
        if (minutes > 0) add(resources.getQuantityString(R.plurals.unlock_n_minutes_spoken, minutes, minutes))
        if (rest > 0 || minutes == 0) add(resources.getQuantityString(R.plurals.unlock_n_seconds_spoken, rest, rest))
    }
    return getString(R.string.common_x_left, parts.joinToString(", "))
}

/** The one Get help, with the words TalkBack reads everywhere. */
@Composable
internal fun getHelp(onClick: () -> Unit): GetHelpAction {
    val label = stringResource(R.string.common_get_help)
    val spoken = "$label. " + stringResource(R.string.common_tools_for_a_strong_urge_your_partner)
    return GetHelpAction(label, spoken, onClick)
}

/** False in screenshot tests: the clock stands still, so a picture is the same on every run. */
internal val LocalClockRuns = staticCompositionLocalOf { true }

/**
 * Trusted time, read again every [everyMillis] while the screen is shown. Waits and countdowns are worked out from it
 * and never counted by the screen itself, so leaving and coming back shows the truth.
 */
@Composable
internal fun rememberNow(core: AppCore, everyMillis: Long = 1_000): Instant {
    // Tests: read whenever the screen is drawn; they move the fake clock themselves.
    if (!LocalClockRuns.current) return core.device.now()
    var now by remember { mutableStateOf(core.device.now()) }
    LaunchedEffect(everyMillis) {
        while (true) {
            delay(everyMillis)
            now = core.device.now()
        }
    }
    return now
}
