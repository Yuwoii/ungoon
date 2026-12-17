package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.rules.ChangeClassification
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.RuleConstants
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.RuleOutcome
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.WeakeningReason
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/**
 * UR-1 (`POST /functions/v1/unlock-request`): module, level, minutes and perhaps a preset reason. No app, no free text
 * and no time (the server sets it).
 */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
@ConsistentCopyVisibility
data class UnlockRequestPayload private constructor(
    @SerialName("module_kind") val moduleKind: ModuleKind,
    @SerialName("module_slot") @EncodeDefault val moduleSlot: Int = 0,
    @Serializable(with = WireLevelSerializer::class) val level: Level,
    @SerialName("requested_minutes") val requestedMinutes: Int,
    @SerialName("reason_code") @Serializable(with = WireReasonSerializer::class)
    val reasonCode: UnlockPresetReason? = null,
) {
    init {
        requireSlot(moduleKind, moduleSlot)
        require(requestedMinutes in RuleConstants.unlockDurationsMinutes) { "invalid unlock duration" }
    }

    val module: WireModule get() = WireModule(moduleKind, moduleSlot)

    companion object {
        fun make(
            slot: ModuleSlot,
            level: Level,
            requestedMinutes: Int,
            reason: UnlockPresetReason?,
        ): RuleOutcome<UnlockRequestPayload> {
            if (requestedMinutes !in RuleConstants.unlockDurationsMinutes) {
                return Outcome.Refused(RuleError.InvalidUnlockDuration)
            }
            val module = WireModule(slot)
            return Outcome.Success(
                UnlockRequestPayload(module.kind, module.number, level, requestedMinutes, reason),
            )
        }
    }
}

/**
 * LV-11 "Ask partner" for a weakening at Lockdown (the same endpoint with `request_kind: weakening`): the module, its
 * level and the KIND of change; `level_to` only for a lower level.
 */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
@ConsistentCopyVisibility
data class WeakeningRequestPayload private constructor(
    @SerialName("request_kind") val requestKind: String,
    @SerialName("module_kind") val moduleKind: ModuleKind,
    @SerialName("module_slot") @EncodeDefault val moduleSlot: Int = 0,
    @Serializable(with = WireLevelSerializer::class) val level: Level,
    @SerialName("weaken_change") @Serializable(with = WireChangeSerializer::class)
    val weakenChange: WeakeningReason,
    @SerialName("level_to") @Serializable(with = WireLevelSerializer::class) val levelTo: Level? = null,
    @SerialName("reason_code") @Serializable(with = WireReasonSerializer::class)
    val reasonCode: UnlockPresetReason? = null,
) {
    init {
        require(requestKind == KIND) { "not a weakening request" }
        requireSlot(moduleKind, moduleSlot)
        val error = levelError(weakenChange, level, levelTo)
        require(error == null) { "invalid weakening request: $error" }
    }

    val module: WireModule get() = WireModule(moduleKind, moduleSlot)

    companion object {
        private const val KIND = "weakening"

        fun make(
            slot: ModuleSlot,
            level: Level,
            change: WeakeningReason,
            levelTo: Level? = null,
            reason: UnlockPresetReason? = null,
        ): RuleOutcome<WeakeningRequestPayload> {
            levelError(change, level, levelTo)?.let { return Outcome.Refused(it) }
            val module = WireModule(slot)
            return Outcome.Success(
                WeakeningRequestPayload(KIND, module.kind, module.number, level, change, levelTo, reason),
            )
        }

        /** For an edit that needs the partner: its most important weakening. */
        fun make(from: Module, to: Module, classification: ChangeClassification): RuleOutcome<WeakeningRequestPayload> {
            val change = classification.weakenings.firstOrNull() ?: return Outcome.Refused(RuleError.NotAWeakening)
            val levelTo = to.level.takeIf { change == WeakeningReason.LOWER_LEVEL }
            return make(from.id, from.level, change, levelTo)
        }
    }
}

/** `lower_level`, and only that, names the new level, which has to be weaker. */
internal fun levelError(change: WeakeningReason, from: Level?, to: Level?): RuleError? = when {
    change != WeakeningReason.LOWER_LEVEL -> RuleError.NotAWeakening.takeIf { to != null }
    from == null || to == null || !to.isWeaker(from) -> RuleError.LevelNotLowered
    else -> null
}

internal fun requireSlot(kind: ModuleKind, number: Int) =
    require(WireModule(kind, number).slot != null) { "unknown module slot" }
