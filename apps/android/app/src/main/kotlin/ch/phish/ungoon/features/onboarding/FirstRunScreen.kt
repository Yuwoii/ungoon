package ch.phish.ungoon.features.onboarding

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.BrandMark
import ch.phish.ungoon.ui.components.IconAction
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.ShieldMark
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing
import kotlinx.coroutines.launch

/** How O1 was left (FL-01 step 3); each ends the first run except [SUPPORTER], which starts FL-09b. */
enum class FirstRunExit { CONTINUE, SKIP, SUPPORTER }

/** O1: two pages, then Home. No account, no permission, no network (ON-1, ON-4). */
const val FIRST_RUN_PAGES = 2

/**
 * O1-Page1 (what it does) and O1-Page2 (privacy, the Android text: the app sees which apps are opened, and that stays
 * on the phone). [notSaved]: the end of the first run could not be written; say it, the buttons try again.
 */
@Composable
fun FirstRunScreen(
    onExit: (FirstRunExit) -> Unit,
    notSaved: Boolean = false,
    pager: PagerState = rememberPagerState { FIRST_RUN_PAGES },
) {
    val scope = rememberCoroutineScope()
    val app = stringResource(R.string.app_name)
    val isLast = pager.currentPage == FIRST_RUN_PAGES - 1
    Box(Modifier.fillMaxSize().background(LoggoutTheme.colors.ground).windowInsetsPadding(WindowInsets.safeDrawing)) {
        Column(
            Modifier.align(Alignment.TopCenter).widthIn(max = Spacing.contentWidth).fillMaxSize()
                .padding(horizontal = Spacing.m),
            Arrangement.spacedBy(Spacing.m),
        ) {
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically) {
                if (pager.currentPage > 0) {
                    IconAction(R.drawable.ic_back, stringResource(R.string.common_back), {
                        scope.launch { pager.animateScrollToPage(pager.currentPage - 1) }
                    })
                }
                Spacer(Modifier.weight(1f))
                QuietButton(stringResource(R.string.common_skip), { onExit(FirstRunExit.SKIP) })
            }
            // The way to FL-09b scrolls with the words, so that at the largest text the page keeps room to read.
            val supporter = @Composable {
                QuietButton(stringResource(R.string.modules_supporting_a_friend), { onExit(FirstRunExit.SUPPORTER) })
            }
            HorizontalPager(pager, Modifier.weight(1f).fillMaxWidth(), verticalAlignment = Alignment.Top) { page ->
                when (page) {
                    0 -> Page(
                        stringResource(R.string.onboarding_a_pause_before_the_apps_that_pull),
                        stringResource(R.string.onboarding_puts_a_pause_a_wait_or_a, app),
                        supporter,
                    ) { BrandMark(side = 64.dp) }
                    else -> Page(
                        stringResource(R.string.onboarding_what_you_pick_stays_private),
                        stringResource(R.string.onboarding_sees_which_apps_you_pick_but_only, app, app),
                        supporter,
                    ) { ShieldMark(side = 64.dp) }
                }
            }
            if (notSaved) StatusBanner(BannerKind.Error, stringResource(R.string.common_couldnt_save_it_try_again))
            PageDots(pager.currentPage)
            PrimaryButton(
                stringResource(if (isLast) R.string.common_continue else R.string.common_next),
                {
                    if (isLast) onExit(FirstRunExit.CONTINUE) else scope.launch { pager.animateScrollToPage(pager.currentPage + 1) }
                },
                Modifier.padding(bottom = Spacing.m),
            )
        }
    }
}

@Composable
private fun Page(title: String, text: String, supporter: @Composable () -> Unit, symbol: @Composable () -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), Arrangement.spacedBy(Spacing.m)) {
        // Decorative: the words say it all (wireframe O1: illustrations hidden from TalkBack).
        Box(Modifier.fillMaxWidth().padding(vertical = Spacing.xs).clearAndSetSemantics {}, Alignment.Center) { symbol() }
        Text(title, Modifier.semantics { heading() }, style = LoggoutType.title)
        Text(text, style = LoggoutType.body)
        supporter()
    }
}

/** "Page 1 of 2" as one element. The current dot is text colour and larger, the others quiet text: apart by more than colour. */
@Composable
private fun PageDots(current: Int) {
    val colors = LoggoutTheme.colors
    val spoken = stringResource(R.string.onboarding_page_of, current + 1, FIRST_RUN_PAGES)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 20.dp).clearAndSetSemantics { contentDescription = spoken },
        Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
        Alignment.CenterVertically,
    ) {
        repeat(FIRST_RUN_PAGES) { index ->
            val isCurrent = index == current
            Box(
                Modifier.size(if (isCurrent) 10.dp else 8.dp).clip(CircleShape)
                    .background(if (isCurrent) colors.text else colors.textSecondary),
            )
        }
    }
}
