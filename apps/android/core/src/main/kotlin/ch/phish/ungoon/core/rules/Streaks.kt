package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable

/** How one closed day counts for a module's streak (ST-1, ST-2, ST-6), in the order in which two records merge. */
@Serializable(with = DayOutcomeSerializer::class)
enum class DayOutcome(override val code: String) : Coded {
    /** ST-1: module off all day: neither counts nor breaks. */
    FROZEN("frozen"),

    /** Rules kept. */
    CLEAN("clean"),

    /** ST-2: a Lockdown day with a partner's approval; counts like clean, shown with a mark. */
    ASSISTED("assisted"),

    /** Rules broken: the current streak starts again. */
    BROKEN("broken"),
    ;

    val countsTowardStreak: Boolean get() = this == CLEAN || this == ASSISTED
}

/** An unknown outcome neither counts nor breaks. */
object DayOutcomeSerializer :
    CodedSerializer<DayOutcome>("DayOutcome", DayOutcome.entries, fallback = DayOutcome.FROZEN)

/**
 * ST-2, ST-5: how a day is judged.
 *
 * 1. Module never on that day → frozen.
 * 2. Permission taken away that day → broken (ST-5). A silent phone alone does not break a day.
 * 3. Otherwise the **strictest** level of the day decides. Nudge: broken when the open cap was reached. Commit: broken
 *    with any extension. Lockdown: broken with any open that the partner did not approve, also one made earlier that
 *    day at a weaker level; assisted with an approval.
 */
object StreakRules {
    fun outcome(usage: DayUsage): DayOutcome {
        if (!usage.wasEnabled) return DayOutcome.FROZEN
        val isBroken = usage.authorizationRevoked || when (usage.strictestLevel) {
            Level.NUDGE -> usage.nudgeCapReached
            Level.COMMIT -> usage.commitExtensions > 0
            Level.LOCKDOWN -> usage.lockdownBypasses + usage.nudgeOpens + usage.commitOpens > 0
        }
        return when {
            isBroken -> DayOutcome.BROKEN
            usage.strictestLevel == Level.LOCKDOWN && usage.approvedUnlocks > 0 -> DayOutcome.ASSISTED
            else -> DayOutcome.CLEAN
        }
    }
}

/** ST-6, UR-6 (M10): what a closed day keeps besides its outcome. Counts and one flag; never sent. */
@Serializable
data class DayDetail(
    /** LV-6: extensions used that day. */
    val extensions: Int = 0,
    /** UR-3: approvals applied that day. */
    val approvedUnlocks: Int = 0,
    /** ST-5: "Protection was off". */
    val protectionOff: Boolean = false,
) {
    constructor(usage: DayUsage) : this(usage.commitExtensions, usage.approvedUnlocks, usage.authorizationRevoked)

    /** Two records of one local day (a time-zone change, SC-4) add up. */
    internal fun merged(other: DayDetail): DayDetail = DayDetail(
        extensions = extensions + other.extensions,
        approvedUnlocks = approvedUnlocks + other.approvedUnlocks,
        protectionOff = protectionOff || other.protectionOff,
    )
}

/** ST-1, ST-6: one closed day of a module. Stays on the phone. */
@Serializable
data class StreakDay(val day: LocalDay, val outcome: DayOutcome, val detail: DayDetail? = null) {
    /** What is kept of a day when it closes. */
    constructor(closing: DayUsage) : this(closing.day, StreakRules.outcome(closing), DayDetail(closing))
}

/** ST-1. */
@Serializable
data class StreakSummary(val current: Int = 0, val best: Int = 0) {
    /** One more closed day. */
    fun adding(outcome: DayOutcome): StreakSummary = when (outcome) {
        DayOutcome.CLEAN, DayOutcome.ASSISTED -> StreakSummary(current + 1, maxOf(best, current + 1))
        DayOutcome.BROKEN -> copy(current = 0)
        DayOutcome.FROZEN -> this
    }
}

/**
 * ST-1: the streak numbers. A day without a record (app not run, or skipped by a time-zone change, SC-4) neither counts
 * nor breaks. Several records of one day count once, as the worst of them.
 */
object StreakCalculator {
    /** The streak after [days], continued from [baseline]: the older days [StreakHistoryBuilder.trim] took out. */
    fun summary(days: List<StreakDay>, baseline: StreakSummary = StreakSummary()): StreakSummary = days
        .groupingBy { it.day }
        .fold(DayOutcome.FROZEN) { worst, entry -> maxOf(worst, entry.outcome) }
        .toSortedMap()
        .values
        .fold(baseline, StreakSummary::adding)

    /** ST-6: the last [count] entries, oldest first. */
    fun history(days: List<StreakDay>, count: Int = RuleConstants.STREAK_HISTORY_DAYS): List<StreakDay> =
        days.sortedBy { it.day }.takeLast(count)
}
