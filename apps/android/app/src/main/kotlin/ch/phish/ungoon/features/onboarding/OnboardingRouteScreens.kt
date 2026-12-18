package ch.phish.ungoon.features.onboarding

import android.Manifest
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.blocking.api.SettingsScreen
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.data.state.FirstRunIntent
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.features.modules.AddModule
import ch.phish.ungoon.features.modules.Home
import ch.phish.ungoon.state.NotificationPermission
import kotlinx.coroutines.launch

/** O1. "Continue" lands on Home with the add-module flow on top (Back = M1-Start); "Skip" on Home. */
@Composable
internal fun FirstRunRoute(context: FeatureContext) {
    var notSaved by remember { mutableStateOf(false) }
    FirstRunScreen(
        onExit = { exit ->
            if (exit == FirstRunExit.SUPPORTER) {
                context.nav.navigate(SupporterStart)
            } else {
                // In the process's scope: the stored end of the first run must not depend on this screen.
                context.core.services.scope.launch {
                    val intent = if (exit == FirstRunExit.CONTINUE) FirstRunIntent.CUT_BACK else FirstRunIntent.SKIPPED
                    notSaved = !context.core.lifecycle.finishOnboarding(intent)
                    if (notSaved) return@launch
                    context.nav.navigate(Home) { popUpTo(0) }
                    // The first module is chosen by the modules feature; nothing is asked before its kind is picked.
                    if (exit == FirstRunExit.CONTINUE) context.nav.navigate(AddModule)
                }
            }
        },
        notSaved = notSaved,
    )
}

/** FL-09b. Done = the first run is stored as "support"; the shell then shows Home (M1-Supporter). */
@Composable
internal fun SupporterRoute(context: FeatureContext) {
    // The typed invite code and the inviter's name are private words.
    PrivateScreen()
    val holder = viewModel { SupporterHolder(context.core) }
    val state by holder.supporter.state.collectAsStateWithLifecycle()
    val signIn by holder.signIn.state.collectAsStateWithLifecycle()
    val android = LocalContext.current
    val scope = context.core.services.scope
    val leave = { if (state.step == SupporterStep.SIGN_IN) holder.supporter.signInCancelled() else context.nav.popBackStack() }
    BackHandler { leave() }
    LaunchedEffect(signIn.step) {
        if (signIn.step == SignInStep.DONE && state.step == SupporterStep.SIGN_IN) holder.supporter.signedIn()
    }
    LaunchedEffect(state.step) {
        if (state.step == SupporterStep.DONE) context.nav.navigate(Home) { popUpTo(0) }
    }
    val actions = SupporterActions(
        type = holder.supporter::type,
        paste = { holder.supporter.paste(android.clipboardText()) },
        next = { scope.launch { holder.supporter.continueFromEntry() } },
        noCode = holder.supporter::noCode,
        haveCode = holder.supporter::haveCodeNow,
        accept = { scope.launch { holder.supporter.accept() } },
        decline = holder.supporter::decline,
        retryFinish = { scope.launch { holder.supporter.finish() } },
        backToHome = { scope.launch { holder.supporter.backToHome() } },
        leave = { leave() },
    )
    SupporterScreen(state, actions) {
        val google = GoogleNotSetUp
        SignInContent(
            signIn,
            SignInLook(isGoogleSetUp = google.isSetUp, showsEmailCode = holder.showsEmailCode),
            SignInActions(
                google = {
                    holder.signIn.googleStarted()
                    scope.launch {
                        val nonce = Nonce.make()
                        holder.signIn.google(google.idToken(android, nonce.hashed), nonce)
                    }
                },
                email = holder.signIn::typeEmail,
                sendCode = { scope.launch { holder.signIn.sendCode() } },
                code = holder.signIn::typeCode,
                signIn = { scope.launch { holder.signIn.signInWithCode() } },
                changeEmail = holder.signIn::changeEmail,
                name = holder.signIn::typeName,
                saveName = { scope.launch { holder.signIn.saveName() } },
            ),
        )
    }
}

/** Read only on the tap of "Paste". */
private fun Context.clipboardText(): String? =
    (getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager)?.primaryClip
        ?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(this)?.toString()

