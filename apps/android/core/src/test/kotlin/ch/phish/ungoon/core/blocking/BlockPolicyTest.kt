package ch.phish.ungoon.core.blocking

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BlockPolicyTest {
    private val facts = SystemFacts(
        ownPackage = "ch.phish.ungoon.odd",
        home = setOf("maker.launcher", "second.launcher"),
        phone = setOf("maker.dialer"),
        settings = setOf("maker.settings", "maker.security"),
        installers = setOf("maker.installer"),
        inputMethods = setOf("some.keyboard"),
        signIn = setOf("maker.credentials"),
        clock = setOf("maker.clock"),
        accessibility = setOf("some.reader"),
    )

    @Test
    fun everyGroupIsSafe() {
        facts.all.flatten().forEach { assertTrue(it, BlockPolicy.isNeverBlocked(it, facts)) }
        assertTrue(BlockPolicy.isNeverBlocked("ch.phish.ungoon.odd", facts))
        assertFalse(BlockPolicy.isNeverBlocked("com.example.game", facts))
    }

    @Test
    fun theMostImportantOnesAreSafeEvenWhenEveryLookupFails() {
        val nothing = SystemFacts("ch.phish.ungoon", home = emptySet())
        val always = listOf(
            "ch.phish.ungoon", "ch.phish.ungoon.debug", "android", "com.android.systemui", "com.android.settings",
            "com.android.phone", "com.android.server.telecom", "com.android.emergency", "com.google.android.gms",
            "com.android.permissioncontroller", "com.google.android.packageinstaller",
        )
        always.forEach { assertTrue(it, BlockPolicy.isNeverBlocked(it, nothing)) }
        // Only our own builds, not everything below our name.
        assertFalse(BlockPolicy.isNeverBlocked("ch.phish.ungoon.spike.victim", nothing))
    }

    @Test
    fun aNewLauncherIsSafeAtOnceAndTheOldOneCanBeBlocked() {
        val changed = facts.copy(home = setOf("new.launcher"))
        assertTrue(BlockPolicy.isNeverBlocked("new.launcher", changed))
        assertFalse(BlockPolicy.isNeverBlocked("maker.launcher", changed))
    }

    /** Settings handles HOME as a stand-in; as a home screen it would hide what is beside it in split screen. */
    @Test
    fun settingsIsNoLauncherAlthoughItHandlesHome() {
        val all = facts.copy(home = facts.home + "com.android.settings" + "maker.settings")
        assertEquals(setOf("maker.launcher", "second.launcher"), all.launchers)
        assertTrue(BlockPolicy.isNeverBlocked("com.android.settings", all))
        assertEquals(setOf("com.android.settings"), facts.copy(home = setOf("com.android.settings")).launchers)
    }

    @Test
    fun callsAreKnownEvenWhenTheLookupFails() {
        assertTrue(BlockPolicy.isPhone("maker.dialer", facts))
        assertTrue(BlockPolicy.isPhone("com.android.incallui", facts.copy(phone = emptySet())))
        assertTrue(BlockPolicy.isPhone("com.samsung.android.incallui", facts))
        assertFalse(BlockPolicy.isPhone("maker.launcher", facts))
    }

    @Test
    fun failedLookupsKeepTheLastAnswer() {
        val failed = facts.copy(home = emptySet(), settings = emptySet(), phone = emptySet())
        assertEquals(facts, failed.orLastKnown(facts))
        assertEquals(failed, failed.orLastKnown(null))
        assertEquals(facts, facts.orLastKnown(failed))
    }

    @Test
    fun blockableLeavesThemOut() {
        assertEquals(setOf("com.example.game"), BlockPolicy.blockable(setOf("com.example.game", "maker.dialer"), facts))
        assertFalse("maker" in facts.toString())
    }
}
