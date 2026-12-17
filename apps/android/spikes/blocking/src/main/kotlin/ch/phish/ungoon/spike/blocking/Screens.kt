package ch.phish.ungoon.spike.blocking

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import android.window.OnBackInvokedDispatcher

val ACTIVITY_COLOR = Color.rgb(200, 0, 200)   // magenta = block activity
val OVERLAY_COLOR = Color.rgb(0, 0, 220)      // blue = overlay

fun Context.goHome() = startActivity(
    Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
)

/** Same content for both kinds of block screen; touches and back end up at "close". */
class BlockView(context: Context, label: String, bg: Int, private val onDrawn: () -> Unit, private val onClose: () -> Unit) :
    LinearLayout(context) {
    init {
        orientation = VERTICAL; gravity = Gravity.CENTER; setBackgroundColor(bg); isClickable = true
        addView(TextView(context).apply { text = label; textSize = 28f; setTextColor(Color.WHITE) })
        addView(Button(context).apply { text = "CLOSE"; setOnClickListener { log("ev=close via=button"); onClose() } })
    }
    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        viewTreeObserver.registerFrameCommitCallback(onDrawn)
        if (Build.VERSION.SDK_INT >= 33) findOnBackInvokedDispatcher()?.registerOnBackInvokedCallback(
            OnBackInvokedDispatcher.PRIORITY_DEFAULT) { log("ev=close via=back"); onClose() }
    }
    override fun dispatchKeyEvent(e: KeyEvent): Boolean {
        if (e.keyCode == KeyEvent.KEYCODE_BACK) {
            if (e.action == KeyEvent.ACTION_UP) { log("ev=close via=backkey"); onClose() }
            return true
        }
        return super.dispatchKeyEvent(e)
    }
}

class BlockActivity : Activity() {
    override fun onCreate(state: Bundle?) { super.onCreate(state); log("ev=act_create task=$taskId") }
    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); log("ev=act_newintent") }
    override fun onResume() {
        super.onResume()
        resumed = true
        log("ev=act_resume multi=$isInMultiWindowMode")
        val v = BlockView(this, "BLOCKED (activity)", ACTIVITY_COLOR, { drawn = true; log("ev=act_drawn") }, { goHome() })
        setContentView(v)
    }
    override fun onPause() { resumed = false; log("ev=act_pause"); super.onPause() }
    override fun onStop() { drawn = false; log("ev=act_stop"); super.onStop() }
    override fun onDestroy() { log("ev=act_destroy"); super.onDestroy() }
    override fun onConfigurationChanged(c: Configuration) { super.onConfigurationChanged(c); log("ev=act_config") }

    companion object {
        @Volatile var resumed = false
        @Volatile var drawn = false
    }
}

/** adb entry: am start -n …/.MainActivity --es mode C --ei poll 500 --ez on true */
class MainActivity : Activity() {
    override fun onCreate(state: Bundle?) { super.onCreate(state); show(); applyConfig(intent.extras) }
    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); applyConfig(intent.extras) }
    private fun applyConfig(b: Bundle?) {
        configure(b)
        if (cfg.getBoolean("on", false)) WatchService.start(this, "ui")
    }
    private fun show() = setContentView(LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER; setBackgroundColor(Color.DKGRAY)
        addView(TextView(context).apply { text = "Spike blocker\n${perms()}"; setTextColor(Color.WHITE) } as View)
    })
}
