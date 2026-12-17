package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot

/** A module as the API names it: `module_kind` and `module_slot` (presets 0, `custom_N` → N). */
data class WireModule(val kind: ModuleKind, val number: Int) {
    constructor(slot: ModuleSlot) : this(slot.kind, ModuleSlot.customSlots.indexOf(slot) + 1)

    /** Null for a combination the app does not have. */
    val slot: ModuleSlot? get() = ModuleSlot.entries.firstOrNull { WireModule(it) == this }
}
