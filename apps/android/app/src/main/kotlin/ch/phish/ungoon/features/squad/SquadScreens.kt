package ch.phish.ungoon.features.squad

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.PersistableBundle
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.data.squad.SquadMemberSummary
import ch.phish.ungoon.data.squad.SquadOverview
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.partner.SignIn
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.LoggoutSheet
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Duration

// Each destination: reads the app state, hands it to its screen, and starts the work in the app's scope, so an answer
// of the server is not lost when the screen closes first (AppCore).

private fun AppCore.run(work: suspend () -> Unit) {
    services.scope.launch { work() }
}

@Composable
internal fun SquadHomeRoute(context: FeatureContext) {
    val core = context.core
    val session = remember(core) { SquadSession.of(core) }
    val state by core.squads.state.collectAsStateWithLifecycle()
    val stored by core.stored.collectAsStateWithLifecycle()
    var isRefreshing by remember { mutableStateOf(false) }
    var member by remember { mutableStateOf<SquadMemberSummary?>(null) }
    val refresh = {
        if (!isRefreshing) {
            isRefreshing = true
            core.run {
                try {
                    core.squads.refresh()
                } finally {
                    isRefreshing = false
                }
            }
        }
    }
    LaunchedEffect(Unit) { refresh() }
    LaunchedEffect(state.isIn) { if (state.isIn == false) session.forget() }

    val local = (stored as? StoredState.Ready)?.snapshot?.squad
    val zone = core.device.calendar().zone
    val overview = state.overview
    val view = SquadHomeView(
        homePhase(state, isRefreshing),
        answered = hasAnsweredThisWeek(overview, local, core.device.now(), zone),
        weekComplete = overview?.let { weekCompleteToShow(it, local?.celebratedWeek) },
        isRefreshing = isRefreshing,
    )
    val nav = context.nav
    SquadHomeContent(
        view,
        SquadFrame.of(context),
        SquadHomeActions(
            refresh = refresh,
            start = { nav.navigate(StartSquad) },
            join = { nav.navigate(JoinSquad) },
            invite = { nav.navigate(InviteToSquad) },
            checkIn = { nav.navigate(WeeklyCheckIn) },
            settings = { nav.navigate(SquadSettings) },
            member = { if (!it.isMe) member = it },
            removalSeen = core.squads::removalSeen,
            weekCompleteSeen = { week -> core.run { core.squads.celebrated(week) } },
        ),
    )
    member?.let { MemberSheetRoute(core, session, it, overview) { member = null } }
}

@Composable
private fun MemberSheetRoute(
    core: AppCore,
    session: SquadSession,
    member: SquadMemberSummary,
    overview: SquadOverview?,
    onClose: () -> Unit,
) {
    val flow = remember(member.id) { MemberFlow(core, session, member, overview) }
    // A sheet of several steps: no question of the app comes over it.
    DisposableEffect(flow) {
        core.presenter.hold(flow)
        onDispose { core.presenter.release(flow) }
    }
    LaunchedEffect(flow.phase) { if (flow.phase == MemberFlow.Phase.Closed) onClose() }
    val android = LocalContext.current
    val subject = stringResource(SquadReport.SUBJECT)
    LoggoutSheet(memberSheetTitle(flow), stringResource(R.string.common_close), onClose) {
        MemberSheetBody(
            flow,
            core.device.calendar().zone,
            MemberActions(
                cheer = { core.run { flow.cheer() } },
                report = {
                    if (!SquadReport.open(android, subject, member.id, overview?.me?.id)) flow.mailFailed()
                },
                confirmRemove = { core.run { flow.confirmRemove() } },
                confirmBlock = { core.run { flow.confirmBlock() } },
                leave = { core.run { flow.leave() } },
            ),
        )
    }
}

@Composable
internal fun StartSquadRoute(context: FeatureContext) {
    val core = context.core
    val people by core.people.collectAsStateWithLifecycle()
    val flow = rememberRetainedFlow { StartFlow(SquadSession.of(core)) }
    LaunchedEffect(flow.phase) { if (flow.phase == StartFlow.Phase.Done) context.nav.popBackStack() }
    StartSquadContent(
        flow,
        people.isSignedIn,
        core.device.calendar().zone,
        SquadFrame.of(context),
        onStart = { core.run { flow.start() } },
        onSignIn = { context.nav.navigate(SignIn) },
    )
}

@Composable
internal fun JoinSquadRoute(context: FeatureContext) {
    // A code is private: no screenshot, nothing in the list of recent apps.
    PrivateScreen()
    val core = context.core
    val people by core.people.collectAsStateWithLifecycle()
    val flow = rememberRetainedFlow { JoinFlow(core, SquadSession.of(core)) }
    val android = LocalContext.current
    LaunchedEffect(flow.phase) { if (flow.phase == JoinFlow.Phase.Done) context.nav.popBackStack() }
    JoinSquadContent(
        flow,
        people.isSignedIn,
        core.device.calendar().zone,
        SquadFrame.of(context),
        JoinActions(
            onContinue = { core.run { flow.continueTapped() } },
            onPaste = { android.pastedText()?.let(flow::input) },
            onJoin = { core.run { flow.join() } },
            onSignIn = { context.nav.navigate(SignIn) },
        ),
    )
}

