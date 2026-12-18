package ch.phish.ungoon.spike.victim

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Person
import android.app.PictureInPictureParams
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.Log
import android.view.MotionEvent
import android.view.View

fun log(msg: String) { Log.i("SPIKE_VICTIM", "t=${SystemClock.elapsedRealtime()} $msg") }

/** Plain green screen with a running counter: easy to recognise in a screenshot. */
class CounterView(context: Context, private val label: String, private val bg: Int) : View(context) {
    private val paint = Paint().apply { color = Color.BLACK; textSize = 64f }
    private var frame = 0
    private var waiting = false
    var paused = true

    fun resumed() { waiting = true; paused = false; invalidate() }

    override fun onDraw(canvas: Canvas) {
        canvas.drawColor(bg)
        canvas.drawText("$label #${frame++} t=${SystemClock.elapsedRealtime()}", 40f, height / 2f, paint)
        if (waiting) {
            waiting = false
            viewTreeObserver.registerFrameCommitCallback { log("ev=drawn act=$label") }
        }
        postInvalidateDelayed(100)
    }
}

abstract class BaseActivity(private val label: String, private val bg: Int) : Activity() {
    private lateinit var view: CounterView
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        view = CounterView(this, label, bg)
        setContentView(view)
        log("ev=create act=$label task=$taskId")
    }
    override fun onResume() { super.onResume(); log("ev=resume act=$label task=$taskId multi=$isInMultiWindowMode"); view.resumed() }
    override fun onPause() { log("ev=pause act=$label pip=$isInPictureInPictureMode"); super.onPause() }
    override fun onStop() { log("ev=stop act=$label"); super.onStop() }
    override fun onDestroy() { log("ev=destroy act=$label"); super.onDestroy() }
    override fun onPictureInPictureModeChanged(pip: Boolean, c: Configuration) { log("ev=pipchanged pip=$pip") }
    override fun onTouchEvent(e: MotionEvent): Boolean { log("ev=touch act=$label action=${e.actionMasked}"); return true }
}

class SecondActivity : BaseActivity("second", Color.rgb(0, 150, 0))

/**
 * A player screen of its own, like video apps have: it goes into picture-in-picture while the main screen does not.
 * adb: am broadcast -a spike.victim.PLAYER
 */
class PlayerActivity : BaseActivity("player", Color.rgb(0, 220, 40)) {
    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) { enterPictureInPictureMode(PictureInPictureParams.Builder().build()) }
    }
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val filter = IntentFilter("spike.victim.PLAYER")
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(receiver, filter, RECEIVER_EXPORTED)
        else @Suppress("UnspecifiedRegisterReceiverFlag") registerReceiver(receiver, filter)
    }
    override fun onDestroy() { unregisterReceiver(receiver); super.onDestroy() }
}

/** What a chat app shows in a bubble: a live screen above every other app. */
class BubbleActivity : BaseActivity("bubble", Color.rgb(0, 215, 0))

/** A conversation that may float as a bubble (Android 11+). */
private fun Activity.sendBubble() {
    if (Build.VERSION.SDK_INT < 30) return
    val open = Intent(Intent.ACTION_VIEW).setClass(this, BubbleActivity::class.java)
    val icon = Icon.createWithResource(this, android.R.drawable.ic_dialog_info)
    val bob = Person.Builder().setName("Bob").setImportant(true).build()
    getSystemService(ShortcutManager::class.java).pushDynamicShortcut(
        ShortcutInfo.Builder(this, "bob").setLongLived(true).setShortLabel("Bob").setIcon(icon).setPerson(bob).setIntent(open).build(),
    )
    val notes = getSystemService(NotificationManager::class.java)
    notes.createNotificationChannel(
        NotificationChannel("b", "Bubbles", NotificationManager.IMPORTANCE_HIGH).apply { setAllowBubbles(true) },
    )
    val tap = PendingIntent.getActivity(this, 2, open, if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
    notes.notify(
        2,
        Notification.Builder(this, "b").setSmallIcon(icon).setContentTitle("BOB").setShortcutId("bob")
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setStyle(Notification.MessagingStyle(bob).addMessage("hi", System.currentTimeMillis(), bob))
            .setBubbleMetadata(Notification.BubbleMetadata.Builder(tap, icon).setDesiredHeight(600).setAutoExpandBubble(true).build())
            .build(),
    )
}

/** adb: am broadcast -a spike.victim.CMD --es do second|player|pip|notify|bubble|auto|hint|adjacent */
class VictimActivity : BaseActivity("main", Color.rgb(0, 200, 0)) {
    private var pipOnLeave = false
    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) { command(i.getStringExtra("do") ?: "") }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val filter = IntentFilter("spike.victim.CMD")
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(receiver, filter, RECEIVER_EXPORTED)
        else @Suppress("UnspecifiedRegisterReceiverFlag") registerReceiver(receiver, filter)
        intent.getStringExtra("do")?.let(::command)
    }
    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); intent.getStringExtra("do")?.let(::command) }
    override fun onDestroy() { unregisterReceiver(receiver); super.onDestroy() }
    override fun onUserLeaveHint() {
        log("ev=leavehint")
        if (pipOnLeave) enterPictureInPictureMode(PictureInPictureParams.Builder().build())
    }

    private fun command(what: String) {
        log("ev=cmd do=$what")
        when (what) {
            "second" -> startActivity(Intent(this, SecondActivity::class.java))
            "player" -> startActivity(Intent(this, PlayerActivity::class.java))
            "adjacent" -> startActivity(Intent(this, SecondActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT or Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_MULTIPLE_TASK))
            "pip" -> enterPictureInPictureMode(PictureInPictureParams.Builder().build())
            "hint" -> pipOnLeave = true
            "auto" -> if (Build.VERSION.SDK_INT >= 31) setPictureInPictureParams(PictureInPictureParams.Builder().setAutoEnterEnabled(true).build())
            "bubble" -> sendBubble()
            "notify" -> {
                val nm = getSystemService(NotificationManager::class.java)
                nm.createNotificationChannel(NotificationChannel("v", "Victim", NotificationManager.IMPORTANCE_HIGH))
                val pi = PendingIntent.getActivity(this, 1, Intent(this, SecondActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
                nm.notify(1, Notification.Builder(this, "v").setSmallIcon(android.R.drawable.ic_dialog_info)
                    .setContentTitle("VICTIM NOTIFICATION").setContentIntent(pi).build())
            }
        }
    }
}
