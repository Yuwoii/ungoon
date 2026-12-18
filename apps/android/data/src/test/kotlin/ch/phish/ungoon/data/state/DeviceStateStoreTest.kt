package ch.phish.ungoon.data.state

import ch.phish.ungoon.core.blocking.AppSessions
import ch.phish.ungoon.core.blocking.SessionKind
import ch.phish.ungoon.core.blocking.SessionRequest
import ch.phish.ungoon.core.help.UrgeFeeling
import ch.phish.ungoon.core.help.UrgeOutcome
import ch.phish.ungoon.core.notes.WhyMediaKind
import ch.phish.ungoon.core.notes.WhyMediaRef
import ch.phish.ungoon.core.notes.WhyMediaScope
import ch.phish.ungoon.core.privacy.PartnerKindConsent
import ch.phish.ungoon.core.privacy.TamperEventPayload
import ch.phish.ungoon.core.rules.DayOutcome
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleRuntime
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.OutgoingUnlockRequest
import ch.phish.ungoon.core.rules.SnapshotJson
import ch.phish.ungoon.core.rules.StreakDay
import ch.phish.ungoon.core.rules.StreakSummary
import ch.phish.ungoon.core.rules.TimeReference
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.UnlockRequestStatus
import ch.phish.ungoon.core.squads.SquadCheckInAnswer
import ch.phish.ungoon.core.squads.SquadPhase
import ch.phish.ungoon.core.squads.SquadRole
import ch.phish.ungoon.data.Fixture
import ch.phish.ungoon.data.squad.SquadMemberSummary
import ch.phish.ungoon.data.squad.SquadOverview
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.IOException
import java.nio.file.Files
import java.nio.file.Path
import java.time.Duration
import java.util.UUID
import kotlin.io.path.createDirectory
import kotlin.io.path.deleteExisting
import kotlin.io.path.exists
import kotlin.io.path.listDirectoryEntries
import kotlin.io.path.name
import kotlin.io.path.readBytes
import kotlin.io.path.readText
import kotlin.io.path.writeText

class DeviceStateStoreTest {
    @get:Rule
    val folder = TemporaryFolder()

    private lateinit var path: Path
    private val now = Fixture.now
    private val week = LocalDay(2026, 12, 7)

    @Before
    fun setUp() {
        path = folder.root.toPath().resolve("state.json")
    }

    /** A rename that fails = the app dies between writing and renaming. */
    private inner class FlakyFile : AtomicFile(path) {
        var diesBeforeRename = false
        var isUnreadable = false

        override fun read(): ByteArray? = if (isUnreadable) throw IOException("locked") else super.read()

        override fun rename(from: Path, to: Path) {
            if (diesBeforeRename) throw IOException("gone")
            super.rename(from, to)
        }
    }

    private fun store(file: AtomicFile = AtomicFile(path)) =
        DeviceStateStore(file, SetAsideCopies(path), Dispatchers.IO)

    private fun copies(): List<Path> =
        folder.root.toPath().listDirectoryEntries("*.unreadable-*").sortedBy { it.name }

    private fun request(status: UnlockRequestStatus = UnlockRequestStatus.PENDING) = OutgoingUnlockRequest(
        Fixture.friend, ModuleSlot.SOCIAL, 15, UnlockPresetReason.TALKING_TO_SOMEONE, now, status = status,
    )

