package ch.phish.ungoon.core.help

import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.withCode
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder

/** Where Get help was opened: a module [kind], or Home and every other place without one (null). */
@Serializable(with = HelplineContextSerializer::class)
data class HelplineContext(val kind: ModuleKind?) {
    val code: String get() = kind?.code ?: HOME_CODE

    companion object {
        internal const val HOME_CODE = "home"
        val home = HelplineContext(null)
        val entries: List<HelplineContext> = listOf(home) + ModuleKind.entries.map(::HelplineContext)
    }
}

/** "home" or the module kind. An unknown word fails the whole file: the catalog is strict. */
object HelplineContextSerializer : KSerializer<HelplineContext> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("HelplineContext", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: HelplineContext) = encoder.encodeString(value.code)

    override fun deserialize(decoder: Decoder): HelplineContext {
        val code = decoder.decodeString()
        if (code == HelplineContext.HOME_CODE) return HelplineContext.home
        return HelplineContext(
            ModuleKind.entries.withCode(code) ?: throw SerializationException("unknown helpline context"),
        )
    }
}

/** One helpline (SO-5). */
@Serializable
data class Helpline(
    val id: String,
    /** Proper name, the same in every language. */
    val name: String,
    /** One sentence saying what the line is for. */
    val purpose: LocalizedText,
    /** Who it is for, when not everyone (never an age, PF-30). */
    val audienceNote: LocalizedText? = null,
    /** The module kinds that list this line. */
    val modules: List<ModuleKind>,
    /** The contexts where this line comes first. */
    val primaryFor: List<HelplineContext>,
    val channels: List<HelplineChannel>,
    val hours: LocalizedText,
    /** Only where the operator says so: 143 costs a little, so it is not free. */
    val free: Boolean,
    val anonymous: Boolean,
    /** Language codes the line answers in. */
    val languages: List<String>,
) {
    /** The first channel of a kind (the main number for phone). */
    fun first(kind: HelplineChannel.Kind): HelplineChannel? = channels.firstOrNull { it.kind == kind }

    fun channels(kind: HelplineChannel.Kind): List<HelplineChannel> = channels.filter { it.kind == kind }

    /** Home lists every line. */
    fun isListed(context: HelplineContext): Boolean = context.kind == null || context.kind in modules
}

/** The emergency footer (144, 112): phone channels only, each with a label. */
@Serializable
data class HelplineEmergency(val channels: List<HelplineChannel>) {
    companion object {
        /** Built in, so it shows even when the file is missing or damaged. */
        val fallback = HelplineEmergency(
            listOf(
                number("144", en = "Ambulance", de = "Sanität"),
                number("112", en = "Emergency number", de = "Notruf"),
            ),
        )

        private fun number(digits: String, en: String, de: String) = HelplineChannel(
            kind = HelplineChannel.Kind.PHONE,
            phone = digits,
            phoneDisplay = digits,
            label = LocalizedText(mapOf("en" to en, "de" to de)),
        )
    }
}
