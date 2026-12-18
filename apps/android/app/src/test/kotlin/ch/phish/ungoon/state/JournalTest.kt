package ch.phish.ungoon.state

import ch.phish.ungoon.core.help.UrgeFeeling
import ch.phish.ungoon.core.help.UrgeOutcome
import ch.phish.ungoon.core.privacy.HeartbeatPayload
import ch.phish.ungoon.core.privacy.ModuleStatePayload
import ch.phish.ungoon.core.privacy.OutboundPayloadKeys
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.privacy.UnlockRequestPayload
import ch.phish.ungoon.core.privacy.WeakeningRequestPayload
import ch.phish.ungoon.core.privacy.WireJson
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import kotlinx.serialization.SerializationStrategy
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration
import java.util.UUID

/** Ports of JournalPrivacyTests, UrgeOutcomeFlowTests (state part), and "only allowlisted keys leave" (PR-1, D7). */
class JournalTest {
    @Test fun theGuideRunsTenMinutesAndOverARestart() = protectedApp {
        core.journal.startUrgeTimer()
        pass(Duration.ofMinutes(3))
        app.restart()
        refresh()
        assertEquals(Duration.ofMinutes(7), core.journal.urgeTimer()?.remaining)
        pass(Duration.ofMinutes(30))
        assertEquals(Duration.ZERO, core.journal.urgeTimer()?.remaining)
        pass(Duration.ofMinutes(50))
        refresh()
        assertNull(core.journal.urgeTimer())
        assertTrue(snapshot.journal.urgeRecords.isEmpty())
    }

    @Test fun theQuestionSurvivesARestartAndKeepsTheTimeOfTheEnd() = protectedApp {
        core.journal.startUrgeTimer()
        core.journal.awaitUrgeOutcome()
        val end = core.device.now()
        app.restart()
        pass(Duration.ofMinutes(5))
        refresh()
        assertTrue(core.journal.isUrgeOutcomePending)
        core.journal.saveUrge(UrgeOutcome.GOT_THROUGH, UrgeFeeling.WEAKER)
        assertEquals(end, snapshot.journal.urgeRecords.single().endedAt)
        assertFalse(core.journal.isUrgeOutcomePending)
    }

    @Test fun anOldQuestionCountsAsSkippedButNotUnderAnOpenHelp() = protectedApp {
        core.journal.awaitUrgeOutcome()
        pass(Duration.ofMinutes(70))
        core.presenter.coverChanged(isOpen = true, isHelp = true)
        refresh()
        assertNotNull(snapshot.journal.urgeOutcomePendingSince)
        core.presenter.coverChanged(isOpen = false)
        refresh()
        assertNull(snapshot.journal.urgeOutcomePendingSince)
        assertNull(snapshot.journal.urgeRecords.single().outcome)
    }

    @Test fun aNewGuideKeepsAnUnansweredOneAsSkipped() = protectedApp {
        core.journal.awaitUrgeOutcome()
        core.journal.startUrgeTimer()
        assertEquals(1, snapshot.journal.urgeRecords.size)
        assertNotNull(core.journal.urgeTimer())
    }

    @Test fun erasingTakesThePicturesAlong() = protectedApp {
        core.journal.setWhy("x")
        app.whyMedia.files += UUID.randomUUID()
        assertTrue(core.journal.erase())
        assertTrue(app.whyMedia.files.isEmpty())
        assertTrue(snapshot.journal.whyNote.isEmpty())
    }

    @Test fun anEmptyNoteIsNoNote() = protectedApp {
        core.journal.setModuleWhy(ModuleSlot.SOCIAL, "x")
        core.journal.setModuleWhy(ModuleSlot.SOCIAL, "   ")
        assertTrue(snapshot.journal.moduleWhy.isEmpty())
    }

    @Test fun aHardMomentOfflineIsNotSentAndNotKept() = protectedApp {
        partners.isOffline = true
        assertEquals(HardMomentResult.Offline, core.services.sendHardMoment())
        partners.isOffline = false
        refresh()
        assertTrue(partners.hardMoments.isEmpty())
        assertEquals(HardMomentResult.Sent, core.services.sendHardMoment())
        assertTrue(core.services.sendHardMoment() is HardMomentResult.TooSoon)
    }

    @Test fun onlyAllowlistedKeysLeaveAndNoAppNoteOrReason() = protectedApp {
        val reason = "secret sentence for nobody"
        core.journal.setWhy("secret note")
        core.opens.startWait(ModuleSlot.GAMING)
        pass(Duration.ofSeconds(31))
        assertTrue(core.opens.openWithReason(ModuleSlot.GAMING, "com.example.blocks", reason) is OpenResult.Opened)
        val porn = module(ModuleSlot.PORN)
        core.modules.startWaiting(porn.at(Level.COMMIT))
        core.modules.requests.ask(porn, porn.at(Level.COMMIT))
        core.unlocks.send(ModuleSlot.PORN, 15, null)
        blocking.setPermissions(switchedOff)
        refresh()
        pass(Duration.ofMinutes(2))
        val sent = buildList<JsonElement> {
            partners.heartbeats.forEach { add(json(HeartbeatPayload.serializer(), it)) }
            partners.tamperEvents.forEach { add(json(TamperEventPayload.serializer(), it)) }
            partners.unlockPayloads.forEach { add(json(UnlockRequestPayload.serializer(), it)) }
            partners.weakeningPayloads.forEach { add(json(WeakeningRequestPayload.serializer(), it)) }
            partners.moduleStates.flatten().forEach { add(json(ModuleStatePayload.serializer(), it)) }
        }
        assertTrue(partners.tamperEvents.size >= 2 && partners.weakeningPayloads.size == 1)
        val unknown = sent.flatMap { it.keys() }.toSet() - OutboundPayloadKeys.allowlist
        assertEquals(emptySet<String>(), unknown)
        listOf("com.example", "secret", "Example").forEach { assertFalse(it, it in "$sent") }
        // Nor into a log or crash text.
        val texts = listOf(
            snapshot, core.stored.value, core.people.value, core.access.state.value, core.presenter.blockedApp, blocking.plan,
        ).joinToString()
        listOf("com.example", "secret").forEach { assertFalse(it, it in texts) }
    }

    private fun <T> json(type: SerializationStrategy<T>, value: T) = Json.parseToJsonElement(WireJson.encode(type, value))

    private fun JsonElement.keys(): List<String> = when (this) {
        is JsonObject -> keys.toList() + values.flatMap { it.keys() }
        is JsonArray -> flatMap { it.keys() }
        else -> emptyList()
    }
}