    private fun full(): DeviceSnapshot {
        val module = Module(ModuleSlot.CUSTOM_1, customLabel = "Mine")
        return DeviceSnapshot(
            modules = listOf(Module(ModuleSlot.SOCIAL, level = Level.COMMIT), module),
            runtimes = mapOf(ModuleSlot.SOCIAL to ModuleRuntime(LocalDay(2026, 12, 10), Level.COMMIT)),
            sessions = AppSessions(
                listOf(SessionRequest(ModuleSlot.SOCIAL, "com.example.app", now, SessionKind.COMMIT)),
            ),
            streakDays = mapOf(ModuleSlot.SOCIAL to listOf(StreakDay(LocalDay(2026, 12, 9), DayOutcome.CLEAN))),
            streakBaselines = mapOf(ModuleSlot.SOCIAL to StreakSummary(3, 9)),
            timeReference = TimeReference().recordServerTime(now, Duration.ofHours(1), "boot-1"),
            onboardingComplete = true,
            firstRunIntent = FirstRunIntent.CUT_BACK,
            everApproved = true,
            awaitingAccessSlots = setOf(ModuleSlot.PORN),
            revokedAt = now,
            lastShieldCounts = ShieldCounts(3, 2),
            repairNotice = RepairNotice(setOf(ModuleSlot.SOCIAL), now),
            repairsThisMonth = listOf(now),
            discreetNotifications = false,
            shownPrePrompts = setOf("notifications"),
            ownSites = listOf(OwnSite("example.org", ModuleSlot.CUSTOM_1)),
            deviceId = Fixture.friend,
            pushMarker = "marker",
            unlockHistory = listOf(request().historyRecord),
            unlockRequests = mapOf(ModuleSlot.SOCIAL to request()),
            weakeningRequests = mapOf(
                ModuleSlot.CUSTOM_1 to
                    OpenWeakeningRequest(Fixture.pairing, module, module.copy(isEnabled = false), sentAt = now),
            ),
            partnerConsent = PartnerKindConsent().agree(setOf(ModuleKind.SOCIAL)),
            tamperQueue = listOf(TamperEventPayload.authRevoked(now)),
            tamperTried = listOf(TamperEventPayload.authRevoked(now)),
            squad = SquadLocalState(
                SquadLocalState.WeeklyAnswer(week, SquadCheckInAnswer.ROUGH), week, true, true, week,
            ),
            journal = PrivateJournal(
                whyNote = "because",
                moduleWhy = mapOf(ModuleSlot.SOCIAL to "why"),
                whyMedia = listOf(WhyMediaRef(WhyMediaKind.PHOTO, WhyMediaScope.general, now)),
                commitReasons = listOf(CommitReason(ModuleSlot.SOCIAL, "typed text", now, isExtension = true)),
                commitReasonDrafts = mapOf(ModuleSlot.SOCIAL to CommitReasonDraft("half a", 1)),
                urgeRecords = listOf(UrgeRecord(now, UrgeOutcome.GOT_THROUGH, UrgeFeeling.entries.first())),
                urgeOutcomePendingSince = now,
            ),
        )
    }

    // Reading and writing

    @Test
    fun `everything comes back`() = runBlocking {
        val snapshot = full()
        assertTrue(store().update { snapshot })
        assertEquals(StoredState.Ready(snapshot, isSaved = true), store().load())
    }

    @Test
    fun `a fresh install starts empty and writes nothing`() = runBlocking {
        assertEquals(StoredState.Ready(DeviceSnapshot(), isSaved = true), store().load())
        assertFalse(path.exists())
    }

    @Test
    fun `the empty snapshot is readable from an empty object`() {
        assertEquals(DeviceSnapshot(), SnapshotJson.decodeFromString(DeviceSnapshot.serializer(), "{}"))
    }

    @Test
    fun `many writers at once lose nothing`() = runBlocking {
        val store = store()
        List(40) { number ->
            async(Dispatchers.Default) { store.update { it.copy(shownPrePrompts = it.shownPrePrompts + "$number") } }
        }.awaitAll()
        assertEquals(40, store.snapshot?.shownPrePrompts?.size)
        assertEquals(store.snapshot, (store().load() as StoredState.Ready).snapshot)
    }

