package ch.phish.ungoon.core.privacy

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.assertRefused
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.rules.DomainValidator
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.RuleError
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.core.rules.WebFilterSetting
import ch.phish.ungoon.core.rules.withCode
import ch.phish.ungoon.core.value
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.util.UUID

/** Any word of a key that could carry an app, a site or free text (D7). A hit is a defect. */
val forbiddenKeyWords: Set<String> = setOf(
    "app", "apps", "application", "applications", "bundle", "site", "sites", "domain", "domains", "url", "urls",
    "host", "web", "token", "tokens", "category", "categories", "label", "name", "title", "text", "note", "notes",
    "selection", "browser", "history", "screenshot", "path", "target", "targets", "query", "content", "message",
    "description", "comment", "opaque", "data", "blob",
    // Android only
    "package", "packages", "icon", "activity", "window",
)

/**
 * PR-1, PR-2, MO-4, ST-3, TA-2, UR-1: what leaves the phone is counts, levels, states and times only. Twin of Swift
 * `PayloadPrivacyTests`.
 */
class PayloadPrivacyTest {
    /**
     * Contain a forbidden word but are checked: `app_version` is this app's own version (digits only), and
     * `web_blocker_state` is one of four words ([PayloadWebBlockerTest]).
     */
    private val reviewedKeys = setOf("app_version", "web_blocker_state")
    private val samples = PayloadSamples.all()
    private val atNine = TS.date(2026, 12, 3, 9, tz = "UTC")

    @Test
    fun noKeyMatchesAnIdentityPattern() {
        for (sample in samples) {
            for (key in sample.fields.keys()) {
                val isSafe = key in reviewedKeys || words(key).none { it in forbiddenKeyWords }
                assertTrue("${sample.name}: $key could carry identity", isSafe)
                assertTrue("${sample.name}: $key is not on the list", key in OutboundPayloadKeys.allowlist)
            }
        }
    }

    @Test
    fun payloadsAreFlat() {
        for (sample in samples) {
            assertTrue(sample.name, sample.fields.values.all { it is JsonPrimitive })
        }
    }

    @Test
    fun everyStringValueIsAnEnumDateVersionOrUUID() {
        val words = listOf(
            ModuleKind.entries, Level.entries, WireAuthStatus.entries, WireWebBlockerState.entries,
            UnlockPresetReason.entries, TamperEventKind.entries, WeakeningReason.entries, WirePlatform.entries,
        ).flatten().map { it.code } + "weakening"
        val shapes = listOf(
            Regex("""\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}:\d{2}Z)?"""),
            Regex("""\d+(\.\d+){0,3}( \(\d+\))?"""),
            Regex("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"),
        )
        for (sample in samples) {
            for (text in sample.fields.texts()) {
                val isKnown = text in words || shapes.any { it.matches(text) }
                assertTrue("${sample.name}: free text $text", isKnown)
            }
        }
    }

    /**
     * Swift: `handoffTargetAndSessionTokenNeverLeave`. The Android counterpart of an app token is a package name: none
     * of the blocked packages shows up in what is sent.
     */
    @Test
    fun blockedPackagesNeverLeave() {
        for (sample in samples) {
            assertFalse(sample.name, "com.example" in sample.json)
            for (key in sample.fields.keys()) {
                val bad = words(key).intersect(setOf("target", "token", "handoff", "session", "package"))
                assertEquals("${sample.name}: $key", emptySet<String>(), bad)
            }
        }
    }

