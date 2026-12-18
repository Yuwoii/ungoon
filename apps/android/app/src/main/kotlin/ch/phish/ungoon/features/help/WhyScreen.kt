package ch.phish.ungoon.features.help

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import ch.phish.ungoon.core.notes.WhyMediaKind
import ch.phish.ungoon.core.notes.WhyMediaRef
import ch.phish.ungoon.core.notes.WhyMediaRules
import ch.phish.ungoon.core.notes.WhyMediaScope
import ch.phish.ungoon.ui.components.LoggoutSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontStyle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.withCode
import ch.phish.ungoon.data.state.PrivateJournal
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.state.Journal
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.FieldCounter
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.async
import kotlinx.coroutines.launch

/** The general note is edited under this word; a module note under its slot code. */
private const val GENERAL = "general"

/**
 * X4 · My why (SO-3): the general note and one per module, 1,000 characters each, with up to 6 / 3 photos and videos,
 * all on this phone only (PR-2, PR-4). The import, the strip and the viewer are in [WhyMediaImporter],
 * [WhyMediaStrip] and [WhyViewerScreen].
 */
@Composable
internal fun WhyScreen(context: FeatureContext) {
    PrivateScreen()
    val core = context.core
    val nav = context.nav
    val stored by core.stored.collectAsStateWithLifecycle()
    val snapshot = (stored as? StoredState.Ready)?.snapshot
    val journal = snapshot?.journal ?: PrivateJournal()
    val modules = snapshot?.modules.orEmpty()
    var editing by rememberSaveable { mutableStateOf<String?>(null) }
    var draft by rememberSaveable { mutableStateOf("") }
    var failed by rememberSaveable { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val android = LocalContext.current
    val folder = remember { whyMediaFolder(core, android) }
    val importer = remember { WhyMediaImporter(core, android.contentResolver, folder) }
    // Which why the picker was opened for: it comes back after the system picker, maybe in a new activity.
    var pickingFor by rememberSaveable { mutableStateOf<String?>(null) }
    var importing by remember { mutableStateOf<Pair<String, Boolean>?>(null) }
    var progress by remember { mutableStateOf<Float?>(null) }
    var failure by rememberSaveable { mutableStateOf<String?>(null) }
    var captioning by rememberSaveable { mutableStateOf<String?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        val target = pickingFor
        pickingFor = null
        if (uri == null || target == null) return@rememberLauncherForActivityResult
        val mediaScope = WhyMediaScope(ModuleSlot.entries.withCode(target))
        importing = target to (mediaKindOf(android.contentResolver.getType(uri)) == WhyMediaKind.VIDEO)
        failure = null
        progress = null
        // In the long-lived scope: a copy cut off half way by leaving the screen would leave a stray file.
        val work = core.services.scope.async { importer.import(uri, mediaScope, onProgress = { progress = it }) }
        scope.launch {
            failure = work.await()?.let { "$target:${it.name}" }
            importing = null
            progress = null
        }
    }
    fun stripFor(code: String, items: List<WhyMediaRef>, limit: Int): @Composable () -> Unit = {
        val failed = failure?.split(':')?.takeIf { it.size == 2 && it[0] == code }
            ?.let { (_, reason) -> ImportFailure.entries.firstOrNull { it.name == reason } }
        val state = when {
            importing?.first == code -> StripState.Importing(importing?.second == true, progress)
            failed != null -> StripState.Failed(failed, limit)
            else -> StripState.Idle
        }
        WhyMediaStrip(
            items, limit, folder, state,
            object : StripActions {
                override fun add() {
                    if (importing != null) return
                    pickingFor = code
                    picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageAndVideo))
                }
                override fun open(ref: WhyMediaRef) = nav.navigate(WhyViewer(ref.id.toString()))
                override fun caption(ref: WhyMediaRef) { captioning = ref.id.toString() }
                override fun delete(ref: WhyMediaRef) { core.services.scope.launch { core.journal.removeWhyMedia(ref.id) } }
                override fun dismissFailure() { failure = null }
            },
        )
    }
    BackHandler(editing != null) { editing = null }

    val target = editing
    if (target != null) {
        val slot = ModuleSlot.entries.withCode(target)
        val title = if (slot == null) stringResource(R.string.common_your_why) else moduleName(core.module(slot))
        EditWhy(
            title, draft, { draft = it }, failed,
            onCancel = { editing = null },
            onSave = {
                val text = draft
                val work = core.services.scope.async {
                    if (slot == null) core.journal.setWhy(text) else core.journal.setModuleWhy(slot, text)
                }
                scope.launch {
                    failed = !work.await()
                    if (!failed) editing = null
                }
            },
        )
        return
    }
    val leave = LeaveAction(stringResource(R.string.common_back)) { nav.leave() }
    LoggoutScreen(stringResource(R.string.common_your_why), help = null, leave = leave) {
        val general = journal.whyMedia.filter { it.scope == WhyMediaScope.general }
        if (journal.whyNote.isBlank() && journal.moduleWhy.isEmpty() && journal.whyMedia.isEmpty()) {
            // X4-Empty: no text and no media.
            Text(stringResource(R.string.help_no_why_note_yet), style = LoggoutType.title)
            Text(stringResource(R.string.help_a_few_words_now_help_a_lot), color = LoggoutTheme.colors.textSecondary)
            PrimaryButton(stringResource(R.string.help_write_one), { draft = ""; failed = false; editing = GENERAL })
            stripFor(GENERAL, general, WhyMediaRules.GENERAL_LIMIT)()
        } else {
            LoggoutCard {
                Text(journal.whyNote.ifBlank { stringResource(R.string.help_write_your_why) }, fontStyle = FontStyle.Italic)
                QuietButton(stringResource(R.string.common_edit), { draft = journal.whyNote; failed = false; editing = GENERAL })
            }
            stripFor(GENERAL, general, WhyMediaRules.GENERAL_LIMIT)()
        }
        for (module in modules) {
            val name = moduleName(module)
            val note = journal.moduleWhy[module.id]
            Text(name, Modifier.semantics { heading() }, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
            if (note != null) {
                LoggoutCard {
                    Text(stringResource(R.string.common_x, note), fontStyle = FontStyle.Italic)
                    QuietButton(stringResource(R.string.help_edit_the_note_for, name), { draft = note; failed = false; editing = module.id.code })
                }
            } else {
                SecondaryButton(stringResource(R.string.help_add_a_note_for, name), { draft = ""; failed = false; editing = module.id.code })
            }
            val own = journal.whyMedia.filter { it.scope.slot == module.id }
            stripFor(module.id.code, own, WhyMediaRules.MODULE_LIMIT)()
        }
        Text(
            stringResource(R.string.help_never_uploads_your_notes_photos_or_videos, appName()),
            color = LoggoutTheme.colors.textSecondary,
            style = LoggoutType.footnote,
        )
    }
    val captioned = journal.whyMedia.firstOrNull { it.id.toString() == captioning }
    if (captioned != null) {
        CaptionSheet(captioned.caption.orEmpty(), onDone = { captioning = null }) { text ->
            core.services.scope.async { core.journal.setCaption(captioned.id, text) }.await()
        }
    }
}

