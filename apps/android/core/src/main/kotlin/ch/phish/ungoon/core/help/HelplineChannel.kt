package ch.phish.ungoon.core.help

import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.trimWhitespaceLikeSwift
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.net.URI
import java.net.URISyntaxException

/**
 * A short text in every shipped language ([HelplineFile.requiredLanguages]). The catalog carries its own copy because
 * the entries are data, not string resources.
 */
@Serializable
@JvmInline
value class LocalizedText(val values: Map<String, String>) {
    /** The text for [language] ("de", "de-CH" and "de_CH" all give German); English when that language is missing. */
    fun resolved(language: String?): String {
        val code = language?.takeWhile { it != '-' && it != '_' }?.lowercase()
        return values[code]?.takeUnless(::isBlankText)
            ?: values["en"]
            ?: values.values.minOrNull().orEmpty()
    }

    /** Every required language has a text. */
    val isComplete: Boolean
        get() = HelplineFile.requiredLanguages.all { code -> values[code]?.let { !isBlankText(it) } == true }
}

internal fun isBlankText(text: String): Boolean = text.trimWhitespaceLikeSwift().isEmpty()

/** One way to reach a helpline: a number to call, a chat, WhatsApp, mail or a website. */
@Serializable
data class HelplineChannel(
    val kind: Kind,
    /** [Kind.PHONE]: digits only, what is dialled. */
    val phone: String? = null,
    /** [Kind.PHONE]: grouped for reading; without the spaces it must equal [phone]. */
    val phoneDisplay: String? = null,
    /** Chat, WhatsApp, web, and mail when the operator uses a web form: an `https` link. */
    val url: String? = null,
    /** [Kind.MAIL] with a plain address, opened as `mailto:`. */
    val address: String? = null,
    /** What the channel is, when the kind alone does not say it ("English line"). */
    val label: LocalizedText? = null,
    /** Only when they differ from the helpline's hours. */
    val hours: LocalizedText? = null,
    /** Only when they differ from the helpline's languages. */
    val languages: List<String>? = null,
) {
    @Serializable
    enum class Kind(override val code: String) : Coded {
        @SerialName("phone")
        PHONE("phone"),

        @SerialName("chat")
        CHAT("chat"),

        @SerialName("whatsapp")
        WHATSAPP("whatsapp"),

        @SerialName("mail")
        MAIL("mail"),

        @SerialName("web")
        WEB("web"),
    }

    val id: String get() = "${kind.code}:${phone ?: address ?: url.orEmpty()}"

    /** What the system opens: `tel:0800040080`, `mailto:…` or the https link. Opening one is never logged. */
    val link: String?
        get() = when (kind) {
            Kind.PHONE -> phone?.takeIf(::isDialable)?.let { "tel:$it" }
            Kind.MAIL -> address?.let { "mailto:$it" } ?: url
            Kind.CHAT, Kind.WHATSAPP, Kind.WEB -> url
        }

    /** The site a link really leads to, without "www."; null for calls and mail addresses. */
    val displayHost: String?
        get() = if (address == null) url?.let(::hostOf)?.removePrefix("www.") else null

    /** A dialable number whose display form is the same digits. */
    internal val isValidPhone: Boolean
        get() = phone != null && isDialable(phone) && phoneDisplay?.replace(" ", "") == phone

    internal val hasValidLink: Boolean get() = url != null && isHttps(url)

    internal val hasValidAddress: Boolean get() = address != null && mailShape.matches(address)

    companion object {
        private val dialable = Regex("[0-9]{3,15}")

        /** One "@", a dotted domain, ASCII letters, digits and `.-_+` only. */
        private val mailShape = Regex("[A-Za-z0-9._+-]+@(?!\\.)[A-Za-z0-9._+-]*\\.[A-Za-z0-9._+-]*(?<!\\.)")

        /** 3 to 15 digits, nothing else. */
        fun isDialable(phone: String): Boolean = dialable.matches(phone)

        /** `https` with a host, nothing else (no `http`, `tel`, `javascript`, …). */
        fun isHttps(url: String): Boolean = parse(url)?.scheme == "https" && !hostOf(url).isNullOrEmpty()

        private fun hostOf(url: String): String? = parse(url)?.host

        private fun parse(url: String): URI? = try {
            URI(url)
        } catch (_: URISyntaxException) {
            null
        }
    }
}
