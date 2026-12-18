package ch.phish.ungoon.state

import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.partner.FriendSummary
import ch.phish.ungoon.data.partner.MyPartner
import ch.phish.ungoon.data.partner.PartnerError
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

/** Who I am signed in as and who is connected with me. In memory only: nothing about other people is stored. */
data class People(
    val account: Account? = null,
    val partner: MyPartner = MyPartner.None,
    val friends: List<FriendSummary> = emptyList(),
    /**
     * False before the first answer and after a failed one. Then [hasPartner] = false means "not known", **not** "no
     * partner": never cancel, clear or report anything because of it.
     */
    val isKnown: Boolean = false,
    /** Why the last read failed. What is shown is from before. */
    val syncError: PartnerError? = null,
) {
    val isSignedIn: Boolean get() = account != null
    val hasPartner: Boolean get() = partner is MyPartner.Paired
    val partnerName: String? get() = (partner as? MyPartner.Paired)?.displayName

    /** For the block screen: null = not known. */
    val isPaired: Boolean? get() = if (hasPartner) true else if (isKnown) false else null

    override fun toString(): String = "People(signedIn=$isSignedIn, partner=$hasPartner, friends=${friends.size})"
}

/** Holds [People]; only the state layer changes it. */
class PeopleState {
    private val mutable = MutableStateFlow(People())
    val flow: StateFlow<People> = mutable.asStateFlow()
    val now: People get() = mutable.value

    internal fun update(change: (People) -> People) = mutable.update(change)
}
