package ch.phish.ungoon.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.theme.LoggoutShapes
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import ch.phish.ungoon.ui.theme.isLargeText
import ch.phish.ungoon.ui.theme.withText

enum class BannerKind(@param:DrawableRes internal val icon: Int) {
    Info(R.drawable.ic_info),
    Success(R.drawable.ic_ok),
    Warning(R.drawable.ic_warning),
    Error(R.drawable.ic_error),
}

/** A label and what happens on tap. */
data class UiAction(val label: String, val onClick: () -> Unit)

/** A status message with an optional button. TalkBack reads it when it appears or changes. */
@Composable
fun StatusBanner(
    kind: BannerKind,
    title: String,
    modifier: Modifier = Modifier,
    message: String? = null,
    action: UiAction? = null,
) {
    val colors = LoggoutTheme.colors
    val status = when (kind) {
        BannerKind.Info -> colors.neutralStatus
        BannerKind.Success -> colors.okStatus
        BannerKind.Warning -> colors.warnStatus
        BannerKind.Error -> colors.faultStatus
    }
    val symbol = @Composable {
        Icon(painterResource(kind.icon), null, Modifier.size(24.dp.withText()), status.symbol)
    }
    val words = @Composable { wordsModifier: Modifier ->
        Column(wordsModifier, Arrangement.spacedBy(Spacing.xxs)) {
            Column(
                Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                Arrangement.spacedBy(Spacing.xxs),
            ) {
                Text(title, style = LoggoutType.headline)
                if (message != null) Text(message, style = LoggoutType.subhead)
            }
            if (action != null) BannerButton(action)
        }
    }
    Surface(modifier.fillMaxWidth(), LoggoutShapes.medium, status.fill, colors.text) {
        if (isLargeText()) {
            Column(Modifier.padding(Spacing.m), Arrangement.spacedBy(Spacing.xs)) {
                symbol()
                words(Modifier.fillMaxWidth())
            }
        } else {
            Row(Modifier.padding(Spacing.m), Arrangement.spacedBy(Spacing.s)) {
                symbol()
                words(Modifier.weight(1f))
            }
        }
    }
}

/** Sage on the opaque card colour, so the banner's tint never sits under the label. */
@Composable
private fun BannerButton(action: UiAction) {
    val colors = LoggoutTheme.colors
    Surface(
        action.onClick,
        Modifier.padding(top = Spacing.xxs).semantics { role = Role.Button },
        shape = LoggoutShapes.pill,
        color = colors.card,
        contentColor = colors.primary.fill,
    ) {
        CenteredLabel(action.label)
    }
}
