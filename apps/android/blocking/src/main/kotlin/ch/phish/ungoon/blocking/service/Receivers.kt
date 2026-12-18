package ch.phish.ungoon.blocking.service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import ch.phish.ungoon.blocking.Engine
import ch.phish.ungoon.blocking.EngineLog

/**
 * After a boot (also sent to us when we are opened after a force stop) and after our own update. Not exported: only
 * the system can reach it, and it still looks at the action, because an intent may name a receiver directly.
 */
internal class RestartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in actions) return
        EngineLog.write { "ev=restart by=${intent.action?.substringAfterLast('.')}" }
        repair(context, "restart")
    }

    companion object {
        val actions = setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED)
    }
}

/** The alarm of [Watchdog]. */
internal class WatchdogReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Watchdog.ACTION) return
        EngineLog.write { "ev=watchdog" }
        repair(context, "watchdog")
    }
}

private fun BroadcastReceiver.repair(context: Context, from: String) {
    val pending = goAsync()
    Engine.get(context).ensureRunning(from) { pending.finish() }
}
