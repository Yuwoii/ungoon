package ch.phish.ungoon.features.help

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.core.notes.WhyMediaKind
import ch.phish.ungoon.core.notes.WhyMediaRef
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.overPhoto
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import kotlin.math.roundToInt

/** The side of a thumbnail in X4; X1 uses a smaller one. */
internal val THUMB: Dp = 88.dp

/** What the strip of one why shows besides its items. */
internal sealed interface StripState {
    data object Idle : StripState
    /** [progress]: 0..1 for a video being copied; null = not known (a photo), the bar then just runs. */
    data class Importing(val isVideo: Boolean, val progress: Float? = null) : StripState
    data class Failed(val reason: ImportFailure, val limit: Int) : StripState
}

/** What a tap in the strip asks for; the screen decides. */
internal interface StripActions {
    fun add()
    fun open(ref: WhyMediaRef)
    fun caption(ref: WhyMediaRef)
    fun delete(ref: WhyMediaRef)
    fun dismissFailure()
}

/** "Photo 2 of 4, {caption}" / "Video 3 of 4, 24 seconds, {caption}"; an unknown length is left out (X4 VoiceOver). */
@Composable
internal fun spokenItem(ref: WhyMediaRef, position: Int, count: Int): String {
    val seconds = ref.durationSeconds?.takeIf { it.isFinite() && it > 0 }?.roundToInt()
    val base = when {
        ref.kind == WhyMediaKind.PHOTO -> stringResource(R.string.help_photo_of, position, count)
        seconds != null -> pluralStringResource(R.plurals.help_video_of_seconds, seconds, position, count, seconds)
        else -> stringResource(R.string.help_video_of, position, count)
    }
    val caption = ref.caption ?: return base
    return stringResource(R.string.common_x_x, base, caption)
}

/** "0:24" under a video thumbnail. */
internal fun videoLength(seconds: Double?): String? {
    val whole = seconds?.takeIf { it.isFinite() && it > 0 }?.roundToInt() ?: return null
    return "%d:%02d".format(whole / 60, whole % 60)
}

/**
 * X4-Media / X4-Importing / X4-ImportFailed for one why: the thumbnails, the add tile while under the limit, the count
 * "3 of 6". Each item has a visible "…" menu (Caption, Delete), so nothing depends on a long press.
 */
@Composable
internal fun WhyMediaStrip(
    items: List<WhyMediaRef>,
    limit: Int,
    folder: File,
    state: StripState,
    actions: StripActions,
) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.xs), verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
            items.forEachIndexed { index, ref -> MediaTile(ref, index + 1, items.size, folder, actions) }
            when {
                state is StripState.Importing -> PreparingTile(state.isVideo)
                items.size < limit -> AddTile(actions::add)
            }
        }
        if (items.isNotEmpty()) {
            Text(
                stringResource(R.string.common_n_of_n, items.size, limit),
                color = LoggoutTheme.colors.textSecondary,
                style = LoggoutType.footnote,
            )
        }
        if (state is StripState.Importing) ImportingProgress(state.progress)
        if (state is StripState.Failed) {
            StatusBanner(BannerKind.Error, failureText(state))
            PrimaryButton(stringResource(R.string.common_ok), actions::dismissFailure)
        }
    }
}

/** X4-Importing: the bar with its percentage, and that the app stays usable meanwhile. */
@Composable
private fun ImportingProgress(progress: Float?) {
    val colors = LoggoutTheme.colors
    if (progress == null) {
        LinearProgressIndicator(Modifier.fillMaxWidth(), color = colors.primary.fill, trackColor = colors.fill)
    } else {
        val percent = stringResource(R.string.help_android_percent, (progress * 100).toInt())
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.xs)) {
            LinearProgressIndicator(
                { progress },
                Modifier.weight(1f).semantics { stateDescription = percent },
                color = colors.primary.fill,
                trackColor = colors.fill,
            )
            Text(percent, color = colors.textSecondary, style = LoggoutType.footnote)
        }
    }
    Text(stringResource(R.string.help_you_can_keep_using, appName()), color = colors.textSecondary, style = LoggoutType.footnote)
}

@Composable
private fun failureText(failed: StripState.Failed): String = when (failed.reason) {
    ImportFailure.TOO_LONG -> stringResource(R.string.help_videos_can_be_up_to_60_seconds)
    ImportFailure.FILE_TYPE -> stringResource(R.string.help_this_file_type_cant_be_used)
    ImportFailure.LIMIT -> stringResource(R.string.help_you_can_add_here_remove_one_first, failed.limit)
    ImportFailure.SAVE_FAILED -> stringResource(R.string.common_couldnt_save_it_try_again)
}

/** The picture, decoded off the main thread. Null while loading or when the file cannot be read. */
@Composable
internal fun rememberThumbnail(folder: File, ref: WhyMediaRef, side: Dp): ImageBitmap? {
    val pixels = with(LocalDensity.current) { side.roundToPx() }
    val image by produceState<ImageBitmap?>(null, ref.id, pixels) {
        value = withContext(Dispatchers.IO) { thumbnail(folder, ref, pixels)?.asImageBitmap() }
    }
    return image
}

