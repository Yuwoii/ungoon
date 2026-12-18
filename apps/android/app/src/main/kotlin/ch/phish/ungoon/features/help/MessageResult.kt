package ch.phish.ungoon.features.help

import androidx.compose.runtime.Composable
import androidx.compose.runtime.saveable.Saver
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.state.HardMomentResult
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import java.time.Duration
import java.time.Instant

/** The gap the server keeps between two messages (SO-4); only for the "you messaged at" time. */
private val messageGap: Duration = Duration.ofMinutes(10)

/**
 * Keeps X5 over a rotation: without it the person lands back on X1 with no answer and may send again (TooSoon then).
 * A word and, for TooSoon, the time; nothing about the person.
 */
internal val HardMomentSaver = Saver<HardMomentResult?, String>(
    save = { result ->
        when (result) {
            HardMomentResult.Sent -> "sent"
            HardMomentResult.Offline -> "offline"
            HardMomentResult.Failed -> "failed"
            is HardMomentResult.TooSoon -> "soon:${result.retryAt.toEpochMilli()}"
            null -> null
        }
    },
    restore = { word ->
        when {
            word == "sent" -> HardMomentResult.Sent
            word == "offline" -> HardMomentResult.Offline
            word == "failed" -> HardMomentResult.Failed
            word.startsWith("soon:") -> word.removePrefix("soon:").toLongOrNull()?.let { HardMomentResult.TooSoon(Instant.ofEpochMilli(it)) }
            else -> null
        }
    },
)

/**
 * X5. Offline means **not sent**: nothing is kept to go out later (map-ios conflict 8), so the screen never promises
 * that it will.
 */
@Composable
internal fun MessageResult(
    result: HardMomentResult,
    partner: String?,
    ownName: String,
    onBack: () -> Unit,
    onClose: () -> Unit,
) {
    val context = context()
    val name = partner ?: stringResource(R.string.common_your_partner)
    when (result) {
        HardMomentResult.Sent ->
            StatusBanner(BannerKind.Success, stringResource(R.string.help_got_is_having_a_hard_moment, name, ownName))
        HardMomentResult.Offline ->
            StatusBanner(BannerKind.Warning, stringResource(R.string.help_android_offline_not_sent))
        HardMomentResult.Failed ->
            StatusBanner(BannerKind.Error, stringResource(R.string.help_the_message_didnt_go_out_try_again))
        is HardMomentResult.TooSoon -> StatusBanner(
            BannerKind.Warning,
            stringResource(
                R.string.help_you_messaged_at_you_can_again_at, name,
                context.clock(result.retryAt - messageGap), context.clock(result.retryAt),
            ),
        )
    }
    PrimaryButton(stringResource(R.string.help_back_to_help), onBack)
    SecondaryButton(stringResource(R.string.common_close), onClose)
}
