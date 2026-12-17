package ch.phish.ungoon.core.blocking

import ch.phish.ungoon.core.rules.Coded
import ch.phish.ungoon.core.rules.CodedSerializer
import ch.phish.ungoon.core.rules.InstantSerializer
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.lenientList
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import java.time.Instant

/** Which open lifted a block. Never leaves the phone. */
@Serializable(with = SessionKindSerializer::class)
enum class SessionKind(override val code: String) : Coded {
    /** LV-2. */
    NUDGE("nudge"),

    /** LV-4 … LV-6. */
    COMMIT("commit"),

    /** UR-3: lifts the whole module. */
    PARTNER_GRANT("partnerGrant"),
}

object SessionKindSerializer : CodedSerializer<SessionKind>("SessionKind", SessionKind.entries)

/**
 * One open (the twin of Swift's `SessionRequest`). On Android a target is a package name, so a pause or a Commit open
 * always lifts exactly one app; only a partner's approval lifts the module, and only it has no [target].
 *
 * Stored state that breaks this rule fails to decode.
 */
@Serializable
data class SessionRequest(
    val slot: ModuleSlot,
    /** Package name. Never leaves the phone. */
    val target: String? = null,
    @Serializable(with = InstantSerializer::class) val until: Instant,
    val kind: SessionKind,
) {
    init {
        require((target == null) == (kind == SessionKind.PARTNER_GRANT)) { "only a partner's approval lifts a module" }
    }

    /** [now] = trusted time. */
    fun isExpired(now: Instant): Boolean = now >= until

    override fun toString(): String = "SessionRequest(slot=$slot, kind=$kind, until=$until)"
}

/**
 * The apps that are open right now, per module. The end is compared with **trusted** time on every look, so it also
 * holds after a reboot, a killed process or a moved clock. Persist it together with the module runtimes.
 */
@Serializable
data class AppSessions(
    @Serializable(with = SessionListSerializer::class) val entries: List<SessionRequest> = emptyList(),
) {
    /** Adds an open; a newer one for the same app and module replaces the older. */
    fun adding(request: SessionRequest): AppSessions =
        AppSessions(entries.filterNot { it.slot == request.slot && it.target == request.target } + request)

    fun isOpen(slot: ModuleSlot, pkg: String, now: Instant): Boolean = endOf(slot, pkg, now) != null

    internal fun endOf(slot: ModuleSlot, pkg: String, now: Instant): Instant? = entries
        .filter { it.slot == slot && it.target == pkg && !it.isExpired(now) }.maxOfOrNull { it.until }

    /** The opens that are over: if their app is in front, it is blocked again at once. */
    fun expired(now: Instant): List<SessionRequest> = entries.filter { it.isExpired(now) }

    fun withoutExpired(now: Instant): AppSessions = AppSessions(entries.filterNot { it.isExpired(now) })
}

object SessionListSerializer : KSerializer<List<SessionRequest>> by lenientList(SessionRequest.serializer())