/** A square picture; videos show ▶ and the length. Without a readable file: a plain tile, never a wrong picture. */
@Composable
internal fun MediaPicture(folder: File, ref: WhyMediaRef, side: Dp, modifier: Modifier = Modifier) {
    val image = rememberThumbnail(folder, ref, side)
    val colors = LoggoutTheme.colors
    Box(modifier.size(side).clip(LoggoutShapes.card).background(colors.tint), Alignment.Center) {
        image?.let { Image(it, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop) }
        if (ref.kind == WhyMediaKind.VIDEO) {
            Row2(Modifier.align(Alignment.BottomStart).padding(Spacing.xxs)) {
                Text(
                    listOfNotNull("▶", videoLength(ref.durationSeconds)).joinToString(" "),
                    Modifier.background(colors.overPhoto, LoggoutShapes.pill).padding(horizontal = 6.dp),
                    color = colors.text,
                    style = LoggoutType.footnote,
                )
            }
        }
    }
}

/** A wrapper so the overlay keeps its own size inside the square. */
@Composable
private fun Row2(modifier: Modifier, content: @Composable () -> Unit) = Box(modifier) { content() }

@Composable
private fun MediaTile(ref: WhyMediaRef, position: Int, count: Int, folder: File, actions: StripActions) {
    var menu by remember { mutableStateOf(false) }
    val spoken = spokenItem(ref, position, count)
    val more = stringResource(
        if (ref.kind == WhyMediaKind.PHOTO) R.string.help_more_for_photo_of else R.string.help_more_for_video_of,
        position, count,
    )
    Box {
        MediaPicture(
            folder, ref, THUMB,
            Modifier.clickable(role = Role.Button) { actions.open(ref) }.semantics { contentDescription = spoken },
        )
        Box(Modifier.align(Alignment.TopEnd)) {
            MoreButton(more) { menu = true }
            DropdownMenu(menu, { menu = false }, containerColor = LoggoutTheme.colors.ground) {
                DropdownMenuItem(
                    { Text(stringResource(R.string.help_caption)) },
                    { menu = false; actions.caption(ref) },
                    Modifier.heightIn(min = Spacing.touch),
                )
                DropdownMenuItem(
                    { Text(stringResource(R.string.help_delete), color = LoggoutTheme.colors.errorText) },
                    { menu = false; actions.delete(ref) },
                    Modifier.heightIn(min = Spacing.touch),
                )
            }
        }
    }
}

/** "Add photo or video": the system photo picker, no permission question. Wide enough for its words at 200 %. */
@Composable
private fun AddTile(onAdd: () -> Unit) {
    val colors = LoggoutTheme.colors
    Column(
        Modifier
            .widthIn(min = THUMB, max = THUMB * 2)
            .heightIn(min = THUMB)
            .clip(LoggoutShapes.card)
            .border(1.dp, colors.primary.fill, LoggoutShapes.card)
            .clickable(onClick = onAdd)
            .semantics { role = Role.Button }
            .padding(Spacing.xs),
        Arrangement.spacedBy(Spacing.xxs, Alignment.CenterVertically),
        Alignment.CenterHorizontally,
    ) {
        Icon(painterResource(R.drawable.ic_add), null, Modifier.size(24.dp), colors.primary.fill)
        Text(stringResource(R.string.help_add_photo_or_video), color = colors.primary.fill, style = LoggoutType.footnote, textAlign = TextAlign.Center)
    }
}

/** X4-Importing: the item being copied takes the add tile's place, so the limit cannot be passed meanwhile. */
@Composable
private fun PreparingTile(isVideo: Boolean) {
    val colors = LoggoutTheme.colors
    Column(
        Modifier
            .widthIn(min = THUMB, max = THUMB * 2)
            .heightIn(min = THUMB)
            .clip(LoggoutShapes.card)
            .background(colors.tint)
            .semantics(mergeDescendants = true) {}
            .padding(Spacing.xs),
        Arrangement.spacedBy(Spacing.xxs, Alignment.CenterVertically),
        Alignment.CenterHorizontally,
    ) {
        CircularProgressIndicator(Modifier.size(24.dp), color = colors.primary.fill, strokeWidth = 3.dp)
        Text(
            stringResource(if (isVideo) R.string.help_preparing_video else R.string.help_preparing_photo),
            style = LoggoutType.footnote,
        )
    }
}

/** The visible "…" in the corner, 48 dp, on its own disc so it reads on any picture. */
@Composable
private fun MoreButton(label: String, onClick: () -> Unit) {
    val colors = LoggoutTheme.colors
    Box(
        Modifier
            .size(Spacing.touch)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label },
        Alignment.Center,
    ) {
        Text(
            "…",
            Modifier.background(colors.overPhoto, LoggoutShapes.pill).padding(horizontal = 8.dp),
            color = colors.text,
            style = LoggoutType.headline,
        )
    }
}
