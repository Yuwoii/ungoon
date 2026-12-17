package ch.phish.ungoon.core.help

import ch.phish.ungoon.core.rules.LocalCalendar
import ch.phish.ungoon.core.rules.LocalDay
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.core.rules.Outcome
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.Instant

/** Why the bundled file was refused. The app then shows only the emergency numbers. */
sealed interface HelplineError {
    /** Not JSON, a field is missing, or a word is unknown. */
    data object Unreadable : HelplineError
    data class UnsupportedVersion(val version: Int) : HelplineError

    /** `checked` is not an ISO day. */
    data class CheckedDate(val text: String) : HelplineError
    data object NoHelplines : HelplineError
    data class DuplicateId(val id: String) : HelplineError
    data class EmptyName(val id: String) : HelplineError

    /** Purpose, hours, audience note or a channel label lacks English or German. */
    data class MissingText(val id: String) : HelplineError
    data class NoModules(val id: String) : HelplineError
    data class NoLanguages(val id: String) : HelplineError
    data class NoChannel(val id: String) : HelplineError
    data class Phone(val id: String) : HelplineError

    /** A link that is not `https` or has no host. */
    data class Link(val id: String) : HelplineError
    data class Mail(val id: String) : HelplineError

    /** A context with no first line, more than one, or a first line that it does not list. */
    data class Primary(val context: HelplineContext) : HelplineError
    data object MissingEmergency : HelplineError
    data object Emergency : HelplineError
}

/**
 * The bundled Swiss helpline file, version 2 (`helplines.json`, SO-5, PF-30). Bundled, never fetched. One bad entry
 * refuses the whole file, so the app never dials or opens something half-valid.
 */
@Serializable
data class HelplineFile(
    val version: Int,
    /** ISO day the entries were last checked against the operators' sites. */
    val checked: String,
    val helplines: List<Helpline>,
    /** Optional only so that a file without it gets its own error. */
    val emergency: HelplineEmergency? = null,
) {
    /**
     * The lines for Get help opened from a module of [kind] (null = anywhere else): the context's first line, then the
     * others in file order.
     */
    fun ordered(kind: ModuleKind?): List<Helpline> {
        val context = HelplineContext(kind)
        val (first, others) = helplines.filter { it.isListed(context) }.partition { context in it.primaryFor }
        return first + others
    }

    val emergencyChannels: List<HelplineChannel> get() = (emergency ?: HelplineEmergency.fallback).channels

    /** Whole days from [checked] to [now]; null when [checked] is not a real day. */
    fun daysSinceChecked(now: Instant, calendar: LocalCalendar): Long? =
        LocalDay.fromWire(checked)?.daysUntil(calendar.day(now))

    /** Older than [maxAgeDays], or unreadable: a release must not ship it (PF-30). */
    fun isStale(now: Instant, calendar: LocalCalendar, maxAgeDays: Int = MAX_AGE_DAYS): Boolean =
        (daysSinceChecked(now, calendar) ?: return true) > maxAgeDays

    internal fun error(): HelplineError? = when {
        version != SUPPORTED_VERSION -> HelplineError.UnsupportedVersion(version)
        LocalDay.fromWire(checked) == null -> HelplineError.CheckedDate(checked)
        helplines.isEmpty() -> HelplineError.NoHelplines
        else -> linesError() ?: primaryError() ?: emergencyError()
    }

    private fun linesError(): HelplineError? {
        val seen = mutableSetOf<String>()
        return helplines.firstNotNullOfOrNull { line ->
            if (seen.add(line.id)) HelplineValidator.error(line) else HelplineError.DuplicateId(line.id)
        }
    }

    private fun primaryError(): HelplineError? = HelplineContext.entries.firstOrNull { context ->
        helplines.filter { context in it.primaryFor }.singleOrNull()?.isListed(context) != true
    }?.let(HelplineError::Primary)

    private fun emergencyError(): HelplineError? {
        val channels = emergency?.channels ?: return HelplineError.MissingEmergency
        val isValid = channels.isNotEmpty() && channels.all {
            it.kind == HelplineChannel.Kind.PHONE && it.isValidPhone && it.label?.isComplete == true
        }
        return if (isValid) null else HelplineError.Emergency
    }

    @Serializable
    private data class VersionProbe(val version: Int)

    companion object {
        const val SUPPORTED_VERSION = 2

        /** Release gate (PF-30). */
        const val MAX_AGE_DAYS = 90
        val requiredLanguages = listOf("en", "de")

        private val json = Json { ignoreUnknownKeys = true }

        /** Reads and checks the file. Another version is refused as such, whatever else it holds. */
        fun decode(text: String): Outcome<HelplineFile, HelplineError> = try {
            val version = json.decodeFromString<VersionProbe>(text).version
            if (version != SUPPORTED_VERSION) {
                Outcome.Refused(HelplineError.UnsupportedVersion(version))
            } else {
                val file = json.decodeFromString<HelplineFile>(text)
                file.error()?.let { Outcome.Refused(it) } ?: Outcome.Success(file)
            }
        } catch (_: IllegalArgumentException) {
            Outcome.Refused(HelplineError.Unreadable)
        }
    }
}

/**
 * What Get help shows. [emergency] is never empty; [file] is null when the bundled file is missing or damaged, and the
 * app then shows no helpline at all.
 */
data class HelplineCatalog(val file: HelplineFile?, val emergency: List<HelplineChannel>) {
    fun ordered(kind: ModuleKind?): List<Helpline> = file?.ordered(kind).orEmpty()

    companion object {
        fun load(text: String?): HelplineCatalog {
            val file = text?.let { HelplineFile.decode(it).valueOrNull }
            return HelplineCatalog(file, file?.emergencyChannels ?: HelplineEmergency.fallback.channels)
        }
    }
}