    /** Web filters reach the server as the code of a weakening only, never as a site, not even as a count. */
    @Test
    fun webFiltersLeaveOnlyAsCountsOrCodes() {
        val own = listOf("my-casino.example", "missed-adult.example")
        val porn = TS.module(ModuleSlot.PORN)
        val gambling = TS.module(ModuleSlot.GAMBLING)
        val filtered = listOf(
            porn.copy(webFilter = WebFilterSetting(adultFilter = true, customDomains = setOf(own[1]))),
            gambling.copy(webFilter = WebFilterSetting(gamblingList = true, customDomains = setOf(own[0]))),
        )
        fun heartbeat(modules: List<Module>) = PayloadSamples.heartbeat(
            "heartbeat-web",
            PayloadSamples.heartbeat(LevelCounts.enabled(modules)).value,
        )
        assertEquals(heartbeat(listOf(porn, gambling)).json, heartbeat(filtered).json)
        val removed = WeakeningReason.REMOVE_CUSTOM_DOMAIN
        val more = listOf(
            heartbeat(filtered),
            PayloadSamples.tamper(
                "tamper-filter-off",
                TamperEventPayload.weakening(
                    TamperEventKind.WEAKENING_STARTED, WeakeningReason.WEB_FILTER_OFF, ModuleSlot.PORN, TS.now,
                    effectiveAt = TS.now + 24.hours,
                ).value,
            ),
            PayloadSamples.tamper(
                "tamper-site-removed",
                TamperEventPayload.weakening(
                    TamperEventKind.MODULE_WEAKENED, removed, ModuleSlot.GAMBLING, TS.now,
                ).value,
            ),
            Sample(
                "request-site-removed", WeakeningRequestPayload.serializer(),
                WeakeningRequestPayload.make(ModuleSlot.GAMBLING, Level.LOCKDOWN, removed).value,
            ),
        )
        for (sample in samples + more) {
            for (site in own) assertFalse("${sample.name}: $site", site in sample.json)
            for (text in sample.fields.texts()) {
                assertNull("${sample.name}: $text reads as a site", DomainValidator.normalise(text))
                assertNull("${sample.name}: $text holds a site", DomainValidator.suggestion(text))
            }
            for ((key, value) in sample.fields) {
                val isNumber = value is JsonPrimitive && !value.isString && value.content.toIntOrNull() != null
                assertTrue("${sample.name}: $key is not a number", "count" !in key || isNumber)
            }
        }
    }

    /** SO-3: the "why" photo or video, and anything worked out from it, never leaves the phone. */
    @Test
    fun noOutboundKeyNamesWhyMedia() {
        val media = listOf(
            "media", "photo", "video", "why", "caption", "thumb", "image", "picture", "attachment", "file", "size",
            "bytes", "duration",
        )
        for (key in samples.flatMap { it.fields.keys() } + OutboundPayloadKeys.allowlist) {
            assertTrue("$key names why media", media.none { it in key })
        }
    }

    /** Swift: `noOutboundPayloadHasDataOrURLField`. Here the allowed field types are listed instead. */
    @Test
    fun payloadFieldsHaveOnlyPlainTypes() {
        val plain = setOf<Class<*>?>(
            UUID::class.java, Instant::class.java, LocalDay::class.java,
            Int::class.javaPrimitiveType, Int::class.javaObjectType, Boolean::class.javaPrimitiveType,
        )
        for (sample in samples) {
            for ((name, type) in fieldTypes(sample.payload)) {
                val isReviewedText = type == String::class.java && name in setOf("appVersion", "requestKind")
                assertTrue("${sample.name}.$name is $type", type.isEnum || type in plain || isReviewedText)
            }
        }
    }

    @Test
    fun customLabelAndDomainsNeverLeave() {
        for (sample in samples) assertFalse(sample.name, "reddit" in sample.json.lowercase())
    }