@Composable
internal fun InviteRoute(context: FeatureContext) {
    PrivateScreen()
    val core = context.core
    val session = remember(core) { SquadSession.of(core) }
    val flow = rememberRetainedFlow { InviteFlow(core, session) }
    val android = LocalContext.current
    val people by core.people.collectAsStateWithLifecycle()
    val app = stringResource(R.string.app_name)
    val name = people.account?.displayName.orEmpty()
    // Only the code and my display name (K3); the link waits until the domain is decided.
    val shareText = (flow.phase as? InviteFlow.Phase.Ready)?.let {
        stringResource(R.string.squad_join_my_squad_code_valid_24_h, app, it.invite.displayCode, name)
    }
    LaunchedEffect(Unit) { core.run { flow.appear() } }
    LaunchedEffect(flow.phase) {
        val ready = flow.phase as? InviteFlow.Phase.Ready ?: return@LaunchedEffect
        delay(Duration.between(session.now, ready.invite.expiresAt).toMillis().coerceAtLeast(0))
        flow.checkExpiry()
    }
    InviteContent(
        flow,
        core.device.calendar().zone,
        SquadFrame.of(context),
        InviteActions(
            copy = { invite ->
                android.copySensitive(invite.displayCode)
                flow.didCopy = true
            },
            share = { shareText?.let(android::share) },
            newCode = { core.run { flow.create() } },
        ),
    )
}

@Composable
internal fun CheckInRoute(context: FeatureContext) {
    val core = context.core
    val session = remember(core) { SquadSession.of(core) }
    val state by core.squads.state.collectAsStateWithLifecycle()
    val sharing by session.sharing.collectAsStateWithLifecycle()
    // Closed for good with the offer still unanswered ("Not now", close, back): it counts as shown then, not before.
    val flow = rememberRetainedFlow<CheckInFlow>({ closed -> core.run { closed.offerSeen() } }) {
        CheckInFlow(core, session)
    }
    var isRetrying by remember { mutableStateOf(false) }
    val nav = context.nav
    LaunchedEffect(Unit) {
        // From a reminder or a push, K1 may not have read the squad in this process yet.
        core.run {
            if (core.squads.state.value.overview == null) core.squads.refresh()
            flow.appear()
        }
    }
    LaunchedEffect(flow.phase) { if (flow.phase == CheckInFlow.Phase.Finished) nav.popBackStack() }
    CheckInContent(
        flow,
        sharing?.shareAnswer,
        checkInAccess(state),
        core.device.calendar().zone,
        SquadFrame.of(context),
        CheckInActions(
            save = { core.run { flow.save() } },
            acceptShare = { core.run { flow.acceptShare() } },
            openSquad = {
                if (!nav.popBackStack<SquadHome>(inclusive = false)) {
                    nav.navigate(SquadHome) { popUpTo<WeeklyCheckIn> { inclusive = true } }
                }
            },
            retry = {
                if (!isRetrying) {
                    isRetrying = true
                    core.run {
                        try {
                            core.squads.refresh()
                        } finally {
                            isRetrying = false
                        }
                    }
                }
            },
        ),
        isRetrying,
    )
}

@Composable
internal fun SquadSettingsRoute(context: FeatureContext) {
    val core = context.core
    val session = remember(core) { SquadSession.of(core) }
    val state by core.squads.state.collectAsStateWithLifecycle()
    val sharing by session.sharing.collectAsStateWithLifecycle()
    val flow = rememberRetainedFlow { SettingsFlow(session) }
    val android = LocalContext.current
    // The same subject as K5 and iOS (SquadReport.mailURL default), so support sees one kind of mail.
    val subject = stringResource(SquadReport.SUBJECT)
    LaunchedEffect(Unit) { core.run { flow.appear() } }
    LaunchedEffect(flow.phase) { if (flow.phase == SettingsFlow.Phase.Left) context.nav.popBackStack() }
    SquadSettingsContent(
        flow,
        sharing,
        state.overview,
        core.device.calendar().zone,
        SquadFrame.of(context),
        SettingsActions(
            setStreak = { on -> core.run { flow.setStreak(on) } },
            setAnswer = { on -> core.run { flow.setAnswer(on) } },
            report = { flow.mailFailed = !SquadReport.open(android, subject, null, state.overview?.me?.id) },
            leave = { core.run { flow.leave() } },
        ),
    )
}

// The system's clipboard and share sheet.

/** Read only on the tap of "Paste" (ON-8). */
private fun Context.pastedText(): String? {
    val clipboard = getSystemService(ClipboardManager::class.java) ?: return null
    return clipboard.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(this)?.toString()
}

/** Marked sensitive, so Android does not show the code in its clipboard preview. */
private fun Context.copySensitive(text: String) {
    val clip = ClipData.newPlainText(getString(R.string.common_invite_code), text)
    clip.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
    getSystemService(ClipboardManager::class.java)?.setPrimaryClip(clip)
}

private fun Context.share(text: String) {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
    startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}
