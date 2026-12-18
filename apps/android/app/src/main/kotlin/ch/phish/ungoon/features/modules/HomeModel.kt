package ch.phish.ungoon.features.modules

import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.blocking.BlockingNotice
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.blocking.visibility.NotCoveredReason
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.features.onboarding.BlockingAccess
import java.time.Instant

/**
 * What M1 shows as its body (wireframe 5, M1 variants). NONE = M1-NoAccess without modules: only its red notice, no
 * start cards while blocking is switched off after it had been given.
 */
internal enum class HomeLayout { START, SUPPORTER, MODULES, NONE }

/**
 * A notice above the modules, worst first. A notice about one module names it, as the rows already do (wireframes
 * M1-NotProtected, -NeedsRepick, -Repaired, O3-Resume): Home stays calm by its order and tone, not by hiding names.
 */
internal sealed interface HomeNotice {
    /** T6 in short: a permission was switched off after it had been given. */
    data class AccessOff(val overlay: Boolean) : HomeNotice

    /** Modules exist, but the permissions were never given (M1-NeedsAccess). */
    data class NeedsAccess(val slot: ModuleSlot?) : HomeNotice

    /** The phone stopped the blocking service. */
    data class Paused(val batteryRestricted: Boolean) : HomeNotice

    /** The engine sees something it cannot cover: never "protected" while this shows. */
    data class NotCovered(val reasons: List<NotCoveredReason>) : HomeNotice

    /** The last check found a module that does not block. */
    data class NotProtected(val slot: ModuleSlot) : HomeNotice

    /** None of a module's apps is installed any more. */
    data class Repick(val slot: ModuleSlot) : HomeNotice

    /** Permissions are back after the "add" flow saved a module switched off: pick its apps now. */
    data class Resume(val slot: ModuleSlot) : HomeNotice

    data object RestartedAfterStop : HomeNotice

    data class Repaired(val slot: ModuleSlot) : HomeNotice
}

/** Everything M1's notices depend on, read once per frame. */
internal data class HomeFacts(
    val authorization: BlockingAuthorization?,
    val overlayOff: Boolean,
    val notice: BlockingNotice,
    val notCovered: Set<NotCoveredReason>,
    val batteryRestricted: Boolean,
    val statuses: Map<ModuleSlot, ProtectionStatus?>,
    val awaitingAccess: Set<ModuleSlot>,
    /** A module the last repair put back, while its notice is shown (24 h). */
    val repaired: ModuleSlot?,
)

internal object HomeRules {
    fun layout(hasModules: Boolean, supportsSomeone: Boolean, accessOff: Boolean = false): HomeLayout = when {
        hasModules -> HomeLayout.MODULES
        accessOff -> HomeLayout.NONE
        supportsSomeone -> HomeLayout.SUPPORTER
        else -> HomeLayout.START
    }

    /** The order of wireframe 5 M1: access off, access missing, then what the blocking says, then good news. */
    fun notices(facts: HomeFacts): List<HomeNotice> {
        val hasModules = facts.statuses.isNotEmpty()
        val found = mutableListOf<HomeNotice>()
        val access = facts.authorization
        // M1-NoAccess comes first whether or not modules exist (HomeStore.variant): it was approved once.
        if (access == BlockingAuthorization.DENIED) {
            found += HomeNotice.AccessOff(facts.overlayOff)
        } else if (access == BlockingAuthorization.NOT_DETERMINED && hasModules) {
            found += HomeNotice.NeedsAccess(facts.awaitingAccess.minOrNull())
        }
        if (access == BlockingAuthorization.APPROVED) {
            facts.awaitingAccess.minOrNull()?.let { found += HomeNotice.Resume(it) }
            when {
                facts.notice == BlockingNotice.PAUSED -> found += HomeNotice.Paused(facts.batteryRestricted)
                facts.notCovered.isNotEmpty() -> found += HomeNotice.NotCovered(facts.notCovered.sorted())
                facts.notice == BlockingNotice.CANNOT_SEE_APPS -> found += HomeNotice.NotCovered(emptyList())
                else -> facts.statuses.entries.firstOrNull { it.value == ProtectionStatus.NOT_PROTECTED }
                    ?.let { found += HomeNotice.NotProtected(it.key) }
            }
            facts.statuses.entries.firstOrNull { it.value == ProtectionStatus.NEEDS_REPICK }
                ?.let { found += HomeNotice.Repick(it.key) }
            if (facts.notice == BlockingNotice.REPAIRED_AFTER_FORCE_STOP) found += HomeNotice.RestartedAfterStop
            facts.repaired?.let { found += HomeNotice.Repaired(it) }
        }
        return found
    }

    /**
     * N1: the module M3 opens for after O2 / O3 answered Home. Only "approved"; the module that waits for the
     * permissions (the add flow kept it, FL-01b 6b), the lowest slot first as M1-NeedsAccess names it.
     */
    fun slotAfterAccess(answer: String?, snapshot: DeviceSnapshot?): ModuleSlot? =
        if (answer == BlockingAccess.APPROVED) snapshot?.awaitingAccessSlots?.minOrNull() else null

    /**
     * M1's banners for own unlock requests (S9 "reached as an M1 banner while a request is active", iPhone
     * HomeStore.unlockBanners): waiting, being applied or open now, the newest first. Finished ones show none.
     */
    fun unlockBanners(requests: Collection<OutgoingUnlockRequest>, now: Instant): List<Pair<OutgoingUnlockRequest, UnlockRequestPhase>> =
        requests.mapNotNull { request ->
            when (val phase = request.phase(now)) {
                is UnlockRequestPhase.Waiting, is UnlockRequestPhase.Approved, is UnlockRequestPhase.Active -> request to phase
                else -> null
            }
        }.sortedByDescending { it.first.sentAt }

    /**
     * The dot of a row. `Access.protection` already says "not protected" while the blocking is paused; the engine's
     * own list of what it cannot cover counts the same, even before the next check reaches the notice.
     */
    fun rowStatus(status: ProtectionStatus?, notCovered: Set<NotCoveredReason>): ProtectionStatus? {
        val claimsToBlock = status == ProtectionStatus.PROTECTED || status == ProtectionStatus.CHANGE_PENDING
        return if (claimsToBlock && notCovered.isNotEmpty()) ProtectionStatus.NOT_PROTECTED else status
    }
}
