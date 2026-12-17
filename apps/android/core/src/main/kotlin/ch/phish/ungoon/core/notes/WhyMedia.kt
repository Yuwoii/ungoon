package ch.phish.ungoon.core.notes

import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.InstantSerializer
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.UnknownCodeException
import ch.phish.ungoon.core.rules.UuidSerializer
import ch.phish.ungoon.core.rules.withCode
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.time.Instant
import java.util.UUID

// SO-3, PR-2, PR-4: photos and short videos attached to a why. The files live only in the app's private folder.
// Nothing about them leaves the phone, not even a count.

@Serializable
enum class WhyMediaKind(override val code: String) : Coded {
    @SerialName("photo")
    PHOTO("photo"),

    @SerialName("video")
    VIDEO("video"),
}

/** Which why an item belongs to: one module's, or the general one (null). */
@Serializable(with = WhyMediaScopeSerializer::class)
data class WhyMediaScope(val slot: ModuleSlot?) {
    companion object {
        val general = WhyMediaScope(null)
    }
}

/** One word: "general" or the slot. An unknown slot leaves its entry out of a `lenientList`. */
object WhyMediaScopeSerializer : KSerializer<WhyMediaScope> {
    private const val GENERAL = "general"
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("WhyMediaScope", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: WhyMediaScope) = encoder.encodeString(value.slot?.code ?: GENERAL)

    override fun deserialize(decoder: Decoder): WhyMediaScope {
        val code = decoder.decodeString()
        if (code == GENERAL) return WhyMediaScope.general
        return WhyMediaScope(ModuleSlot.entries.withCode(code) ?: throw UnknownCodeException("why-media scope"))
    }
}

/**
 * A reference to one item. It holds no bytes, no path and no link to the original photo: the file is found by [id] in
 * the app's own folder only.
 */
@Serializable(with = WhyMediaRefSerializer::class)
@ConsistentCopyVisibility
data class WhyMediaRef private constructor(
    val id: UUID,
    val kind: WhyMediaKind,
    val scope: WhyMediaScope,
    val createdAt: Instant,
    /** Videos only. */
    val durationSeconds: Double?,
    /** For the screen reader, at most [WhyMediaRules.CAPTION_LIMIT] characters. Private. */
    val caption: String?,
) {
    constructor(
        kind: WhyMediaKind,
        scope: WhyMediaScope,
        createdAt: Instant,
        id: UUID = UUID.randomUUID(),
        durationSeconds: Double? = null,
        caption: String? = null,
    ) : this(
        id,
        kind,
        scope,
        createdAt,
        durationSeconds.takeIf { kind == WhyMediaKind.VIDEO },
        WhyMediaRules.clampCaption(caption),
    )

    fun withCaption(caption: String?): WhyMediaRef = copy(caption = WhyMediaRules.clampCaption(caption))

    /** Without the caption, so no log can carry it. */
    override fun toString(): String = "WhyMediaRef(kind=$kind)"
}

/** Goes through the public constructor: a caption that is too long is cut, not a reason to lose the stored state. */
object WhyMediaRefSerializer : KSerializer<WhyMediaRef> {
    @Serializable
    private data class Stored(
        @Serializable(with = UuidSerializer::class) val id: UUID,
        val kind: WhyMediaKind,
        val scope: WhyMediaScope,
        @Serializable(with = InstantSerializer::class) val createdAt: Instant,
        val durationSeconds: Double? = null,
        val caption: String? = null,
    )

    override val descriptor: SerialDescriptor = Stored.serializer().descriptor

    override fun serialize(encoder: Encoder, value: WhyMediaRef) = encoder.encodeSerializableValue(
        Stored.serializer(),
        with(value) { Stored(id, kind, scope, createdAt, durationSeconds, caption) },
    )

    override fun deserialize(decoder: Decoder): WhyMediaRef =
        with(decoder.decodeSerializableValue(Stored.serializer())) {
            WhyMediaRef(kind, scope, createdAt, id, durationSeconds, caption)
        }
}
