package ch.phish.ungoon.features.unlock

import androidx.navigation.NavController
import androidx.navigation.toRoute
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.features.help.GetHelp

/**
 * "Get help" on S6, S8, S9, S10. Came the person from X1 for this module, they go back to it (iOS `dismiss()` inside
 * Get help); otherwise one X1 opens, never a second one on top of another.
 */
internal fun NavController.toHelp(slot: ModuleSlot) {
    val open = runCatching { getBackStackEntry<GetHelp>() }.getOrNull()
    if (open != null && open.toRoute<GetHelp>().slot == slot) {
        popBackStack<GetHelp>(inclusive = false)
    } else {
        navigate(GetHelp(slot)) {
            popUpTo<GetHelp> { inclusive = true }
            launchSingleTop = true
        }
    }
}

/** S10 "Not now", "Close" after Done: the gate and the Get help it was opened from close together (iOS `closeHelp()`). */
internal fun NavController.closeHelp() {
    if (!popBackStack<GetHelp>(inclusive = true)) popBackStack()
}
