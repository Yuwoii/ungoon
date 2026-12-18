package ch.phish.ungoon.data.state

import ch.phish.ungoon.core.help.UrgeFeeling
import ch.phish.ungoon.core.help.UrgeOutcome
import ch.phish.ungoon.core.notes.WhyMediaRef
import ch.phish.ungoon.core.rules.InstantSerializer
import ch.phish.ungoon.core.rules.ModuleSlot
import kotlinx.serialization.Serializable
import java.time.Instant

/** LV-5: one reason typed for a Commit open. */
@Serializable
data class CommitReason(
    val slot: ModuleSlot,
    val text: String,
    @Serializable(with = InstantSerializer::class) val at: Instant,
    /** LV-6: for 5 minutes more after the allowance. */
    val isExtension: Boolean = false,
) {
    override fun toString(): String = "CommitReason(redacted)"
}

/** The reason typed so far. [step] = `DayUsage.commitOpens` at that time: the open it belongs to. */
@Serializable
data class CommitReasonDraft(val text: String, val step: Int) {
    override fun toString(): String = "CommitReasonDraft(redacted)"
}

/** X3: one finished urge guide; a null outcome = skipped. */
@Serializable
data class UrgeRecord(
    @Serializable(with = InstantSerializer::class) val endedAt: Instant,
    @Serializable(with = StoredOutcomeSerializer::class) val outcome: UrgeOutcome? = null,
    @Serializable(with = StoredFeelingSerializer::class) val feeling: UrgeFeeling? = null,
) {
    override fun toString(): String = "UrgeRecord(redacted)"
}

/**
 * PR-2, PR-4: what the person wrote or answered for themselves. It never leaves the phone, not even as a count, and can
 * be erased without touching the modules. Photos and videos are files of their own; here are only references.
 */
@Serializable
data class PrivateJournal(
    val whyNote: String = "",
    @Serializable(with = SlotNoteMapSerializer::class) val moduleWhy: Map<ModuleSlot, String> = emptyMap(),
    @Serializable(with = WhyMediaListSerializer::class) val whyMedia: List<WhyMediaRef> = emptyList(),
    @Serializable(with = CommitReasonListSerializer::class) val commitReasons: List<CommitReason> = emptyList(),
    @Serializable(with = CommitDraftMapSerializer::class)
    val commitReasonDrafts: Map<ModuleSlot, CommitReasonDraft> = emptyMap(),
    val urgeRecords: List<UrgeRecord> = emptyList(),
    /** X2: the guide that is running, so that it survives a restart of the app. */
    @Serializable(with = InstantSerializer::class) val urgeStartedAt: Instant? = null,
    /** X3-Ask: the guide ended at this time and is not answered yet. */
    @Serializable(with = InstantSerializer::class) val urgeOutcomePendingSince: Instant? = null,
) {
    override fun toString(): String = "PrivateJournal(redacted)"
}
