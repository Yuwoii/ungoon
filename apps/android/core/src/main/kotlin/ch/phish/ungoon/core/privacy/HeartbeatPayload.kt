package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.RuleOutcome
import ch.phish.ungoon.core.rules.UuidSerializer
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.util.UUID

/** How many modules are on, per level (TA-2). */
data class LevelCounts(val nudge: Int = 0, val commit: Int = 0, val lockdown: Int = 0) {
    companion object {
        fun enabled(modules: List<Module>): LevelCounts {
            val counts = modules.filter { it.isEnabled }.groupingBy { it.level }.eachCount()
            return LevelCounts(
                nudge = counts[Level.NUDGE] ?: 0,
                commit = counts[Level.COMMIT] ?: 0,
                lockdown = counts[Level.LOCKDOWN] ?: 0,
            )
        }
    }
}

/** TA-2 `auth_status`: whether the phone may block at all. On Android: the permissions the blocking needs. */
@Serializable
enum class WireAuthStatus(override val code: String) : Coded {
    @SerialName("approved")
    APPROVED("approved"),

    @SerialName("denied")
    DENIED("denied"),

    @SerialName("not_determined")
    NOT_DETERMINED("not_determined"),
}

/**
 * `web_blocker_state`: the state of the iPhone's Safari list, one word that never says what it blocks. Android v1 has
 * no web blocker and leaves the field out.
 */
@Serializable
enum class WireWebBlockerState(override val code: String) : Coded {
    @SerialName("not_set_up")
    NOT_SET_UP("not_set_up"),

    @SerialName("on")
    ON("on"),

    @SerialName("off")
    OFF("off"),

    @SerialName("fault")
    FAULT("fault"),
}

/** Which app checks in. The iPhone app leaves the field out, and the server reads that as [IOS]. */
@Serializable
enum class WirePlatform(override val code: String) : Coded {
    @SerialName("ios")
    IOS("ios"),

    @SerialName("android")
    ANDROID("android"),
}

/**
 * TA-2 heartbeat (`POST /functions/v1/heartbeat`): a random id of this installation, the time, whether blocking is
 * allowed, counts and the app version. Nothing else; the account comes from the session.
 */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
@ConsistentCopyVisibility
data class HeartbeatPayload private constructor(
    /** Made by the app, never an id of the hardware. */
    @SerialName("device_id") @Serializable(with = UuidSerializer::class) val deviceId: UUID,
    @SerialName("sent_at") @Serializable(with = WireInstantSerializer::class) val sentAt: Instant,
    @SerialName("auth_status") val authStatus: WireAuthStatus,
    @SerialName("shields_expected_count") val shieldsExpectedCount: Int,
    @SerialName("shields_applied_count") val shieldsAppliedCount: Int,
    @SerialName("enabled_nudge_count") @EncodeDefault val enabledNudgeCount: Int = 0,
    @SerialName("enabled_commit_count") @EncodeDefault val enabledCommitCount: Int = 0,
    @SerialName("enabled_lockdown_count") @EncodeDefault val enabledLockdownCount: Int = 0,
    /** `1.0.3` or `1.0.3 (42)`; checked, so it can never carry text. */
    @SerialName("app_version") val appVersion: String,
    /** Null = left out. */
    @SerialName("web_blocker_state") val webBlockerState: WireWebBlockerState? = null,
    /** Null only when read from an iPhone's check-in; [make] always says Android. */
    @SerialName("platform") val platform: WirePlatform? = null,
) {
    init {
        val error = error(
            LevelCounts(enabledNudgeCount, enabledCommitCount, enabledLockdownCount),
            shieldsExpectedCount, shieldsAppliedCount, appVersion,
        )
        require(error == null) { "invalid heartbeat: $error" }
    }

    companion object {
        private val shieldCountRange = 0..1000
        private val enabledCountRange = 0..50

        /** The server's pattern. */
        private val version = Regex("""[0-9]{1,4}(\.[0-9]{1,4}){0,3}( \([0-9]{1,8}\))?""")

        /** Without `platform` the server would take this phone for a reinstall of the person's iPhone app. */
        fun make(
            deviceId: UUID,
            sentAt: Instant,
            authStatus: WireAuthStatus,
            shieldsExpected: Int,
            shieldsApplied: Int,
            enabled: LevelCounts,
            appVersion: String,
            webBlockerState: WireWebBlockerState? = null,
        ): RuleOutcome<HeartbeatPayload> {
            val error = error(enabled, shieldsExpected, shieldsApplied, appVersion)
            if (error != null) return Outcome.Refused(error)
            return Outcome.Success(
                HeartbeatPayload(
                    deviceId, sentAt, authStatus, shieldsExpected, shieldsApplied,
                    enabled.nudge, enabled.commit, enabled.lockdown, appVersion, webBlockerState,
                    WirePlatform.ANDROID,
                ),
            )
        }

        private fun error(enabled: LevelCounts, expected: Int, applied: Int, appVersion: String): RuleError? {
            val countsFit = expected in shieldCountRange && applied in shieldCountRange &&
                listOf(enabled.nudge, enabled.commit, enabled.lockdown).all { it in enabledCountRange }
            return when {
                !version.matches(appVersion) -> RuleError.InvalidClientVersion
                !countsFit -> RuleError.InvalidPayloadCount
                else -> null
            }
        }
    }
}
