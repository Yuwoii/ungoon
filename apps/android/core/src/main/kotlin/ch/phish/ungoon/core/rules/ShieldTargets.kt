package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable

/** How many targets of each type a selection holds. Android only fills [applications]; the rest stays for parity. */
@Serializable
data class TargetCounts(val applications: Int = 0, val categories: Int = 0, val webDomains: Int = 0) {
    val total: Int get() = applications + categories + webDomains
    val isEmpty: Boolean get() = total == 0

    /** No type has fewer targets than in [other] (a pure addition is possible). */
    fun isAtLeast(other: TargetCounts): Boolean = applications >= other.applications &&
        categories >= other.categories && webDomains >= other.webDomains

    companion object {
        val zero = TargetCounts()
    }
}

/**
 * The apps a module blocks. Swift holds an opaque Apple token blob here; on Android a target is a package name.
 *
 * **Never leaves the phone** (brief D7): not sent, not hashed, not logged. [toString] therefore shows counts only.
 * Keep it out of cloud backup too.
 */
@Serializable
data class ShieldTargetSet(
    val packages: Set<String> = emptySet(),
    val counts: TargetCounts = TargetCounts(applications = packages.size),
) {
    /** How many of [old]'s apps are missing here: the `targetsRemoved` of `ChangePolicy.gate`. */
    fun removedSince(old: ShieldTargetSet): Int = (old.packages - packages).size

    override fun toString(): String = "ShieldTargetSet(counts=$counts)"

    companion object {
        val empty = ShieldTargetSet()
    }
}

/** The type a [TokenLimit] applies to. */
enum class TokenType { APPLICATIONS, CATEGORIES, WEB_DOMAINS }

sealed interface TokenLimitStatus {
    data object Ok : TokenLimitStatus

    /** At or above the warning threshold in these types. */
    data class NearLimit(val types: List<TokenType>) : TokenLimitStatus

    /** Too many: must not be saved. How many to remove per type. */
    data class OverLimit(val excess: Map<TokenType, Int>) : TokenLimitStatus
}

/**
 * MO-3: the most targets of one type. Apple's cap ([apple], 50) is a limit of Apple's block screen; Android has none,
 * so rules default to [none].
 */
data class TokenLimit(val perType: Int?, val warningThreshold: Int?) {
    fun status(counts: TargetCounts): TokenLimitStatus {
        if (perType == null) return TokenLimitStatus.Ok
        val byType = listOf(
            TokenType.APPLICATIONS to counts.applications,
            TokenType.CATEGORIES to counts.categories,
            TokenType.WEB_DOMAINS to counts.webDomains,
        )
        val over = byType.filter { it.second > perType }.associate { (type, count) -> type to count - perType }
        val near = byType.filter { warningThreshold != null && it.second >= warningThreshold }.map { it.first }
        return when {
            over.isNotEmpty() -> TokenLimitStatus.OverLimit(over)
            near.isNotEmpty() -> TokenLimitStatus.NearLimit(near)
            else -> TokenLimitStatus.Ok
        }
    }

    companion object {
        val apple = TokenLimit(perType = 50, warningThreshold = 40)
        val none = TokenLimit(perType = null, warningThreshold = null)
    }
}
