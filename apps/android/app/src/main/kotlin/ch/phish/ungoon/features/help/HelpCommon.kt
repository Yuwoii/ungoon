package ch.phish.ungoon.features.help

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.format
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module as moduleOf
import ch.phish.ungoon.ui.components.GetHelpAction
import kotlinx.coroutines.delay
import java.time.Instant

/** The module's own name: the person's label for a Custom one, else the kind. Shown on this phone only. */
@Composable
internal fun moduleName(module: Module?): String = when {
    module == null -> stringResource(R.string.help_this_app)
    module.kind == ModuleKind.CUSTOM && !module.customLabel.isNullOrBlank() -> module.customLabel.orEmpty()
    else -> stringResource(module.kind.nameRes)
}

internal val ModuleKind.nameRes: Int
    get() = when (this) {
        ModuleKind.SOCIAL -> R.string.common_social
        ModuleKind.GAMING -> R.string.common_gaming
        ModuleKind.GAMBLING -> R.string.common_gambling
        ModuleKind.PORN -> R.string.common_porn
        ModuleKind.CUSTOM -> R.string.common_custom
    }

internal fun AppCore.module(slot: ModuleSlot?): Module? = slot?.let { device.snapshot?.moduleOf(it) }

/** "14:13" or "2:13 PM", as the phone shows times. */
internal fun Context.clock(instant: Instant): String = format(instant, "jm")

/** "3 Mar, 14:00". */
internal fun Context.dayAndClock(instant: Instant): String = format(instant, "dMMMjm")

/** "1:42" for a wait or the guide. */
internal fun minutesAndSeconds(seconds: Long): String = "%d:%02d".format(seconds / 60, seconds % 60)

/** The app's clock, read again every second while the screen is there. */
@Composable
internal fun rememberTick(core: AppCore, everyMillis: Long = 1_000): Instant {
    var now by remember { mutableStateOf(core.device.now()) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(everyMillis)
            now = core.device.now()
        }
    }
    return now
}

/** "Get help" from screens of this package that are not Get help itself. */
@Composable
internal fun helpAction(nav: NavController, slot: ModuleSlot? = null): GetHelpAction {
    val label = stringResource(R.string.common_get_help)
    val spoken = stringResource(R.string.common_x_x_2, label, stringResource(R.string.common_tools_for_a_strong_urge_your_partner))
    return GetHelpAction(label, spoken) { nav.navigate(GetHelp(slot?.code)) }
}

/** Back, or Home when there is nothing under this screen (it was opened from a block screen). */
internal fun NavController.leave() {
    if (!popBackStack()) navigate(Home) { popUpTo(0) }
}

/** Closes Get help with everything opened from it. */
internal fun NavController.closeHelp() {
    if (!popBackStack<GetHelp>(inclusive = true)) leave()
}

/** The phone's home screen: the safe way out of a gate, like "Close" on the block screen. */
internal fun Context.goToPhoneHome() {
    val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    runCatching { startActivity(home) }
}

/** Starts the app that was just opened. False: it has no screen to start; the person opens it themselves. */
internal fun Context.launch(intent: Intent?): Boolean =
    intent != null && runCatching { startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }.isSuccess

@Composable
internal fun appName() = stringResource(R.string.app_name)

@Composable
internal fun context(): Context = LocalContext.current

/** "30 s" or "2 min", like the wait the module asks for. */
@Composable
internal fun waitText(seconds: Int): String = if (seconds < 60) {
    stringResource(R.string.help_android_seconds, seconds)
} else {
    stringResource(R.string.common_x_min, ((seconds + 59) / 60).toString())
}
