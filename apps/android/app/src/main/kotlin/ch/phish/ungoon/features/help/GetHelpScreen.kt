package ch.phish.ungoon.features.help

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.features.modules.PickApps
import ch.phish.ungoon.features.modules.ModuleDetail
import ch.phish.ungoon.features.partner.PartnerHub
import ch.phish.ungoon.features.unlock.AskPartner
import ch.phish.ungoon.features.unlock.PauseToOpen
import ch.phish.ungoon.features.unlock.ReasonToOpen
import ch.phish.ungoon.features.unlock.UnlockStatus
import ch.phish.ungoon.state.HardMomentResult
import ch.phish.ungoon.state.OpenResult
import ch.phish.ungoon.state.sendHardMoment
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import kotlinx.coroutines.async
import kotlinx.coroutines.launch

/**
 * X1 · Get help, the one help screen (SO-1 … SO-5), and X5 in place after "Message {partner}". Works offline and
 * signed out; only the message needs the network. Where it was opened from, the lines tapped and the answers never
 * leave the phone (PR-2).
 */
@Composable
internal fun GetHelpScreen(context: FeatureContext, route: GetHelp) {
    PrivateScreen()
    val core = context.core
    val nav = context.nav
    val people by core.people.collectAsStateWithLifecycle()
    val stored by core.stored.collectAsStateWithLifecycle()
    val slot = route.slot
    val now = rememberTick(core, everyMillis = 5_000)
    val card = remember(now, people, stored) { HelpCard.of(core, slot, route.isGate) }
    var message by rememberSaveable(stateSaver = HardMomentSaver) { mutableStateOf<HardMomentResult?>(null) }
    var isSending by remember { mutableStateOf(false) }
    var isOpening by remember { mutableStateOf(false) }
    var openError by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val android = context()
    val module = core.module(slot)
    val name = moduleName(module)
    val couldNotOpen = stringResource(R.string.common_couldnt_open_try_again, name)

    // A guide still running, or its question still open, comes back first when help is opened without a block.
    var hasLookedForGuide by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        if (hasLookedForGuide) return@LaunchedEffect
        hasLookedForGuide = true
        if (card == null && (core.journal.urgeTimer() != null || core.journal.isUrgeOutcomePending)) nav.navigate(UrgeGuide)
    }
    BackHandler(message != null) { message = null }

    val leave = LeaveAction(stringResource(R.string.help_close_get_help), isClose = true) { nav.closeHelp() }
    LoggoutScreen(stringResource(R.string.common_get_help), help = null, leave = leave) {
        val result = message
        if (result != null) {
            MessageResult(result, people.partnerName, ownName(people.account?.displayName), onBack = { message = null }, onClose = nav::closeHelp)
            return@LoggoutScreen
        }
        Text(stringResource(R.string.help_a_strong_urge_feels_urgent_but_it), color = LoggoutTheme.colors.textSecondary)
        if (card != null) {
            val actions = object : HelpCardActions {
                override fun pause() = nav.navigate(PauseToOpen(card.slot))
                override fun startWait() = nav.navigate(ReasonToOpen(card.slot))
                override fun askPartner() {
                    val shield = card as? HelpCard.Shield
                    nav.navigate(if (shield?.hasRequestOut == true) UnlockStatus(card.slot.code) else AskPartner(card.slot.code))
                }
                override fun lowerLevel() = nav.navigate(ModuleDetail(card.slot.code))
                override fun backToGate() = nav.leave()
                override fun askFromGate() {
                    // Only the slot travels (PR-1); the screen under Get help is M7 when route.isGate.
                    if (route.isGate) nav.previousBackStackEntry?.savedStateHandle?.set(GetHelp.GATE_ASK, card.slot.code)
                    nav.closeHelp()
                }
                override fun repick() {
                    // X1-Shield-Generic: straight to M3 for this module, with Home under it (Back = Home).
                    nav.navigate(Home) { popUpTo(0) }
                    nav.navigate(PickApps(card.slot))
                }
                override fun openToo() {
                    val app = core.presenter.recentlyBlocked(core.device.now()) ?: return
                    if (isOpening) return
                    isOpening = true
                    openError = null
                    // In the long-lived scope: a lift half done must not be cut off by leaving the screen.
                    val work = core.services.scope.async { core.opens.openToo(card.slot, app.pkg) }
                    scope.launch {
                        val opened = work.await()
                        isOpening = false
                        if (opened is OpenResult.Opened) android.launch(core.opens.launch(app.pkg)) else openError = couldNotOpen
                    }
                }
            }
            HelpCardView(card, name, people.partnerName, actions, isOpening = isOpening, error = openError)
        }
        UrgeBlock { nav.navigate(UrgeGuide) }
        // One thumbnail: the module's own items first, else the general why's (X1 block 2). Nothing plays here.
        val media = core.journal.whyMedia(preferring = slot)
        val shown = media.firstOrNull()?.let { WhyThumb(it, 1, media.size, whyMediaFolder(core, android)) }
        WhyBlock(whyPreview(core, slot), shown, onOpen = { nav.navigate(MyWhy) }, onThumb = { nav.navigate(WhyViewer(it.id.toString())) })
        BlockHeader(stringResource(R.string.help_reach_someone))
        val partner = people.partnerName
        if (partner != null) {
            SecondaryButton(
                stringResource(R.string.common_message_x, partner),
                onClick = {
                    isSending = true
                    val work = core.services.scope.async { core.services.sendHardMoment() }
                    scope.launch {
                        message = work.await()
                        isSending = false
                    }
                },
                enabled = !isSending,
            )
            Text(
                stringResource(R.string.help_gets_is_having_a_hard_moment_nothing, partner, ownName(people.account?.displayName)),
                color = LoggoutTheme.colors.textSecondary,
                style = LoggoutType.footnote,
            )
        } else {
            LinkRow(stringResource(R.string.common_add_a_partner)) { nav.navigate(PartnerHub) { popUpTo<Home>() } }
        }
        HelplinesBlock(slot?.kind)
    }
}

