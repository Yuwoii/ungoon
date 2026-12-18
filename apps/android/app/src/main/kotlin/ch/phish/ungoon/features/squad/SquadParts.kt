package ch.phish.ungoon.features.squad

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import ch.phish.ungoon.R
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.ui.components.GetHelpAction
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import java.util.UUID

/** What a squad screen needs from outside: get help, and the way out. Tests pass `{}`. */
class SquadFrame(val onHelp: () -> Unit, val onLeave: () -> Unit) {
    companion object {
        fun of(context: FeatureContext) =
            SquadFrame({ context.nav.navigate(GetHelp()) }, { context.nav.popBackStack() })

        val preview = SquadFrame({}, {})
    }
}

@Composable
fun helpAction(frame: SquadFrame): GetHelpAction {
    val help = stringResource(R.string.common_get_help)
    return GetHelpAction(help, help, frame.onHelp)
}

/** An inner squad screen: back or close, "Get help" always there (wireframes 2.1), one scrolling column. */
@Composable
fun SquadScreen(
    title: String,
    frame: SquadFrame,
    isClose: Boolean = false,
    actions: @Composable RowScope.() -> Unit = {},
    content: @Composable ColumnScope.() -> Unit,
) {
    val leave = LeaveAction(
        stringResource(if (isClose) R.string.common_cancel else R.string.common_back),
        isClose,
        frame.onLeave,
    )
    LoggoutScreen(title, helpAction(frame), leave = leave, actions = actions, content = content)
}

/**
 * "What your squad sees" (the same allowlist as T7, SQ-5). TalkBack reads the list as one: "your name, …, 4 items".
 * [title] null drops the heading (K6, where the row above already says it).
 */
@Composable
fun SquadSharedList(title: String?, modifier: Modifier = Modifier) {
    val items = listOf(
        stringResource(R.string.squad_your_name),
        stringResource(R.string.squad_your_weekly_check_in),
        stringResource(R.string.squad_your_answer_if_you_share_it),
        stringResource(R.string.squad_one_streak_number_if_shared),
    )
    val spoken = (items + pluralStringResource(R.plurals.squad_n_items, items.size, items.size)).joinToString(", ")
    Column(modifier, Arrangement.spacedBy(Spacing.xs)) {
        if (title != null) Text(title, Modifier.semantics { heading() }, style = LoggoutType.headline)
        Column(
            Modifier.clearAndSetSemantics { contentDescription = spoken },
            Arrangement.spacedBy(Spacing.xxs),
        ) {
            items.forEach { Text("· $it") }
        }
        Text(stringResource(R.string.squad_never_apps_sites_or_which_vice), style = LoggoutType.headline)
    }
}

/** The honest lines before starting or joining: known to use the app, what a streak can show, sharing is on. */
@Composable
fun SquadHonestLines() {
    Text(stringResource(R.string.squad_everyone_in_your_squad_will_know_you, stringResource(R.string.app_name)))
    Text(stringResource(R.string.squad_your_streak_can_show_that_a_relapse))
    Text(stringResource(R.string.squad_your_streak_is_shared_unless_you_turn))
}

/**
 * Report (SQ-12, App Review 1.2): the mail app on this phone, to the published contact, with opaque ids only (never a
 * name, D7). Nothing goes to the backend. False: no mail app; then the screen shows the address.
 */
object SquadReport {
    /** The published support address of the iPhone app (`AppBrand.contactEmail`). */
    const val ADDRESS = "support@loggout.com"

    /** One subject for K5 and K6, as iOS (`SquadReport.mailURL` default "Squad report"), so support sees one kind. */
    val SUBJECT = R.string.squad_squad_report

    fun body(member: UUID?, reporter: UUID?): String =
        listOfNotNull(member?.let { "member: $it" }, reporter?.let { "reporter: $it" }).joinToString("\n")

    fun open(context: Context, subject: String, member: UUID?, reporter: UUID?): Boolean {
        val uri = Uri.parse("mailto:$ADDRESS?subject=${Uri.encode(subject)}&body=${Uri.encode(body(member, reporter))}")
        return try {
            context.startActivity(Intent(Intent.ACTION_SENDTO, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
