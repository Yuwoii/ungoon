package ch.phish.ungoon.core.rules

/**
 * LV-10: every kind of weakening, the most important first. Unpairing is none of them (owner decision 2026-12-04,
 * PA-5). [code] is the API's `weaken_change`: the KIND of a weakening, never what it was about.
 */
enum class WeakeningReason(override val code: String) : Coded {
    LOWER_LEVEL("lower_level"),
    DISABLE_MODULE("disable_module"),
    DELETE_MODULE("delete_module"),
    REMOVE_TARGETS("remove_targets"),
    RAISE_ALLOWANCE("raise_allowance"),
    RAISE_OPEN_CAP("raise_open_cap"),
    NARROW_SCHEDULE("narrow_schedule"),
    SHORTEN_PAUSE("shorten_pause"),
    SHORTEN_COOLDOWN("shorten_cooldown"),
    WEB_FILTER_OFF("web_filter_off"),
    REMOVE_CUSTOM_DOMAIN("remove_custom_domain"),
}

/** The difference between two versions of a module (LV-9, LV-10). */
data class ChangeClassification(
    /** In the order of [WeakeningReason], each at most once. */
    val weakenings: List<WeakeningReason>,
    /** Something got stricter, with or without weakenings. */
    val strengthens: Boolean,
) {
    val isWeakening: Boolean get() = weakenings.isNotEmpty()

    /** Nothing that matters for strictness, e.g. a new name for a custom module. */
    val isNeutral: Boolean get() = !isWeakening && !strengthens
}

/**
 * LV-9, LV-10: classifies an edit.
 *
 * - `targetsRemoved` = how many apps the new selection lost (`ShieldTargetSet.removedSince`). Unknown (null) counts as
 *   a removal whenever the selection changed (MO-2).
 * - The settings of every level are compared, whatever the current level is: a Commit allowance raised while the module
 *   sits at Lockdown is a weakening, so it cannot be prepared before a later "lower level" (LV-10).
 * - Lock periods: a new or longer one is a strengthening. Shortening an active one is refused by [ChangePolicy]
 *   (LV-8), and removing an ended one changes nothing.
 */
object ModuleEditClassifier {
    fun classify(from: Module, to: Module, targetsRemoved: Int? = null): ChangeClassification {
        val edit = Comparison()
        edit.compare(from.level, to.level, WeakeningReason.LOWER_LEVEL)
        edit.compare(from.isEnabled, to.isEnabled, WeakeningReason.DISABLE_MODULE)
        edit.compareTargets(from.targets, to.targets, targetsRemoved)
        // Fewer minutes and opens are stricter, so old and new are swapped here.
        edit.compare(to.commit.allowanceMinutes, from.commit.allowanceMinutes, WeakeningReason.RAISE_ALLOWANCE)
        edit.compare(to.nudge.openCap, from.nudge.openCap, WeakeningReason.RAISE_OPEN_CAP)
        edit.compare(
            from.commit.cooldownBaseSeconds, to.commit.cooldownBaseSeconds, WeakeningReason.SHORTEN_COOLDOWN,
        )
        edit.compare(from.commit.cooldownCapSeconds, to.commit.cooldownCapSeconds, WeakeningReason.SHORTEN_COOLDOWN)
        edit.compare(from.nudge.pauseSeconds, to.nudge.pauseSeconds, WeakeningReason.SHORTEN_PAUSE)

        if (!from.schedule.isCoveredBy(to.schedule)) edit.weaker(WeakeningReason.NARROW_SCHEDULE)
        if (!to.schedule.isCoveredBy(from.schedule)) edit.stronger()

        edit.compare(from.webFilter.adultFilter, to.webFilter.adultFilter, WeakeningReason.WEB_FILTER_OFF)
        edit.compare(from.webFilter.gamblingList, to.webFilter.gamblingList, WeakeningReason.WEB_FILTER_OFF)
        val oldSites = from.webFilter.customDomains
        val newSites = to.webFilter.customDomains
        if (!newSites.containsAll(oldSites)) edit.weaker(WeakeningReason.REMOVE_CUSTOM_DOMAIN)
        if (!oldSites.containsAll(newSites)) edit.stronger()

        val oldEnd = from.lockPeriod?.end
        val newEnd = to.lockPeriod?.end
        if (newEnd != null && (oldEnd == null || newEnd > oldEnd)) edit.stronger()
        return edit.result()
    }

    private class Comparison {
        private val weakenings = sortedSetOf<WeakeningReason>()
        private var strengthens = false

        fun weaker(reason: WeakeningReason) {
            weakenings += reason
        }

        fun stronger() {
            strengthens = true
        }

        /** For values where more is stricter. */
        fun <T : Comparable<T>> compare(old: T, new: T, reason: WeakeningReason) {
            if (new < old) weaker(reason)
            if (new > old) stronger()
        }

        fun compareTargets(old: ShieldTargetSet, new: ShieldTargetSet, removed: Int?) {
            if (old == new) return
            val countsFell = !new.counts.isAtLeast(old.counts)
            if (countsFell || removed != 0) weaker(WeakeningReason.REMOVE_TARGETS)
            if (new.counts.total > old.counts.total || (removed == 0 && !countsFell)) stronger()
        }

        fun result() = ChangeClassification(weakenings.toList(), strengthens)
    }
}
