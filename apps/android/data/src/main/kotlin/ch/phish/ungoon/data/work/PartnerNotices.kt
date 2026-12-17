package ch.phish.ungoon.data.work

import ch.phish.ungoon.core.rules.Outcome
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerNotice
import ch.phish.ungoon.data.partner.PartnerService
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import java.util.UUID

/** PA-5, M1-UnpairedCard. In memory only: nothing about a former partner is stored on the phone. */
class PartnerNotices(private val service: PartnerService) {
    data class State(
        val listed: List<PartnerNotice> = emptyList(),
        /** Closed here, on its way or confirmed: an older list must not bring the card back. */
        val dismissed: Set<UUID> = emptySet(),
        /** Why the last "Got it" did not arrive; the card is back. */
        val dismissError: PartnerError? = null,
        /** Changes when somebody else signs in. */
        internal val era: Int = 0,
    ) {
        /** One at a time, the newest first. */
        val card: PartnerNotice? get() = listed.firstOrNull { it.id !in dismissed }
    }

    private val mutableState = MutableStateFlow(State())
    val state: StateFlow<State> = mutableState.asStateFlow()

    /** Whenever Home opens or the app returns to the front. A failure keeps what is shown. */
    suspend fun load() {
        val era = state.value.era
        when (val answer = service.notices()) {
            is Outcome.Refused -> if (answer.error == PartnerError.NotSignedIn) forget()
            is Outcome.Success -> mutableState.update { now ->
                if (now.era != era) return@update now
                val ids = answer.value.map { it.id }.toSet()
                now.copy(
                    listed = answer.value.sortedWith(PartnerNotice.newestFirst),
                    dismissed = now.dismissed intersect ids,
                )
            }
        }
    }

    /** "Got it": gone at once, and back with the reason if the server did not hear it. */
    suspend fun dismiss(id: UUID) {
        val before = state.value
        if (id in before.dismissed) return
        mutableState.update { it.copy(dismissed = it.dismissed + id, dismissError = null) }
        val error = service.dismissNotice(id).errorOrNull
        mutableState.update { now ->
            when {
                now.era != before.era -> now
                // NotFound: the server deleted it already, which is the same.
                error == null || error == PartnerError.NotFound ->
                    now.copy(listed = now.listed.filterNot { it.id == id })
                else -> now.copy(dismissed = now.dismissed - id, dismissError = error)
            }
        }
    }

    /** Signed out. */
    fun forget() = mutableState.update { State(era = it.era + 1) }
}