    @Test
    fun exactShapes() {
        val heartbeat = HeartbeatPayload.make(
            PayloadSamples.device, atNine, WireAuthStatus.NOT_DETERMINED, 3, 2, LevelCounts(1, 2, 1), "1.0",
        ).value
        // As on the iPhone, plus `platform`, which the server needs from Android.
        assertEquals(
            """{"app_version":"1.0","auth_status":"not_determined",""" +
                """"device_id":"0b7c1e1a-3f7d-4c2e-9a51-6f2d8e4b1c90","enabled_commit_count":2,""" +
                """"enabled_lockdown_count":1,"enabled_nudge_count":1,"platform":"android",""" +
                """"sent_at":"2026-12-03T09:00:00Z",""" +
                """"shields_applied_count":2,"shields_expected_count":3}""",
            PayloadSamples.heartbeat("", heartbeat).json,
        )
        val streak =
            StreakCountPayload.make(PayloadSamples.user, ModuleSlot.CUSTOM_1, StreakSummary(2, 5), day(2026, 1, 9))
        assertEquals(
            """{"as_of_date":"2026-01-09","best_streak":5,"current_streak":2,"module_kind":"custom",""" +
                """"module_slot":1,"user_id":"5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11"}""",
            WireJson.encode(StreakCountPayload.serializer(), streak.value),
        )
        val unlock =
            UnlockRequestPayload.make(ModuleSlot.GAMING, Level.COMMIT, 30, UnlockPresetReason.TALKING_TO_SOMEONE)
        assertEquals(
            """{"level":"commit","module_kind":"gaming","module_slot":0,"reason_code":"talking",""" +
                """"requested_minutes":30}""",
            WireJson.encode(UnlockRequestPayload.serializer(), unlock.value),
        )
        val locked = TS.module(ModuleSlot.CUSTOM_3, Level.LOCKDOWN, lock = TS.lock(days = 7))
        val off = TS.module(ModuleSlot.GAMING).copy(isEnabled = false)
        assertEquals(
            listOf(
                """{"enabled":false,"level":"commit","lock_until":null,"module_kind":"gaming","module_slot":0}""",
                """{"enabled":true,"level":"lockdown","lock_until":"2026-12-10T09:00:00Z",""" +
                    """"module_kind":"custom","module_slot":3}""",
            ),
            PayloadSamples.moduleStates(listOf(locked, off)).map { it.json },
        )
        assertEquals(
            """{"detected_at":"2026-12-03T09:00:00Z","kind":"auth_revoked"}""",
            PayloadSamples.tamper("", TamperEventPayload.authRevoked(atNine)).json,
        )
    }

    /** Android only: the server must never take this phone for the person's iPhone. */
    @Test
    fun everyHeartbeatNamesItsPlatform() {
        val heartbeats = samples.mapNotNull { it.payload as? HeartbeatPayload }
        assertEquals(2, heartbeats.size)
        assertTrue(heartbeats.all { it.platform == WirePlatform.ANDROID })
    }

    /** Android only: Swift cuts fractions of a second off; so does this. */
    @Test
    fun timesAreSentInWholeSeconds() {
        val payload = TamperEventPayload.authRevoked(atNine.plusMillis(999))
        assertTrue("2026-12-03T09:00:00Z" in PayloadSamples.tamper("", payload).json)
    }

    @Test
    fun moduleStateHasExactlyFiveKeys() {
        val locked = TS.module(ModuleSlot.PORN, lock = TS.lock(days = 7))
        val states = listOf(locked, TS.module(ModuleSlot.SOCIAL), TS.module(ModuleSlot.CUSTOM_1))
            .let(PayloadSamples::moduleStates)
        assertEquals(3, states.size)
        for (sample in states) {
            assertEquals(
                setOf("module_kind", "module_slot", "enabled", "level", "lock_until"), sample.fields.keys,
            )
        }
    }

    /** `lock_until` is the end of an ACTIVE lock period only (LV-8). */
    @Test
    fun moduleStateLockUntilOnlyWhileLocked() {
        val lock = TS.lock(days = 7)
        val locked = TS.module(ModuleSlot.PORN, lock = lock)
        assertEquals(lock.end, ModuleStatePayload.of(locked, TS.now).lockUntil)
        assertNull(ModuleStatePayload.of(locked, lock.end).lockUntil)
        assertNull(ModuleStatePayload.of(locked.copy(level = Level.COMMIT), TS.now).lockUntil)
        assertNull(ModuleStatePayload.of(TS.module(ModuleSlot.SOCIAL), TS.now).lockUntil)
    }

    /** A slot that is stored twice (broken state) is sent once, with its first entry. */
    @Test
    fun moduleStateListKeepsSlotOrderAndOneEntryPerSlot() {
        val modules = listOf(
            TS.module(ModuleSlot.CUSTOM_2), TS.module(ModuleSlot.PORN), TS.module(ModuleSlot.SOCIAL),
            TS.module(ModuleSlot.PORN, Level.NUDGE),
        )
        val list = ModuleStatePayload.list(modules, TS.now)
        assertEquals(
            listOf(ModuleSlot.SOCIAL, ModuleSlot.PORN, ModuleSlot.CUSTOM_2).map(::WireModule),
            list.map { it.module },
        )
        assertEquals(listOf(Level.NUDGE, Level.LOCKDOWN, Level.NUDGE), list.map { it.level })
        assertTrue(list.all { it.enabled })
    }

