package ch.phish.ungoon.features.help

import android.content.res.Resources
import ch.phish.ungoon.R
import ch.phish.ungoon.core.help.Helpline
import ch.phish.ungoon.core.help.HelplineCatalog
import ch.phish.ungoon.core.help.HelplineChannel

/** The bundled lines, read once per process. A damaged copy leaves only 144 and 112 (fails closed, SO-5). */
internal object BundledHelplines {
    val catalog: HelplineCatalog by lazy { HelplineCatalog.load(BUNDLED_HELPLINES_JSON) }
}

/** One button of a helpline row, still without its tap. */
internal data class HelplineButton(val channel: HelplineChannel, val label: String, val spoken: String)

/**
 * The texts of the helpline rows, as on the iPhone (`HelplinesStore`). Pure, so a JVM test can check every line of the
 * shipped file. [language] is the phone's ("de", "en", …); the file falls back to English.
 */
internal class HelplineWords(private val res: Resources, private val language: String?) {
    /** "SOS Spielsucht · 0800 040 080"; "Pro Juventute 147" already ends in its number. */
    fun title(line: Helpline): String = if (showsNumber(line)) "${line.name} · ${line.display}" else line.name

    /** The number digit by digit, so TalkBack does not read "one hundred forty-three". */
    fun spokenTitle(line: Helpline): String =
        if (line.display.isEmpty()) line.name else "${line.name}, ${digits(line.display)}"

    fun purpose(line: Helpline): String = line.purpose.resolved(language)

    fun audience(line: Helpline): String? = line.audienceNote?.resolved(language)

    /** "24 h · free · anonymous". */
    fun hours(line: Helpline): String = hourParts(line).joinToString(" · ")

    fun spokenHours(line: Helpline): String = hourParts(line).joinToString(", ")

    private fun hourParts(line: Helpline) = buildList {
        add(line.hours.resolved(language))
        if (line.free) add(res.getString(R.string.help_free))
        if (line.anonymous) add(res.getString(R.string.help_anonymous))
    }

    /**
     * Call (main number), other numbers, Chat, WhatsApp, Write. Websites only for a line without any way to write; a
     * line reached only through its website gets "Write".
     */
    fun buttons(line: Helpline): List<HelplineButton> {
        val writing = listOf(HelplineChannel.Kind.CHAT, HelplineChannel.Kind.WHATSAPP, HelplineChannel.Kind.MAIL)
        val hasWriting = writing.any { line.channels(it).isNotEmpty() }
        val main = line.first(HelplineChannel.Kind.PHONE)
        return buildList {
            line.channels(HelplineChannel.Kind.PHONE).forEach { add(phone(it, line, it == main)) }
            line.channels(HelplineChannel.Kind.CHAT).forEach {
                add(HelplineButton(it, res.getString(R.string.help_chat), res.getString(R.string.help_chat_with, line.name)))
            }
            line.channels(HelplineChannel.Kind.WHATSAPP).forEach { add(whatsApp(it, line)) }
            line.channels(HelplineChannel.Kind.MAIL).forEach {
                add(HelplineButton(it, res.getString(R.string.help_write), res.getString(R.string.help_write_to, line.name)))
            }
            if (!hasWriting) line.channels(HelplineChannel.Kind.WEB).forEach { add(web(it, line, writes = main == null)) }
        }
    }

    private fun phone(channel: HelplineChannel, line: Helpline, isMain: Boolean): HelplineButton {
        val number = channel.phoneDisplay.orEmpty()
        val label = channel.label?.resolved(language)
        if (isMain || label == null) {
            val spoken = if (showsNumber(line)) {
                res.getString(R.string.help_call_x_x_2, line.name, digits(number))
            } else {
                res.getString(R.string.help_call_x, line.name)
            }
            return HelplineButton(channel, res.getString(R.string.help_call), spoken)
        }
        val title = channel.hours?.resolved(language)?.let { res.getString(R.string.help_call_x_x, label, it) }
            ?: res.getString(R.string.help_call_x, label)
        return HelplineButton(channel, title, res.getString(R.string.common_x_x, title, digits(number)))
    }

    private fun whatsApp(channel: HelplineChannel, line: Helpline): HelplineButton {
        val hours = channel.hours?.resolved(language)
        val spoken = hours?.let { res.getString(R.string.help_on_whatsapp_2, line.name, it) }
            ?: res.getString(R.string.help_on_whatsapp, line.name)
        return HelplineButton(channel, res.getString(R.string.help_whatsapp), spoken)
    }

    private fun web(channel: HelplineChannel, line: Helpline, writes: Boolean): HelplineButton {
        val host = channel.displayHost.orEmpty()
        if (writes) {
            return HelplineButton(
                channel, res.getString(R.string.help_write), res.getString(R.string.help_write_to_opens, line.name, host),
            )
        }
        val title = channel.label?.resolved(language) ?: res.getString(R.string.help_website)
        return HelplineButton(channel, title, res.getString(R.string.help_x_opens_x, title, host))
    }

    /** The red buttons under the footer: "Call 144 (Ambulance)". */
    fun emergency(channel: HelplineChannel): HelplineButton {
        val number = channel.phoneDisplay.orEmpty()
        val label = channel.label?.resolved(language)
        val title = label?.let { res.getString(R.string.help_call_x_x, number, it) }
            ?: res.getString(R.string.help_call_x, number)
        return HelplineButton(channel, title, title)
    }

    private fun showsNumber(line: Helpline) = line.display.isNotEmpty() && !line.name.endsWith(" ${line.display}")

    private val Helpline.display: String get() = first(HelplineChannel.Kind.PHONE)?.phoneDisplay.orEmpty()

    companion object {
        /** "0800 040 080" → "0 8 0 0 0 4 0 0 8 0". */
        fun digits(number: String): String = number.filter(Char::isDigit).toList().joinToString(" ")
    }
}
