package ch.phish.ungoon.features.modules

import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import ch.phish.ungoon.R
import ch.phish.ungoon.app.PrivateScreen
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.Module
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.state.AppCore
import ch.phish.ungoon.ui.components.GetHelpAction
import ch.phish.ungoon.ui.components.ProtectionLook
import kotlinx.coroutines.delay
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

// Names and short texts of modules and levels, shared by every screen of this feature.

@StringRes
internal fun slotNameRes(slot: ModuleSlot): Int = when (slot) {
    ModuleSlot.SOCIAL -> R.string.common_social
    ModuleSlot.GAMING -> R.string.common_gaming
    ModuleSlot.GAMBLING -> R.string.common_gambling
    ModuleSlot.PORN -> R.string.common_porn
    ModuleSlot.CUSTOM_1 -> R.string.common_custom_1
    ModuleSlot.CUSTOM_2 -> R.string.common_custom_2
    ModuleSlot.CUSTOM_3 -> R.string.common_custom_3
}

@StringRes
internal fun kindNameRes(kind: ModuleKind): Int = when (kind) {
    ModuleKind.SOCIAL -> R.string.common_social
    ModuleKind.GAMING -> R.string.common_gaming
    ModuleKind.GAMBLING -> R.string.common_gambling
    ModuleKind.PORN -> R.string.common_porn
    ModuleKind.CUSTOM -> R.string.common_custom
}

/**
 * One rule for the typed label of a custom module (MO-4): it is private words like a note, so every screen that can
 * show it is kept out of screenshots and the recent-apps picture, and only those (Home stays shareable otherwise).
 */
@Composable
internal fun PrivateIfCustom(slots: Collection<ModuleSlot>) {
    if (slots.any { it.kind == ModuleKind.CUSTOM }) PrivateScreen()
}

/** The label typed for a custom module, shown on this phone only (MO-4); otherwise the slot's name. */
@Composable
internal fun moduleName(module: Module?, slot: ModuleSlot): String =
    module?.customLabel?.trim()?.takeIf { it.isNotEmpty() } ?: stringResource(slotNameRes(slot))

@StringRes
internal fun levelNameRes(level: Level): Int = when (level) {
    Level.NUDGE -> R.string.common_pause_first
    Level.COMMIT -> R.string.common_commit
    Level.LOCKDOWN -> R.string.common_lockdown
}

@Composable
internal fun levelName(level: Level): String = stringResource(levelNameRes(level))

@StringRes
internal fun levelDescriptionRes(level: Level): Int = when (level) {
    Level.NUDGE -> R.string.common_opens_after_a_short_pause
    Level.COMMIT -> R.string.common_wait_and_write_a_reason_to_open
    Level.LOCKDOWN -> R.string.common_only_your_partner_or_a_set_date
}

/** One sentence with the module's own numbers (M4). */
@Composable
internal fun levelSummary(module: Module, level: Level): String = when (level) {
    Level.NUDGE -> pluralStringResource(
        R.plurals.common_a_pause_then_you_choose_up_to, module.nudge.openCap, module.nudge.openCap,
    )
    Level.COMMIT -> stringResource(R.string.common_a_wait_that_grows_a_typed_reason, "${module.commit.allowanceMinutes}")
    Level.LOCKDOWN -> stringResource(R.string.common_no_way_in_except_your_partner_or)
}

/** How a dot looks. Unknown (null) claims nothing: never "protected" before the first check. */
internal fun ProtectionStatus?.look(): ProtectionLook = when (this) {
    ProtectionStatus.PROTECTED -> ProtectionLook.Protected
    ProtectionStatus.NOT_PROTECTED, ProtectionStatus.NEEDS_ACCESS -> ProtectionLook.NotProtected
    ProtectionStatus.NEEDS_REPICK -> ProtectionLook.Repick
    ProtectionStatus.CHANGE_PENDING -> ProtectionLook.ChangePending
    ProtectionStatus.OFF -> ProtectionLook.Off
    ProtectionStatus.NO_TARGETS, null -> ProtectionLook.NothingChosen
}

@StringRes
internal fun ProtectionStatus?.textRes(): Int = when (this) {
    ProtectionStatus.PROTECTED -> R.string.common_protected
    ProtectionStatus.NOT_PROTECTED -> R.string.common_not_protected
    ProtectionStatus.NEEDS_ACCESS -> R.string.common_needs_access
    ProtectionStatus.NEEDS_REPICK -> R.string.modules_android_status_repick
    ProtectionStatus.NO_TARGETS -> R.string.common_no_targets_yet
    ProtectionStatus.OFF -> R.string.common_off
    ProtectionStatus.CHANGE_PENDING -> R.string.common_change_pending
    null -> R.string.modules_android_status_checking
}

/** Dates in the phone's zone of the trusted clock, in the app's language. */
internal class Dates(private val zone: ZoneId, private val locale: Locale) {
    private val isGerman = locale.language == "de"

    private fun format(english: String, german: String, at: Instant): String =
        DateTimeFormatter.ofPattern(if (isGerman) german else english, locale).format(at.atZone(zone))

    /** "Thu 4 Dec, 14:02". */
    fun dayTime(at: Instant) = format("EEE d MMM, HH:mm", "EEE d. MMM, HH:mm", at)

    /** "3 Mar 2027". */
    fun day(at: Instant) = format("d MMM yyyy", "d. MMM yyyy", at)

    /** "3 Mar 2027, 14:00". */
    fun dayYearTime(at: Instant) = format("d MMM yyyy, HH:mm", "d. MMM yyyy, HH:mm", at)

    /** "3 March 2027": a lock date is read with the month written out. */
    fun spokenDay(at: Instant) = format("d MMMM yyyy", "d. MMMM yyyy", at)

    fun time(at: Instant) = format("HH:mm", "HH:mm", at)
}

@Composable
internal fun rememberDates(core: AppCore): Dates {
    val locale = LocalConfiguration.current.locales[0]
    val zone = core.device.calendar().zone
    return remember(locale, zone) { Dates(zone, locale) }
}

/** "18 h 40 min", "2 min", "8 s". Rounded up, so "0" never shows while something is left. */
@Composable
internal fun durationText(left: Duration): String {
    val seconds = maxOf(0, left.seconds + if (left.nano > 0) 1 else 0)
    return when {
        seconds >= HOUR -> stringResource(
            R.string.modules_android_hours_minutes, (seconds / HOUR).toInt(), ((seconds % HOUR) / MINUTE).toInt(),
        )
        seconds >= MINUTE -> stringResource(R.string.common_x_min, "${(seconds + MINUTE - 1) / MINUTE}")
        else -> stringResource(R.string.modules_android_seconds, seconds.toInt())
    }
}

private const val MINUTE = 60L
private const val HOUR = 3600L

/** Trusted time, read again every [every]: waits and countdowns change by the clock alone. */
@Composable
internal fun rememberNow(core: AppCore, every: Duration = Duration.ofSeconds(30)): Instant {
    var now by remember(core) { mutableStateOf(core.device.now()) }
    LaunchedEffect(core, every) {
        while (true) {
            delay(every.toMillis())
            now = core.device.now()
        }
    }
    return now
}

/** "Get help", read with what it offers. [onClick] opens X1. */
@Composable
internal fun helpAction(onClick: () -> Unit): GetHelpAction {
    val label = stringResource(R.string.common_get_help)
    val spoken = stringResource(
        R.string.common_x_x_2, label, stringResource(R.string.common_tools_for_a_strong_urge_your_partner),
    )
    return GetHelpAction(label, spoken, onClick)
}
