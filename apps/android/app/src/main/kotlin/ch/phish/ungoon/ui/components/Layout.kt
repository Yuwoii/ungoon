package ch.phish.ungoon.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.foundation.focusable
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.traversalIndex
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing

/** The button that leaves an inner screen: back (an arrow) or close (a cross), with its TalkBack label. */
data class LeaveAction(val label: String, val isClose: Boolean = false, val onClick: () -> Unit)

/**
 * The frame of every screen. [help] has no default on purpose: "Get help" is always present and pinned at the top, so
 * leaving it out (null: the help screens themselves, sign-in) is a decision each screen writes down.
 *
 * With [leave] this is an inner screen: arrow, small help pill, and the title goes into the content ([ScreenTitle]).
 * Without it, it is a tab: large title in the bar, full-width help pill under it.
 * [content] gets the padding to put on its list or scrolling column; [LoggoutScreen] does that for simple screens.
 */
@Composable
fun LoggoutScaffold(
    title: String,
    help: GetHelpAction?,
    modifier: Modifier = Modifier,
    leave: LeaveAction? = null,
    actions: @Composable RowScope.() -> Unit = {},
    bottomBar: @Composable () -> Unit = {},
    focusTitle: Boolean = false,
    content: @Composable (PaddingValues) -> Unit,
) {
    Scaffold(
        modifier = modifier.semantics { paneTitle = title },
        topBar = { TopArea(title, help, leave, actions, focusTitle) },
        bottomBar = bottomBar,
        containerColor = LoggoutTheme.colors.ground,
        contentColor = LoggoutTheme.colors.text,
        contentWindowInsets = WindowInsets.safeDrawing,
        content = content,
    )
}

/** A scaffold with one scrolling column: the title first (inner screens), 16 dp between the parts. */
@Composable
fun LoggoutScreen(
    title: String,
    help: GetHelpAction?,
    modifier: Modifier = Modifier,
    leave: LeaveAction? = null,
    actions: @Composable RowScope.() -> Unit = {},
    bottomBar: @Composable () -> Unit = {},
    focusTitle: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) {
    LoggoutScaffold(title, help, modifier, leave, actions, bottomBar, focusTitle) { padding ->
        Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(padding), Alignment.TopCenter) {
            Column(
                Modifier.widthIn(max = Spacing.contentWidth).fillMaxWidth().padding(Spacing.m),
                Arrangement.spacedBy(Spacing.m),
            ) {
                if (leave != null) ScreenTitle(title, focusFirst = focusTitle)
                content()
            }
        }
    }
}

@Composable
fun ScreenTitle(text: String, modifier: Modifier = Modifier, focusFirst: Boolean = false) {
    if (!focusFirst) {
        Text(text, modifier.semantics { heading() }, style = LoggoutType.largeTitle)
        return
    }
    // A takeover (T6): TalkBack starts on the title, not wherever it was before the screen came.
    val focus = remember { FocusRequester() }
    Text(text, modifier.semantics { heading() }.focusRequester(focus).focusable(), style = LoggoutType.largeTitle)
    LaunchedEffect(focus) { focus.requestFocus() }
}

@Composable
private fun TopArea(
    title: String,
    help: GetHelpAction?,
    leave: LeaveAction?,
    actions: @Composable RowScope.() -> Unit,
    focusTitle: Boolean,
) {
    val insets = WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Top)
    Box(Modifier.fillMaxWidth().windowInsetsPadding(insets), Alignment.TopCenter) {
        // One traversal group: TalkBack reads the title, then Get help (NFR-8, SO-1: one swipe from the top), then the
        // buttons next to the title.
        Column(
            Modifier.widthIn(max = Spacing.contentWidth).fillMaxWidth().padding(vertical = Spacing.xs)
                .semantics { isTraversalGroup = true },
            Arrangement.spacedBy(Spacing.xs),
        ) {
            Row(
                Modifier.fillMaxWidth().heightIn(min = 56.dp)
                    .padding(start = if (leave == null) Spacing.m else Spacing.xxs, end = Spacing.m),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (leave == null) {
                    ScreenTitle(title, Modifier.weight(1f), focusFirst = focusTitle)
                    Row(
                        Modifier.semantics { isTraversalGroup = true; traversalIndex = AFTER_GET_HELP },
                        verticalAlignment = Alignment.CenterVertically,
                        content = actions,
                    )
                } else {
                    IconAction(if (leave.isClose) R.drawable.ic_close else R.drawable.ic_back, leave.label, leave.onClick)
                    // The pill takes what the other buttons leave and wraps its label rather than cutting it.
                    Row(Modifier.weight(1f), Arrangement.End, Alignment.CenterVertically) {
                        actions()
                        if (help != null) GetHelpChip(help, Modifier.weight(1f, fill = false))
                    }
                }
            }
            if (leave == null && help != null) GetHelpButton(help, Modifier.padding(horizontal = Spacing.m))
        }
    }
}

