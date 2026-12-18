package ch.phish.ungoon.features.modules

import androidx.activity.compose.BackHandler
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.blocking.BlockingAuthorization
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ShieldTargetSet
import ch.phish.ungoon.features.onboarding.BlockingAccess
import ch.phish.ungoon.data.state.DeviceSnapshot
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.module
import ch.phish.ungoon.state.nextCustomSlot
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.FieldCounter
import ch.phish.ungoon.ui.components.InlineError
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LevelCard
import ch.phish.ungoon.ui.components.LevelCardState
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.SettingRow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import java.text.BreakIterator

/** The steps of "Add module" (map-ios 3.2, AddModuleFlowStore). ACCESS = O2 / O3 is open over this screen. */
internal enum class AddStep { KIND, LEVEL, LOCK, ACCESS, PICK, APPLY }

/**
 * The draft lives in memory only, never in a route or saved state: a custom name and picked apps must not end up in
 * a back stack. Saving rule (AddModuleFlowStore): nothing is stored before apps are picked, except when O3 says the
 * permissions were refused ("denied", saved off and waiting). Leaving O2 before any refusal saves nothing.
 */
internal class AddModuleDraft : ViewModel() {
    var step by mutableStateOf(AddStep.KIND)
    var slot by mutableStateOf<ModuleSlot?>(null)
    var label by mutableStateOf("")
    var level by mutableStateOf(Level.NUDGE)
    var lock by mutableStateOf<LockLength?>(null)
    val lockChoice = LockChoice()
    val picker = PickerState()

    /** O6, once the apps are picked. */
    var apply by mutableStateOf<FirstProtection?>(null)

    /** The last answer of O2 / O3 and whether this draft is already stored as "waiting". */
    var answer: String? = null
        private set
    private var isSavedWaiting = false
    private var isListening = false

    /** True after the access screen covered this one: its next appearance is the return. */
    var wasAway = false

    fun choose(chosen: ModuleSlot) {
        slot = chosen
        level = chosen.kind.defaultLevel
        lock = null
    }

    fun module(): Module? = slot?.let { Module(it, level = level, customLabel = label.trim().takeIf { _ -> it.kind == ModuleKind.CUSTOM }) }

    /** Back one step; null = leave the flow. */
    fun previous(): AddStep? = when (step) {
        AddStep.KIND -> null
        AddStep.LEVEL -> AddStep.KIND
        AddStep.LOCK -> AddStep.LEVEL
        AddStep.ACCESS, AddStep.PICK -> if (lock != null) AddStep.LOCK else AddStep.LEVEL
        AddStep.APPLY -> null
    }

    /**
     * Follows the answers of O2 / O3 while this screen waits under them (in the view model's scope, which lives as long
     * as this screen's place in the back stack). "denied" comes the moment O3 appears, before the person goes to the
     * settings, so the choice is kept even if Android ends the app meanwhile (FL-01b step 6b).
     */
    fun listen(core: AppCore, answers: StateFlow<String?>?) {
        if (answers == null || isListening) return
        isListening = true
        viewModelScope.launch { answers.collect { take(core, it) } }
    }

    fun take(core: AppCore, code: String?) {
        answer = code
        if (code != BlockingAccess.DENIED || isSavedWaiting || step != AddStep.ACCESS) return
        val module = module() ?: return
        isSavedWaiting = true
        val withLock = lock?.periodFrom(core.device.now(), core.device.calendar())
        core.inApp { core.modules.saveAwaitingAccess(module.copy(lockPeriod = withLock)) }
    }

    /** Back from O2 / O3: on to M3 when both permissions are there, otherwise the flow ends (the module may wait). */
    fun returned(isApproved: Boolean): Boolean {
        wasAway = false
        if (answer == BlockingAccess.APPROVED || isApproved) {
            step = AddStep.PICK
            return true
        }
        return false
    }
}

/** What is left to add: presets not there yet, and Custom while a custom slot is free (MO-3). */
internal fun addable(snapshot: DeviceSnapshot): List<ModuleSlot> =
    ModuleSlot.presets.filter { snapshot.module(it) == null } + listOfNotNull(snapshot.nextCustomSlot)

/** MO-4, counted as a person counts (one emoji is one): 1 to 24. */
internal fun isValidLabel(text: String): Boolean = characterCount(text.trim()) in 1..CUSTOM_LABEL_MAX