/** The caption of one item: one line, at most 120 characters, only for the screen reader and the viewer. */
@Composable
private fun CaptionSheet(current: String, onDone: () -> Unit, save: suspend (String) -> Boolean) {
    var text by rememberSaveable { mutableStateOf(current) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val count = text.codePointCount(0, text.length)
    val limit = WhyMediaRules.CAPTION_LIMIT
    LoggoutSheet(stringResource(R.string.help_caption), stringResource(R.string.common_cancel), onDone) {
        LoggoutTextField(
            text, { text = it.replace('\n', ' '); failed = false }, stringResource(R.string.help_caption),
            counter = FieldCounter(
                stringResource(R.string.common_x_x_3, count.toString(), limit.toString()),
                stringResource(R.string.common_of_characters, count, limit),
            ),
            error = when {
                count > limit -> stringResource(R.string.help_thats_over_120_characters)
                failed -> stringResource(R.string.common_couldnt_save_it_try_again)
                else -> null
            },
            isPrivate = true,
        )
        PrimaryButton(
            stringResource(R.string.common_save),
            { scope.launch { if (save(text)) onDone() else failed = true } },
            enabled = count <= limit,
        )
    }
}

/** X4-Edit. Over 1,000 characters it is cut on save, so the counter says it before. */
@Composable
private fun EditWhy(
    title: String,
    text: String,
    onChange: (String) -> Unit,
    failed: Boolean,
    onCancel: () -> Unit,
    onSave: () -> Unit,
) {
    val leave = LeaveAction(stringResource(R.string.common_cancel), isClose = true, onClick = onCancel)
    LoggoutScreen(title, help = null, leave = leave) {
        val count = text.length
        val limit = Journal.WHY_LIMIT
        LoggoutTextField(
            text, onChange, stringResource(R.string.common_your_why),
            counter = FieldCounter(
                stringResource(R.string.common_x_x_3, count.toString(), limit.toString()),
                stringResource(R.string.common_of_characters, count, limit),
            ),
            error = stringResource(R.string.help_thats_over_1_000_characters).takeIf { count > limit },
            minLines = 5,
            isPrivate = true,
        )
        Text(stringResource(R.string.help_never_uploaded), color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
        if (failed) StatusBanner(BannerKind.Error, stringResource(R.string.common_couldnt_save_it_try_again))
        PrimaryButton(stringResource(R.string.common_save), onSave, enabled = count <= limit)
    }
}
