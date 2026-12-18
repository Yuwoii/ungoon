package ch.phish.ungoon.app

import android.content.Context
import android.os.SystemClock
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import ch.phish.ungoon.core.rules.ClockReading
import ch.phish.ungoon.core.rules.DeviceClock
import ch.phish.ungoon.data.net.Session
import ch.phish.ungoon.data.net.SessionLoad
import ch.phish.ungoon.data.net.SessionStore
import ch.phish.ungoon.state.WhyMediaFiles
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.InvalidKeyException
import java.security.KeyStore
import java.security.UnrecoverableKeyException
import java.time.Duration
import java.time.Instant
import java.util.UUID
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** SC-6: the same three readings as the engine's, because both compare their times with the same anchor. */
class AndroidClock(context: Context) : DeviceClock {
    /** Cannot change while we live. */
    private val bootId: String? by lazy {
        Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, -1).takeIf { it >= 0 }?.toString()
    }

    override fun read() = ClockReading(
        wall = Instant.ofEpochMilli(System.currentTimeMillis()),
        uptime = Duration.ofMillis(SystemClock.elapsedRealtime()),
        bootId = bootId,
    )
}

/**
 * Where everything of ours lies: a folder Android never backs up and never moves to another phone. The manifest and
 * `data_extraction_rules.xml` say the same once more.
 */
class PrivateFolder(context: Context) {
    private val root: File = context.noBackupFilesDir
    val state = File(root, "state/device-state.json")
    val checkIn = File(root, "state/check-in.json")
    val session = File(root, "session.bin")
    val whyMedia = File(root, "why-media")
}

/** The key of the stored sign-in. It never leaves the phone's key store. */
interface SessionKey {
    /** Null: there is none (any more). */
    fun find(): SecretKey?
    fun findOrMake(): SecretKey

    /** The next [findOrMake] makes a new one. What was encrypted with the old one is lost. */
    fun forget()
}

class KeystoreSessionKey : SessionKey {
    private val store by lazy { KeyStore.getInstance(STORE).apply { load(null) } }

    override fun find(): SecretKey? = store.getKey(ALIAS, null) as? SecretKey

    override fun findOrMake(): SecretKey = find() ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE).run {
        init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        generateKey()
    }

    override fun forget() = store.deleteEntry(ALIAS)

    private companion object {
        const val STORE = "AndroidKeyStore"
        const val ALIAS = "session"
    }
}

/**
 * The sign-in on the disk: 12 bytes nonce, then AES-256-GCM. Nothing here may log or rethrow: a message could repeat a
 * token.
 *
 * A key that is gone or a file that fails its check can never be read again: that counts as "none", or the person could
 * neither use the account nor sign in. A key store or disk that does not answer **now** is [SessionLoad.Unreadable].
 */
class EncryptedSessionStore(
    path: File,
    private val key: SessionKey,
    private val io: CoroutineDispatcher = Dispatchers.IO,
) : SessionStore {
    private val file = AtomicFile(path)
    private val folder = path.parentFile
    private val turn = Mutex()

    override suspend fun load(): SessionLoad = guarded(SessionLoad.Unreadable) {
        val bytes = try {
            file.readFully()
        } catch (_: FileNotFoundException) {
            return@guarded if (file.baseFile.exists()) SessionLoad.Unreadable else SessionLoad.Missing
        }
        if (bytes.size <= NONCE) return@guarded SessionLoad.Missing
        val secret = key.find() ?: return@guarded SessionLoad.Missing
        val text = try {
            Cipher.getInstance(CIPHER).run {
                init(Cipher.DECRYPT_MODE, secret, GCMParameterSpec(TAG_BITS, bytes, 0, NONCE))
                doFinal(bytes, NONCE, bytes.size - NONCE).decodeToString()
            }
        } catch (_: AEADBadTagException) {
            return@guarded SessionLoad.Missing
        }
        Session.fromStoredText(text)?.let(SessionLoad::Loaded) ?: SessionLoad.Missing
    }

    override suspend fun save(session: Session): Boolean = guarded(false) {
        val cipher = try {
            encrypting()
        } catch (_: UnrecoverableKeyException) {
            withNewKey()
        } catch (_: InvalidKeyException) {
            withNewKey()
        }
        val bytes = cipher.iv + cipher.doFinal(session.toStoredText().encodeToByteArray())
        folder?.mkdirs()
        val out = file.startWrite()
        try {
            out.write(bytes)
            file.finishWrite(out)
            true
        } catch (_: IOException) {
            file.failWrite(out)
            false
        }
    }

    override suspend fun clear(): Boolean = guarded(false) {
        file.delete()
        !file.baseFile.exists()
    }

    private fun encrypting(): Cipher =
        Cipher.getInstance(CIPHER).apply { init(Cipher.ENCRYPT_MODE, key.findOrMake()) }

    /** The key is there but unusable. The session being saved replaces the only thing it protects, so nothing is lost. */
    private fun withNewKey(): Cipher {
        key.forget()
        return encrypting()
    }

    private suspend fun <T> guarded(otherwise: T, work: () -> T): T = withContext(io) {
        turn.withLock {
            try {
                work()
            } catch (_: IOException) {
                otherwise
            } catch (_: GeneralSecurityException) {
                otherwise
            } catch (_: RuntimeException) {
                // Some phones' key stores throw IllegalState or their own runtime exceptions.
                otherwise
            }
        }
    }

    private companion object {
        const val CIPHER = "AES/GCM/NoPadding"
        const val NONCE = 12
        const val TAG_BITS = 128
    }
}

/** SO-3: one or more files per item, named `<id>.<something>`. The import belongs to the help feature. */
class WhyMediaFolder(val folder: File) : WhyMediaFiles {
    override suspend fun ids(): Set<UUID> = withContext(Dispatchers.IO) { files().mapNotNull { it.mediaId }.toSet() }

    override suspend fun delete(ids: Set<UUID>) = withContext(Dispatchers.IO) {
        files().filter { it.mediaId in ids }.forEach { it.delete() }
    }

    private fun files(): List<File> = folder.listFiles()?.toList().orEmpty()

    private val File.mediaId: UUID?
        get() = try {
            UUID.fromString(name.substringBefore('.'))
        } catch (_: IllegalArgumentException) {
            null
        }
}
