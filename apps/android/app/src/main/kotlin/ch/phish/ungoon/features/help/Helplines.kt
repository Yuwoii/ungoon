package ch.phish.ungoon.features.help

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.core.help.Helpline
import ch.phish.ungoon.core.help.HelplineCatalog
import ch.phish.ungoon.core.help.HelplineChannel
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.CompactButton
import ch.phish.ungoon.ui.components.CompactButtonRow
import ch.phish.ungoon.ui.components.HelplineRow
import ch.phish.ungoon.ui.components.HelplineState
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.components.HelplineChannel as ChannelButton

/**
 * Opens a call, a mail or a site with the phone's own apps. Calls go to the dialer (no permission, the person presses
 * call). Never logged, never counted, nothing leaves the phone (PR-2). False = nothing could open it.
 */
internal fun interface LinkOpener {
    fun open(link: String): Boolean
}

internal fun Context.linkOpener() = LinkOpener { link ->
    val uri = Uri.parse(link)
    val action = when (uri.scheme) {
        "tel" -> Intent.ACTION_DIAL
        "mailto" -> Intent.ACTION_SENDTO
        else -> Intent.ACTION_VIEW
    }
    try {
        startActivity(Intent(action, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }
}

/** Why a tap did not open anything: shown at that line, or under the footer for 144 / 112. */
private data class Notice(val channel: HelplineChannel, val title: String, val message: String)

/**
 * Block 3 of X1 after the partner part: every line of the file in context order (Gambling → SOS Spielsucht first,
 * else 143), then the emergency footer, which shows even when the file is damaged.
 */
@Composable
internal fun HelplinesBlock(
    kind: ModuleKind?,
    modifier: Modifier = Modifier,
    catalog: HelplineCatalog = BundledHelplines.catalog,
    opener: LinkOpener = LocalContext.current.linkOpener(),
) {
    val res = LocalContext.current.resources
    val language = LocalConfiguration.current.locales[0]?.language
    val words = remember(res, language) { HelplineWords(res, language) }
    var notice by remember { mutableStateOf<Notice?>(null) }
    val lines = catalog.ordered(kind)

    fun tap(channel: HelplineChannel, line: Helpline?) {
        notice = null
        if (channel.link?.let(opener::open) == true) return
        notice = if (channel.kind == HelplineChannel.Kind.PHONE) {
            val number = channel.phoneDisplay.orEmpty()
            val isFreeMain = line != null && line.free && line.first(HelplineChannel.Kind.PHONE) == channel
            val message = if (isFreeMain) R.string.help_dial_from_a_phone_the_call_is else R.string.help_dial_from_a_phone
            Notice(channel, res.getString(R.string.help_this_device_cant_place_calls), res.getString(message, number))
        } else {
            Notice(
                channel, res.getString(R.string.help_the_website_didnt_open),
                res.getString(R.string.help_type_into_your_browser, channel.displayHost.orEmpty()),
            )
        }
    }

    Column(modifier, Arrangement.spacedBy(Spacing.l)) {
        if (catalog.file == null) {
            StatusBanner(
                BannerKind.Error, stringResource(R.string.help_helplines_couldnt_load),
                message = stringResource(R.string.help_updating_the_app_usually_fixes_this),
            )
        }
        for (line in lines) {
            val buttons = words.buttons(line).map { button ->
                ChannelButton(button.label, button.spoken, if (button.channel.kind == HelplineChannel.Kind.PHONE) R.drawable.ic_call else null) {
                    tap(button.channel, line)
                }
            }
            val state = HelplineState(
                words.title(line), words.spokenTitle(line), words.audience(line), words.purpose(line), words.hours(line),
                words.spokenHours(line), buttons,
            )
            HelplineRow(state) {
                notice?.takeIf { it.channel in line.channels }?.let {
                    StatusBanner(BannerKind.Warning, it.title, message = it.message)
                }
            }
        }
        EmergencyFooter(catalog.emergency, words, onTap = { tap(it, null) })
        notice?.takeIf { shown -> catalog.emergency.contains(shown.channel) }?.let {
            StatusBanner(BannerKind.Warning, it.title, message = it.message)
        }
    }
}

@Composable
private fun EmergencyFooter(channels: List<HelplineChannel>, words: HelplineWords, onTap: (HelplineChannel) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
        Text(
            stringResource(R.string.help_isnt_a_crisis_service_in_danger_right, stringResource(R.string.app_name)),
            color = LoggoutTheme.colors.textSecondary,
            style = LoggoutType.subhead,
        )
        CompactButtonRow {
            for (channel in channels) {
                val button = words.emergency(channel)
                CompactButton(button.label, { onTap(channel) }, spoken = button.spoken, urgent = true, icon = R.drawable.ic_call)
            }
        }
    }
}
