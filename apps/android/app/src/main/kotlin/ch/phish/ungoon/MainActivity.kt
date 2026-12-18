package ch.phish.ungoon

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import ch.phish.ungoon.app.LoggoutShell
import ch.phish.ungoon.app.graph
import ch.phish.ungoon.state.PushMessage
import ch.phish.ungoon.ui.theme.LoggoutTheme
import kotlinx.coroutines.launch

/** The only activity of the app's own screens. Work is started in the app's scope: it must survive a turned phone. */
class MainActivity : ComponentActivity() {
    private val notificationQuestion =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) {
            graph.phone.notificationsWereAsked()
            graph.scope.launch { graph.core.notifications.permissionMayHaveChanged() }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // Restored: the navigation knows where we were, and an old tap must not open its screen again.
        if (savedInstanceState == null) follow(intent)
        setContent { LoggoutTheme { LoggoutShell(graph.core, ::askForNotifications) } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        follow(intent)
    }

    override fun onStart() {
        super.onStart()
        if (isTurning) {
            isTurning = false
            return
        }
        graph.scope.launch {
            graph.core.notifications.permissionMayHaveChanged()
            graph.core.lifecycle.refresh()
        }
    }

    override fun onStop() {
        super.onStop()
        // Turned, or another language: the app does not leave, so a wait goes on (LV-4).
        isTurning = isChangingConfigurations
        if (!isTurning) graph.scope.launch { graph.core.lifecycle.wentAway() }
    }

    /**
     * A notification of ours, or a push that Android showed (its data come as extras). Every app may start this
     * activity with any extras: they only choose a screen, which then asks the server.
     */
    private fun follow(intent: Intent) {
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        val message = PushMessage.of(
            intent.getStringExtra(PushMessage.KEY_TYPE), intent.getStringExtra(PushMessage.KEY_REQUEST),
        ) ?: return
        graph.scope.launch { graph.core.pushes.open(message) }
    }

    private fun askForNotifications() {
        if (Build.VERSION.SDK_INT >= 33) notificationQuestion.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    private companion object {
        /** Between the two lives of the activity. */
        var isTurning = false
    }
}
