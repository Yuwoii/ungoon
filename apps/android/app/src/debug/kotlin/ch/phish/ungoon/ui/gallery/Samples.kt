package ch.phish.ungoon.ui.gallery

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import ch.phish.ungoon.R
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleKind
import ch.phish.ungoon.ui.components.BannerKind
import ch.phish.ungoon.ui.components.BlockScreenContent
import ch.phish.ungoon.ui.components.BlockScreenState
import ch.phish.ungoon.ui.components.BrandMark
import ch.phish.ungoon.ui.components.BreathingRing
import ch.phish.ungoon.ui.components.CardList
import ch.phish.ungoon.ui.components.CardTone
import ch.phish.ungoon.ui.components.CheckRow
import ch.phish.ungoon.ui.components.CodeDisplay
import ch.phish.ungoon.ui.components.CompactButton
import ch.phish.ungoon.ui.components.CompactButtonRow
import ch.phish.ungoon.ui.components.CountdownRing
import ch.phish.ungoon.ui.components.DestructiveButton
import ch.phish.ungoon.ui.components.DialogContent
import ch.phish.ungoon.ui.components.EmptyState
import ch.phish.ungoon.ui.components.ErrorState
import ch.phish.ungoon.ui.components.FieldCounter
import ch.phish.ungoon.ui.components.GetHelpAction
import ch.phish.ungoon.ui.components.GetHelpButton
import ch.phish.ungoon.ui.components.GetHelpLink
import ch.phish.ungoon.ui.components.HelplineChannel
import ch.phish.ungoon.ui.components.HelplineRow
import ch.phish.ungoon.ui.components.HelplineState
import ch.phish.ungoon.ui.components.IconAction
import ch.phish.ungoon.ui.components.IconTile
import ch.phish.ungoon.ui.components.InfoItem
import ch.phish.ungoon.ui.components.InfoList
import ch.phish.ungoon.ui.components.KindIcon
import ch.phish.ungoon.ui.components.LeaveAction
import ch.phish.ungoon.ui.components.LevelBadge
import ch.phish.ungoon.ui.components.LevelCard
import ch.phish.ungoon.ui.components.LevelCardState
import ch.phish.ungoon.ui.components.LevelGlyph
import ch.phish.ungoon.ui.components.LoadingRow
import ch.phish.ungoon.ui.components.LoggoutCard
import ch.phish.ungoon.ui.components.LoggoutScreen
import ch.phish.ungoon.ui.components.LoggoutTabBar
import ch.phish.ungoon.ui.components.LoggoutTextField
import ch.phish.ungoon.ui.components.ModuleRow
import ch.phish.ungoon.ui.components.ModuleRowState
import ch.phish.ungoon.ui.components.OfflineState
import ch.phish.ungoon.ui.components.PersonRow
import ch.phish.ungoon.ui.components.PrimaryButton
import ch.phish.ungoon.ui.components.ProtectionLabel
import ch.phish.ungoon.ui.components.ProtectionLook
import ch.phish.ungoon.ui.components.QuietButton
import ch.phish.ungoon.ui.components.RadioCard
import ch.phish.ungoon.ui.components.RadioCardGroup
import ch.phish.ungoon.ui.components.SecondaryButton
import ch.phish.ungoon.ui.components.SectionLabel
import ch.phish.ungoon.ui.components.SegmentedChoice
import ch.phish.ungoon.ui.components.SettingRow
import ch.phish.ungoon.ui.components.SheetContent
import ch.phish.ungoon.ui.components.StatusBanner
import ch.phish.ungoon.ui.components.SwitchRow
import ch.phish.ungoon.ui.components.TabBadge
import ch.phish.ungoon.ui.components.TabItem
import ch.phish.ungoon.ui.components.UiAction
import ch.phish.ungoon.ui.theme.LoggoutTheme
import ch.phish.ungoon.ui.theme.LoggoutType
import ch.phish.ungoon.ui.theme.Spacing

/** Sample texts in both languages. Not the app's strings: this file never ships. */
class Words(private val german: Boolean) {
    fun t(en: String, de: String) = if (german) de else en

