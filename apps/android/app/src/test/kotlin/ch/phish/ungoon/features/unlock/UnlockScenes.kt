package ch.phish.ungoon.features.unlock

import androidx.compose.runtime.Composable
import ch.phish.ungoon.blocking.api.BlockScreenRequest
import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.blocking.api.BlockedApp
import ch.phish.ungoon.core.rules.CommitSettings
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.NudgeSettings
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.fake.FakeApp
import ch.phish.ungoon.state.AppCore
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlin.coroutines.CoroutineContext
import java.time.Duration

/**
 * Every S state as the person meets it, made on the real state layer with fakes. A scene acts as the person would
 * (block screen, waits, taps) and then shows the screen; nothing is put into the models by hand.
 */
class UnlockScene(val name: String, val make: FakeApp.() -> @Composable () -> Unit) {
    override fun toString() = name
}

private const val PHOTOS = "com.example.photos"
private const val GAME = "com.example.blocks"
private const val BROWSER = "com.example.browser"
private const val BETS = "com.example.bets"

private val noExits = UnlockStatusExits({}, {}, {}, {}, {})

private fun FakeApp.pass(by: Duration) = runBlocking {
    clock.advance(by)
    core.lifecycle.refresh()
}

private fun AppCore.blockScreen(slot: ModuleSlot, pkg: String) = blockScreens.tapped(BlockScreenTap.Second(slot, pkg))

private fun FakeApp.pause(seconds: Long, open: Boolean = false): @Composable () -> Unit {
    core.blockScreen(ModuleSlot.SOCIAL, PHOTOS)
    val model = NudgePauseModel(core, ModuleSlot.SOCIAL)
    if (seconds > 0) pass(Duration.ofSeconds(seconds))
    if (open) runBlocking { model.open() }
    return { NudgePauseScreen(core, model, {}, {}) }
}

private fun FakeApp.reason(text: String, waited: Boolean, leaveField: Boolean = false, open: Boolean = false):
    @Composable () -> Unit {
    core.blockScreen(ModuleSlot.GAMING, GAME)
    val model = CommitReasonModel(core, ModuleSlot.GAMING)
    runBlocking { model.resumed() }
    model.type(text)
    if (leaveField) model.fieldLeft()
    // Waited = the whole step, whatever it is (the second Commit open of a day waits longer than the first).
    pass(Duration.ofSeconds(if (waited) model.remainingSeconds(core.device.now()).toLong() else 12))
    if (open) runBlocking { model.submit() }
    return { CommitReasonScreen(core, model, {}, {}) }
}

private fun FakeApp.ask(slot: ModuleSlot = ModuleSlot.PORN, offline: Boolean = false, error: Boolean = false):
    @Composable () -> Unit {
    val model = AskPartnerModel(core, slot)
    heldStores[this]?.let { store ->
        // S8-Sending: the send starts and stays on its way, because the phone's storage is held.
        model.toggle(UnlockPresetReason.WORK)
        store.hold()
        CoroutineScope(Dispatchers.Unconfined).launch { model.send() }
        return { AskPartnerScreen(core, model, {}, {}, {}) }
    }
    model.toggle(UnlockPresetReason.WORK)
    partners.isOffline = offline
    if (error) partners.partner = ch.phish.ungoon.data.partner.MyPartner.None
    if (offline || error) runBlocking { model.send() }
    return { AskPartnerScreen(core, model, {}, {}, {}) }
}

private fun FakeApp.status(slot: ModuleSlot = ModuleSlot.PORN, then: FakeApp.() -> Unit = {}): @Composable () -> Unit {
    runBlocking { AskPartnerModel(core, slot).send() }
    then()
    val model = UnlockStatusModel(core, slot)
    runBlocking { model.refresh() }
    return { UnlockStatusScreen(core, model, noExits) }
}

private fun FakeApp.answer(isApproved: Boolean) =
    partners.answerMine(core.unlocks.request(ModuleSlot.PORN)!!.id, isApproved, minutes = if (isApproved) 15 else null)

private fun FakeApp.block(slot: ModuleSlot, pkg: String, level: Level): @Composable () -> Unit = {
    UnlockBlockScreenHost(androidx.compose.ui.platform.LocalContext.current, core)
        .BlockScreen(BlockScreenRequest(BlockedApp(pkg, slot, level))) {}
}