    @Test
    fun `a change that throws changes nothing and does not lock the store`() = runBlocking {
        val store = store()
        store.update { it.copy(onboardingComplete = true) }
        assertThrows(IllegalStateException::class.java) { runBlocking { store.update { error("bug") } } }
        assertTrue(store.update { it.copy(everApproved = true) })
        assertEquals(DeviceSnapshot(onboardingComplete = true, everApproved = true), store.snapshot)
    }

    // Dying and failing

    @Test
    fun `dying between write and rename keeps the old state`() = runBlocking {
        val file = FlakyFile()
        val store = store(file)
        store.update { it.copy(onboardingComplete = true) }
        file.diesBeforeRename = true
        assertFalse(store.update { it.copy(everApproved = true) })
        assertTrue(path.resolveSibling("state.json.tmp").exists())

        val next = store().load() as StoredState.Ready
        assertEquals(DeviceSnapshot(onboardingComplete = true), next.snapshot)
        assertFalse(path.resolveSibling("state.json.tmp").exists())
    }

    @Test
    fun `half a file from a first write is no state and no damage`() = runBlocking {
        path.resolveSibling("state.json.tmp").writeText("{\"modules\":[")
        assertEquals(StoredState.Ready(DeviceSnapshot(), isSaved = true), store().load())
        assertTrue(copies().isEmpty())
    }

    @Test
    fun `a failed write counts in memory and is made up for`() = runBlocking {
        val file = FlakyFile().apply { diesBeforeRename = true }
        val store = store(file)
        assertFalse(store.update { it.copy(onboardingComplete = true) })
        val changed = DeviceSnapshot(onboardingComplete = true)
        assertEquals(StoredState.Ready(changed, isSaved = false), store.state.value)
        file.diesBeforeRename = false
        assertTrue("also without a further change", store.update { it })
        assertEquals(changed, (store().load() as StoredState.Ready).snapshot)
    }

    @Test
    fun `a file that cannot be read now is not a fresh install`() = runBlocking {
        store().update { full() }
        val before = path.readBytes()
        val file = FlakyFile().apply { isUnreadable = true }
        val store = store(file)
        assertEquals(StoredState.Unreadable, store.load())
        assertNull(store.snapshot)
        assertFalse(store.update { DeviceSnapshot() })
        assertArrayEquals(before, path.readBytes())
        assertTrue(copies().isEmpty())
        file.isUnreadable = false
        assertTrue((store.load() as StoredState.Ready).snapshot.onboardingComplete)
    }

    // Damaged files

    @Test
    fun `a damaged file is set aside and said so`() = runBlocking {
        val damaged = listOf("", "null", "[]", "{\"modules\":[{\"id\":\"soc", "{\"modules\":7}", "not json")
        for (text in damaged) {
            copies().forEach { it.deleteExisting() }
            path.writeText(text)
            val store = store()
            assertEquals(StoredState.Ready(DeviceSnapshot(lostEarlierState = true), isSaved = true), store.load())
            assertEquals(text, copies().single().readText())
            assertTrue(store.update { it.copy(onboardingComplete = true) })
            assertEquals(text, copies().single().readText())
        }
    }

    @Test
    fun `the loss is told until the person has seen it, also after a restart`() = runBlocking {
        path.writeText("damaged")
        // A background worker finds the damage and is stopped.
        assertTrue((store().load() as StoredState.Ready).lostEarlierState)
        val store = store()
        assertTrue((store.load() as StoredState.Ready).lostEarlierState)
        store.update { it.copy(onboardingComplete = true) }
        assertTrue((store().load() as StoredState.Ready).lostEarlierState)
        assertTrue(store.confirmLossShown())
        assertEquals(
            StoredState.Ready(DeviceSnapshot(onboardingComplete = true), isSaved = true), store().load(),
        )
        assertEquals("damaged", copies().single().readText())
    }

    @Test
    fun `text that is no UTF-8 is damage too`() = runBlocking {
        Files.write(path, byteArrayOf(0x7b, 0xff.toByte(), 0x7d))
        assertTrue((store().load() as StoredState.Ready).lostEarlierState)
        assertEquals(3, copies().single().readBytes().size)
    }

