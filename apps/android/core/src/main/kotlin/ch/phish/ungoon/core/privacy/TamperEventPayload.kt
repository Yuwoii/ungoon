package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.rules.ChangeClassification
import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.RuleOutcome
import ch.phish.ungoon.core.rules.WeakeningReason
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant

/** What the phone may report (TA-1, TA-4, TA-5, LV-11). A silent phone (TA-3) is noticed by the server. */
@Serializable
enum class TamperEventKind(override val code: String) : Coded {
    /** TA-1: a permission the blocking needs was taken away. */
    @SerialName("auth_revoked")
    AUTH_REVOKED("auth_revoked"),

    /** TA-4: a weakening applied. */
    @SerialName("module_weakened")
    MODULE_WEAKENED("module_weakened"),

    /** LV-11: the 24 h of a weakening started. */
    @SerialName("weakening_started")
    WEAKENING_STARTED("weakening_started"),

    /** LV-11: the user took it back. */
    @SerialName("weakening_cancelled")
    WEAKENING_CANCELLED("weakening_cancelled"),

    /** TA-5: the self-check found blocks that do not match. */
    @SerialName("selfcheck_mismatch")
    SELFCHECK_MISMATCH("selfcheck_mismatch"),

    /** iPhone only: the Safari list was switched off. */
    @SerialName("web_blocker_off")
    WEB_BLOCKER_OFF("web_blocker_off"),
    ;

    val isWeakening: Boolean
        get() = this == MODULE_WEAKENED || this == WEAKENING_STARTED || this == WEAKENING_CANCELLED
}

/** From one level to a weaker one. */
data class LevelDrop(val from: Level, val to: Level)

/**
 * `POST /functions/v1/tamper-report`. Each kind has its own fields, for building and for reading:
 * - a weakening carries its KIND and the module, the levels only for `lower_level`, and `effective_at` only when the
 *   24 h start;
 * - `selfcheck_mismatch` carries a count;
 * - the others carry nothing but the time.
 */
@Serializable
@ConsistentCopyVisibility
data class TamperEventPayload private constructor(
    val kind: TamperEventKind,
    /** When it happened, also if it is sent later (TA-1). */
    @SerialName("detected_at") @Serializable(with = WireInstantSerializer::class) val detectedAt: Instant,
    @SerialName("module_kind") val moduleKind: ModuleKind? = null,
    @SerialName("module_slot") val moduleSlot: Int? = null,
    @SerialName("weaken_change") @Serializable(with = WireChangeSerializer::class)
    val weakenChange: WeakeningReason? = null,
    @SerialName("level_from") @Serializable(with = WireLevelSerializer::class) val levelFrom: Level? = null,
    @SerialName("level_to") @Serializable(with = WireLevelSerializer::class) val levelTo: Level? = null,
    @SerialName("effective_at") @Serializable(with = WireInstantSerializer::class)
    val effectiveAt: Instant? = null,
    @SerialName("mismatch_count") val mismatchCount: Int? = null,
) {
    init {
        val error = if (kind.isWeakening) weakeningFieldsError() else otherFieldsError()
        require(error == null) { "invalid ${kind.code} report: $error" }
    }

    val module: WireModule? get() = moduleKind?.let { WireModule(it, moduleSlot ?: 0) }

    private fun weakeningFieldsError(): RuleError? = when {
        weakenChange == null || module?.slot == null || mismatchCount != null -> RuleError.NotAWeakening
        else -> weakeningError(kind, weakenChange, levelFrom, levelTo, effectiveAt)
    }

    private fun otherFieldsError(): RuleError? {
        val extra = listOf(moduleKind, moduleSlot, weakenChange, levelFrom, levelTo, effectiveAt)
        val countFits = when (kind) {
            TamperEventKind.SELFCHECK_MISMATCH -> mismatchCount != null && mismatchCount in mismatchCountRange
            else -> mismatchCount == null
        }
        return RuleError.InvalidPayloadCount.takeIf { !countFits || extra.any { it != null } }
    }

    companion object {
        private val mismatchCountRange = 1..1000

        /** TA-1. */
        fun authRevoked(at: Instant): TamperEventPayload = TamperEventPayload(TamperEventKind.AUTH_REVOKED, at)

        /** Part of the wire format; Android never sends it. */
        fun webBlockerOff(at: Instant): TamperEventPayload =
            TamperEventPayload(TamperEventKind.WEB_BLOCKER_OFF, at)

        /** TA-5. */
        fun selfcheckMismatch(count: Int, at: Instant): RuleOutcome<TamperEventPayload> =
            if (count in mismatchCountRange) {
                Outcome.Success(TamperEventPayload(TamperEventKind.SELFCHECK_MISMATCH, at, mismatchCount = count))
            } else {
                Outcome.Refused(RuleError.InvalidPayloadCount)
            }

        /** TA-4, LV-11. [levels] only for a lower level, [effectiveAt] only for a start of the 24 h. */
        fun weakening(
            kind: TamperEventKind,
            change: WeakeningReason,
            slot: ModuleSlot,
            at: Instant,
            levels: LevelDrop? = null,
            effectiveAt: Instant? = null,
        ): RuleOutcome<TamperEventPayload> {
            weakeningError(kind, change, levels?.from, levels?.to, effectiveAt)?.let { return Outcome.Refused(it) }
            val module = WireModule(slot)
            return Outcome.Success(
                TamperEventPayload(
                    kind, at, module.kind, module.number, change, levels?.from, levels?.to, effectiveAt,
                ),
            )
        }

        /** The report about an edit: its most important weakening. Null when the edit is none. */
        fun weakening(
            kind: TamperEventKind,
            from: Module,
            to: Module,
            classification: ChangeClassification,
            at: Instant,
            effectiveAt: Instant? = null,
        ): TamperEventPayload? {
            val change = classification.weakenings.firstOrNull() ?: return null
            val levels = LevelDrop(from.level, to.level).takeIf { change == WeakeningReason.LOWER_LEVEL }
            return weakening(kind, change, from.id, at, levels, effectiveAt).valueOrNull
        }

        private fun weakeningError(
            kind: TamperEventKind,
            change: WeakeningReason,
            from: Level?,
            to: Level?,
            effectiveAt: Instant?,
        ): RuleError? {
            if (!kind.isWeakening) return RuleError.NotAWeakening
            val fieldsFit = (from == null) == (to == null) &&
                (kind == TamperEventKind.WEAKENING_STARTED) == (effectiveAt != null)
            return levelError(change, from, to) ?: RuleError.NotAWeakening.takeIf { !fieldsFit }
        }
    }
}