/** O2 / O3 for [slot]. Re-reads on every return from the settings; the answer goes back to the opener. */
@Composable
internal fun BlockingAccessRoute(context: FeatureContext, slot: ModuleSlot?) {
    val holder = viewModel { AccessHolder(context.core, createSavedStateHandle()) }
    val flow = holder.flow
    val phase by flow.phase.collectAsStateWithLifecycle()
    val notification by context.core.notifications.permission.collectAsStateWithLifecycle()
    val android = LocalContext.current
    val scope = rememberCoroutineScope()
    val blocking = context.core.services.blocking
    var notOpened by remember { mutableStateOf<AccessStep?>(null) }
    val mayBeRestricted by produceState(false) { value = blocking.mayBeRestrictedSetting() }
    val moduleName = slot?.let { stringResource(it.title) }

    fun answer(outcome: AccessOutcome) =
        context.nav.previousBackStackEntry?.savedStateHandle?.set(BLOCKING_ACCESS_RESULT, outcome.code)

    LaunchedEffect(Unit) { flow.start() }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        holder.reader.forget()
        scope.launch { flow.returned() }
    }
    val askNotifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        flow.leftForSettings()
        scope.launch { flow.returned() }
    }
    LaunchedEffect(phase) {
        when (val now = phase) {
            AccessPhase.Denied -> answer(AccessOutcome.DENIED)
            is AccessPhase.Done -> {
                answer(now.outcome)
                // Applies the plan and tells the server; it must finish even though this screen closes now.
                if (now.outcome == AccessOutcome.APPROVED) {
                    context.core.services.scope.launch { context.core.access.confirmPermissions() }
                }
                context.nav.popBackStack()
            }
            else -> Unit
        }
    }
    BackHandler { flow.leave() }

    fun open(step: AccessStep) {
        notOpened = null
        if (step == AccessStep.NOTIFICATIONS && notification == NotificationPermission.NOT_ASKED &&
            Build.VERSION.SDK_INT >= NOTIFICATION_QUESTION_SDK
        ) {
            askNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
            return
        }
        val intent = blocking.settingsIntent(step.screen)
        if (intent == null) {
            notOpened = step
            return
        }
        flow.leftForSettings()
        android.startActivity(intent)
    }

    AccessScreen(
        phase,
        AccessLook(
            moduleName = moduleName,
            mayBeRestricted = mayBeRestricted,
            maker = MakerHint.of(Build.MANUFACTURER),
            isOldBattery = Build.VERSION.SDK_INT <= OLD_BATTERY_SDK,
            asksForNotifications = notification == NotificationPermission.NOT_ASKED,
            notOpened = notOpened,
        ),
        AccessActions(
            continueFromPreAlert = { scope.launch { flow.continueFromPreAlert() } },
            open = ::open,
            openAppInfo = {
                blocking.settingsIntent(SettingsScreen.APP_INFO)?.let {
                    flow.leftForSettings()
                    android.startActivity(it)
                }
            },
            notNow = { scope.launch { flow.notNow() } },
            tryAgain = { scope.launch { flow.tryAgain() } },
            backToHome = flow::backToHome,
            resume = flow::resume,
            leave = flow::leave,
            help = { context.nav.navigate(GetHelp(slot?.code)) },
        ),
    )
}

private val AccessStep.screen: SettingsScreen
    get() = when (this) {
        AccessStep.USAGE -> SettingsScreen.USAGE_ACCESS
        AccessStep.OVERLAY -> SettingsScreen.OVERLAY
        AccessStep.NOTIFICATIONS -> SettingsScreen.NOTIFICATIONS
        AccessStep.BATTERY -> SettingsScreen.BATTERY
    }

/** Module names as everywhere in the app; a custom module goes by its slot. */
@get:StringRes
internal val ModuleSlot.title: Int
    get() = when (this) {
        ModuleSlot.SOCIAL -> R.string.common_social
        ModuleSlot.GAMING -> R.string.common_gaming
        ModuleSlot.GAMBLING -> R.string.common_gambling
        ModuleSlot.PORN -> R.string.common_porn
        ModuleSlot.CUSTOM_1 -> R.string.common_custom_1
        ModuleSlot.CUSTOM_2 -> R.string.common_custom_2
        ModuleSlot.CUSTOM_3 -> R.string.common_custom_3
    }

private const val NOTIFICATION_QUESTION_SDK = 33
private const val OLD_BATTERY_SDK = 30
