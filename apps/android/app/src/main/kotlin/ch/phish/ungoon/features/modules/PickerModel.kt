package ch.phish.ungoon.features.modules

import ch.phish.ungoon.blocking.api.AppGroup
import ch.phish.ungoon.blocking.api.InstalledApp
import ch.phish.ungoon.core.rules.ModuleKind

/** The picker's groups. Browsers are their own group: on Android a browser is blocked as an app (M9). */
internal enum class PickerGroup { GAMES, SOCIAL, BROWSERS, OTHER }

internal fun InstalledApp.pickerGroup(): PickerGroup = when {
    isBrowser -> PickerGroup.BROWSERS
    group == AppGroup.GAME -> PickerGroup.GAMES
    group == AppGroup.SOCIAL -> PickerGroup.SOCIAL
    else -> PickerGroup.OTHER
}

/** The group a module of [kind] most likely wants comes first. */
internal fun groupOrder(kind: ModuleKind): List<PickerGroup> = when (kind) {
    ModuleKind.GAMING -> listOf(PickerGroup.GAMES, PickerGroup.SOCIAL, PickerGroup.BROWSERS, PickerGroup.OTHER)
    ModuleKind.SOCIAL -> listOf(PickerGroup.SOCIAL, PickerGroup.BROWSERS, PickerGroup.GAMES, PickerGroup.OTHER)
    ModuleKind.GAMBLING, ModuleKind.PORN ->
        listOf(PickerGroup.BROWSERS, PickerGroup.OTHER, PickerGroup.SOCIAL, PickerGroup.GAMES)
    ModuleKind.CUSTOM -> listOf(PickerGroup.SOCIAL, PickerGroup.GAMES, PickerGroup.BROWSERS, PickerGroup.OTHER)
}

/**
 * M3's choice, pure. Labels and packages live only in memory on this phone; nothing here is stored but the packages
 * of the module, through `Modules`.
 */
internal data class PickerChoice(val installed: List<InstalledApp>, val selected: Set<String>) {
    private val installedPackages = installed.map { it.pkg }.toSet()

    /** Picked earlier, no longer installed: they stay picked, but do not protect anything. */
    val gone: Set<String> get() = selected - installedPackages

    /** A module counts as protected only with at least one installed app (ProtectionResolver). */
    val canSave: Boolean get() = selected.any { it in installedPackages }

    val picksMessagesApp: Boolean get() = installed.any { it.isDefaultSms && it.pkg in selected }

    /** Every browser blocked: helpline websites would not open either. */
    val picksAllBrowsers: Boolean
        get() = installed.filter { it.isBrowser }.let { browsers -> browsers.isNotEmpty() && browsers.all { it.pkg in selected } }

    fun toggle(pkg: String): PickerChoice = copy(selected = if (pkg in selected) selected - pkg else selected + pkg)

    fun selectAll(group: PickerGroup): PickerChoice =
        copy(selected = selected + installed.filter { it.pickerGroup() == group }.map { it.pkg })

    /** Groups in [order], each sorted by label, filtered by [query] (case and accents ignored). */
    fun groups(order: List<PickerGroup>, query: String): List<Pair<PickerGroup, List<InstalledApp>>> {
        val wanted = query.trim().fold()
        val shown = installed.filter { wanted.isEmpty() || it.label.fold().contains(wanted) }
        return order.mapNotNull { group ->
            shown.filter { it.pickerGroup() == group }.sortedBy { it.label.fold() }.takeIf { it.isNotEmpty() }?.let { group to it }
        }
    }
}

private fun String.fold(): String =
    java.text.Normalizer.normalize(lowercase(), java.text.Normalizer.Form.NFD).replace(Regex("\\p{Mn}+"), "")
