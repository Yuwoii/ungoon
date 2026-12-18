package ch.phish.ungoon.core.blocking

/**
 * What the phone says about itself right now. `:blocking` fills it and reads it again on every change of a default app
 * (a new launcher or dialer must be safe at once). Facts stay on the phone.
 */
data class SystemFacts(
    /** This build's own package. */
    val ownPackage: String,
    /** The HOME role and every other app that handles HOME; the settings app may be one of them (see [launchers]). */
    val home: Set<String>,
    /** Default and system dialer, in-call screen, emergency information. */
    val phone: Set<String> = emptySet(),
    /** Whatever opens the settings, usage-access and battery screens, makers' security apps included. */
    val settings: Set<String> = emptySet(),
    /** Package installer and permission controller: uninstalling must stay possible. */
    val installers: Set<String> = emptySet(),
    /** Enabled keyboards. */
    val inputMethods: Set<String> = emptySet(),
    /** Google Play services, credential manager. */
    val signIn: Set<String> = emptySet(),
    /** Default alarm clock. */
    val clock: Set<String> = emptySet(),
    /** Enabled accessibility services. */
    val accessibility: Set<String> = emptySet(),
) {
    internal val all: Sequence<Set<String>>
        get() = sequenceOf(home, phone, settings, installers, inputMethods, signIn, clock, accessibility)

    /**
     * The apps whose screen really is the home screen. Settings handles HOME too, as a stand-in until a launcher is
     * ready, but beside a blocked app in split screen it is an ordinary app.
     */
    val launchers: Set<String>
        get() = (home - settings - BlockPolicy.SETTINGS).ifEmpty { home }

    /**
     * Home and settings must always be found. When the system answered nothing (it happens right after boot), the
     * [previous] facts stay in force, so a failed lookup never makes the home screen blockable.
     */
    fun orLastKnown(previous: SystemFacts?): SystemFacts = copy(
        home = home.ifEmpty { previous?.home.orEmpty() },
        settings = settings.ifEmpty { previous?.settings.orEmpty() },
        phone = phone.ifEmpty { previous?.phone.orEmpty() },
    )

    override fun toString(): String = "SystemFacts(${all.sumOf { it.size }} packages)"
}

/**
 * Apps that are never blocked, whatever a list or a level says (map-ios 7.1). Asked by the picker (hide them), when the
 * list of blocked apps is built, and again right before the block screen shows.
 */
object BlockPolicy {
    internal const val SETTINGS = "com.android.settings"
    private const val OWN_BASE = "ch.phish.ungoon"

    /** Build variants of this app. Not every name below the base: the spike's test app must stay blockable. */
    private val ownSuffixes = listOf("", ".debug", ".beta", ".staging", ".benchmark")

    private val phone = setOf(
        "com.android.phone",
        "com.android.server.telecom",
        "com.android.incallui",
        // Samsung's call screen: neither the default phone app nor a DIAL handler, so no lookup finds it.
        "com.samsung.android.incallui",
        "com.android.emergency",
        "com.google.android.apps.safetyhub",
    )

    /** Works even when a lookup fails. Makers rename some of these, so [SystemFacts] stays the main source. */
    private val always = ownSuffixes.mapTo(mutableSetOf()) { OWN_BASE + it } + phone + setOf(
        "android",
        "com.android.systemui",
        SETTINGS,
        "com.android.permissioncontroller",
        "com.google.android.permissioncontroller",
        "com.android.packageinstaller",
        "com.google.android.packageinstaller",
        "com.android.credentialmanager",
        "com.google.android.gms",
    )

    fun isNeverBlocked(pkg: String, systemFacts: SystemFacts): Boolean =
        pkg in always || pkg == systemFacts.ownPackage || systemFacts.all.any { pkg in it }

    /** A call or the emergency screen: nothing may be started on top of it. */
    internal fun isPhone(pkg: String, systemFacts: SystemFacts): Boolean = pkg in phone || pkg in systemFacts.phone

    /** [packages] without the ones that are never blocked. */
    fun blockable(packages: Set<String>, systemFacts: SystemFacts): Set<String> =
        packages.filterNotTo(mutableSetOf()) { isNeverBlocked(it, systemFacts) }
}
