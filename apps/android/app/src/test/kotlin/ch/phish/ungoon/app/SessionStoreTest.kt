package ch.phish.ungoon.app

import ch.phish.ungoon.data.net.Session
import ch.phish.ungoon.data.net.SessionLoad
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.security.KeyStoreException
import java.security.UnrecoverableKeyException
import java.time.Instant
import java.util.UUID
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

/** With a key in memory. That the key store of a phone gives out such a key is seen on the emulator only. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = android.app.Application::class)
class SessionStoreTest {
    @get:Rule val folder = TemporaryFolder()

    private class MemoryKey : SessionKey {
        var key: SecretKey? = null
        var isBroken = false
        var isUnusable = false

        override fun find(): SecretKey? = when {
            isBroken -> throw KeyStoreException("later")
            isUnusable -> throw UnrecoverableKeyException("for good")
            else -> key
        }

        override fun forget() {
            key = null
            isUnusable = false
        }

        override fun findOrMake(): SecretKey =
            find() ?: KeyGenerator.getInstance("AES").apply { init(256) }.generateKey().also { key = it }
    }

    private val key = MemoryKey()
    private val file by lazy { File(folder.root, "private/session.bin") }
    private val store by lazy { EncryptedSessionStore(file, key) }
    private val session = Session("access-secret", "refresh-secret", UUID.randomUUID(), Instant.EPOCH, 3_600)

    @Test fun whatWasSavedComesBackAndIsNotReadableOnTheDisk() = runTest {
        assertEquals(SessionLoad.Missing, store.load())
        assertTrue(store.save(session))
        assertEquals(session.toStoredText(), (store.load() as SessionLoad.Loaded).session.toStoredText())
        val text = file.readBytes().toString(Charsets.ISO_8859_1)
        listOf("secret", "access", "Token").forEach { assertFalse(it, it in text) }
    }

    @Test fun eachSaveIsEncryptedAnew() = runTest {
        store.save(session)
        val first = file.readBytes()
        store.save(session)
        assertFalse(first.contentEquals(file.readBytes()))
    }

    @Test fun aLostKeyOrADamagedFileMeansSignedOut() = runTest {
        store.save(session)
        val old = key.key
        key.key = null
        assertEquals(SessionLoad.Missing, store.load())
        key.key = old
        val bytes = file.readBytes()
        file.writeBytes(bytes.also { it[20] = (it[20] + 1).toByte() })
        assertEquals(SessionLoad.Missing, store.load())
        file.writeBytes(ByteArray(3))
        assertEquals(SessionLoad.Missing, store.load())
    }

    @Test fun aKeyStoreThatDoesNotAnswerIsNotSignedOut() = runTest {
        store.save(session)
        key.isBroken = true
        assertEquals(SessionLoad.Unreadable, store.load())
        assertFalse(store.save(session))
        key.isBroken = false
        assertEquals(session.toStoredText(), (store.load() as SessionLoad.Loaded).session.toStoredText())
    }

    @Test fun clearingRemovesTheFile() = runTest {
        store.save(session)
        assertTrue(store.clear())
        assertFalse(file.exists())
        assertEquals(SessionLoad.Missing, store.load())
        assertTrue(store.clear())
    }

    @Test fun aNewSignInReplacesAKeyThatCanNeverBeReadAgain() = runTest {
        store.save(session)
        key.isUnusable = true
        assertEquals(SessionLoad.Unreadable, store.load())
        assertTrue(store.save(session))
        assertEquals(session.toStoredText(), (store.load() as SessionLoad.Loaded).session.toStoredText())
    }
}
