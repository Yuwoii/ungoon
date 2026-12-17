package ch.phish.ungoon.data.net

import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull

/**
 * Where the backend is. Both values are handed in by the build; none is written down in this module.
 *
 * Plain HTTP is taken only for a test stack on the same computer, so a session can never cross a network unencrypted.
 */
class BackendConfig(baseUrl: String, internal val publishableKey: String) {
    internal val base: HttpUrl = requireNotNull(baseUrl.toHttpUrlOrNull()) { "not a backend address" }

    /** The local Supabase stack (also as the emulator sees it). Only there sign-in by email code exists. */
    val isLocalStack: Boolean = base.host in localHosts

    init {
        require(base.isHttps || isLocalStack) { "the backend needs HTTPS" }
        require(publishableKey.isNotBlank()) { "no publishable key" }
    }

    override fun toString(): String = "BackendConfig(isLocalStack=$isLocalStack)"

    private companion object {
        /** 10.0.2.2 is the Android emulator's fixed name for the computer it runs on. */
        val localHosts = setOf("localhost", "127.0.0.1", "::1", "10.0.2.2")
    }
}
