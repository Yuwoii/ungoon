package ch.phish.ungoon.features.help

import android.media.MediaPlayer
import android.widget.VideoView
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavController
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.notes.WhyMediaKind
import ch.phish.ungoon.core.notes.WhyMediaRef
import ch.phish.ungoon.data.state.StoredState
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.ui.components.CompactButton
import ch.phish.ungoon.ui.components.IconAction
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.pageDotIdle
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.rememberReducedMotion
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/** True while Get help (X1) or the urge guide (X2) is under this screen: then nothing plays by itself (X4). */
internal fun NavController.isInsideHelp(): Boolean =
    runCatching { getBackStackEntry<GetHelp>() }.isSuccess || runCatching { getBackStackEntry<UrgeGuide>() }.isSuccess

/**
 * X4-Viewer: full screen, paged through the items of the same why, photos without zoom, videos muted and looping with
 * a Sound switch. Inside Get help, and with "Remove animations", videos wait for ▶.
 */
@Composable
internal fun WhyViewerScreen(context: FeatureContext, route: WhyViewer) {
    PrivateScreen()
    val core = context.core
    val nav = context.nav
    val stored by core.stored.collectAsStateWithLifecycle()
    val all = (stored as? StoredState.Ready)?.snapshot?.journal?.whyMedia.orEmpty()
    val start = all.firstOrNull { it.id.toString() == route.mediaId }
    val items = start?.let { first -> all.filter { it.scope == first.scope } }.orEmpty()
    if (start == null || items.isEmpty()) {
        // Deleted meanwhile: back to where it came from.
        LaunchedEffect(Unit) { nav.leave() }
        return
    }
    val folder = whyMediaFolder(core, LocalContext.current)
    val reduced by rememberReducedMotion()
    val autoplay = remember { !nav.isInsideHelp() } && !reduced
    val pager = rememberPagerState(initialPage = items.indexOf(start).coerceAtLeast(0)) { items.size }
    var sound by rememberSaveable { mutableStateOf(false) }
    // Always the dark set, like the urge guide: a picture reads best on a dark ground.
    LoggoutTheme(darkTheme = true) {
        val colors = LoggoutTheme.colors
        Column(Modifier.fillMaxSize().background(colors.ground).safeDrawingPadding()) {
            val current = items.getOrNull(pager.currentPage) ?: items.first()
            Row(Modifier.fillMaxWidth().padding(horizontal = Spacing.xs), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                IconAction(R.drawable.ic_close, stringResource(R.string.common_close), { nav.leave() })
                Text(stringResource(R.string.common_n_of_n, pager.currentPage + 1, items.size), style = LoggoutType.headline)
                if (current.kind == WhyMediaKind.VIDEO) {
                    val state = stringResource(if (sound) R.string.common_on else R.string.common_off)
                    CompactButton(
                        stringResource(R.string.help_sound),
                        { sound = !sound },
                        Modifier.semantics { stateDescription = state },
                        icon = if (sound) R.drawable.ic_check else null,
                    )
                } else {
                    Box(Modifier.size(Spacing.touch))
                }
            }
            HorizontalPager(pager, Modifier.weight(1f).fillMaxWidth()) { page ->
                val ref = items[page]
                Box(Modifier.fillMaxSize(), Alignment.Center) {
                    if (ref.kind == WhyMediaKind.PHOTO) {
                        Photo(folder, ref, spokenItem(ref, page + 1, items.size))
                    } else {
                        Video(File(folder, "${ref.id}.mp4"), isShown = page == pager.currentPage, autoplay, sound)
                    }
                }
            }
            current.caption?.let { Text(it, Modifier.padding(Spacing.m), style = LoggoutType.body) }
            Dots(items.size, pager.currentPage)
        }
    }
}

@Composable
private fun Photo(folder: File, ref: WhyMediaRef, spoken: String) {
    val image by produceState<ImageBitmap?>(null, ref.id) {
        value = withContext(Dispatchers.IO) { thumbnail(folder, ref, VIEWER_PIXELS)?.asImageBitmap() }
    }
    image?.let { Image(it, spoken, Modifier.fillMaxSize(), contentScale = ContentScale.Fit) }
}

/** The video plays muted and loops; [sound] turns the sound on. Paused while its page is not the one shown. */
@Composable
private fun Video(file: File, isShown: Boolean, autoplay: Boolean, sound: Boolean) {
    var player by remember { mutableStateOf<MediaPlayer?>(null) }
    var playing by remember { mutableStateOf(false) }
    Box(Modifier.fillMaxSize(), Alignment.Center) {
        AndroidView(
            factory = { android ->
                VideoView(android).apply {
                    setVideoPath(file.path)
                    setOnPreparedListener { prepared ->
                        prepared.isLooping = true
                        player = prepared
                    }
                }
            },
            modifier = Modifier.fillMaxSize().clearAndSetSemantics {},
            update = { view ->
                player?.let { val volume = if (sound) 1f else 0f; runCatching { it.setVolume(volume, volume) } }
                if (playing && isShown) view.start() else if (view.isPlaying) view.pause()
            },
            onRelease = { it.stopPlayback() },
        )
        if (!playing || !isShown) {
            SecondaryButton(stringResource(R.string.help_play), { playing = true }, Modifier.padding(Spacing.m))
        }
    }
    LaunchedEffect(isShown, autoplay) { if (isShown && autoplay) playing = true }
    DisposableEffect(Unit) { onDispose { player = null } }
}

/** ○ ● ○: decoration only, the position is already in "2 of 4". */
@Composable
private fun Dots(count: Int, current: Int) {
    if (count < 2) return
    Row(
        Modifier.fillMaxWidth().padding(Spacing.s).clearAndSetSemantics {},
        Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
    ) {
        repeat(count) { index ->
            val colors = LoggoutTheme.colors
            Box(
                Modifier.size(8.dp).background(if (index == current) colors.text else colors.pageDotIdle, CircleShape),
            )
        }
    }
}

private const val VIEWER_PIXELS = 1600
