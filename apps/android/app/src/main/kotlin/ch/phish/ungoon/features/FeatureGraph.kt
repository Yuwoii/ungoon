package ch.phish.ungoon.features

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.withCode
import ch.phish.ungoon.features.help.helpRoutes
import ch.phish.ungoon.features.modules.modulesRoutes
import ch.phish.ungoon.features.onboarding.onboardingRoutes
import ch.phish.ungoon.features.partner.partnerRoutes
import ch.phish.ungoon.features.settings.settingsRoutes
import ch.phish.ungoon.features.squad.squadRoutes
import ch.phish.ungoon.features.unlock.unlockRoutes
import ch.phish.ungoon.state.AppCore

/**
 * What every feature gets. Only the app core changes this class: something all features need (the app state) becomes
 * a property here, so the `…Routes` functions keep their signature.
 */
class FeatureContext(val nav: NavController, val core: AppCore)

/**
 * All screens of the app, for the one `NavHost`. Each feature owns its package and registers its own screens in its
 * `<Name>Routes.kt`; nobody but the app core edits this file.
 *
 * - A destination is a `@Serializable` type in the feature that owns the screen. Another feature opens it with
 *   `context.nav.navigate(AskPartner(slot))` and uses nothing else from that package. Destinations without arguments
 *   or with a slot may be added freely; changing an existing one concerns everybody who opens it.
 * - **A destination carries slots, ids and levels only. Never a package name, an app label, a typed text or an invite
 *   code**: navigation turns it into a route string that is kept by the system and quoted in error messages. The app a
 *   block screen was about stays in memory, in the app state.
 * - One building block is shared instead of a destination: `features.signin` (P2), put into their own screens by the
 *   supporter path (onboarding) and the partner feature. It registers no destination.
 * - Sheets and dialogs belong to the screen that shows them and need no destination. Get help and the T6 takeover lie
 *   over everything else; the app core decides when.
 */
fun NavGraphBuilder.featureGraph(context: FeatureContext) {
    onboardingRoutes(context)
    modulesRoutes(context)
    unlockRoutes(context)
    partnerRoutes(context)
    squadRoutes(context)
    helpRoutes(context)
    settingsRoutes(context)
}

/** A slot as it travels in a destination. Null for a word this build does not know: show the parent screen then. */
internal fun slotOf(code: String?): ModuleSlot? = code?.let(ModuleSlot.entries::withCode)

/** Stands in until the feature is built. Delete it with the last use. */
@Composable
internal fun PlaceholderScreen() =
    Box(Modifier.fillMaxSize(), Alignment.Center) { Text(stringResource(R.string.app_name)) }
