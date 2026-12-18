package ch.phish.ungoon.blocking.cover

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.PowerManager
import android.view.ViewGroup.LayoutParams
import androidx.activity.ComponentActivity
import androidx.activity.addCallback
import androidx.activity.enableEdgeToEdge
import ch.phish.ungoon.blocking.Engine
import ch.phish.ungoon.blocking.EngineLog

/**
 * The block screen as an activity. Only the engine opens it (`exported=false`) and only for a running request. If the
 * system brings it back by itself (the back stack, a restart after the process died), it stands in front of nothing
 * and closes.
 */
internal class BlockActivity : ComponentActivity() {
    private val covers get() = Engine.get(this).covers
    private var isAskedFor = false
    private var wasLeft = false

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        enableEdgeToEdge()
        isAskedFor = state == null
        onBackPressedDispatcher.addCallback(this) { covers.closeTapped() }
        covers.attached(this)
        setContentView(covers.content(this), LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        isAskedFor = true
    }

    override fun onResume() {
        super.onResume()
        val isStale = !isAskedFor && wasLeft || covers.request == null
        isAskedFor = false
        wasLeft = false
        EngineLog.write { "ev=activity_resume stale=$isStale multi=$isInMultiWindowMode" }
        if (isStale) leave() else traceFirstFrame()
    }

    override fun onStop() {
        // Stopped because the display went dark is not "left": the same block goes on when it comes back.
        wasLeft = getSystemService(PowerManager::class.java).isInteractive
        EngineLog.write { "ev=activity_stop" }
        super.onStop()
    }

    fun leave() = finishAndRemoveTask()

    private fun traceFirstFrame() = EngineLog.write {
        window.decorView.viewTreeObserver.registerFrameCommitCallback { EngineLog.write { "ev=activity_drawn" } }
        "ev=activity_wait"
    }

    companion object {
        /**
         * Carries nothing: the system keeps intents and writes them into its dumps. [isAfresh] replaces the one in
         * front. Only that closes a chat bubble above it; starting the same one again changes nothing (API 36, 37).
         */
        fun intent(context: Context, isAfresh: Boolean): Intent = Intent(context, BlockActivity::class.java).addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION or
                Intent.FLAG_ACTIVITY_NO_USER_ACTION or if (isAfresh) Intent.FLAG_ACTIVITY_CLEAR_TASK else 0,
        )
    }
}