internal fun characterCount(text: String): Int {
    val breaks = BreakIterator.getCharacterInstance()
    breaks.setText(text)
    var count = 0
    while (breaks.next() != BreakIterator.DONE) count++
    return count
}

private const val CUSTOM_LABEL_MAX = 24

@Composable
internal fun AddModuleScreen(
    core: AppCore,
    onHelp: () -> Unit,
    onAccess: (ModuleSlot) -> Unit,
    onAddPartner: () -> Unit,
    onDone: () -> Unit,
    onLeave: () -> Unit,
    draft: AddModuleDraft = viewModel(),
    onRepick: (ModuleSlot) -> Unit = {},
    accessAnswers: StateFlow<String?>? = null,
) {
    PrivateScreen() // the custom name
    val stored by core.stored.collectAsStateWithLifecycle()
    val access by core.access.state.collectAsStateWithLifecycle()
    val people by core.people.collectAsStateWithLifecycle()
    val snapshot = (stored as? StoredState.Ready)?.snapshot ?: return
    var problem by remember { mutableStateOf<String?>(null) }
    val back = { draft.previous()?.let { draft.step = it; problem = null } ?: onLeave() }
    BackHandler(onBack = back)
    LaunchedEffect(draft, accessAnswers) { draft.listen(core, accessAnswers) }

    fun afterLevel() {
        val needsLock = draft.level == Level.LOCKDOWN && !people.hasPartner
        if (needsLock && draft.lock == null) {
            draft.step = AddStep.LOCK
            return
        }
        val module = draft.module() ?: return
        if (access.authorization == BlockingAuthorization.APPROVED) {
            draft.step = AddStep.PICK
            return
        }
        // Nothing is saved here: only O3's "denied" keeps the module (see AddModuleDraft.take).
        draft.wasAway = false
        draft.step = AddStep.ACCESS
        onAccess(module.id)
    }

    val slot = draft.slot
    when (draft.step) {
        AddStep.KIND -> LoggoutScreen(
            title = stringResource(R.string.modules_add_module),
            help = helpAction(onHelp),
            leave = LeaveAction(stringResource(R.string.common_cancel), isClose = true, onClick = onLeave),
        ) {
            val open = addable(snapshot)
            val presets = open.filter { it.kind != ModuleKind.CUSTOM }
            CardList(
                presets.map { preset ->
                    @Composable {
                        SettingRow(
                            stringResource(slotNameRes(preset)),
                            description = stringResource(levelNameRes(preset.kind.defaultLevel)),
                            onClick = {
                                draft.choose(preset)
                                draft.label = ""
                                draft.step = AddStep.LEVEL
                            },
                        )
                    }
                },
            )
            val custom = open.firstOrNull { it.kind == ModuleKind.CUSTOM }
            if (custom != null) {
                SectionLabel(stringResource(R.string.common_custom))
                val count = characterCount(draft.label.trim())
                LoggoutTextField(
                    value = draft.label,
                    onValueChange = { draft.label = it },
                    label = stringResource(R.string.common_name),
                    placeholder = stringResource(R.string.modules_e_g_shopping),
                    counter = FieldCounter(
                        stringResource(R.string.common_x_x_3, "$count", "$CUSTOM_LABEL_MAX"),
                        stringResource(R.string.common_of_characters, count, CUSTOM_LABEL_MAX),
                    ),
                    error = if (count > CUSTOM_LABEL_MAX) stringResource(R.string.modules_android_name_too_long) else null,
                    isPrivate = true,
                )
                Note(
                    stringResource(
                        R.string.modules_the_name_is_never_sent_to_your,
                        stringResource(R.string.app_name),
                        stringResource(slotNameRes(custom)),
                    ),
                )
                SecondaryButton(
                    stringResource(R.string.modules_add_custom_module),
                    {
                        draft.choose(custom)
                        draft.step = AddStep.LEVEL
                    },
                    enabled = isValidLabel(draft.label),
                )
            }
            if (open.isEmpty()) Text(stringResource(R.string.modules_android_all_added))
        }
        AddStep.LEVEL -> LoggoutScreen(
            title = stringResource(R.string.modules_x_level, nameOf(slot, draft.label)),
            help = helpAction(onHelp),
            leave = LeaveAction(stringResource(R.string.common_back), onClick = back),
        ) {
            val module = draft.module() ?: return@LoggoutScreen
            for (level in Level.entries) {
                val levelText = levelName(level)
                val description = stringResource(levelDescriptionRes(level))
                val summary = levelSummary(module, level)
                LevelCard(
                    LevelCardState(level, levelText, description, summary, null, listOf(levelText, description, summary).joinToString(". ")),
                    selected = draft.level == level,
                    onSelect = { draft.level = level; draft.lock = null },
                )
            }
            Note(stringResource(R.string.modules_levels_are_suggestions_change_them_any_time))
            if (draft.level == Level.LOCKDOWN && !people.hasPartner) {
                Note(stringResource(R.string.modules_you_have_no_partner_so_lockdown_needs_2))
            }
            problem?.let { InlineError(it) }
            PrimaryButton(stringResource(R.string.common_continue), ::afterLevel)
        }
        AddStep.LOCK -> LoggoutScreen(
            title = stringResource(R.string.modules_set_a_lock_period),
            help = helpAction(onHelp),
            leave = LeaveAction(stringResource(R.string.common_back), onClick = back),
        ) {
            Text(stringResource(R.string.modules_you_have_no_partner_so_lockdown_needs_2))
            LockChooser(core, draft.lockChoice) { length ->
                draft.lock = length
                afterLevel()
            }
            // M4-NeedsLockPeriod's other two choices: nothing is saved by either.
            SecondaryButton(stringResource(R.string.modules_add_a_partner_first), onAddPartner)
            SecondaryButton(stringResource(R.string.modules_lower_to_commit), {
                draft.level = Level.COMMIT
                draft.lock = null
                afterLevel()
            })
            problem?.let { InlineError(it) }
        }
        AddStep.ACCESS -> LoggoutScreen(
            title = nameOf(slot, draft.label),
            help = helpAction(onHelp),
            leave = LeaveAction(stringResource(R.string.common_back), onClick = back),
        ) {
            // Shown only for the moment O2 opens or closes over it. Its leaving marks the return.
            DisposableEffect(Unit) { onDispose { draft.wasAway = true } }
            LaunchedEffect(Unit) {
                if (draft.wasAway && !draft.returned(access.authorization == BlockingAuthorization.APPROVED)) onLeave()
            }
            Text(stringResource(R.string.modules_blocking_needs_two_permissions))
        }
        AddStep.PICK -> {
            val module = draft.module() ?: return
            AppPicker(
                core = core,
                title = nameOf(slot, draft.label),
                kind = module.kind,
                initial = emptySet(),
                state = draft.picker,
                problem = problem,
                onHelp = onHelp,
                onBack = back,
                onSave = { picked ->
                    problem = null
                    // A module kept while it waited for the permissions is the base; its lock period stays.
                    val waiting = snapshot.module(module.id)
                    val withLock = waiting?.lockPeriod ?: draft.lock?.periodFrom(core.device.now(), core.device.calendar())
                    val proposed = (waiting ?: module).copy(
                        targets = ShieldTargetSet(picked),
                        lockPeriod = withLock,
                        isEnabled = true,
                    )
                    val o6 = FirstProtection(core, proposed, from = waiting)
                    draft.apply = o6
                    draft.step = AddStep.APPLY
                    core.inApp { o6.run() }
                },
                saveLabel = stringResource(R.string.modules_add),
            )
        }
        AddStep.APPLY -> LoggoutScreen(title = nameOf(slot, draft.label), help = helpAction(onHelp)) {
            val o6 = draft.apply ?: return@LoggoutScreen
            // Not while the engine is still applying: the result would have nowhere to show.
            BackHandler { if (o6.phase != ApplyPhase.Applying) onDone() }
            val links = FirstProtectionLinks(
                hasPartner = people.hasPartner,
                addPartner = onAddPartner,
                repick = { onRepick(o6.proposed.id) },
            )
            FirstProtectionContent(core, o6, nameOf(slot, draft.label), onDone, links)
        }
    }
}

@Composable
private fun nameOf(slot: ModuleSlot?, label: String): String =
    if (slot?.kind == ModuleKind.CUSTOM && label.isNotBlank()) label.trim()
    else slot?.let { stringResource(slotNameRes(it)) }.orEmpty()
