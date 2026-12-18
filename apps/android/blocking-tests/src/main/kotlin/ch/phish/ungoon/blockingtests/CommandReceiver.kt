package ch.phish.ungoon.blockingtests

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.provider.Settings
import ch.phish.ungoon.blocking.Blocking
import ch.phish.ungoon.blocking.api.BlockingAdapter
import ch.phish.ungoon.blocking.api.BlockingPlan
import ch.phish.ungoon.blocking.api.PlannedModule
import ch.phish.ungoon.blocking.api.movedUpTo
import ch.phish.ungoon.core.blocking.SessionKind
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.TimeReference
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.time.Duration
import java.time.Instant

/**
 * What the app does in real life, for adb (see suite/device.py):
 * - `plan --es modules "SOCIAL:NUDGE:pkg,pkg;GAMING:LOCKDOWN:pkg"` (empty = switch everything off)
 * - `open --es slot SOCIAL [--es target pkg] --ei secs 20`   without a target: the partner's approval
 * - `end --es slot SOCIAL [--es target pkg]`
 * - `state`, `apps`
 */
class CommandReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val adapter = Blocking.adapter(context)
        val pending = goAsync()
        CoroutineScope(Dispatchers.Main).launch {
            pending.resultData = try {
                adapter.answer(context, intent)
            } catch (e: RuntimeException) {
                "error ${e.javaClass.simpleName}"
            }
            pending.finish()
        }
    }

    private suspend fun BlockingAdapter.answer(context: Context, intent: Intent): String {
        val reading = context.clock()
        val slot = intent.getStringExtra("slot")?.let(ModuleSlot::valueOf)
        val target = intent.getStringExtra("target")
        return when (intent.getStringExtra("do")) {
            "plan" -> apply(
                BlockingPlan(
                    modules = modules(intent.getStringExtra("modules").orEmpty()),
                    time = TimeReference().observe(reading),
                ),
            ).toString()
            "open" -> {
                val time = state().plan.time.movedUpTo(reading)
                val until = time.trustedNow(reading) + Duration.ofSeconds(intent.getIntExtra("secs", 20).toLong())
                val kind = if (target == null) SessionKind.PARTNER_GRANT else SessionKind.NUDGE
                startSession(SessionRequest(checkNotNull(slot), target, until, kind), time).toString()
            }
            "end" -> endSession(checkNotNull(slot), target).toString()
            "apps" -> installedApps().joinToString(" ") { it.pkg }
            else -> report()
        }
    }

    private suspend fun BlockingAdapter.report(): String {
        val engine = state()
        val facts = health.value
        return JSONObject()
            .put("modules", engine.plan.modules.size)
            .put("opens", engine.plan.sessions.entries.size)
            .put("held", engine.held.values.sumOf { it.size })
            .put("running", facts.isServiceRunning)
            .put("usage", facts.usageAccess)
            .put("overlay", facts.overlay)
            .put("restricted", facts.isBatteryRestricted)
            .put("forceStopped", facts.wasForceStopped)
            .put("cannotSee", facts.cannotSeeApps)
            .put("notCovered", JSONArray(notCovered.value.map { it.name }))
            .put("taps", JSONArray(tapsSeen))
            .toString()
    }

    private fun modules(text: String) = text.split(";").filter { it.isNotBlank() }.map {
        val (slot, level, pkgs) = it.split(":")
        PlannedModule(ModuleSlot.valueOf(slot), Level.valueOf(level), pkgs.split(",").toSet())
    }

    private fun Context.clock() = ClockReading(
        Instant.ofEpochMilli(System.currentTimeMillis()),
        Duration.ofMillis(SystemClock.elapsedRealtime()),
        Settings.Global.getInt(contentResolver, Settings.Global.BOOT_COUNT, 0).toString(),
    )
}
