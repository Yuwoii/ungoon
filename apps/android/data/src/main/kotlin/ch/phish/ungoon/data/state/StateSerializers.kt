package ch.phish.ungoon.data.state

import ch.phish.ungoon.core.help.UrgeFeeling
import ch.phish.ungoon.core.help.UrgeOutcome
import ch.phish.ungoon.core.notes.WhyMediaRef
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.rules.CodedSerializer
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.OptionalCodedSerializer
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.StreakDay
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UnlockRequestRecord
import ch.phish.ungoon.core.rules.lenientList
import ch.phish.ungoon.core.rules.lenientSlotMap
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonDecoder

// How the collections of the stored state survive a newer app version: an entry about a module slot this build does not
// know is left out; any other damage still makes the whole file unreadable, and then it is set aside, not overwritten.

internal object ModuleListSerializer : KSerializer<List<Module>> by lenientList(Module.serializer())
internal object RuntimeMapSerializer :
    KSerializer<Map<ModuleSlot, ModuleRuntime>> by lenientSlotMap(ModuleRuntime.serializer())
internal object StreakDayMapSerializer :
    KSerializer<Map<ModuleSlot, List<StreakDay>>> by lenientSlotMap(ListSerializer(StreakDay.serializer()))
internal object StreakSummaryMapSerializer :
    KSerializer<Map<ModuleSlot, StreakSummary>> by lenientSlotMap(StreakSummary.serializer())
internal object UnlockRequestMapSerializer :
    KSerializer<Map<ModuleSlot, OutgoingUnlockRequest>> by lenientSlotMap(OutgoingUnlockRequest.serializer())
internal object UnlockHistorySerializer :
    KSerializer<List<UnlockRequestRecord>> by lenientList(UnlockRequestRecord.serializer())
internal object WeakeningMapSerializer :
    KSerializer<Map<ModuleSlot, OpenWeakeningRequest>> by lenientSlotMap(OpenWeakeningRequest.serializer())
internal object OwnSiteListSerializer : KSerializer<List<OwnSite>> by lenientList(OwnSite.serializer())
internal object SlotNoteMapSerializer :
    KSerializer<Map<ModuleSlot, String>> by lenientSlotMap(String.serializer())
internal object CommitReasonListSerializer :
    KSerializer<List<CommitReason>> by lenientList(CommitReason.serializer())
internal object CommitDraftMapSerializer :
    KSerializer<Map<ModuleSlot, CommitReasonDraft>> by lenientSlotMap(CommitReasonDraft.serializer())
internal object WhyMediaListSerializer : KSerializer<List<WhyMediaRef>> by lenientList(WhyMediaRef.serializer())

/** A set of slots as a list; unknown ones are left out. */
internal object SlotSetSerializer : KSerializer<Set<ModuleSlot>> {
    private val list = lenientList(ModuleSlot.serializer())
    override val descriptor = list.descriptor

    override fun serialize(encoder: Encoder, value: Set<ModuleSlot>) = list.serialize(encoder, value.sorted())

    override fun deserialize(decoder: Decoder): Set<ModuleSlot> = list.deserialize(decoder).toSet()
}

/** Reports waiting to be sent. One that cannot be read is left out: it must not cost the person their modules. */
internal object TamperListSerializer : KSerializer<List<TamperEventPayload>> {
    private val list = ListSerializer(TamperEventPayload.serializer())
    override val descriptor = list.descriptor

    override fun serialize(encoder: Encoder, value: List<TamperEventPayload>) = list.serialize(encoder, value)

    override fun deserialize(decoder: Decoder): List<TamperEventPayload> {
        if (decoder !is JsonDecoder) return list.deserialize(decoder)
        val items = decoder.decodeJsonElement() as? JsonArray ?: return emptyList()
        return items.mapNotNull {
            try {
                decoder.json.decodeFromJsonElement(TamperEventPayload.serializer(), it)
            } catch (_: IllegalArgumentException) {
                null
            }
        }
    }
}

internal object StoredOutcomeSerializer :
    OptionalCodedSerializer<UrgeOutcome>("UrgeOutcome", UrgeOutcome.entries)
internal object StoredFeelingSerializer :
    OptionalCodedSerializer<UrgeFeeling>("UrgeFeeling", UrgeFeeling.entries)

object FirstRunIntentSerializer :
    CodedSerializer<FirstRunIntent>("FirstRunIntent", FirstRunIntent.entries, fallback = FirstRunIntent.UNKNOWN)
