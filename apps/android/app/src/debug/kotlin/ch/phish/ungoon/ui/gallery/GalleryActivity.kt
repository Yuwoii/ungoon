package ch.phish.ungoon.ui.gallery

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.ui.components.LoggoutDialog
import ch.phish.ungoon.ui.components.LoggoutScaffold
import ch.phish.ungoon.ui.components.LoggoutSheet
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.SegmentedChoice
import ch.phish.ungoon.ui.components.SwitchRow
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.Spacing

/** Every component with sample content. Debug builds only; the screenshot tests draw the same [gallerySamples]. */
class GalleryActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { Gallery() }
    }
}

@Composable
internal fun Gallery() {
    val systemDark = isSystemInDarkTheme()
    var dark by remember { mutableStateOf(systemDark) }
    var language by remember { mutableIntStateOf(0) }
    var open by remember { mutableStateOf<Overlay?>(null) }
    val close = { open = null }
    LoggoutTheme(darkTheme = dark) {
        val words = Words(german = language == 1)
        LoggoutScaffold("Gallery", words.help) { padding ->
            LazyColumn(contentPadding = padding) {
                item {
                    Column(Modifier.padding(Spacing.m), Arrangement.spacedBy(Spacing.s)) {
                        SegmentedChoice(listOf("English", "Deutsch"), language, { language = it })
                        SwitchRow("Dark", dark, { dark = it })
                        SecondaryButton("Open sheet", { open = Overlay.Sheet })
                        SecondaryButton("Open dialog", { open = Overlay.Dialog })
                    }
                }
                items(gallerySamples, key = { it.name }) { sample ->
                    SectionLabel(sample.name)
                    val height = if (sample.fullScreen) Modifier.heightIn(max = 640.dp) else Modifier
                    Box(height.padding(if (sample.fullScreen) 0.dp else Spacing.m)) { sample.content(words) }
                }
            }
        }
        when (open) {
            Overlay.Sheet -> LoggoutSheet("Sheet", "Close", close) { SecondaryButton("Close", close) }
            Overlay.Dialog -> LoggoutDialog("Dialog", "Text", UiAction("OK", close), UiAction("Cancel", close))
            null -> Unit
        }
    }
}

private enum class Overlay { Sheet, Dialog }
