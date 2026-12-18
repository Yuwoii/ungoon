package ch.phish.ungoon.features.settings

import android.content.res.AssetManager
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import ch.phish.ungoon.R
import ch.phish.ungoon.features.FeatureContext
import ch.phish.ungoon.features.help.GetHelp
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** One bundled licence: the file name without ".txt" is the title, the text is shown as it is. */
internal data class Licence(val title: String, val text: String)

private const val FOLDER = "licences"

/** Every text file in `assets/licences`, by name. Null: the folder could not be read (T7-Licences error). */
internal fun readLicences(assets: AssetManager): List<Licence>? = runCatching {
    assets.list(FOLDER).orEmpty().filter { it.endsWith(".txt") }.sorted().map { file ->
        val text = assets.open("$FOLDER/$file").bufferedReader().use { it.readText() }
        Licence(file.removeSuffix(".txt").replace('-', ' '), text)
    }
}.getOrNull()?.takeIf { it.isNotEmpty() }

/** T7 · Licence texts, read from the app's own files; nothing is fetched. */
@Composable
internal fun LicencesScreen(context: FeatureContext) {
    val nav = context.nav
    val assets = LocalContext.current.assets
    var licences by remember { mutableStateOf<List<Licence>?>(emptyList()) }
    LaunchedEffect(assets) { licences = withContext(Dispatchers.IO) { readLicences(assets) } }
    val leave = LeaveAction(stringResource(R.string.common_back)) { nav.popBackStack() }
    LoggoutScreen(stringResource(R.string.settings_licences), help = helpButton { nav.navigate(GetHelp()) }, leave = leave) {
        Text(stringResource(R.string.settings_uses_open_source_software_the_licences_are, stringResource(R.string.app_name)))
        val shown = licences
        if (shown == null) {
            StatusBanner(BannerKind.Error, stringResource(R.string.settings_the_licence_texts_could_not_be_read))
            return@LoggoutScreen
        }
        for (licence in shown) {
            Text(licence.title, Modifier.semantics { heading() }, style = LoggoutType.headline)
            Text(licence.text, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.footnote)
        }
    }
}