/** The title's buttons come after Get help for TalkBack. */
private const val AFTER_GET_HELP = 1f

/** One tab. [badge] = number of open requests with its spoken form ("2 requests"). */
data class TabItem(
    val label: String,
    @param:DrawableRes val icon: Int,
    @param:DrawableRes val selectedIcon: Int,
    val badge: TabBadge? = null,
)

data class TabBadge(val text: String, val spoken: String)

@Composable
fun LoggoutTabBar(tabs: List<TabItem>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val density = LocalDensity.current
    // Three labels share one row: up to 130 % all of them grow. Above, only the selected tab keeps its label, and that
    // one grows on up to 200 % (Android has no large-content viewer, which makes the cap acceptable on iPhone).
    val isLarge = density.fontScale > MAX_TAB_FONT_SCALE
    val scale = density.fontScale.coerceAtMost(if (isLarge) MAX_LARGE_TAB_FONT_SCALE else MAX_TAB_FONT_SCALE)
    CompositionLocalProvider(LocalDensity provides Density(density.density, scale)) {
        TabBar(tabs, selected, onSelect, modifier, showAllLabels = !isLarge)
    }
}

/** Up to here every tab label grows with the text size. */
private const val MAX_TAB_FONT_SCALE = 1.3f

/** The selected label at large text sizes. */
private const val MAX_LARGE_TAB_FONT_SCALE = 2f

@Composable
private fun TabBar(tabs: List<TabItem>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier, showAllLabels: Boolean) {
    val colors = LoggoutTheme.colors
    NavigationBar(modifier, containerColor = colors.card, contentColor = colors.text) {
        tabs.forEachIndexed { index, tab ->
            NavigationBarItem(
                selected = index == selected,
                onClick = { onSelect(index) },
                // Here and not on the badge: NavigationBarItem hides its icon slot from TalkBack.
                modifier = Modifier.semantics { if (tab.badge != null) stateDescription = tab.badge.spoken },
                icon = {
                    // The badge stays at the size all labels have; only the selected label grows past it.
                    val density = LocalDensity.current
                    val small = Density(density.density, density.fontScale.coerceAtMost(MAX_TAB_FONT_SCALE))
                    CompositionLocalProvider(LocalDensity provides small) {
                        BadgedBox(badge = { if (tab.badge != null) TabBadgeView(tab.badge) }) {
                            Icon(
                                painterResource(if (index == selected) tab.selectedIcon else tab.icon),
                                contentDescription = null,
                                Modifier.size(24.dp),
                            )
                        }
                    }
                },
                label = {
                    if (showAllLabels) {
                        Text(tab.label, style = LoggoutType.caption, textAlign = TextAlign.Center)
                    } else {
                        // Up to 200 %, but a single word must never break: shrinks to fit its third of a narrow phone,
                        // never below the 130 % all labels have.
                        BasicText(
                            tab.label,
                            style = LoggoutType.caption.copy(color = LocalContentColor.current, textAlign = TextAlign.Center),
                            maxLines = 1,
                            softWrap = false,
                            autoSize = TextAutoSize.StepBased(
                                minFontSize = LoggoutType.caption.fontSize * (MAX_TAB_FONT_SCALE / MAX_LARGE_TAB_FONT_SCALE),
                                maxFontSize = LoggoutType.caption.fontSize,
                                stepSize = 0.25.sp,
                            ),
                        )
                    }
                },
                alwaysShowLabel = showAllLabels,
                colors = NavigationBarItemDefaults.colors(
                    selectedIconColor = colors.primary.fill,
                    selectedTextColor = colors.primary.fill,
                    indicatorColor = colors.tint,
                    unselectedIconColor = colors.textSecondary,
                    unselectedTextColor = colors.textSecondary,
                ),
            )
        }
    }
}

@Composable
private fun TabBadgeView(badge: TabBadge) {
    val primary = LoggoutTheme.colors.primary
    Badge(containerColor = primary.fill, contentColor = primary.content) {
        Text(badge.text, style = LoggoutType.caption)
    }
}

/** The padded, centred label of small pill buttons. */
@Composable
internal fun CenteredLabel(text: String) {
    Box(
        Modifier.heightIn(min = Spacing.touch).padding(horizontal = Spacing.m, vertical = Spacing.xs),
        Alignment.Center,
    ) {
        Text(text, style = LoggoutType.headline, textAlign = TextAlign.Center)
    }
}
