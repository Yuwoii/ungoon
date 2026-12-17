package ch.phish.ungoon.core.rules

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/**
 * Strictness of a module (brief D5, LV-1), weakest first, so the strictest of several levels is `maxOf`
 * (MO-6, ST-2).
 */
@Serializable(with = LevelSerializer::class)
enum class Level(override val code: String) : Coded {
    /** Pause with a choice, and a daily open cap (LV-2, LV-3). Shown as "Pause first". */
    NUDGE("nudge"),

    /** Growing wait, typed reason and daily allowance (LV-4, LV-5, LV-6). */
    COMMIT("commit"),

    /** Only the partner or the end of a lock period opens it (LV-7, LV-8). */
    LOCKDOWN("lockdown"),
    ;

    fun isWeaker(than: Level): Boolean = this < than

    fun isStronger(than: Level): Boolean = this > than
}

/** A level of a newer app version reads as the strictest one: an unreadable word must never weaken a module. */
object LevelSerializer : CodedSerializer<Level>("Level", Level.entries, fallback = Level.LOCKDOWN)

/** The vice a module covers (brief D5, MO-1): the only description of a module that may reach the backend (PR-1). */
@Serializable
enum class ModuleKind(override val code: String) : Coded {
    @SerialName("social")
    SOCIAL("social"),

    @SerialName("gaming")
    GAMING("gaming"),

    @SerialName("gambling")
    GAMBLING("gambling"),

    @SerialName("porn")
    PORN("porn"),

    @SerialName("custom")
    CUSTOM("custom"),
    ;

    /** Suggested level (brief D5, ON-6). */
    val defaultLevel: Level
        get() = when (this) {
            SOCIAL, CUSTOM -> Level.NUDGE
            GAMING -> Level.COMMIT
            GAMBLING, PORN -> Level.LOCKDOWN
        }
}

/**
 * Identity of a module (MO-1, MO-4): one per preset kind and up to three custom ones. The label the user typed for a
 * custom module never appears here; server and partner only see `custom_1` … `custom_3` (PR-2).
 */
@Serializable(with = ModuleSlotSerializer::class)
enum class ModuleSlot(override val code: String, val kind: ModuleKind) : Coded {
    SOCIAL("social", ModuleKind.SOCIAL),
    GAMING("gaming", ModuleKind.GAMING),
    GAMBLING("gambling", ModuleKind.GAMBLING),
    PORN("porn", ModuleKind.PORN),
    CUSTOM_1("custom_1", ModuleKind.CUSTOM),
    CUSTOM_2("custom_2", ModuleKind.CUSTOM),
    CUSTOM_3("custom_3", ModuleKind.CUSTOM),
    ;

    companion object {
        /** The preset slots in display order. */
        val presets: List<ModuleSlot> = listOf(SOCIAL, GAMING, GAMBLING, PORN)
        val customSlots: List<ModuleSlot> = listOf(CUSTOM_1, CUSTOM_2, CUSTOM_3)
    }
}

/** An unknown slot has no stand-in; `lenientList` and `lenientSlotMap` leave its entry out. */
object ModuleSlotSerializer : CodedSerializer<ModuleSlot>("ModuleSlot", ModuleSlot.entries)
