package ch.phish.ungoon.core.privacy

/**
 * PR-1: every JSON key that may leave the phone, the same list as on the iPhone. Tests compare it with
 * `api/openapi.yaml` and with every payload.
 *
 * The rules for a payload: typed fields only (enum words, counts, levels, states, times, account and installation ids).
 * No package name, app label, icon or site, not even hashed; no label, no typed reason, no free text, no free-form map.
 */
object OutboundPayloadKeys {
    val allowlist: Set<String> = setOf(
        // Heartbeat
        "device_id", "sent_at", "auth_status", "shields_expected_count", "shields_applied_count",
        "enabled_nudge_count", "enabled_commit_count", "enabled_lockdown_count", "app_version", "platform",
        "web_blocker_state",
        // Unlock and weakening requests
        "request_kind", "module_kind", "module_slot", "level", "requested_minutes", "reason_code",
        "weaken_change",
        // Streaks
        "user_id", "current_streak", "best_streak", "as_of_date",
        // Module states
        "enabled", "lock_until",
        // Tamper reports
        "kind", "detected_at", "level_from", "level_to", "effective_at", "mismatch_count",
        // Squads: the keys that carry data. Control words (`action`, `code`, `share_*`) are not listed.
        "week_start", "mood",
        "p_current", "p_best", "p_as_of",
    )
}

/** PR-1 for squads. All but the control word `action` are also in [OutboundPayloadKeys.allowlist]. */
object SquadPayloadKeys {
    val allowlist: Set<String> = setOf(
        "action", "week_start", "mood", "user_id",
        "p_current", "p_best", "p_as_of",
    )
}
