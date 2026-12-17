package ch.phish.ungoon.core.help

/** The checks of one helpline, in the same order as Swift, so both apps name the same first error. */
internal object HelplineValidator {
    private val languageCode = Regex("[a-z]{2,3}")

    fun error(line: Helpline): HelplineError? = when {
        isBlankText(line.id) || isBlankText(line.name) -> HelplineError.EmptyName(line.id)
        !line.purpose.isComplete || !line.hours.isComplete || line.audienceNote?.isComplete == false ->
            HelplineError.MissingText(line.id)
        line.modules.isEmpty() -> HelplineError.NoModules(line.id)
        !areLanguages(line.languages) -> HelplineError.NoLanguages(line.id)
        line.channels.isEmpty() -> HelplineError.NoChannel(line.id)
        else -> line.channels.firstNotNullOfOrNull { error(it, line.id) }
    }

    private fun error(channel: HelplineChannel, id: String): HelplineError? = when {
        channel.label?.isComplete == false || channel.hours?.isComplete == false -> HelplineError.MissingText(id)
        channel.languages?.let(::areLanguages) == false -> HelplineError.NoLanguages(id)
        else -> targetError(channel, id)
    }

    private fun targetError(channel: HelplineChannel, id: String): HelplineError? = with(channel) {
        when (kind) {
            HelplineChannel.Kind.PHONE ->
                HelplineError.Phone(id).unless(isValidPhone && url == null && address == null)
            HelplineChannel.Kind.MAIL ->
                if (address != null) {
                    HelplineError.Mail(id).unless(hasValidAddress && url == null)
                } else {
                    HelplineError.Link(id).unless(hasValidLink)
                }
            HelplineChannel.Kind.CHAT, HelplineChannel.Kind.WHATSAPP, HelplineChannel.Kind.WEB ->
                HelplineError.Link(id).unless(hasValidLink && phone == null && address == null)
        }
    }

    private fun HelplineError.unless(isFine: Boolean): HelplineError? = if (isFine) null else this

    private fun areLanguages(codes: List<String>) = codes.isNotEmpty() && codes.all(languageCode::matches)
}
