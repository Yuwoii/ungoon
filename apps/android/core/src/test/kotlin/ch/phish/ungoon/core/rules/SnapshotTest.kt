package ch.phish.ungoon.core.rules

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.blocking.RevocationWatch
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.seconds
import kotlinx.serialization.KSerializer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Android only: stored state must survive an update and a downgrade. Fields added later are optional, unknown words
 * never make the state unreadable, and what is unknown is read as the stricter thing.
 */
class SnapshotTest {
    private fun <T> read(serializer: KSerializer<T>, text: String) = SnapshotJson.decodeFromString(serializer, text)

    private fun <T> assertRoundTrip(serializer: KSerializer<T>, value: T) =
        assertEquals(value, read(serializer, SnapshotJson.encodeToString(serializer, value)))

    @Test
    fun fullStateRoundTrips() {
        val night = TS.window(Weekday.everyDay, 1_320, 360)
        val module = TS.module(ModuleSlot.PORN, lock = TS.lock(days = 7), schedule = night)
            .copy(webFilter = WebFilterSetting(true, true, setOf("a.example")))
        assertRoundTrip(Module.serializer(), module)
        val gaming = TS.module(ModuleSlot.GAMING)
        val runtime = TS.runtime(gaming).startCommitCooldown(gaming, TS.now).leaveCommitCooldown(TS.now + 7.seconds)
        assertRoundTrip(ModuleRuntime.serializer(), runtime)
        val change = PendingChange(module, module.copy(level = Level.COMMIT), TS.now)
        assertRoundTrip(PendingChanges.serializer(), PendingChanges().submit(change))
    }

    /** Stored state holds app names and sites; an exception text can end in a crash report. */
    @Test
    fun errorsNeverRepeatWhatWasStored() {
        val damaged = listOf(
            """{"isReported":"com.secret.app"}""", """{"since":"com.secret.app"}""", """{"com.secret.app":1,""",
            """{"isReported":com.secret.app}""", """{"since":{"com.secret.app":1}}""", """["com.secret.app"]""",
        )
        for (text in damaged) {
            val error = assertThrows(IllegalArgumentException::class.java) { read(RevocationWatch.serializer(), text) }
            generateSequence<Throwable>(error) { it.cause }.forEach { assertFalse("$it", "secret" in "$it") }
        }
        val module = """{"id":"gaming","targets":{"packages":["com.secret.app",{}]}}"""
        val error = assertThrows(IllegalArgumentException::class.java) { read(Module.serializer(), module) }
        generateSequence<Throwable>(error) { it.cause }.forEach { assertFalse("$it", "secret" in "$it") }
    }

    @Test
    fun missingFieldsGetTheirDefaults() {
        assertEquals(Module(ModuleSlot.GAMING), read(Module.serializer(), """{"id":"gaming"}"""))
        val runtime = read(
            ModuleRuntime.serializer(),
            """{"usage":{"day":{"year":2026,"month":12,"day":3},"strictestLevel":"nudge","wasEnabled":true}}""",
        )
        assertEquals(ModuleRuntime(LocalDay(2026, 12, 3), Level.NUDGE), runtime)
    }

    @Test
    fun newerFieldsAndWordsDoNotBreakReading() {
        val module = read(
            Module.serializer(),
            """{"id":"social","level":"extreme","futureField":{"x":[1]},"schedule":{"lunar":true}}""",
        )
        // Not known: as strict as possible, and always active.
        assertEquals(Level.LOCKDOWN, module.level)
        assertEquals(Schedule.Always, module.schedule)
        val record = read(
            UnlockRequestRecord.serializer(),
            """{"slot":"porn","requestedMinutes":5,"sentAt":"2026-12-03T09:00:00Z","status":"paused","kind":"x"}""",
        )
        assertEquals(UnlockRequestStatus.EXPIRED, record.status)
        assertEquals(PartnerRequestKind.UNLOCK, record.kind)
    }

    @Test
    fun entriesOfAnUnknownModuleAreLeftOut() {
        val modules = lenientList(Module.serializer())
        val text = """[{"id":"social"},{"id":"shopping"},{"id":"porn"}]"""
        assertEquals(listOf(Module(ModuleSlot.SOCIAL), Module(ModuleSlot.PORN)), read(modules, text))
        val counts = lenientSlotMap(UnlockCounts.serializer())
        assertEquals(
            mapOf(ModuleSlot.PORN to UnlockCounts(2)),
            read(counts, """{"shopping":{"requests":1},"porn":{"requests":2}}"""),
        )
    }

    /** Broken (not merely newer) state is not swallowed, and the message does not repeat it. */
    @Test
    fun anUnknownModuleAloneFailsWithoutNamingIt() {
        val error = assertThrows(UnknownCodeException::class.java) {
            read(Module.serializer(), """{"id":"shopping"}""")
        }
        assertFalse("shopping" in "${error.message}")
        assertThrows(IllegalArgumentException::class.java) {
            read(lenientList(Module.serializer()), """[{"id":"social","nudge":"broken"}]""")
        }
    }

    /** The reason and the label are counted like on the iPhone: by visible characters, after the same trimming. */
    @Test
    fun charactersAreCountedLikeInSwift() {
        val family = "👨‍👩‍👧"
        val flag = "🇨🇭"
        assertEquals(4, (family + flag + "é" + "\r\n").characterCount)
        assertEquals("x", "​ \u0085 　x\t\n".trimWhitespaceLikeSwift())
        assertEquals("﻿x᠎", "﻿x᠎".trimWhitespaceLikeSwift())
        assertFalse(ModuleRuntime.isValidReason("short" + "​".repeat(20)))
        assertTrue(ModuleRuntime.isValidReason(flag.repeat(15)))
        assertFalse(ModuleRuntime.isValidReason(flag.repeat(14)))
    }

    /** A session that started before an update keeps its end. */
    @Test
    fun timesKeepTheirFractions() {
        val runtime = TS.runtime(TS.module(ModuleSlot.SOCIAL)).copy(sessionUntil = TS.now.plusMillis(250) + 1.hours)
        assertRoundTrip(ModuleRuntime.serializer(), runtime)
    }
}