val unlockScenes = listOf(
    UnlockScene("s10-breathing") { pause(seconds = 2) },
    UnlockScene("s10-ready") { pause(seconds = 8) },
    UnlockScene("s10-done") { pause(seconds = 8, open = true) },
    UnlockScene("s6-cooling") { reason("", waited = false) },
    UnlockScene("s6-too-short") { reason("bored", waited = false, leaveField = true) },
    UnlockScene("s6-entry") { reason("ranked match with Tim, then bed", waited = true) },
    UnlockScene("s6-done") { reason("ranked match with Tim, then bed", waited = true, open = true) },
    UnlockScene("s6-allowance-used") { reason("ranked match with Tim, then bed", waited = true, open = true) },
    UnlockScene("s8-compose") { ask() },
    UnlockScene("s8-sending") { ask() },
    UnlockScene("s8-offline") { ask(offline = true) },
    UnlockScene("s8-error") { ask(error = true) },
    UnlockScene("s9-waiting") { status() },
    UnlockScene("s9-active") { status { answer(isApproved = true) } },
    UnlockScene("s9-denied") { status { answer(isApproved = false) } },
    UnlockScene("s9-no-answer") { status { pass(Duration.ofMinutes(31)) } },
    UnlockScene("s1-default") { block(ModuleSlot.SOCIAL, PHOTOS, Level.NUDGE) },
    UnlockScene("s2-default") { block(ModuleSlot.GAMING, GAME, Level.COMMIT) },
    UnlockScene("s3-locked") { block(ModuleSlot.PORN, BROWSER, Level.LOCKDOWN) },
    UnlockScene("s3-locked-until") { block(ModuleSlot.GAMBLING, BETS, Level.LOCKDOWN) },
    UnlockScene("s3-request-pending") {
        runBlocking { AskPartnerModel(core, ModuleSlot.PORN).send() }
        block(ModuleSlot.PORN, BROWSER, Level.LOCKDOWN)
    },
)

/** A fresh app for each picture: Sam is the partner, four modules, nothing opened yet. */
fun sceneApp(): FakeApp = FakeApp.standard()

/**
 * For S1-CapReached, S2-AllowanceUsed and S6-AllowanceUsed: the one Nudge open and Gaming's 10 minutes are really
 * used (an allowance of 0 would never count as "used", so the block screen would show its plain line).
 */
fun usedUpApp(): FakeApp = runBlocking {
    FakeApp().apply {
        pair()
        seedModules(
            standardModules().map {
                when (it.id) {
                    ModuleSlot.SOCIAL -> it.copy(nudge = NudgeSettings(openCap = 1))
                    ModuleSlot.GAMING -> it.copy(commit = CommitSettings(allowanceMinutes = 10))
                    else -> it
                }
            },
        )
        core.lifecycle.refresh()
        core.blockScreen(ModuleSlot.SOCIAL, PHOTOS)
        val pause = NudgePauseModel(core, ModuleSlot.SOCIAL)
        clock.advance(Duration.ofSeconds(8))
        pause.open()
        core.blockScreen(ModuleSlot.GAMING, GAME)
        val gate = CommitReasonModel(core, ModuleSlot.GAMING)
        gate.resumed()
        gate.type("ranked match with Tim, then bed")
        clock.advance(Duration.ofSeconds(30))
        gate.submit()
        check(gate.phase is CommitReasonModel.Phase.Done) { "the first Commit open did not happen" }
        clock.advance(Duration.ofMinutes(11))
        core.lifecycle.refresh()
    }
}

val usedUpScenes = listOf(
    UnlockScene("s1-cap-reached") { block(ModuleSlot.SOCIAL, PHOTOS, Level.NUDGE) },
    UnlockScene("s2-allowance-used") { block(ModuleSlot.GAMING, GAME, Level.COMMIT) },
)

/** The app each picture starts from. */
fun appFor(scene: UnlockScene): FakeApp = when {
    scene in usedUpScenes || scene.name == "s6-allowance-used" -> usedUpApp()
    scene.name == "s8-sending" -> heldApp()
    else -> sceneApp()
}

private val heldStores = java.util.WeakHashMap<FakeApp, HeldStore>()

/** A store that can be held: what is saved after [hold] waits, so a send stays "on its way" for the picture. */
class HeldStore : CoroutineDispatcher() {
    private var isHeld = false
    private val waiting = mutableListOf<Runnable>()

    fun hold() {
        isHeld = true
    }

    override fun dispatch(context: CoroutineContext, block: Runnable) {
        if (isHeld) waiting += block else block.run()
    }
}

/** From now on, what the app saves waits: a send started after this stays "on its way". */
fun FakeApp.holdStore() = checkNotNull(heldStores[this]) { "not a heldApp()" }.hold()

/** The standard app on a [HeldStore]: for S8-Sending. */
fun heldApp(): FakeApp = runBlocking {
    val store = HeldStore()
    FakeApp(io = store).apply {
        heldStores[this] = store
        pair()
        seedModules()
        core.lifecycle.refresh()
    }
}
