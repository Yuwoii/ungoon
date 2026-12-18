package ch.phish.ungoon.features.unlock

import android.content.ActivityNotFoundException
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner

/**
 * Starts the app that was just opened. Android lets us do what iOS cannot: the person does not have to find
 * the app again. False = it has no screen to start, or the system refused: then they open it themselves.
 */
internal fun Context.launchOpened(core: AppCore, pkg: String?): Boolean {
    val intent = pkg?.let(core.opens::launch) ?: return false
    return try {
        startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }
}

/**
 * S6-Done, S10-Done: "Social is open until 14:13." Names the module, never the app. The app is started once, right
 * away; "Open it" starts it again for someone who came back here first.
 */
@Composable
internal fun OpenedPart(
    core: AppCore,
    pkg: String?,
    title: String,
    note: String?,
    onDone: () -> Unit,
    startsAtOnce: Boolean = true,
) {
    val context = LocalContext.current
    // A binder call to the package manager: once per app, not on every second's redraw.
    val canLaunch = remember(pkg) { pkg != null && core.opens.launch(pkg) != null }
    // Once per open, not again after the screen was rebuilt (rotation, dark mode).
    var hasStarted by rememberSaveable { mutableStateOf(!startsAtOnce) }
    LaunchedEffect(Unit) {
        if (!hasStarted) {
            hasStarted = true
            context.launchOpened(core, pkg)
        }
    }
    val message = listOfNotNull(
        note,
        stringResource(if (canLaunch) R.string.unlock_block_comes_back else R.string.unlock_open_it_yourself),
    ).joinToString(" ")
    StatusBanner(BannerKind.Success, title, message = message)
    if (canLaunch) {
        PrimaryButton(stringResource(R.string.unlock_open_it), { context.launchOpened(core, pkg) })
        SecondaryButton(stringResource(R.string.common_done), onDone)
    } else {
        PrimaryButton(stringResource(R.string.common_done), onDone)
    }
}

/** The block screen is gone from memory (the process ended): send the person back to the app, honestly. */
@Composable
internal fun AppUnknownPart(onBack: () -> Unit) {
    val app = stringResource(R.string.app_name)
    StatusBanner(
        BannerKind.Info,
        stringResource(R.string.unlock_app_unknown_title),
        message = stringResource(R.string.unlock_app_unknown_text, app),
    )
    QuietButton(stringResource(R.string.common_back), onBack)
}

/** S6-NotAvailable, S10-NotAvailable: the way changed meanwhile ("Try again" could never work). */
@Composable
internal fun NotAvailablePart(module: String, onBack: () -> Unit) {
    StatusBanner(BannerKind.Info, stringResource(R.string.unlock_way_changed, module))
    PrimaryButton(stringResource(R.string.common_back), onBack)
}

/** The activity behind a Compose context, to tell a rotation from leaving. */
internal tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}
