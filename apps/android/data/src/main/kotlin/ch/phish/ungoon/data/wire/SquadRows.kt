package ch.phish.ungoon.data.wire

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** `squad_overview()`. */
@Serializable
internal class SquadOverviewRow(
    val state: String,
    val role: String,
    @SerialName("member_count") val memberCount: Int,
    @SerialName("streak_weeks") val streakWeeks: Int? = null,
    @SerialName("best_streak_weeks") val bestStreakWeeks: Int? = null,
    @SerialName("last_complete_week") val lastCompleteWeek: String? = null,
    @SerialName("next_owner_id") val nextOwnerId: ServerId? = null,
    val members: List<SquadMemberRow>,
)

@Serializable
internal class SquadMemberRow(
    @SerialName("user_id") val userId: ServerId,
    @SerialName("display_name") val displayName: String,
    val role: String,
    @SerialName("is_me") val isMe: Boolean,
    @SerialName("checked_in") val checkedIn: Boolean? = null,
    val mood: String? = null,
    @SerialName("overall_current") val overallCurrent: Int? = null,
    @SerialName("needs_encouragement") val needsEncouragement: Boolean? = null,
)

@Serializable
internal class SquadSharingRow(
    @SerialName("share_streak") val shareStreak: Boolean,
    @SerialName("share_struggling_signal") val shareAnswer: Boolean,
)

@Serializable
internal class SquadCheckedInRow(@SerialName("mood_shared") val moodShared: Boolean)
