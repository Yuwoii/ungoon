package ch.phish.ungoon.blocking

import android.content.Intent
import android.graphics.Bitmap
import ch.phish.ungoon.blocking.api.BlockingAdapter
import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.blocking.api.BlockingPlan
import ch.phish.ungoon.blocking.api.EngineState
import ch.phish.ungoon.blocking.api.InstalledApp
import ch.phish.ungoon.blocking.api.SettingsScreen
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.TimeReference
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** [BlockingAdapter] over the real engine. */
internal class AndroidBlockingAdapter(private val engine: Engine) : BlockingAdapter {
    private val settings = SettingsIntents(engine.context)

    override val permissions get() = engine.health.permissions
    override val health get() = engine.health.facts
    override val notCovered get() = engine.health.notCovered
    override val battery get() = engine.health.battery

    override suspend fun settledPermissions(): BlockingPermissions = withContext(Dispatchers.IO) {
        engine.health.refresh()
        engine.health.settle()
    }

    override suspend fun mayBeRestrictedSetting(): Boolean = withContext(Dispatchers.IO) {
        !permissions.value.isApproved && settings.wasInstalledFromFile()
    }

    override fun settingsIntent(screen: SettingsScreen): Intent? = settings.intent(screen)

    override suspend fun installedApps(): List<InstalledApp> =
        withContext(Dispatchers.IO) { engine.catalog.installedApps(engine.facts.refresh()) }

    override suspend fun label(pkg: String): String? = withContext(Dispatchers.IO) { engine.catalog.label(pkg) }

    override suspend fun icon(pkg: String, sizePx: Int): Bitmap? =
        withContext(Dispatchers.IO) { engine.catalog.icon(pkg, sizePx) }

    override fun launchIntent(pkg: String): Intent? = engine.catalog.launchIntent(pkg)

    override suspend fun apply(plan: BlockingPlan): Boolean = changed { replace(plan) }

    override suspend fun startSession(request: SessionRequest, time: TimeReference): Boolean = changed {
        change { it.copy(time = time).opening(request, time.trustedNow(engine.phone.read())) }
    }

    override suspend fun endSession(slot: ModuleSlot, target: String?): Boolean =
        changed { change { it.closing(slot, target) } }

    override suspend fun state(): EngineState = withContext(Dispatchers.IO) {
        val plan = engine.plans.current
        val installed = engine.catalog.blockable(engine.facts.refreshDefaults())
        val isWorking = health.value.isServiceRunning && permissions.value.isApproved
        val now = plan.time.trustedNow(engine.phone.read())
        EngineState(plan, if (isWorking) plan.held(now, engine.calendar(), installed) else emptyMap(), installed)
    }

    override fun forceStopShown() = engine.health.forceStopShown()

    private suspend fun changed(change: PlanStore.() -> Boolean): Boolean = withContext(Dispatchers.IO) {
        engine.plans.change().also { engine.planChanged() }
    }
}
