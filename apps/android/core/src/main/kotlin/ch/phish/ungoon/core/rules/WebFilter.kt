package ch.phish.ungoon.core.rules

import kotlinx.serialization.Serializable

/**
 * A module's web filter (WB-1, WB-2, WB-4). Android v1 cannot block websites, so every module starts with [off] (on
 * iPhone Porn and Gambling start with theirs on). The rules are complete, so turning one off stays a weakening if it
 * ever comes. The sites never leave the phone (PR-2); [toString] shows only how many there are.
 */
@Serializable
data class WebFilterSetting(
    val adultFilter: Boolean = false,
    val gamblingList: Boolean = false,
    val customDomains: Set<String> = emptySet(),
) {
    val isActive: Boolean get() = adultFilter || gamblingList || customDomains.isNotEmpty()

    override fun toString(): String =
        "WebFilterSetting(adultFilter=$adultFilter, gamblingList=$gamblingList, own=${customDomains.size})"

    companion object {
        val off = WebFilterSetting()

        /** WB-5: the union of several filters; weakening one module only removes what it contributed. */
        fun combined(settings: List<WebFilterSetting>): WebFilterSetting = WebFilterSetting(
            adultFilter = settings.any { it.adultFilter },
            gamblingList = settings.any { it.gamblingList },
            customDomains = settings.flatMapTo(mutableSetOf()) { it.customDomains },
        )
    }
}

/** WB-4: checks a site the user typed (host name only, at most 253 characters). Phone only, like every site. */
object DomainValidator {
    private const val MAX_LENGTH = 253
    private val label = Regex("(?!-)[a-z0-9-]{1,63}(?<!-)")

    /** The lower-case domain without a trailing dot, or null when it is not one. */
    fun normalise(input: String): String? {
        val text = input.trimWhitespaceLikeSwift().lowercase().removeSuffix(".")
        if (text.isEmpty() || text.length > MAX_LENGTH) return null
        val labels = text.split(".")
        if (labels.size < 2 || !labels.all(label::matches)) return null
        return text.takeIf { labels.last().any(Char::isLetter) }
    }

    /**
     * M9-InvalidDomain "Use example.com": the bare site a pasted link most likely means, without scheme, user, path,
     * port and leading "www.". Null when there is none: IP addresses, single names, anything over 253 characters.
     */
    fun suggestion(input: String): String? {
        var text = input.trimWhitespaceLikeSwift().lowercase()
        if (text.isEmpty() || text.length > MAX_LENGTH) return null
        text = if ("://" in text) text.substringAfter("://") else text.removePrefix("//")
        text = text.takeWhile { it !in "/?#\\" }.substringAfterLast("@")
        // An IPv6 literal ("[::1]:8080") is never a site name.
        if ('[' in text || ']' in text) return null
        text = text.substringBefore(":").removeSuffix(".")
        if (text.startsWith("www.") && '.' in text.removePrefix("www.")) text = text.removePrefix("www.")
        return normalise(text)
    }
}
