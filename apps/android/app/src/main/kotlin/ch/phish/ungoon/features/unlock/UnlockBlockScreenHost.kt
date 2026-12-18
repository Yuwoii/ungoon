package ch.phish.ungoon.features.unlock

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import ch.phish.ungoon.MainActivity
import ch.phish.ungoon.app.words
import ch.phish.ungoon.blocking.api.BlockScreenHost
import ch.phish.ungoon.blocking.api.BlockScreenRequest
import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.state.BlockScreenFacts
import ch.phish.ungoon.ui.components.BlockScreenContent
import ch.phish.ungoon.ui.components.BlockScreenState
import ch.phish.ungoon.ui.components.GetHelpAction
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme

/**
 * S1 … S3 on the engine's two windows (overlay and block activity), the same content in both.
 *
 * - Neutral to anyone looking over the shoulder: the module's kind, never the app or a Custom label.
 * - The three buttons hand the slot and the package to the state layer **in memory**; the intent that brings our app
 *   to the front names only our activity (the system keeps intents in its dumps).
 * - Lines that carry an end ("No opens left today", "Locked until …", "Request sent at …") fall back to the plain line
 *   once that end has passed, also while the screen stays up: the facts are worked out again every [TICK_MILLIS].
 */
class UnlockBlockScreenHost(private val context: Context, private val core: AppCore) : BlockScreenHost {
    @Composable
    override fun BlockScreen(request: BlockScreenRequest, onTap: (BlockScreenTap) -> Unit) {
        val stored by core.stored.collectAsState()
        val people by core.people.collectAsState()
        val now = rememberNow(core, TICK_MILLIS)
        // Complete in the first frame: without a state yet, facts() answers from the engine's level alone.
        val facts = remember(request, stored, people, now) { core.blockScreens.facts(request.app) }
        LoggoutTheme(darkTheme = false) {
            BlockScreenContent(blockScreenState(LocalContext.current, facts, request, onTap))
        }
    }

    /** Called once per block screen; true from the state layer = our app has to come to the front. */
    override fun onTap(tap: BlockScreenTap): Intent? =
        if (core.blockScreens.tapped(tap)) Intent(context, MainActivity::class.java) else null

    private companion object {
        const val TICK_MILLIS = 15_000L
    }
}

/** The words for [facts] and the taps, each with the slot the app decided on (it may be stricter than the engine's). */
internal fun blockScreenState(
    context: Context,
    facts: BlockScreenFacts,
    request: BlockScreenRequest,
    onTap: (BlockScreenTap) -> Unit,
): BlockScreenState {
    val words = context.words(facts, request.needsWayOut)
    val pkg = request.app.pkg
    return BlockScreenState(
        title = words.title,
        subtitle = words.subtitle,
        close = UiAction(words.close) { onTap(BlockScreenTap.Close(facts.slot, pkg)) },
        secondary = UiAction(words.second) { onTap(BlockScreenTap.Second(facts.slot, pkg)) },
        help = GetHelpAction(words.help, words.help) { onTap(BlockScreenTap.GetHelp(facts.slot, pkg)) },
    )
}
