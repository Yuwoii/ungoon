package ch.phish.ungoon.state

import ch.phish.ungoon.blocking.api.BlockedApp
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import java.time.Duration
import java.time.Instant
import java.util.UUID

/** O7: the moments we explain notifications before Android asks. [shownKey] is stored: each is offered once. */
enum class PrePromptTrigger(val shownKey: String) {
    PAIRING("pairing"),
    PARTNER("partner"),

    /** Shares its one offer with [PARTNER]: both lead to the same question. */
    SUPPORTER("partner"),
    SQUAD("squad"),
}

/** A question of the app itself, over any screen, one at a time. */
sealed interface AppSheet {
    data class PrePrompt(val trigger: PrePromptTrigger) : AppSheet

    /** P10, to a pair from before the question existed. */
    data object ConsentExistingPair : AppSheet

    /** P10, for kinds my yes does not cover. */
    data class ConsentNewKinds(val kinds: List<ModuleKind>) : AppSheet
}

/** Where the shell should go. Never a package name in here. */
sealed interface AppRoute {
    /** Over everything: T6. */
    data object Takeover : AppRoute

    /** Over everything: X1. With a slot the context card; [Presenter.blockedApp] may know the app. */
    data class GetHelp(val slot: ModuleSlot?) : AppRoute
    data class PauseToOpen(val slot: ModuleSlot) : AppRoute
    data class ReasonToOpen(val slot: ModuleSlot) : AppRoute
    data class AskPartner(val slot: ModuleSlot) : AppRoute
    data object Home : AppRoute
    data class ModulePage(val slot: ModuleSlot) : AppRoute
    data class UnlockStatus(val slot: ModuleSlot) : AppRoute
    data object PartnerTab : AppRoute
    data class FriendAlerts(val friend: UUID) : AppRoute
    data class AnswerRequest(val request: UUID) : AppRoute
    data object Requests : AppRoute
    data class Squad(val opensCheckIn: Boolean = false) : AppRoute
}

/** One wish to go somewhere. [id] makes two equal ones different, so the same module opens twice. */
data class RouteRequest(val id: Long, val route: AppRoute)

/**
 * The order of everything that can come up over a screen: T6 and Get help go first, a push target next, our own
 * questions last and only when nothing else is open.
 */
class Presenter {
    data class State(
        /** Wait until the shell has gone there ([routeDone]); a later wish replaces an earlier one. */
        val route: RouteRequest? = null,
        val sheet: AppSheet? = null,
    )

    private val mutable = MutableStateFlow(State())
    val state: StateFlow<State> = mutable.asStateFlow()

    /**
     * The app the last block screen was about, for "open" in S6 and S10 and the card in X1. Memory only: gone after
     * the process died, and then those screens can only send the person back to open the app again.
     */
    var blockedApp: BlockedApp? = null
        private set
    private var blockedAt: Instant? = null

    internal fun blocked(app: BlockedApp, at: Instant) {
        blockedApp = app
        blockedAt = at
    }

    /**
     * For the card in X1: [blockedApp], unless that block screen is 10 minutes old. An old block says nothing about
     * why somebody wants help now. [now] = `DeviceState.now()`.
     */
    fun recentlyBlocked(now: Instant): BlockedApp? =
        blockedApp.takeIf { blockedAt?.let { Duration.between(it, now) < staleAfter } == true }

    private var counter = 0L
    private val holders = mutableSetOf<Any>()
    private var isCoverOpen = false

    /** Get help was asked for while T6 still waited: T6 comes when help is closed. */
    private var isTakeoverUnderHelp = false

    /** X1 is on screen or about to be. */
    internal var isHelpOpen = false
        private set

    /** P10 was on screen and had to go: the question has to come back ([Consent]). */
    internal var onSheetTakenAway: (AppSheet) -> Unit = {}

    /** Nothing is open any more: the next question may come. */
    internal var onFree: () -> Unit = {}

    internal fun go(route: AppRoute) {
        // T6 waits for nothing, and nothing but Get help comes over it.
        val waiting = mutable.value.route?.route
        if (waiting == AppRoute.Takeover && route !is AppRoute.GetHelp) return
        if (route is AppRoute.GetHelp && waiting == AppRoute.Takeover) isTakeoverUnderHelp = true
        if (route == AppRoute.Takeover) isTakeoverUnderHelp = false
        val taken = mutable.value.sheet
        counter += 1
        if (route is AppRoute.GetHelp) isHelpOpen = true
        mutable.update { State(route = RouteRequest(counter, route)) }
        if (taken != null) onSheetTakenAway(taken)
    }

    /** The shell went there. */
    fun routeDone(request: RouteRequest) = mutable.update { if (it.route?.id == request.id) it.copy(route = null) else it }

    /** The shell tells whether the current screen is one no question may cover (help, T6, a gate, a flow). */
    fun coverChanged(isOpen: Boolean, isHelp: Boolean = false) {
        isHelpOpen = isHelp || mutable.value.route?.route is AppRoute.GetHelp
        if (isTakeoverUnderHelp && !isHelpOpen) go(AppRoute.Takeover)
        if (isCoverOpen == isOpen) return
        isCoverOpen = isOpen
        freeIfSo()
    }

    /** A screen's own sheet or a flow of several steps is open: hold our questions until [release]. */
    fun hold(owner: Any) {
        holders += owner
    }

    fun release(owner: Any) {
        if (holders.remove(owner)) freeIfSo()
    }

    val isFree: Boolean get() = holders.isEmpty() && !isCoverOpen && mutable.value == State()

    /** False when something else is open; ask again at [onFree]. */
    internal fun offer(sheet: AppSheet): Boolean {
        if (!isFree) return false
        mutable.update { it.copy(sheet = sheet) }
        return true
    }

    internal fun close(sheet: AppSheet) {
        if (mutable.value.sheet != sheet) return
        mutable.update { it.copy(sheet = null) }
        freeIfSo()
    }

    /** A question that no longer makes sense (unpaired, signed out). */
    internal fun dropSheet(isGone: (AppSheet) -> Boolean) =
        mutable.update { if (it.sheet?.let(isGone) == true) it.copy(sheet = null) else it }

    private fun freeIfSo() {
        if (isFree) onFree()
    }

    private companion object {
        val staleAfter: Duration = Duration.ofMinutes(10)
    }
}