    @Test
    fun wireModuleSplitsSlots() {
        assertEquals(WireModule(ModuleKind.PORN, 0), WireModule(ModuleSlot.PORN))
        assertEquals(WireModule(ModuleKind.CUSTOM, 3), WireModule(ModuleSlot.CUSTOM_3))
        for (slot in ModuleSlot.entries) assertEquals(slot, WireModule(slot).slot)
        assertNull(WireModule(ModuleKind.CUSTOM, 0).slot)
        assertNull(WireModule(ModuleKind.PORN, 2).slot)
    }

    @Test
    fun levelCountsOnlyEnabledModules() {
        val modules = listOf(ModuleSlot.SOCIAL, ModuleSlot.GAMING, ModuleSlot.GAMBLING).map { TS.module(it) }
        val off = TS.module(ModuleSlot.PORN).copy(isEnabled = false)
        assertEquals(LevelCounts(nudge = 1, commit = 1, lockdown = 1), LevelCounts.enabled(modules + off))
    }

    @Test
    fun freeTextVersionRejected() {
        val versions = listOf(
            "", "1.0 beta", "v1.0", "1..0", "1.0.0.0.0", "Steam 1.0", "１.０", "1.0-reddit", "12345.0", "1.0 (abc)",
            "1.0 ()", "1.0 (123456789)",
        )
        for (version in versions) {
            val payload = PayloadSamples.heartbeat(LevelCounts(), appVersion = version)
            assertRefused(RuleError.InvalidClientVersion, payload, version)
        }
    }

    @Test
    fun numericVersionsAccepted() {
        for (version in listOf("1", "1.0.3", "1.2.3.4", "1.0.3 (42)")) {
            PayloadSamples.heartbeat(LevelCounts(), appVersion = version).value
        }
    }

    @Test
    fun invalidCountsRejected() {
        val porn = ModuleSlot.PORN
        assertRefused(
            RuleError.InvalidUnlockDuration,
            UnlockRequestPayload.make(porn, Level.LOCKDOWN, 7, reason = null),
        )
        for (summary in listOf(StreakSummary(5, 2), StreakSummary(-1, 2))) {
            assertRefused(
                RuleError.InvalidStreakCount,
                StreakCountPayload.make(PayloadSamples.user, porn, summary, day(2026, 12, 3)),
            )
        }
        assertRefused(RuleError.InvalidPayloadCount, PayloadSamples.heartbeat(LevelCounts(), expected = 1_001))
        assertRefused(RuleError.InvalidPayloadCount, TamperEventPayload.selfcheckMismatch(0, TS.now))
    }

    /** The second half of Swift `invalidCountsRejected`: the field rules of each kind. */
    @Test
    fun invalidWeakeningsRejected() {
        val lower = WeakeningReason.LOWER_LEVEL
        val remove = WeakeningReason.REMOVE_TARGETS
        fun report(kind: TamperEventKind, change: WeakeningReason, levels: LevelDrop? = null) =
            TamperEventPayload.weakening(kind, change, ModuleSlot.PORN, TS.now, levels)
        val weakened = TamperEventKind.MODULE_WEAKENED
        val raised = LevelDrop(Level.COMMIT, Level.LOCKDOWN)
        assertRefused(RuleError.LevelNotLowered, report(weakened, lower, raised))
        assertRefused(RuleError.LevelNotLowered, report(weakened, lower, LevelDrop(Level.COMMIT, Level.COMMIT)))
        // The start of the 24 h needs the time it ends.
        assertRefused(RuleError.NotAWeakening, report(TamperEventKind.WEAKENING_STARTED, remove))
        // Levels belong to a lower level only.
        val lowered = LevelDrop(Level.LOCKDOWN, Level.COMMIT)
        assertRefused(RuleError.NotAWeakening, report(weakened, remove, lowered))
        assertRefused(RuleError.NotAWeakening, report(TamperEventKind.AUTH_REVOKED, remove))
        assertRefused(
            RuleError.LevelNotLowered,
            WeakeningRequestPayload.make(ModuleSlot.PORN, Level.LOCKDOWN, lower),
        )
        // Unpairing is no weakening (owner decision 2026-12-04): the old code is not read any more.
        assertNull(WeakeningReason.entries.withCode("unpair_with_lockdown"))
    }

    @Test
    fun payloadsRoundTrip() {
        for (sample in samples) assertEquals(sample.name, sample.json, sample.again())
    }
}
