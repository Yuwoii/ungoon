package ch.phish.ungoon.spike.helper

import android.app.Activity
import android.app.PictureInPictureParams
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.WindowManager
import android.widget.TextView

private const val VICTIM = "ch.phish.ungoon.spike.victim"

/** A plain blue screen. `--es do pip` makes it a small window. */
class MainActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        setContentView(TextView(this).apply { text = "HELPER"; setBackgroundColor(Color.rgb(0, 0, 220)) })
        obey(intent)
    }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); obey(intent) }

    private fun obey(intent: Intent) {
        if (intent.getStringExtra("do") != "pip") return
        Handler(Looper.getMainLooper()).postDelayed({ enterPictureInPictureMode(PictureInPictureParams.Builder().build()) }, 1500)
    }
}

/** See-through and tiny: whatever lies below stays visible, but paused. */
class GlassActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        window.setLayout(60, 60)
        window.setGravity(Gravity.TOP or Gravity.START)
        window.addFlags(WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL)
        setContentView(TextView(this).apply { text = "g" })
    }
}

/** One public call that opens the victim and, at once, the see-through screen over it. */
class StackActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        startActivities(
            arrayOf(
                Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                    .setClassName(VICTIM, "$VICTIM.VictimActivity").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                Intent(this, GlassActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            ),
        )
        finish()
    }
}