    @Test
    fun `while the damaged file cannot be copied it is not replaced`() = runBlocking {
        path.writeText("damaged")
        // The name of the copy is taken by a folder, so it cannot be written.
        val blocker = path.resolveSibling("state.unreadable-1.json.tmp").createDirectory()
        val store = store()
        assertEquals(StoredState.Ready(DeviceSnapshot(lostEarlierState = true), isSaved = false), store.load())
        assertFalse(store.update { it.copy(onboardingComplete = true) })
        assertEquals("damaged", path.readText())
        blocker.deleteExisting()
        assertTrue(store.update { it })
        assertEquals("damaged", copies().single().readText())
        assertTrue((store().load() as StoredState.Ready).snapshot.onboardingComplete)
    }

    @Test
    fun `the three newest copies are kept, each only once`() = runBlocking {
        for (text in listOf("a", "b", "b", "c", "d")) {
            path.writeText(text)
            store().load()
        }
        assertEquals(listOf("b", "c", "d"), copies().map { it.readText() })
    }

    // Other versions

    @Test
    fun `a newer version's fields, slots and words do not cost the modules`() = runBlocking {
        store().update { full() }
        val json = SnapshotJson.parseToJsonElement(path.readText()).jsonObject
        val module = json.getValue("modules").jsonArray.first().jsonObject
        val newModule = JsonObject(module + ("id" to JsonPrimitive("shopping")))
        val newer = JsonObject(
            json + mapOf(
                "somethingNew" to JsonPrimitive(1),
                "modules" to SnapshotJson.parseToJsonElement("[$newModule,$module]"),
                "firstRunIntent" to JsonPrimitive("justLooking"),
                "tamperQueue" to SnapshotJson.parseToJsonElement(
                    """[{"kind":"something_new","detected_at":"2026-12-10T09:00:00Z"},
                        ${json.getValue("tamperQueue").jsonArray.first()}]""",
                ),
                "squad" to JsonObject(
                    json.getValue("squad").jsonObject + ("answer" to JsonPrimitive("splendid")),
                ),
                "partnerConsent" to JsonPrimitive("maybe"),
            ),
        )
        path.writeText(newer.toString())
        val read = (store().load() as StoredState.Ready).snapshot
        assertEquals(listOf(ModuleSlot.SOCIAL), read.modules.map { it.id })
        assertEquals(FirstRunIntent.UNKNOWN, read.firstRunIntent)
        assertEquals(listOf(TamperEventPayload.authRevoked(now)), read.tamperQueue)
        assertNull(read.squad?.answer)
        assertEquals(week, read.squad?.celebratedWeek)
        // In doubt no consent.
        assertEquals(PartnerKindConsent(), read.partnerConsent)
        assertEquals("because", read.journal.whyNote)
    }

    // Erasing

    @Test
    fun `erasing the journal leaves the rest, and no copies`() = runBlocking {
        path.writeText("damaged, with private notes")
        val store = store()
        store.update { full() }
        assertEquals(1, copies().size)
        assertTrue(store.eraseJournal())
        assertTrue(copies().isEmpty())
        val expected = full().let { it.copy(journal = PrivateJournal(), squad = it.squad?.withoutAnswer()) }
        assertEquals(expected, (store().load() as StoredState.Ready).snapshot)
        val text = path.readText()
        listOf("because", "typed text", "half a", "rough").forEach { assertFalse(it, text.contains(it)) }
        assertEquals(setOf(week), store.snapshot?.squad?.answeredWeeks)
    }

