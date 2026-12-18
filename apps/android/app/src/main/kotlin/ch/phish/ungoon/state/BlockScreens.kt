package ch.phish.ungoon.state

import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.blocking.api.BlockedApp
import ch.phish.ungoon.core.blocking.AppAccess
import ch.phish.ungoon.core.blocking.AppAccessRules
import ch.phish.ungoon.core.blocking.ShieldButtonPolicy
import ch.phish.ungoon.core.blocking.ShieldCopyRules
import ch.phish.ungoon.core.blocking.ShieldPlainSubtitle
import ch.phish.ungoon.core.blocking.ShieldPress
import ch.phish.ungoon.core.blocking.ShieldPressOutcome
import ch.phish.ungoon.core.blocking.ShieldSecondaryButton
import ch.phish.ungoon.core.blocking.ShieldSubtitleState
import ch.phish.ungoon.core.blocking.SystemFacts
import ch.phish.ungoon.core.rules.DecisionContext
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.UnlockRequestPhase

/** What the block screen says about one app, before it is put into words. */
data class BlockScreenFacts(
    /** The strictest module that holds the app: its slot goes into the taps. */
    val slot: ModuleSlot,
    val level: Level,
    val state: ShieldSubtitleState,
    val plain: ShieldPlainSubtitle,
    val button: ShieldSecondaryButton,
)

private val noFacts = SystemFacts(ownPackage = "", home = emptySet())

/** S1 … S3 and what their buttons lead to. Drawing only reads; a tap is handled once ([tapped]). */
class BlockScreens internal constructor(
    private val services: Services,
    private val device: DeviceState,
    private val people: PeopleState,
    private val presenter: Presenter,
) {
    /** From the last time it was known: after a restart of the phone nobody has asked the server yet. */
    private var wasPaired: Boolean? = null

    internal suspend fun prepare() {
        wasPaired = services.contexts.load()?.hasPartner
    }

    /** Null = not known, and treated as no: never promise a partner who may not be there. */
    private val isPaired: Boolean? get() = people.now.isPaired ?: wasPaired

    fun facts(app: BlockedApp): BlockScreenFacts {
        val paired = isPaired
        val snapshot = device.snapshot
        val now = device.now()
        val context = DecisionContext(now, device.calendar(), paired == true)
        // The engine has already ruled out what is never blocked.
        val access = snapshot?.let {
            AppAccessRules.access(app.pkg, it.moduleStates(now, context.calendar), it.sessions, context, noFacts)
        }
        val slot = (access as? AppAccess.Blocked)?.slot ?: app.slot
        val module = snapshot?.module(slot)
        if (module == null) return unread(app, paired)
        if (access is AppAccess.OpenToo) {
            // Opening costs nothing now: the level's own button would announce a pause that does not come.
            return BlockScreenFacts(
                slot, module.level, ShieldSubtitleState.Plain, ShieldPlainSubtitle.OpenAppForHelp,
                ShieldSecondaryButton.OpenApp,
            )
        }
        val request = snapshot.unlockRequests[slot]?.takeIf { it.phase(now) is UnlockRequestPhase.Waiting }
        val runtime = snapshot.runtime(slot, now, context.calendar)
        val state = ShieldSubtitleState.current(module, runtime, context, request?.sentAt).effective(now)
        return BlockScreenFacts(
            slot, module.level, state, ShieldCopyRules.plainSubtitle(module, paired),
            ShieldCopyRules.secondaryButton(module, paired, state),
        )
    }

    /** The state is still being read, or cannot be: only what the engine's plan says. */
    private fun unread(app: BlockedApp, paired: Boolean?) = BlockScreenFacts(
        app.slot, app.level, ShieldSubtitleState.Plain, ShieldPlainSubtitle.OpenAppForHelp,
        if (app.level == Level.LOCKDOWN && paired == true) ShieldSecondaryButton.AskPartner else ShieldSecondaryButton.OpenApp,
    )

    /** True: our app has to come to the front; it finds the way there in [Presenter.state]. */
    fun tapped(tap: BlockScreenTap): Boolean {
        val facts = facts(BlockedApp(tap.pkg, tap.slot, device.snapshot?.module(tap.slot)?.level ?: Level.LOCKDOWN))
        val route = when (tap) {
            is BlockScreenTap.Close -> null
            is BlockScreenTap.GetHelp -> AppRoute.GetHelp(tap.slot)
            is BlockScreenTap.Second -> when (ShieldButtonPolicy.outcome(ShieldPress.SECONDARY, facts.button)) {
                ShieldPressOutcome.GO_HOME -> null
                ShieldPressOutcome.PAUSE -> AppRoute.PauseToOpen(tap.slot)
                ShieldPressOutcome.REASON -> AppRoute.ReasonToOpen(tap.slot)
                ShieldPressOutcome.ASK_PARTNER -> AppRoute.AskPartner(tap.slot)
                ShieldPressOutcome.GET_HELP -> AppRoute.GetHelp(tap.slot)
            }
        } ?: return false
        presenter.blocked(BlockedApp(tap.pkg, tap.slot, facts.level), device.now())
        presenter.go(route)
        return true
    }
}