    val help = GetHelpAction(
        t("Get help", "Hilfe holen"),
        t(
            "Get help. Tools for a strong urge, your partner and helplines.",
            "Hilfe holen. Werkzeuge gegen starken Drang, dein Partner und Beratungsstellen.",
        ),
    ) {}

    fun level(level: Level) = when (level) {
        Level.NUDGE -> t("Pause first", "Erst Pause")
        Level.COMMIT -> "Commit"
        Level.LOCKDOWN -> "Lockdown"
    }

    fun levelDescription(level: Level) = when (level) {
        Level.NUDGE -> t("Opens after a short pause.", "Öffnet nach einer kurzen Pause.")
        Level.COMMIT -> t("Wait and write a reason to open.", "Warten und einen Grund schreiben, um zu öffnen.")
        Level.LOCKDOWN -> t(
            "Only your partner or a set date can open it.",
            "Nur dein Partner oder ein festes Datum kann es öffnen.",
        )
    }
}

/** @property fullScreen fills the screen itself; the others get a margin on the app's ground colour */
class GallerySample(val name: String, val fullScreen: Boolean = false, val content: @Composable Words.() -> Unit)

private val none = {}

@Composable
private fun Stack(content: @Composable () -> Unit) =
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s)) { content() }

private fun Words.module(
    kind: ModuleKind,
    name: String,
    level: Level?,
    streak: String?,
    look: ProtectionLook,
    lookText: String,
    detail: String? = null,
    lockedUntil: String? = null,
) = ModuleRowState(
    kind, name, level, level?.let(::level).orEmpty(), level?.let(::levelDescription), streak, look, lookText,
    detail, lockedUntil, listOfNotNull(name, level?.let(::level), streak, lookText).joinToString(), detail ?: lockedUntil,
)

@Composable
private fun Words.Modules() = CardList(
    listOf(
        module(
            ModuleKind.SOCIAL, t("Social", "Social Media"), Level.NUDGE, t("5 d", "5 T"),
            ProtectionLook.NotProtected, t("Not protected", "Nicht geschützt"),
        ),
        module(
            ModuleKind.GAMBLING, t("Gambling", "Glücksspiel"), Level.LOCKDOWN, t("41 d", "41 T"),
            ProtectionLook.Protected, t("Protected", "Geschützt"),
            lockedUntil = t("Locked until 3 Mar 2027", "Gesperrt bis 3. März 2027"),
        ),
        module(
            ModuleKind.GAMING, "Gaming", Level.COMMIT, t("3 d", "3 T"),
            ProtectionLook.ChangePending, t("Change pending", "Änderung ausstehend"),
            detail = t("18 of 30 min left", "Noch 18 von 30 Min. übrig"),
        ),
        module(
            ModuleKind.CUSTOM, t("Night shopping", "Nächtliches Onlineshopping"), null, null,
            ProtectionLook.Off, t("Off", "Aus"),
        ),
    ).map { state -> { ModuleRow(state, none) } },
)

private fun Words.tabs() = listOf(
    TabItem(t("Home", "Übersicht"), R.drawable.ic_home, R.drawable.ic_home_filled),
    TabItem(
        "Partner", R.drawable.ic_people, R.drawable.ic_people_filled,
        TabBadge("2", t("2 requests", "2 Anfragen")),
    ),
    TabItem(t("Settings", "Einstellungen"), R.drawable.ic_settings, R.drawable.ic_settings_filled),
)

