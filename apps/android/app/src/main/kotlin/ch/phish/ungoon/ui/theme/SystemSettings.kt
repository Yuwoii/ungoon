package ch.phish.ungoon.ui.theme

import android.app.UiModeManager
import android.content.Context
import android.database.ContentObserver
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext

private fun Context.animationsAreOff(): Boolean =
    Settings.Global.getFloat(contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f

/** "Remove animations" (animator scale 0), also when it changes while the screen is open. */
@Composable
internal fun rememberReducedMotion(): State<Boolean> {
    val context = LocalContext.current
    val state = remember(context) { mutableStateOf(context.animationsAreOff()) }
    DisposableEffect(context) {
        val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) {
                state.value = context.animationsAreOff()
            }
        }
        val uri = Settings.Global.getUriFor(Settings.Global.ANIMATOR_DURATION_SCALE)
        context.contentResolver.registerContentObserver(uri, false, observer)
        state.value = context.animationsAreOff()
        onDispose { context.contentResolver.unregisterContentObserver(observer) }
    }
    return state
}

/** Android 14+ "Contrast": medium and high use the high contrast colours. A change recreates the activity. */
@Composable
internal fun rememberHighContrast(): Boolean {
    val context = LocalContext.current
    return remember(context) {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
            (context.getSystemService(UiModeManager::class.java)?.contrast ?: 0f) >= MEDIUM_CONTRAST
    }
}

private const val MEDIUM_CONTRAST = 0.5f