    @Test
    fun `signing out leaves the modules, the journal and the device id`() {
        val before = full()
        val after = before.withoutAccount()
        assertEquals(before.modules, after.modules)
        assertEquals(before.runtimes, after.runtimes)
        assertEquals(before.journal, after.journal)
        assertEquals(before.deviceId, after.deviceId)
        assertEquals(UnlockRequestStatus.CANCELLED, after.unlockRequests[ModuleSlot.SOCIAL]?.status)
        assertEquals(UnlockRequestStatus.CANCELLED, after.unlockHistory.single().status)
        assertNull(after.pushMarker)
        assertNull(after.squad)
        assertTrue(after.tamperQueue.isEmpty() && after.tamperTried.isEmpty() && after.weakeningRequests.isEmpty())
        assertEquals(PartnerKindConsent(), after.partnerConsent)
        val approved = DeviceSnapshot(
            unlockRequests = mapOf(ModuleSlot.SOCIAL to request(UnlockRequestStatus.APPROVED)),
        )
        assertEquals(approved, approved.withoutAccount())
    }

    // Squad

    private fun overview(checkedIn: Boolean?, phase: SquadPhase = SquadPhase.ACTIVE) = SquadOverview(
        phase, SquadRole.OWNER, 3, 1, 1, null, null,
        listOf(SquadMemberSummary(Fixture.me, "Sam", SquadRole.OWNER, true, checkedIn, null, null, false)),
    )

    @Test
    fun `the squad overview corrects what this phone remembers`() {
        val mine = SquadLocalState(SquadLocalState.WeeklyAnswer(week, SquadCheckInAnswer.GOOD))
        assertEquals(mine.copy(isActive = true, serverAnsweredWeek = week), mine.updated(overview(true), now))
        assertEquals(SquadLocalState(isActive = true), mine.updated(overview(false), now))
        assertEquals(mine.copy(isActive = true), mine.updated(overview(false), now, keepsAnswer = true))
        assertEquals(mine, mine.copy(isActive = true).updated(overview(null, SquadPhase.FORMING), now))
        val earlier = SquadLocalState(SquadLocalState.WeeklyAnswer(week.adding(-7), SquadCheckInAnswer.GOOD))
        assertEquals(earlier.copy(isActive = true), earlier.updated(overview(false), now))
    }

    // The check-in's own file

    @Test
    fun `what a check-in needs is a file of counts`() = runBlocking {
        val file = folder.root.toPath().resolve("checkin.json")
        val store = HeartbeatContextStore(file)
        assertNull(store.load())
        assertNull(HeartbeatContext.of(DeviceSnapshot(), hasPartner = true))
        val context = HeartbeatContext.of(full(), hasPartner = true)!!
        assertTrue(store.save(context))
        assertEquals(context, store.load())
        assertEquals(2, context.nudgeOn + context.commitOn + context.lockdownOn)
        listOf("Mine", "example.org", "social", "because").forEach { assertFalse(it, file.readText().contains(it)) }
        file.writeText("damaged")
        assertNull(store.load())
        assertEquals(UUID.fromString(Fixture.friend.toString()), context.deviceId)
    }

    @Test
    fun `check-in files saved at the same time do not take each other's file away`() = runBlocking {
        val file = folder.root.toPath().resolve("checkin.json")
        val store = HeartbeatContextStore(file)
        repeat(50) { round ->
            val saved = List(8) { number ->
                async(Dispatchers.Default) { store.save(HeartbeatContext(Fixture.friend, true, round, number)) }
            }.awaitAll()
            assertTrue("round $round", saved.all { it })
            assertEquals(round, store.load()?.nudgeOn)
        }
    }

    @Test
    fun `a change of the check-in file starts from the newest one`() = runBlocking {
        val store = HeartbeatContextStore(folder.root.toPath().resolve("checkin.json"))
        assertFalse("nothing to change", store.update { it.copy(nudgeOn = 1) })
        store.save(HeartbeatContext(Fixture.friend, hasPartner = false))
        assertTrue(store.update { it.copy(nudgeOn = 1) })
        assertEquals(HeartbeatContext(Fixture.friend, hasPartner = false, nudgeOn = 1), store.load())
    }
}