val gallerySamples: List<GallerySample> = listOf(
    GallerySample("home", fullScreen = true) {
        LoggoutScreen(
            title = "Loggout",
            help = help,
            actions = { IconAction(R.drawable.ic_add, t("Add module", "Modul hinzufügen"), none) },
            bottomBar = { LoggoutTabBar(tabs(), 0, {}) },
        ) {
            StatusBanner(
                BannerKind.Error,
                t("Social is not protected.", "Social Media ist nicht geschützt."),
                message = t("Blocking was switched off.", "Das Blockieren wurde ausgeschaltet."),
                action = UiAction(t("Fix it", "Beheben"), none),
            )
            SectionLabel(t("Your modules", "Deine Module"))
            Modules()
        }
    },
    GallerySample("inner-screen", fullScreen = true) {
        LoggoutScreen(
            title = t("Gambling level", "Stufe für Glücksspiel"),
            help = help,
            leave = LeaveAction(t("Back", "Zurück"), onClick = none),
        ) {
            LevelCards()
            PrimaryButton(t("Make stricter now", "Jetzt strenger machen"), none)
        }
    },
    GallerySample("buttons") {
        Stack {
            PrimaryButton(t("Continue", "Mit Benachrichtigungen weitermachen"), none)
            PrimaryButton(t("Send", "Senden"), none, enabled = false)
            PrimaryButton(t("Send", "Senden"), none, loadingText = t("Sending…", "Wird gesendet …"))
            SecondaryButton(t("Keep Lockdown", "Lockdown behalten"), none)
            DestructiveButton(t("Erase notes and photos", "Notizen und Fotos unwiderruflich löschen"), none)
            DestructiveButton(t("Delete account", "Konto löschen"), none, prominent = true)
            QuietButton(t("Not now", "Jetzt nicht"), none)
        }
    },
    GallerySample("get-help") {
        Stack {
            GetHelpButton(help)
            LoggoutCard { GetHelpLink(help) }
        }
    },
    GallerySample("cards") {
        Stack {
            val text = t("Pick a vice and what to block.", "Wähle ein Laster und was blockiert werden soll.")
            for (tone in CardTone.entries) {
                LoggoutCard(tone = tone) {
                    Text(t("Protect your first app", "Schütze deine erste App"), style = LoggoutType.headline)
                    Text(text, color = LoggoutTheme.colors.textSecondary, style = LoggoutType.subhead)
                }
            }
        }
    },
    GallerySample("module-rows") { Modules() },
    // Large, so that a wrong dot or colour changes thousands of pixels.
    GallerySample("signals") {
        Stack {
            for (level in Level.entries) LevelGlyph(level, dot = 40.dp)
            val density = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(density.density * 2, density.fontScale)) {
                for (look in ProtectionLook.entries) ProtectionLabel(look, "${look.ordinal + 1}")
            }
        }
    },
    GallerySample("levels") {
        Stack {
            for (level in Level.entries) LevelBadge(level, level(level), "Level ${level(level)}")
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.xs)) {
                for (kind in ModuleKind.entries) KindIcon(kind)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.m), verticalAlignment = Alignment.CenterVertically) {
                KindIcon(ModuleKind.GAMING, side = 56.dp)
                BrandMark(side = 56.dp)
            }
        }
    },
    GallerySample("banners") {
        Stack {
            StatusBanner(BannerKind.Info, t("No opens left today.", "Heute sind keine Öffnungen mehr übrig."))
            StatusBanner(
                BannerKind.Success,
                t("Open for 10 minutes", "Für 10 Minuten geöffnet"),
                message = t("It closes by itself.", "Es schliesst sich von selbst."),
            )
            StatusBanner(
                BannerKind.Warning,
                t("Blocking needs access.", "Das Blockieren braucht Zugriff."),
                action = UiAction(t("Allow…", "Berechtigung erteilen …"), none),
            )
            StatusBanner(
                BannerKind.Error,
                t("Social is not protected.", "Social Media ist nicht geschützt."),
                action = UiAction(t("Fix it", "Beheben"), none),
            )
        }
    },
    GallerySample("level-cards") { LevelCards() },
    GallerySample("choices") {
        Stack {
            SegmentedChoice(listOf("5 min", "15 min", "30 min", "60 min"), 1, {})
            SegmentedChoice(
                listOf(t("Work", "Arbeit"), t("Talking to someone", "Gespräch mit jemandem"), t("Other", "Anderes")), 0, {},
            )
            RadioCardGroup {
                val one = t("Add a partner first", "Zuerst einen Partner hinzufügen")
                RadioCard(one, t("They can open it for you.", "Er kann es für dich öffnen."), true, none)
                RadioCard(t("Set a lock period", "Sperrfrist festlegen"), null, false, none)
            }
        }
    },
    GallerySample("text-fields") {
        Stack {
            LoggoutTextField("", {}, t("Invite code", "Einladungscode"), placeholder = "K7P2-XQ9M")
            LoggoutTextField(
                t("My cousin sent me a photo", "Meine Cousine hat mir ein Foto geschickt"), {},
                t("Why do you want to open it?", "Warum möchtest du es öffnen?"),
                counter = FieldCounter("25 / 15", t("25 of at least 15 characters", "25 von mindestens 15 Zeichen")),
                minLines = 3,
            )
            LoggoutTextField(
                "K7P2", {}, t("Invite code", "Einladungscode"),
                error = t("This code does not work.", "Dieser Code funktioniert nicht. Frag nach einem neuen."),
            )
        }
    },
    GallerySample("countdown") {
        CountdownRing("7:42", 0.77f, t("8 minutes left", "noch 8 Minuten"), caption = t("until it opens", "bis zur Öffnung"))
    },
    GallerySample("breathing") { BreathingRing(true, t("breathe in", "einatmen")) },
    GallerySample("empty-state") {
        EmptyState(
            R.drawable.ic_people,
            t("No partner yet", "Noch kein Partner"),
            t(
                "Someone you trust can open a lock for you.",
                "Eine Vertrauensperson kann eine Sperre für dich öffnen.",
            ),
            action = UiAction(t("Invite someone", "Jemanden einladen"), none),
        )
    },
    GallerySample("offline-and-error") {
        Stack {
            OfflineState(
                t("You're offline", "Du bist offline"),
                t("Partner features need a connection.", "Partnerfunktionen brauchen eine Verbindung."),
                UiAction(t("Try again", "Erneut versuchen"), none),
            )
            ErrorState(
                t("That didn't work", "Das hat nicht geklappt"),
                t("The server did not answer.", "Der Server hat nicht geantwortet."),
                UiAction(t("Try again", "Erneut versuchen"), none),
            )
            LoadingRow(t("Sending…", "Wird gesendet …"))
        }
    },
    GallerySample("code") { CodeDisplay("K7P2-XQ9M") },
    GallerySample("rows") {
        CardList(
            listOf(
                { PersonRow("Anna Keller", t("last check-in 2 min ago", "letzte Meldung vor 2 Min."), onClick = none) },
                {
                    PersonRow(
                        "Sam", t("You support Sam", "Du unterstützt Sam"),
                        look = ProtectionLook.Protected, lookText = t("All good", "Alles in Ordnung"),
                    )
                },
                { PersonRow("Wilma Wagner", null) },
                { SettingRow(t("Lock period", "Sperrfrist"), value = t("until 3 Mar 2027", "bis 3. März 2027"), onClick = none) },
                { SettingRow("Version", value = "1.0") },
                {
                    SwitchRow(
                        t("Discreet notifications", "Diskrete Benachrichtigungen"), true, {},
                        description = t("No module names on the lock screen", "Keine Modulnamen auf dem Sperrbildschirm"),
                    )
                },
                { SwitchRow(t("Share my streak", "Meine Serie teilen"), false, {}) },
                { SettingRow(t("Delete account", "Konto löschen"), destructive = true, onClick = none) },
            ),
        )
    },
    GallerySample("check-rows") {
        val icons = listOf(R.drawable.ic_social, R.drawable.ic_gaming, R.drawable.ic_custom)
        val names = listOf(t("Chat", "Nachrichten"), t("Puzzle", "Rätselspiel"), t("Video", "Videos und Livestreams"))
        CardList(
            names.mapIndexed { index, name ->
                {
                    CheckRow(
                        name, index < 2, {},
                        description = t("Already in Gaming", "Schon in Gaming").takeIf { index == 1 },
                        enabled = index != 1,
                    ) { IconTile(icons[index]) }
                }
            },
        )
    },
    GallerySample("helplines") {
        LoggoutCard {
            HelplineRow(
                HelplineState(
                    "Die Dargebotene Hand · 143", "Die Dargebotene Hand, 1 4 3", t("For everyone", "Für alle"),
                    t("Talk about anything that weighs on you.", "Sprich über alles, was dich belastet."),
                    t("Every day, 24 h", "Täglich, 24 Std."), t("Every day, around the clock", "Täglich rund um die Uhr"),
                    listOf(
                        HelplineChannel(t("Call", "Anrufen"), t("Call 1 4 3", "1 4 3 anrufen"), R.drawable.ic_call, none),
                        HelplineChannel("Chat", t("Chat with 1 4 3", "Chat mit 1 4 3"), onClick = none),
                        HelplineChannel(t("Write", "Schreiben"), t("Write to 1 4 3", "1 4 3 schreiben"), onClick = none),
                        HelplineChannel(
                            t("Website (German)", "Website (Deutsch)"), t("Website (German) of 1 4 3", "Website (Deutsch) von 1 4 3"),
                            onClick = none,
                        ),
                    ),
                ),
            )
            CompactButtonRow {
                for (number in listOf("144", "112")) {
                    CompactButton(t("Call $number", "$number anrufen"), none, urgent = true, icon = R.drawable.ic_call)
                }
            }
        }
    },
    GallerySample("info-list") {
        LoggoutCard {
            Text(t("What your partner sees", "Was dein Partner sieht"), style = LoggoutType.headline)
            InfoList(
                listOf(
                    InfoItem(t("Levels and streaks", "Stufen und Serien")),
                    InfoItem(
                        t("How often you asked", "Wie oft du gefragt hast"),
                        detail = t("Never which app it was", "Nie, welche App es war"),
                    ),
                    InfoItem(t("App names stay here", "App-Namen bleiben hier"), R.drawable.ic_porn),
                ),
            )
        }
    },
    GallerySample("sheet") {
        SheetContent(t("Leave the squad?", "Gruppe verlassen?"), t("Close", "Schliessen"), none) {
            Text(t("You can join again in 30 days.", "Du kannst in 30 Tagen wieder beitreten."))
            DestructiveButton(t("Leave", "Gruppe verlassen"), none)
        }
    },
    GallerySample("dialog") {
        DialogContent(
            t("Delete your account?", "Möchtest du dein Konto wirklich löschen?"),
            t("Blocking stays on. This cannot be undone.", "Das Blockieren bleibt an. Das lässt sich nicht rückgängig machen."),
            UiAction(t("Delete account", "Konto löschen"), none),
            UiAction(t("Cancel", "Abbrechen"), none),
            destructive = true,
        )
    },
    GallerySample("block-screen", fullScreen = true) {
        BlockScreenContent(
            BlockScreenState(
                t("Gaming: wait, then say why", "Gaming: warte, dann sag warum"),
                t(
                    "Write a reason while you wait. Then it opens for 10 min.",
                    "Schreibe einen Grund, während du wartest. Dann öffnet es für 10 Min.",
                ),
                UiAction(t("Close", "Schliessen"), none),
                UiAction(t("Give a reason to open", "Grund zum Öffnen angeben"), none),
                help,
            ),
        )
    },
)

@Composable
private fun Words.LevelCards() = RadioCardGroup {
    val summaries = mapOf(
        Level.NUDGE to t("A pause, then you choose. Up to 10 opens a day.", "Eine Pause, dann entscheidest du. Bis zu 10 Öffnungen am Tag."),
        Level.COMMIT to t(
            "A wait that grows, a typed reason, 30 min of opens a day.",
            "Eine wachsende Wartezeit, ein getippter Grund, 30 Min. Öffnungen am Tag.",
        ),
        Level.LOCKDOWN to t(
            "No way in except your partner or the end of a lock period.",
            "Kein Weg hinein, ausser über deinen Partner oder das Ende einer Sperrfrist.",
        ),
    )
    for (level in Level.entries) {
        val summary = summaries.getValue(level)
        val state = LevelCardState(
            level, level(level), levelDescription(level), summary,
            note = t("(current)", "(aktuell)").takeIf { level == Level.COMMIT },
            spoken = "${level(level)}. ${levelDescription(level)} $summary",
        )
        LevelCard(state, level == Level.LOCKDOWN, none)
    }
}
