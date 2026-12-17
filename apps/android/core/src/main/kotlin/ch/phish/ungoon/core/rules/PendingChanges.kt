package ch.phish.ungoon.core.rules

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.time.Instant

/**
 * LV-11: a weakening waiting out its 24 h.
 *
 * It keeps the module it was made from ([base]). If the live module is a different one when the change would apply, the
 * change is dropped and reported, never written over newer settings.
 */
@Serializable
data class PendingChange(
    val base: Module,
    val proposed: Module,
    @Serializable(with = InstantSerializer::class) val requestedAt: Instant,
) {
    val slot: ModuleSlot get() = proposed.id

    val appliesAt: Instant get() = requestedAt + RuleConstants.lockdownWeakeningDelay

    /** The live module is still the one the change was made from. */
    fun isCurrent(current: Module): Boolean = base.id == proposed.id && current == base

    /** The 24 h are over, the module is unchanged, and no lock period set since then is running (LV-11). */
    fun isMature(current: Module, now: Instant): Boolean =
        now >= appliesAt && isCurrent(current) && !current.hasActiveLockPeriod(now)

    /** Checks again when it applies: still current, still valid, LV-12 still met. */
    fun validateForApply(
        current: Module,
        hasPartner: Boolean,
        now: Instant,
        limit: TokenLimit = TokenLimit.none,
    ): RuleOutcome<Unit> {
        if (!isCurrent(current)) return refuse(RuleError.PendingChangeOutdated)
        val error = proposed.validate(limit).errorOrNull ?: ChangePolicy.lockdownError(proposed, hasPartner, now)
        return if (error == null) Outcome.ok else refuse(error)
    }
}

/** Why a pending weakening was dropped instead of applied (LV-11). */
sealed interface PendingDropReason {
    /** The module was deleted. */
    data object ModuleMissing : PendingDropReason

    /** The module was edited after the request. */
    data object ModuleChanged : PendingDropReason

    /** The change no longer passes the rules, e.g. after unpairing. */
    data class NoLongerValid(val error: RuleError) : PendingDropReason
}

data class DroppedChange(val change: PendingChange, val reason: PendingDropReason)

/** Result of [PendingChanges.takeMatured]; both lists in slot order. */
data class PendingResolution(
    /** What is still waiting. */
    val remaining: PendingChanges,
    /** Apply these. */
    val apply: List<PendingChange>,
    /** Removed without applying: tell the user, nothing got weaker. */
    val dropped: List<DroppedChange>,
)

/**
 * LV-11: at most one pending weakening per module.
 *
 * - A new one for the same module replaces the older one, and its 24 h start again.
 * - The user can cancel at any time.
 * - The partner's approval applies it at once.
 * - Any other edit of the module cancels it ([moduleEdited]); [takeMatured] and [approve] also refuse a change that no
 *   longer fits.
 */
@Serializable(with = PendingChangesSerializer::class)
data class PendingChanges(val bySlot: Map<ModuleSlot, PendingChange> = emptyMap()) {
    fun submit(change: PendingChange): PendingChanges = PendingChanges(bySlot + (change.slot to change))

    fun cancel(slot: ModuleSlot): RuleOutcome<PendingChanges> =
        if (slot in bySlot) Outcome.Success(moduleEdited(slot)) else refuse(RuleError.NoPendingChange)

    /** Another edit of [slot] applied: its pending weakening is gone. */
    fun moduleEdited(slot: ModuleSlot): PendingChanges = PendingChanges(bySlot - slot)

    /**
     * LV-11: the partner approved. The outcome holds the module to apply. The change is used up either way, so store
     * the state also when the answer is no.
     */
    fun approve(
        slot: ModuleSlot,
        current: Module,
        hasPartner: Boolean,
        now: Instant,
    ): Attempt<PendingChanges, Module> {
        val change = bySlot[slot] ?: return Attempt(this, refuse(RuleError.NoPendingChange))
        return Attempt(
            state = moduleEdited(slot),
            outcome = change.validateForApply(current, hasPartner, now).map { change.proposed },
        )
    }

    /**
     * Sorts out matured changes (apply) and outdated ones (drop).
     *
     * [isPartnerStateKnown] = false while the app does not know yet whether there is a partner (cold start, offline).
     * `hasPartner = false` then only means "not known", so a change that fails LV-12 for that reason alone stays
     * pending.
     */
    fun takeMatured(
        current: Map<ModuleSlot, Module>,
        hasPartner: Boolean,
        now: Instant,
        isPartnerStateKnown: Boolean = true,
    ): PendingResolution {
        val apply = mutableListOf<PendingChange>()
        val dropped = mutableListOf<DroppedChange>()
        for (change in bySlot.values.sortedBy { it.slot }) {
            val module = current[change.slot]
            when {
                module == null -> dropped += DroppedChange(change, PendingDropReason.ModuleMissing)
                !change.isCurrent(module) -> dropped += DroppedChange(change, PendingDropReason.ModuleChanged)
                change.isMature(module, now) -> {
                    val error = change.validateForApply(module, hasPartner, now).errorOrNull
                    val mayBeFine = error == RuleError.LockdownWithoutPartnerNeedsLockPeriod && !isPartnerStateKnown
                    when {
                        error == null -> apply += change
                        !mayBeFine -> dropped += DroppedChange(change, PendingDropReason.NoLongerValid(error))
                    }
                }
            }
        }
        val gone = apply.map { it.slot } + dropped.map { it.change.slot }
        return PendingResolution(PendingChanges(bySlot - gone.toSet()), apply, dropped)
    }
}

object PendingChangesSerializer : KSerializer<PendingChanges> {
    private val map = lenientSlotMap(PendingChange.serializer())
    override val descriptor: SerialDescriptor = map.descriptor

    override fun serialize(encoder: Encoder, value: PendingChanges) = map.serialize(encoder, value.bySlot)

    override fun deserialize(decoder: Decoder): PendingChanges = PendingChanges(map.deserialize(decoder))
}