@Composable
private fun ownName(name: String?) = name?.takeIf { it.isNotBlank() } ?: stringResource(R.string.common_you)

/** Block 1. */
@Composable
private fun UrgeBlock(onStart: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
        PrimaryButton(stringResource(R.string.help_get_through_the_urge_10_min), onStart)
        Text(
            stringResource(R.string.help_breathe_along_while_the_urge_rises_and),
            color = LoggoutTheme.colors.textSecondary,
            style = LoggoutType.subhead,
        )
    }
}

/** The one picture block 2 shows, and where it stands in its why (for TalkBack). */
internal class WhyThumb(val ref: ch.phish.ungoon.core.notes.WhyMediaRef, val position: Int, val count: Int, val folder: java.io.File)

/** Block 2: the first line of the why and one thumbnail, which opens the viewer on it. */
@Composable
private fun WhyBlock(preview: String?, thumb: WhyThumb?, onOpen: () -> Unit, onThumb: (ch.phish.ungoon.core.notes.WhyMediaRef) -> Unit) {
    BlockHeader(stringResource(R.string.help_remember_why))
    if (thumb != null) {
        val spoken = spokenItem(thumb.ref, thumb.position, thumb.count)
        MediaPicture(
            thumb.folder, thumb.ref, 72.dp,
            Modifier.clickable(role = Role.Button) { onThumb(thumb.ref) }.semantics { contentDescription = spoken },
        )
    }
    val hint = stringResource(R.string.help_opens_your_why_never_uploaded)
    if (preview != null) {
        LinkRow(stringResource(R.string.common_x, preview), italic = true, hint = hint, onClick = onOpen)
    } else {
        LinkRow(stringResource(R.string.help_write_your_why), hint = hint, onClick = onOpen)
    }
}

/** The why of the module help is about, else the general one; its first line that is not empty. */
internal fun whyPreview(core: ch.phish.ungoon.state.AppCore, slot: ModuleSlot?): String? {
    val journal = core.journal.now
    return listOfNotNull(slot?.let { journal.moduleWhy[it] }, journal.whyNote).firstNotNullOfOrNull { note ->
        note.lineSequence().map(String::trim).firstOrNull(String::isNotEmpty)
    }
}

@Composable
internal fun BlockHeader(text: String) = Text(
    text,
    Modifier.semantics { heading() },
    color = LoggoutTheme.colors.textSecondary,
    style = LoggoutType.footnote,
)

/** A row in body text with an arrow, like "Write your why" on the iPhone. */
@Composable
internal fun LinkRow(text: String, italic: Boolean = false, hint: String? = null, onClick: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = Spacing.touch)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) { if (hint != null) onClick(hint) { onClick(); true } },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text,
            Modifier.weight(1f),
            fontStyle = if (italic) FontStyle.Italic else null,
            maxLines = 3,
        )
        Icon(painterResource(R.drawable.ic_chevron), null, Modifier.size(22.dp), LoggoutTheme.colors.textSecondary)
    }
}
