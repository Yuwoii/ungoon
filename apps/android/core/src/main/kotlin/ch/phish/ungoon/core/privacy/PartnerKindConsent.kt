package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.InstantSerializer
import ch.phish.ungoon.core.rules.ModuleKind
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonDecoder
import java.time.Duration
import java.time.Instant

/** PA-8: what the server lets my partner read. Only [PER_MODULE] names kinds of module. */
@Serializable
enum class PartnerView(override val code: String) : Coded {
    @SerialName("per_module")
    PER_MODULE("per_module"),

    @SerialName("overall")
    OVERALL("overall"),
}

/**
 * PA-8: my answer to "may my partner see which kinds of module I use". Kept on this phone only.
 *
 * In doubt the answer is no: [view] is per module only while I said yes **and** every kind that could be on the server
 * is one I said yes to. No answer, no record (new phone), a record this build cannot read or a new kind all give the
 * overall view.
 */
@Serializable(with = PartnerKindConsentSerializer::class)
@ConsistentCopyVisibility
data class PartnerKindConsent internal constructor(
    /** Null = never asked about this partner, or not answered. */
    val answer: Answer?,
    /** The kinds the yes covers (the three custom modules are one kind). */
    val agreedKinds: Set<ModuleKind>,
    /**
     * Kinds that were sent although I had not agreed to them (the overall view hides them there). Remembered, so that
     * deleting such a module does not open the per-module view over its old requests.
     */
    val unagreedSentKinds: Set<ModuleKind>,
    /** The view the server is known to hold; null while writing it, after a failure and before the first time. */
    val storedView: PartnerView?,
    /** When the pairing the answer belongs to began; null when asked while inviting. */
    val pairedSince: Instant?,
    /** Pairs from before this question existed are asked once. */
    val wasAskedWhilePaired: Boolean,
) {
    @Serializable
    enum class Answer(override val code: String) : Coded {
        @SerialName("yes")
        YES("yes"),

        @SerialName("no")
        NO("no"),
    }

    constructor() : this(null, emptySet(), emptySet(), null, null, false)

    /** Paired, never answered, never asked. */
    val asksExistingPair: Boolean get() = pairedSince != null && answer == null && !wasAskedWhilePaired

    /** What the server has to hold while the modules on this phone have these kinds. */
    fun view(deviceKinds: Set<ModuleKind>): PartnerView =
        if (covers(deviceKinds)) PartnerView.PER_MODULE else PartnerView.OVERALL

    /** Every kind that is or may be on the server is one I said yes to. */
    fun covers(kinds: Set<ModuleKind>): Boolean =
        answer == Answer.YES && agreedKinds.containsAll(kinds + unagreedSentKinds)

    /** The kinds my yes does not cover yet. Empty without a yes: then nothing is shown anyway. */
    fun newKinds(deviceKinds: Set<ModuleKind>): Set<ModuleKind> =
        if (answer == Answer.YES) deviceKinds + unagreedSentKinds - agreedKinds else emptySet()

    /** Kinds without a module here that may still be on the server: the question names them, a yes shows them too. */
    fun earlierKinds(besides: Set<ModuleKind>): Set<ModuleKind> = unagreedSentKinds + agreedKinds - besides

    /** "Show module kinds" for exactly the [listed] kinds. One sent before and not listed stays uncovered. */
    fun agree(listed: Set<ModuleKind>): PartnerKindConsent = copy(
        answer = Answer.YES,
        agreedKinds = listed,
        unagreedSentKinds = unagreedSentKinds + agreedKinds - listed,
    )

    /** "Show" for a new kind: adds to an earlier yes. */
    fun agreeAlso(listed: Set<ModuleKind>): PartnerKindConsent = if (answer == Answer.YES) {
        copy(agreedKinds = agreedKinds + listed, unagreedSentKinds = unagreedSentKinds - listed)
    } else {
        this
    }

    fun refuse(): PartnerKindConsent = copy(
        answer = Answer.NO,
        agreedKinds = emptySet(),
        unagreedSentKinds = unagreedSentKinds + agreedKinds,
    )

    fun markAskedWhilePaired(): PartnerKindConsent = copy(wasAskedWhilePaired = true)

    /** The app itself took the question away: it may come back. */
    fun askAgainWhilePaired(): PartnerKindConsent = copy(wasAskedWhilePaired = false)

    /** Call and save before a kind is sent. */
    fun willSend(kinds: Set<ModuleKind>): PartnerKindConsent =
        copy(unagreedSentKinds = unagreedSentKinds + (kinds - agreedKinds))

    /** The server already has these kinds, e.g. from before a reinstall or from my other phone. */
    fun noteOnServer(kinds: Set<ModuleKind>): PartnerKindConsent = willSend(kinds)

    /** Call and save before the view is written: until the answer is in, nothing is known. */
    fun willStoreView(): PartnerKindConsent = copy(storedView = null)

    fun didStore(view: PartnerView): PartnerKindConsent = copy(storedView = view)

    /** Ties the answer to the pairing that began at [since]. An answer from an earlier pairing is dropped. */
    fun bind(since: Instant): PartnerKindConsent = when {
        pairedSince == null -> copy(pairedSince = since)
        Duration.between(pairedSince, since).abs() > samePairingTolerance ->
            PartnerKindConsent().copy(pairedSince = since)
        else -> this
    }

    /** No partner any more: the answer ends with its pairing. One given while inviting waits for the pairing. */
    fun pairingIsGone(): PartnerKindConsent = if (pairedSince == null) this else PartnerKindConsent()

    companion object {
        /** Server times can lose their fraction on the way; a new pairing is never this close to the last one. */
        private val samePairingTolerance: Duration = Duration.ofSeconds(1)
    }
}

/** A record that cannot be read completely counts as no record, and never makes the app's state unreadable. */
object PartnerKindConsentSerializer : KSerializer<PartnerKindConsent> {
    @Serializable
    private class Stored(
        val answer: PartnerKindConsent.Answer? = null,
        val agreedKinds: Set<ModuleKind>,
        val unagreedSentKinds: Set<ModuleKind>,
        val storedView: PartnerView? = null,
        @Serializable(with = InstantSerializer::class) val pairedSince: Instant? = null,
        val wasAskedWhilePaired: Boolean,
    )

    /** Its own settings: the lenient ones of stored state would turn an unknown answer into "none". */
    private val strict = Json { ignoreUnknownKeys = true }

    override val descriptor: SerialDescriptor = Stored.serializer().descriptor

    override fun serialize(encoder: Encoder, value: PartnerKindConsent) = encoder.encodeSerializableValue(
        Stored.serializer(),
        Stored(
            value.answer, value.agreedKinds, value.unagreedSentKinds, value.storedView, value.pairedSince,
            value.wasAskedWhilePaired,
        ),
    )

    override fun deserialize(decoder: Decoder): PartnerKindConsent {
        require(decoder is JsonDecoder) { "only stored as JSON" }
        val element = decoder.decodeJsonElement()
        val stored = try {
            strict.decodeFromJsonElement(Stored.serializer(), element)
        } catch (_: IllegalArgumentException) {
            return PartnerKindConsent()
        }
        return PartnerKindConsent(
            stored.answer, stored.agreedKinds, stored.unagreedSentKinds, stored.storedView, stored.pairedSince,
            stored.wasAskedWhilePaired,
        )
    }
}
