---
type: plan
status: draft
created: 2026-12-15
updated: 2026-12-15
project: Ungoon
aliases: ["Legal and review pack", "Step R2-9", "R2-9"]
tags: [ungoon, roadmap, round-2, legal, privacy, app-review]
---
# Legal and review pack (R2-9)

> [!warning] Draft. Not legal advice. Every legal claim needs owner and legal review
> Written by an agent on the NUC on 2026-12-15 for step **R2-9** of [[10 Round 2 to release]]. The owner's decisions of 2026-12-15 (callout below) are marked ✅; everything else is a draft. Every sentence about law (Swiss nDSG / revFADP, GDPR, Swiss gambling law) is a **reading to be checked**, marked **LEGAL REVIEW**. Apple facts carry a source and access date; anything not confirmed is **UNVERIFIED**. No facts were invented: where a value is unknown there is a `{{PLACEHOLDER}}`.
> **Final only in R2-12**, after Squads (R2-11) are built, because Squads add data ([[10 Round 2 to release]] R2-9 item 1, R2-12 item 1).

> [!success] ✅ Owner decisions 2026-12-15 (later): the §8 questions and the "Sensitive Info" label question are answered
> 1. **Minimum age** in the policy = **the App Store age rating** (no separate number; §1 point 10, §3).
> 2. **L2, module kinds shared with a partner:** the owner left it to our recommendation; **adopted:** an **explicit, separate consent step** before any module kind is shared with a partner (when I ask someone to be my partner, and when a kind is first shared later), withdrawable in Settings. Without consent the partner sees no module kinds. Design in §1 L2; screens in [[05 User Flows]] P10 and [[06 Wireframes]]; build step **R2-13** in [[10 Round 2 to release]]. **✅ Confirmed 2026-12-15 (owner, batch 5):** ask before pairing, ask once more per new kind of module, alerts but only the overall state without consent, switch in Settings. Wording and technical rules stay Proposed.
> 3. **Privacy label: Sensitive Info = Yes** (module kind and Weekly mood; honest choice). **Diagnostics → Other Diagnostic Data = Yes** (heartbeats: app version, shield counts, web blocker state, auth status), matching `PrivacyInfo.xcprivacy`; **Crash Data and Performance Data = No**. The repo draft `docs/APPLE-ACCOUNT-DAY.md` was fixed by the orchestrator (commit `2e1145d`). §2.
> 4. **App Review demo:** a **video** of the partner and squad flows plus the single-user path the reviewer can do with their own Apple ID. **No demo accounts in the hosted database.** §4.
> 5. **Legal text reviewer: the owner** (no lawyer). **Controller: the owner as a private person**; name, address and contact stay placeholders for the owner to fill. The **LEGAL REVIEW** marks below stay as the owner's check list.

> [!info] Sources read for this pack (2026-12-15)
> [[04 PRD]] PR-1 … PR-6, NFR-7, Q13 · [[11 Squads]] §5, §6, §8, §10, D12, D14, D15 · [[10 Round 2 to release]] R2-0, R2-9, R2-12 · [[03 Tech Architecture]] §6.3, §6.4 · [[research/platform-facts]] PF-29, PF-30 · repo `~/ungoon` (read-only): `docs/APPLE-ACCOUNT-DAY.md` §12 step 5, `backend/privacy-allowlist.json` (squads worktree `~/ungoon-wt/squads`, which already holds the Squads K1 columns), `docs/privacy/squads-label-and-policy-draft.md` (squads worktree), `apps/ios/App/Resources/PrivacyInfo.xcprivacy`, `apps/ios/App/Resources/helplines.json`, `apps/ios/App/Sources/Services/Live/AppleSignInCoordinator.swift:25`.
> Web (all accessed 2026-12-15): [Apple age ratings values and definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/), [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/), [App privacy details](https://developer.apple.com/app-store/app-privacy-details/), [Supabase DPA](https://supabase.com/legal/dpa), [sos-spielsucht.ch contact](https://www.sos-spielsucht.ch/de/kontakt/), [147.ch](https://www.147.ch/de/).

**Contents:** [1. Privacy policy draft](#1-privacy-policy-draft-en--de) · [2. App Privacy label](#2-app-store-privacy-label-nutrition-label) · [3. Age rating](#3-age-rating-questionnaire-draft) · [4. App Review notes](#4-app-review-notes-draft) · [5. Helplines](#5-helplines-freshness-status) · [6. ESBK/Gespa email](#6-esbkgespa-licence-email-draft-german) · [7. NFR-7 replacement](#7-nfr-7-replacement-proposal) · [8. Open questions](#8-open-questions-for-the-owner)

---

## 1. Privacy policy draft (EN + DE)

**How to use it.** The policy lists exactly what `backend/privacy-allowlist.json` allows (PR-6). Any schema change → change this text in the same change. **`{{CONTACT_EMAIL}}` = `support@loggout.com`** (owner 2026-12-16: a loggout domain with Cloudflare Email Routing, as for chat-recap; the mailbox name is our choice; **not live yet**: `loggout.com` is on Cloudflare since 2026-12-16, but its mail records still point to IONOS). Placeholders: `{{APP}}` (product name = **Loggout**, ✅ 2026-12-16), `{{CONTROLLER_NAME}}`, `{{CONTROLLER_ADDRESS}}`, `{{CONTACT_EMAIL}}`, `{{POLICY_URL}}`, `{{MIN_AGE}}` (= the App Store age rating, ✅ 2026-12-15), `{{EFFECTIVE_DATE}}`. The owner fills them; the agent does not. Controller = the owner as a private person (✅ 2026-12-15).

**Points marked for LEGAL REVIEW before publishing:**
- **L1** Legal basis for normal use = performance of the contract (GDPR Art. 6(1)(b)); under the Swiss nDSG a private controller needs no legal basis as such but must respect the processing principles (nDSG Art. 6) and needs a justification for disclosing sensitive data to third parties (nDSG Art. 30, 31). Reading only.
- **L2** Whether module kinds (for example "Gambling" or "Porn") and the Weekly mood are **health data** / "besonders schützenswerte Personendaten" (nDSG Art. 5 lit. c; GDPR Art. 9). If yes, they likely need **explicit consent** (GDPR Art. 9(2)(a); nDSG Art. 6 para. 7). The mood is opt-in (K6). Module kinds reach the server only when paired (ST-3, PA-4).
  - **✅ 2026-12-15 (owner adopted our recommendation): a separate, explicit consent step for module kinds** (build step R2-13). **Behaviour ✅ confirmed by the owner 2026-12-15 (batch 5)**; wording (EN and DE in [[06 Wireframes]] P10) and the detailed rules ([[04 PRD]] PA-8) are Proposed:
    - **When:** before any module kind is shared with a partner: (a) when I ask someone to be my partner (before P3 makes an invite, and before a PA-7 partner-back request), and (b) when a module kind is **first** shared later (I turn on a module whose kind my partner has not seen yet). Screen **P10** ([[05 User Flows]] §1 P, [[06 Wireframes]]).
    - **What it says:** which kinds the partner will see (for example "Gambling: Lockdown"), that a kind can show what I am working on, and that I can stop it any time in Settings. Two equal buttons: "Show module kinds" / "Don't show kinds". Not pre-ticked; pairing works either way.
    - **Without consent or after withdrawal:** the partner sees the **"overall state only" view** that the backend already has (`profiles.partner_view = 'overall'`: `partner_modules()` returns aggregates without module kinds, change kinds or levels; pushes say "a module", [[03 Tech Architecture]] §6.4, §7). Nothing is hidden that the partner needs for alerts: tamper, silence and unlock requests still reach them, without the kind. The module is **not** hidden from the partner (hiding it would silence tamper alerts).
    - **Withdraw:** Settings → Privacy (T7) row "Show module kinds to {partner}". Off → `partner_view = 'overall'` at once; the partner's next read has no kinds. Notifications already delivered cannot be taken back. The consent also ends when the pairing ends.
    - **Already paired before the update (Proposed):** they never consented, so everyone is set to the overall state first and then asked once; no answer means no kinds.
    - **Server side true since 2026-12-15** (R2-13 deployed, [[03 Tech Architecture]] §7). The consent screens ship in build 10; do not publish the policy before that build is out and checked on two phones.
    - **Open for LEGAL REVIEW:** (i) the server still **stores** module kinds in my own rows while paired (needed to route requests per module); only the partner's read path drops them. Whether storage itself needs the same consent is not checked. (ii) Whether a consent record (time and text version) must be kept to prove consent (GDPR Art. 7(1)); a new column would need the allowlist (PR-1). (iii) L3 below.
- **L3** Minors: GDPR Art. 8 sets a parental-consent age (16 by default, member states may lower it to 13) for consent-based offers of information society services to children. **It now applies:** since L2 (2026-12-15) sharing module kinds with a partner is consent-based, and the minimum age follows the store rating (likely 13+, §3), so 13–15-year-olds in the EU could give a consent that may need a parent. Not checked.
- **L4** Transfers: Supabase's DPA includes the EU Standard Contractual Clauses (Commission Decision (EU) 2021/914) with a Swiss Addendum and says acceptance of the agreement has the same effect as signing the SCCs ([Supabase DPA](https://supabase.com/legal/dpa), accessed 2026-12-15). Which Supabase entity contracts and in which country is **not named on that page** (UNVERIFIED). Subprocessors: [supabase.com/legal/customer-resources/subprocessor-list](https://supabase.com/legal/customer-resources/subprocessor-list) (not read).
- **L5** Whether the owner as a private individual needs a Swiss representative / EU representative (GDPR Art. 27) when offering the app in the EU. Not checked.
- **L6** Retention periods marked *Proposed* in the PRD (90 days for requests, tamper events and "hard moment" messages; 1 h for failed invite attempts) must be decided before the policy states them as fact (R2-9 question 2).

### 1a. English

> **Privacy policy for {{APP}}**
> Effective {{EFFECTIVE_DATE}}. Contact: {{CONTACT_EMAIL}}.
>
> **1. Who is responsible.** {{CONTROLLER_NAME}}, {{CONTROLLER_ADDRESS}} ("we") is responsible for the processing described here. Contact for all privacy questions: {{CONTACT_EMAIL}}.
>
> **2. The short version.** {{APP}} helps you limit your own use of apps and websites. The apps, websites and categories you pick are kept by Apple's Screen Time on your iPhone as opaque tokens. **We never receive which apps, websites, domains or categories you block or open.** Our server only stores what a partner or squad needs: your account, your display name, pairings, requests, protection states as levels and counts, streak numbers and, if you join a squad, your squad activity. We use no advertising, no tracking and no third-party analytics.
>
> **3. What never leaves your phone to us.** Your app, website and category picks; your own website list; names you give a Custom module; your "why" notes, photos and videos; reasons you type; urge answers and feelings; which helpline you open. These items can be part of your normal iPhone or iCloud backup, which Apple runs and we never see; "why" photos and videos are left out of that backup.
>
> **4. What we process and why.**
> - **Account.** You sign in with Apple. Apple gives us a stable account identifier and, if you allow it, your name. We do not ask Apple for your email address. We create a random account ID. *(LEGAL/TECH CHECK: whether Supabase Auth still stores an email address from Apple's token is UNVERIFIED.)*
> - **Display name.** The name you choose (1–30 characters). Your partner and, if you join a squad, up to 7 squad members see it, and it appears in notifications.
> - **Device data.** A random ID that {{APP}} creates for each installation (not a hardware ID), the push token Apple issues for {{APP}}, and a regular status signal ("heartbeat"): time, whether Screen Time access is on, the {{APP}} version, how many modules are on per level, the state of the Safari blocker and the counts of a self-check. It lets your partner see that protection is still running.
> - **Modules and requests (with a partner).** For each module: its kind (one of Social, Gaming, Gambling, Porn, Custom), level, on/off and lock end; unlock and weakening requests with minutes, a preset reason code and times; tamper and status events; "hard moment" messages (time only); streak numbers per module kind (current, best and the date). A module kind can reveal what you are working on (for example gambling). *(LEGAL REVIEW L2.)*
> - **Partner.** If you pair with a partner, they see your display name, your requests, alerts and streaks, and when your phone last checked in. They see your modules' **kinds and levels only if you agree** in a separate step; otherwise, and after you switch it off in Settings → Privacy, they see only an overall state without kinds. Our server stores the kinds while you are paired in both cases, because requests and alerts need them. They never see apps, websites or anything you typed. Either of you can end the pairing at any time. That removes their access at once and deletes your module states and the streak numbers you shared with them.
> - **Squads.** If you start or join a squad (3–8 people), the other members see your display name and role, whether you did this week's Weekly check-in, and, if "Share my streak" is on, your longest current streak as one number without any module. Your phone sends that number, your best streak and its date to us only while "Share my streak" is on. Your Weekly answer (Good, Mixed or Rough) is stored **only** if you turn on "Let my squad see my weekly answer"; members see it only after they answered themselves, and turning the setting off deletes your stored answers at once. Everyone in your squad will know that you use {{APP}}. A drop in your shared streak can show that a relapse happened, never which kind. The squad screen shows the current state whenever a member opens it; cheers, the Rough-week note and "week complete" notifications are delivered once a day at 18:00 (Swiss time). We store check-ins by week and cheers by day, never the time of day. Invite codes are stored only as a one-way hash. *(LEGAL REVIEW L2 for the Weekly answer.)*
> - **Notifications.** Push texts contain a display name, an event type, a number and at most a module kind; with "Discreet notifications" the kind is replaced by "a module".
> - **Reports and support.** If you report someone or write to us, we receive your email. A report contains random account IDs (the reported person's and, in a squad, yours), never a module or an app. We use it only to handle your message.
> - **Server logs.** Our hosting provider records technical access data such as IP address and time when your phone talks to our server. We use it only to run and protect the service.
>
> **5. Legal basis.** We process this data to provide {{APP}} to you (contract; GDPR Art. 6(1)(b)). Your partner sees your module kinds, and the Weekly answer is stored, only with your explicit consent, which you can withdraw at any time (Settings → Privacy for module kinds, Squad settings for the Weekly answer). *(LEGAL REVIEW L1, L2.)*
>
> **6. Who processes data for us.** Supabase (database, sign-in and server functions; data stored in the AWS region eu-west-1, Ireland *(UNVERIFIED: region-to-country wording)*), under Supabase's Data Processing Addendum, which includes the EU Standard Contractual Clauses and a Swiss addendum. Apple (Sign in with Apple and push notifications). We do not sell or share your data with anyone else. *(LEGAL REVIEW L4.)*
>
> **7. How long we keep data.** Account data: until you delete your account. Heartbeat: one entry per device, overwritten each time. Module states and partner streak numbers: until the pairing ends. Ended pairings: 90 days. "Unpaired" notices (they contain the other person's name at that time): 30 days. Queued notifications: up to 7 days, sent ones 30 days. Requests, tamper events and "hard moment" messages: {{RETENTION_REQUESTS}} *(PRD proposes 90 days, L6)*. Failed invite attempts: {{RETENTION_INVITE_ATTEMPTS}} *(PRD proposes 1 hour)*. Squads: Weekly check-ins for the current and the two previous weeks; cheers 14 days; expired invites 1 day; removals from a squad 30 days; blocks until you unblock or delete your account; squad notifications until delivered. Leaving a squad deletes your check-ins, cheers and shared streak number at once.
>
> **8. Delete and export.** In Settings you can **delete your account** in the app at any time. It ends your pairings, removes you from your squad (another member becomes owner), deletes your data from our server and asks Apple to remove the sign-in. You can also **export your data** as a file. A former partner's "unpaired" notice keeps your name for up to 30 days. The export never includes blocks other people made against you.
>
> **9. Your rights.** You can ask for access, correction, deletion, data portability and restriction, object to processing, and withdraw consent. You can complain to the Swiss Federal Data Protection and Information Commissioner (FDPIC) or to the data protection authority in your EU country. *(LEGAL REVIEW: exact list and authority names.)*
>
> **10. Children.** {{APP}} is meant for people of the age shown in its App Store age rating ({{MIN_AGE}}+) and older. *(✅ owner 2026-12-15: `{{MIN_AGE}}` = the App Store age rating, filled in once App Store Connect calculates it. LEGAL REVIEW L3.)*
>
> **11. Security.** Data is sent encrypted (HTTPS). Every database table has row-level security; a partner or squad member can only read what is listed above.
>
> **12. Changes.** We will update this policy when {{APP}} changes what it stores and show the new date at the top.

### 1b. Deutsch

> **Datenschutzerklärung für {{APP}}**
> Gültig ab {{EFFECTIVE_DATE}}. Kontakt: {{CONTACT_EMAIL}}.
>
> **1. Verantwortlich.** {{CONTROLLER_NAME}}, {{CONTROLLER_ADDRESS}} («wir») ist für die hier beschriebene Bearbeitung verantwortlich. Kontakt für alle Datenschutzfragen: {{CONTACT_EMAIL}}.
>
> **2. Kurz gesagt.** {{APP}} hilft dir, deine eigene Nutzung von Apps und Websites zu begrenzen. Die Apps, Websites und Kategorien, die du wählst, verwaltet Apples Bildschirmzeit auf deinem iPhone als verschlüsselte Kennungen. **Wir erfahren nie, welche Apps, Websites, Domains oder Kategorien du sperrst oder öffnest.** Unser Server speichert nur, was ein Partner oder eine Squad braucht: dein Konto, deinen Anzeigenamen, Verbindungen, Anfragen, Schutzzustände als Stufen und Zahlen, Serien als Zahlen und, wenn du in einer Squad bist, deine Squad-Aktivität. Wir nutzen keine Werbung, kein Tracking und keine Analyse-Dienste Dritter.
>
> **3. Was nie an uns geht.** Deine Auswahl an Apps, Websites und Kategorien; deine eigene Website-Liste; Namen für ein eigenes Modul; deine «Warum»-Notizen, Fotos und Videos; Gründe, die du tippst; Antworten zu Drang und Gefühlen; welche Hilfestelle du öffnest. Diese Daten können Teil deines normalen iPhone- oder iCloud-Backups sein, das Apple betreibt und das wir nie sehen; «Warum»-Fotos und -Videos sind davon ausgenommen.
>
> **4. Was wir bearbeiten und wozu.**
> - **Konto.** Du meldest dich mit Apple an. Apple gibt uns eine feste Konto-Kennung und, wenn du es erlaubst, deinen Namen. Deine E-Mail-Adresse fragen wir bei Apple nicht an. Wir erstellen eine zufällige Konto-ID. *(PRÜFEN: ob Supabase Auth trotzdem eine E-Mail-Adresse aus Apples Token speichert, ist UNVERIFIED.)*
> - **Anzeigename.** Der Name, den du wählst (1–30 Zeichen). Dein Partner und, in einer Squad, bis zu 7 Mitglieder sehen ihn; er steht auch in Mitteilungen.
> - **Gerätedaten.** Eine zufällige ID, die {{APP}} pro Installation erstellt (keine Hardware-ID), das Push-Token, das Apple für {{APP}} ausstellt, und ein regelmässiges Lebenszeichen: Zeitpunkt, ob der Bildschirmzeit-Zugriff an ist, die Version von {{APP}}, wie viele Module pro Stufe an sind, der Zustand des Safari-Blockers und die Zahlen einer Selbstprüfung. So sieht dein Partner, dass der Schutz noch läuft.
> - **Module und Anfragen (mit Partner).** Pro Modul: die Art (Social, Gaming, Glücksspiel, Porno, Eigenes), Stufe, an/aus und Sperrende; Freigabe- und Lockerungsanfragen mit Minuten, einem vorgegebenen Grund-Code und Zeitpunkten; Manipulations- und Statusereignisse; «Schwerer Moment»-Nachrichten (nur der Zeitpunkt); Serien pro Modulart (aktuelle, beste und das Datum). Eine Modulart kann verraten, woran du arbeitest (zum Beispiel Glücksspiel). *(LEGAL REVIEW L2.)*
> - **Partner.** Wenn du dich mit einem Partner verbindest, sieht er deinen Anzeigenamen, deine Anfragen, Warnungen und Serien und wann sich dein iPhone zuletzt gemeldet hat. **Art und Stufe deiner Module sieht er nur, wenn du in einem eigenen Schritt zustimmst**; sonst, und nachdem du es unter Einstellungen → Datenschutz ausgeschaltet hast, sieht er nur einen Gesamtzustand ohne Modulart. Unser Server speichert die Modularten in beiden Fällen, solange ihr verbunden seid, weil Anfragen und Warnungen sie brauchen. Apps, Websites oder Getipptes sieht er nie. Ihr könnt die Verbindung beide jederzeit beenden. Dann verliert er sofort den Zugriff, und deine Modulzustände und die mit ihm geteilten Serien werden gelöscht.
> - **Squads.** Wenn du eine Squad gründest oder ihr beitrittst (3–8 Personen), sehen die anderen Mitglieder deinen Anzeigenamen und deine Rolle, ob du diese Woche den Wochen-Check-in gemacht hast und, wenn «Meine Serie teilen» an ist, deine längste aktuelle Serie als eine Zahl ohne Modul. Dein iPhone sendet uns diese Zahl, deine beste Serie und deren Datum nur, solange «Meine Serie teilen» an ist. Deine Wochenantwort (Gut, Gemischt oder Schwer) speichern wir **nur**, wenn du «Meine Squad darf meine Wochenantwort sehen» einschaltest; Mitglieder sehen sie erst, nachdem sie selbst geantwortet haben, und wenn du die Einstellung ausschaltest, löschen wir deine gespeicherten Antworten sofort. Alle in deiner Squad wissen, dass du {{APP}} nutzt. Ein Rückgang deiner geteilten Serie kann zeigen, dass ein Rückfall passiert ist, nie welcher Art. Der Squad-Bildschirm zeigt den aktuellen Stand, sobald ein Mitglied ihn öffnet; Anfeuerungen, der Hinweis auf eine schwere Woche und «Woche geschafft» kommen einmal täglich um 18:00 Uhr (Schweizer Zeit). Check-ins speichern wir pro Woche und Anfeuerungen pro Tag, nie die Uhrzeit. Einladungscodes speichern wir nur als Einweg-Hash. *(LEGAL REVIEW L2 für die Wochenantwort.)*
> - **Mitteilungen.** Push-Texte enthalten einen Anzeigenamen, die Art des Ereignisses, eine Zahl und höchstens eine Modulart; mit «Diskrete Mitteilungen» steht statt der Art «ein Modul».
> - **Meldungen und Support.** Wenn du jemanden meldest oder uns schreibst, erhalten wir deine E-Mail. Eine Meldung enthält zufällige Konto-IDs (die der gemeldeten Person und in einer Squad deine), nie ein Modul oder eine App. Wir nutzen sie nur, um deine Nachricht zu bearbeiten.
> - **Server-Protokolle.** Unser Hosting-Anbieter protokolliert technische Zugriffsdaten wie IP-Adresse und Zeitpunkt, wenn dein iPhone mit unserem Server spricht. Wir nutzen sie nur für Betrieb und Schutz des Dienstes.
>
> **5. Rechtsgrundlage.** Wir bearbeiten diese Daten, um dir {{APP}} bereitzustellen (Vertrag; Art. 6 Abs. 1 lit. b DSGVO). Deine Modularten sieht dein Partner, und die Wochenantwort speichern wir, nur mit deiner ausdrücklichen Einwilligung, die du jederzeit widerrufen kannst (Einstellungen → Datenschutz für die Modularten, Squad-Einstellungen für die Wochenantwort). *(LEGAL REVIEW L1, L2.)*
>
> **6. Wer für uns Daten bearbeitet.** Supabase (Datenbank, Anmeldung und Serverfunktionen; Speicherort AWS-Region eu-west-1, Irland *(UNVERIFIED: Formulierung Region/Land)*), gestützt auf Supabases Auftragsbearbeitungsvertrag mit den EU-Standardvertragsklauseln und einem Schweizer Zusatz. Apple (Anmelden mit Apple und Push-Mitteilungen). Wir verkaufen deine Daten nicht und geben sie sonst niemandem weiter. *(LEGAL REVIEW L4.)*
>
> **7. Wie lange wir Daten behalten.** Kontodaten: bis du dein Konto löschst. Lebenszeichen: ein Eintrag pro Gerät, jedes Mal überschrieben. Modulzustände und mit dem Partner geteilte Serien: bis die Verbindung endet. Beendete Verbindungen: 90 Tage. Hinweise «Verbindung beendet» (sie enthalten den damaligen Namen der anderen Person): 30 Tage. Wartende Mitteilungen: bis 7 Tage, gesendete 30 Tage. Anfragen, Manipulationsereignisse und «Schwerer Moment»-Nachrichten: {{RETENTION_REQUESTS}} *(PRD schlägt 90 Tage vor, L6)*. Fehlgeschlagene Einladungsversuche: {{RETENTION_INVITE_ATTEMPTS}} *(PRD schlägt 1 Stunde vor)*. Squads: Wochen-Check-ins der laufenden und der zwei vorherigen Wochen; Anfeuerungen 14 Tage; abgelaufene Einladungen 1 Tag; Entfernungen aus einer Squad 30 Tage; Blockierungen bis zum Aufheben oder bis zur Kontolöschung; Squad-Mitteilungen bis zur Zustellung. Wenn du eine Squad verlässt, löschen wir deine Check-ins, Anfeuerungen und deine geteilte Serie sofort.
>
> **8. Löschen und Export.** In den Einstellungen kannst du dein **Konto jederzeit in der App löschen**. Das beendet deine Verbindungen, entfernt dich aus deiner Squad (ein anderes Mitglied wird Inhaber), löscht deine Daten auf unserem Server und bittet Apple, die Anmeldung zu entfernen. Du kannst deine **Daten auch als Datei exportieren**. Der Hinweis «Verbindung beendet» bei einem früheren Partner enthält deinen Namen noch bis zu 30 Tage. Der Export enthält nie Blockierungen, die andere gegen dich gesetzt haben.
>
> **9. Deine Rechte.** Du kannst Auskunft, Berichtigung, Löschung, Datenherausgabe und Einschränkung verlangen, der Bearbeitung widersprechen und eine Einwilligung widerrufen. Du kannst dich beim Eidgenössischen Datenschutz- und Öffentlichkeitsbeauftragten (EDÖB) oder bei der Datenschutzbehörde deines EU-Landes beschweren. *(LEGAL REVIEW: genaue Liste und Behörden.)*
>
> **10. Kinder.** {{APP}} ist für Personen ab dem Alter der Altersfreigabe im App Store ({{MIN_AGE}}+) gedacht. *(✅ Owner 2026-12-15: `{{MIN_AGE}}` = Altersfreigabe im App Store. LEGAL REVIEW L3.)*
>
> **11. Sicherheit.** Daten werden verschlüsselt übertragen (HTTPS). Jede Datenbanktabelle hat Zugriffsregeln pro Zeile; ein Partner oder Squad-Mitglied kann nur lesen, was oben steht.
>
> **12. Änderungen.** Wenn {{APP}} ändert, was gespeichert wird, passen wir diese Erklärung an und zeigen oben das neue Datum.

> [!note] Difference to the repo Squads draft
> `docs/privacy/squads-label-and-policy-draft.md` (squads worktree, K1, 2026-12-14) says notifications go out once a day "so no one learns the time of day you answered or cheered". Since the owner decision of 2026-12-15 (live squad screen, [[11 Squads]] §6 item 4) that sentence is too strong; the text above says only what is true (no time of day stored; pushes once a day). The repo draft should be aligned in the next Squads repo pass (not edited here: vault-only task).

## 2. App Store privacy label ("nutrition label")

Derived from `backend/privacy-allowlist.json` (squads worktree, includes the planned Squads columns), `PrivacyInfo.xcprivacy` and the app. Apple's definitions quoted from [App privacy details](https://developer.apple.com/app-store/app-privacy-details/) (accessed 2026-12-15). **Tracking: No** for every type (no third-party SDKs, PR-3). Purpose for every row: **App Functionality**. "Personal Information and Personal Data, as defined under relevant privacy laws, are considered linked to the user" (same page), so every row is **Linked**.

**Allowlist → label mapping**

| Allowlist columns (tables) | Apple data type | Collected | Linked | Note |
|---|---|---|---|---|
| `profiles.display_name`, `partner_notices.counterpart_name` (copy) | Contact Info → **Name** | Yes | Yes | shown to the partner and up to 7 squad members |
| `*.user_id`, `profiles.id`, `requester_id`, `partner_id`, `squad_id`, `blocker_id`, `blocked_id`, … | Identifiers → **User ID** | Yes | Yes | random account UUIDs |
| `device_tokens.device_id`, `heartbeats.device_id`, `device_tokens.apns_token` | Identifiers → **Device ID** | Yes (conservative) | Yes | random per-install UUID made by {{APP}}; Apple: "Such as the device's advertising identifier, or other device-level ID" |
| `module_states.*`, `unlock_requests.*`, `tamper_events.*`, `sos_pings.*`, `streak_counts.*`, `heartbeats.enabled_*_count`, `invite_attempts.*`, `partnerships.*`, squad tables (`squads`, `squad_members`, `squad_week_checkins.week_start`, `squad_cheers`, `squad_stats`, `squad_invites`, `squad_removals`, `user_blocks`), `notification_outbox.*` | Usage Data → **Other Usage Data** | Yes | Yes | Apple: "Any other data about user activity in the app". Never app, site or category identity (D7) |
| `heartbeats.app_version`, `shields_expected_count`, `shields_applied_count`, `web_blocker_state`, `auth_status` | Diagnostics → **Other Diagnostic Data** | **Yes (✅ owner 2026-12-15)** | Yes | Apple: "Any other data collected for the purposes of measuring technical diagnostics". Matches `PrivacyInfo.xcprivacy` (`OtherDiagnosticData`, linked, App Functionality). The repo draft (`docs/APPLE-ACCOUNT-DAY.md` §12 step 5, was "Diagnostics: No") was fixed by the orchestrator in commit `2e1145d` |
| Crash data, performance data | Diagnostics → Crash Data, Performance Data | **No (✅ owner 2026-12-15)** | — | no crash SDK and no crash or MetricKit upload to us (R2-9 question 3) |
| (none) | Usage Data → Product Interaction | No (proposed) | — | heartbeat times are a status signal, not taps or launches; the manifest does not declare it. **UNVERIFIED** whether Apple would read heartbeat timestamps as "app launches" |
| `module_kind` (5 tables), `squad_week_checkins.mood` | **Sensitive Info** | **Yes (✅ owner 2026-12-15)**; Health: No | Yes | honest choice; see below |
| (none) | Contact Info → Email Address | **No (proposed), UNVERIFIED** | — | the app asks Apple only for `.fullName` (`AppleSignInCoordinator.swift:25`); email sign-in is hidden in live builds (brief D8). Whether Supabase Auth's `auth.users.email` is still filled for Sign in with Apple accounts is not checked. Owner check (read-only, hosted dashboard → Authentication → Users): is the email column empty for the test accounts? The §12 draft row "Email Address — Yes" is stale (R2-12 item 2) |
| why media, typed reasons, Custom labels, own sites | Photos or Videos, Other User Content, Browsing History | No | — | processed only on the device: "Data that is processed only on device is not 'collected'" (PR-2, verified 2026-12-05) |
| — | Location, Contacts, Search History, Purchases, Financial Info, Audio, Gameplay, Customer Support, Advertising Data, Fitness | No | — | |

**"Sensitive Info" (and Health): answered 2026-12-15.**
- Apple's definitions (accessed 2026-12-15): **Sensitive Info** = "Such as racial or ethnic data, sexual orientation, pregnancy or childbirth information, disability, religious or philosophical beliefs, trade union membership, political opinion, genetic information, or biometric data". **Health** = "Health and medical data, including but not limited to data from the Clinical Health Records API, HealthKit API, Movement Disorder API, or health-related human subject research or any other user provided health or medical data".
- Candidates: the **module kind** (for example "Porn", "Gambling": hints at an addiction) and the **Weekly mood** (Good / Mixed / Rough; only with opt-in).
- Neither fits Apple's Sensitive Info examples literally; "any other user provided health or medical data" under Health may fit a self-reported mood. Earlier notes ([[11 Squads]] §8, repo `APPLE-ACCOUNT-DAY.md` §12) lean to declaring conservatively. Which category Apple expects is **UNVERIFIED**.
- ~~Owner decision needed (batch 2): (a) Sensitive Info for both; (b) Health for the mood, Sensitive Info for the kind; (c) Other Usage Data only.~~ **✅ Owner 2026-12-15: (a) declare Sensitive Info** for the module kind and the Weekly mood ("honest choice"). Health stays No, as in the repo draft.

## 3. Age-rating questionnaire (draft)

Apple's tiers and item definitions are quoted from [Age ratings values and definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/) (accessed 2026-12-15). The exact wording and answer options **inside the App Store Connect questionnaire** were not seen (needs the owner's login): **UNVERIFIED**. Frequencies are "Infrequent" / "Frequent"; the page does not define them.

| Item (Apple's tier if present) | Draft answer | Reasoning |
|---|---|---|
| Parental Controls (4+) | **No** | Apple: "Settings or tools that allow parents/guardians to monitor, manage, or restrict a child's access". {{APP}} uses `.individual` authorisation; an adult limits their own use; the partner is a friend, not a guardian (APPLE-ACCOUNT-DAY appendix, NFR-12). UNVERIFIED how Apple treats self-blocking apps here; a Yes would not raise the rating (4+ tier) |
| Age Assurance (4+) | **No** | no age check in the app today (no Declared Age Range API) |
| User-Generated Content (4+) | **No** (UNVERIFIED) | Apple: "broad distribution of content created by users". Only display names reach the partner and ≤ 7 squad members; no posts, photos or text. Rating impact none either way (4+ tier); App Review 1.2 is handled separately (§4) |
| Messaging and Chat (4+) | **No** (UNVERIFIED) | no free text between users; "hard moment" messages, unlock requests and cheers are preset signals. Rating impact none either way |
| Social Media (13+) | **No** | Apple: "through a social feed or similar discovery method that visibly spreads content to many users". No feed, likes or shares; squads are invite-only, ≤ 8 people |
| Advertising (4+) | **No** | no ads (PR-3) |
| Contests (Infrequent 4+, Frequent 13+) | **No** (UNVERIFIED) | Apple: "compete with one another for rankings, rewards, or the achievement of personal goals". Streaks are personal; the squad streak is shared, not a ranking; there is no leaderboard ([[11 Squads]] §1). If Apple reads streaks as "personal goals", answer Infrequent (still 4+) |
| Gambling (18+) / Simulated Gambling | **No** | no betting. The app *names* gambling (module, Swiss self-exclusion help, ESBK/Gespa lists) to stop it, which is not wagering |
| Loot boxes (9+) | No | |
| Mature or Suggestive Themes (Infrequent 9+, Frequent 16+) | **Infrequent** (judgement call) | Apple's examples include "psychological trauma or abuse" and topics "for older audiences due to the complex, intense, or sensitive nature". The app is about porn and gambling addiction by name, but shows no suggestive imagery. "Frequent" (16+) is defensible too; owner decides |
| Sexual Content or Nudity / Graphic | **None** | no depictions; the word "Porn" as a module name is not content |
| Profanity, Horror, Alcohol/Tobacco/Drugs, Violence, Guns | **None** | |
| Medical or Treatment Information (Infrequent 13+, Frequent 16+) | **Infrequent** | Apple's examples include "emergency medical care, or treatment information". Get help lists 144 (ambulance), 112, 143, 147, SOS Spielsucht and SafeZone (helplines.json) and an urge guide; no diagnosis, no medication, no treatment claims ([[05 User Flows]] X2 "promises nothing") |
| Health or Wellness Topics (9+) | **Yes** | Apple: "self-care or lifestyle recommendations"; urge guide, weekly check-ins |
| Unrestricted Web Access (16+) | **No** (UNVERIFIED) | no in-app browser. Helpline links open Safari outside the app. The Safari-blocker "Test now" sheet (`SafariViewProbeClient`, an `SFSafariViewController`) loads three fixed addresses on a reserved example domain; whether a user could navigate on from there is not checked |
| Dating and Relationships (18+) | **No** | partners and squads are accountability, not dating |

**Likely result: 13+**, driven by "Medical or Treatment Information: Infrequent". It becomes **16+** if the owner answers Mature Themes or Medical "Frequent". **UNVERIFIED** until App Store Connect calculates it.

Notes for the owner:
- **✅ Owner 2026-12-15: the policy's minimum age follows the store rating** (`{{MIN_AGE}}` = the rating App Store Connect calculates; no separate number). Consequence to keep in view: a 13+ rating lets 13–15-year-olds download the app, and the Weekly mood and the module-kind consent (L2) are consent-based, which may need parental consent for them under GDPR Art. 8 (LEGAL REVIEW L3). Whether App Store Connect lets a developer pick a **higher rating than calculated** was not found on the page above (UNVERIFIED).
- Squads: no separate Squad age gate (✅ owner 2026-12-13, [[11 Squads]] D12). "Social media" is the item Apple restricts for under-13s ("Users under 13 don't have access to social media capabilities", same page); the draft answers No.

## 4. App Review notes (draft)

Guideline quotes from [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) (accessed 2026-12-15).

**Draft text for App Store Connect → App Review Information → Notes (EN):**

> {{APP}} helps adults limit their own use of social media, games, gambling and porn. It uses the Family Controls framework with **individual** authorisation (the user authorises it for themself; no parent/child relationship, no device management). The Family Controls (Distribution) entitlement is enabled for this team. On first use, please allow Screen Time access when asked, then add a module (for example Social) and pick apps; opening a picked app shows the {{APP}} shield.
> Privacy: app, category and website picks stay on the device as Screen Time tokens; our server never receives which apps or sites are blocked.
> **Sign-in:** Sign in with Apple only. Please sign in with your own Apple ID; a new account is created. No demo credentials are needed for sign-in.
> **Partner and squad features need two (partner) or three (squad) accounts on separate iPhones.** A screen recording of the two-phone partner flow and the three-phone squad flow is at {{REVIEW_VIDEO_URL}}; for questions call {{REVIEW_PHONE}}. Without a second account, you can still see the full single-user app: modules, levels, block screens, Get help, Settings, data export and account deletion (Settings → Account → Delete account; it also revokes Sign in with Apple).
> **User safety (1.2):** users cannot post content. The only user-typed text another user sees is a display name (1–30 characters); abusive names, web addresses and invisible characters are refused by the server. In a squad, every member sheet has **Report** (opens Mail to {{CONTACT_EMAIL}}) and **Block**; the owner can **Remove** a member; anyone can **Leave**. A partnership can be ended by either side at any time. Contact: {{CONTACT_EMAIL}}, also shown in Settings → Privacy and about (T7) and on the store listing.
> **Extensions:** the app includes a Safari content blocker ("{{APP}} Web Blocker", turned on in the iPhone's Safari extension settings; works in Safari only, reads no pages). "Test now" briefly opens a visible Safari sheet with a fixed example address. When testing, please start with the level "Pause first": a Lockdown lock period cannot be shortened on that phone.
> {{APP}} gives no medical advice; Get help lists Swiss emergency numbers and helplines.

**✅ Owner 2026-12-15: option 1** (video of the partner and squad flows) **plus the single-user path** the reviewer does with their own Apple ID. **No demo accounts in the hosted database.** Options 2–4 are kept below for reference only. The owner records the video on the release build in R2-12.

**Options considered:**
1. **Video only (chosen, no code):** attach or link a short screen recording of the two-phone partner flow and the three-phone squad flow, and give a phone number for questions. Whether App Review accepts a video in place of hands-on testing is **UNVERIFIED**; 2.1(a) asks for "full access" and "an active demo account or fully-featured demo mode".
2. **Owner on standby:** the notes ask the reviewer to create a partner invite and say the owner accepts codes sent via App Review's message channel within a window. Slow and fragile (codes expire after 24 h, PA-1).
3. **Review helper accounts with a long-lived code:** owner keeps 2 helper accounts on owner phones; the reviewer joins their squad / pairs with them via a code in the notes. Needs a backend change (a review-only code that outlives 24 h), so it is new work and a privacy review item; not proposed for v1.0 without an owner decision.
4. **Built-in demo mode:** 2.1(a): "you may include a built-in demo mode in lieu of a demo account with prior approval by Apple". Large and needs Apple's prior approval; not proposed.

**Guideline checklist (status as of 2026-12-15):**
- **1.2 UGC** requires filtering, a report mechanism with timely responses, blocking and published contact information. Squads: Report, Block, Remove, Leave designed (SQ-11, SQ-12), contact in T7 + listing. Filter: no free text besides display names; no profanity filter on names (UNVERIFIED whether App Review expects one). Partner: unpair at any time (PA-5); a separate partner **block/report** does not exist (UNVERIFIED whether needed). Whether display names alone make the app "UGC" is UNVERIFIED ([[11 Squads]] §10).
- **2.1(a)** demo account or demo mode: video + single-user path (✅ owner 2026-12-15); acceptance by App Review stays UNVERIFIED.
- **4.10** "You may not monetize … Screen Time APIs": v1.0 is free (✅ 2026-12-13); recheck before any Pro.
- **5.1.1(i)** policy link in App Store Connect **and** in the app; policy must name data, third parties with equal protection, retention/deletion and how to revoke consent: §1 covers these; in-app link location = T7 (check in R2-12).
- **5.1.1(v)** account deletion in the app: live; `revoke-apple` deployed 2026-12-13, app side from build 9 on, RT-18 pending (PR-4).
- **1.4.1** medical apps: {{APP}} makes no health measurements or treatment claims; listing copy must stay that way (R2-9 item "no treatment claims", 07 U26 UNVERIFIED).

## 5. Helplines freshness status

| Item | Status 2026-12-15 |
|---|---|
| Catalog | `apps/ios/App/Resources/helplines.json` v2, `"checked": "2026-12-05"` |
| Release gate | `scripts/check-helplines-fresh.sh` fails after 90 days → **fails from 2027-03-05** (computed). The planned submission (late January / February 2027, [[10 Round 2 to release]] calendar, UNVERIFIED) is inside the window, but the catalog note says to re-check every entry "before each release" |
| Spot check today (web, not a full re-check) | SOS Spielsucht **0800 040 080**, "24h erreichbar", free: still on [sos-spielsucht.ch/de/kontakt](https://www.sos-spielsucht.ch/de/kontakt/) ✓. Pro Juventute **147** free, around the clock; WhatsApp daily 7:30–22:00: still on [147.ch](https://www.147.ch/de/) ✓. Not checked today: 143, SafeZone, 144/112, sos-jeu.ch |
| Ticino coverage of 0800 040 080 | still **UNVERIFIED** (the contact page does not mention it, 2026-12-15); ask the operator (PF-30) |
| Action | full re-check of every entry + bump `checked` in the repo during R2-12 (repo change, not done here) |

## 6. ESBK/Gespa licence email (draft, German)

For the owner to send (PF-29; [[10 Round 2 to release]] R2-0 owner action "send it now"). **The agent does not send it.** No record of sending was found in [[research/weekly-log]] as of 2026-12-15. Send one email to each authority, or one with both in "An". Addresses: take them from the official contact pages of [esbk.admin.ch](https://esbk.admin.ch/) and [gespa.ch](https://gespa.ch/) (`{{ESBK_EMAIL}}`, `{{GESPA_EMAIL}}`, not looked up here). Facts in the email: the Safari list has shipped to internal TestFlight testers since build 5 with the in-app line "Glücksspielseiten: Sperrlisten ESBK/Gespa, Art. 86 BGS." (repo `Localizable.xcstrings`); the owner should confirm before sending.

> **An:** {{ESBK_EMAIL}}; {{GESPA_EMAIL}}
> **Betreff:** Anfrage zur Verwendung der Sperrlisten nach Art. 86 BGS in einer Selbstschutz-App
>
> Sehr geehrte Damen und Herren
>
> Ich entwickle die iPhone-App {{APP}} (Arbeitstitel). Sie hilft Erwachsenen, die eigene Nutzung von Glücksspiel- und anderen Angeboten freiwillig zu begrenzen. Für das Modul «Glücksspiel» möchte ich die von der ESBK und der Gespa veröffentlichten Sperrlisten (Art. 86 BGS) in der App verwenden.
>
> Zur Verwendung:
> - Die Listen werden nur auf dem iPhone der Nutzerin oder des Nutzers angewendet (als Sperrliste im Safari-Browser). Es werden keine Daten darüber, welche Seiten aufgerufen oder gesperrt werden, an uns oder Dritte übermittelt.
> - Die Domains werden unverändert übernommen, nur technisch umgewandelt; nicht mehr erreichbare Einträge werden gegebenenfalls weggelassen.
> - In der App steht die Quelle: «Sperrlisten ESBK/Gespa, Art. 86 BGS», mit dem Stand der jeweiligen Liste.
> - Die App ist in der ersten Version kostenlos. Eine geschlossene Testgruppe nutzt die Listen bereits in dieser Form.
>
> Meine Fragen:
> 1. Darf ich die Listen in dieser Form in der App verwenden und mit Updates der App weitergeben?
> 2. Wünschen Sie eine bestimmte Quellenangabe?
> 3. Gibt es eine maschinenlesbare Bezugsquelle oder einen empfohlenen Aktualisierungsrhythmus?
> 4. Gibt es weitere Bedingungen, die ich beachten muss?
>
> Besten Dank für Ihre Rückmeldung.
>
> Freundliche Grüsse
> {{CONTROLLER_NAME}}
> {{CONTACT_EMAIL}}

After the answer: file it in [[research/platform-facts]] PF-29 and update R2-9 ("R2-9 only files the answer").

## 7. NFR-7 replacement proposal

**Problem.** NFR-7 says "a release is not shipped if beta devices report 'Protection repaired' on more than 5 % of launches". That needs a launch count and a repair count from every beta device. {{APP}} has no analytics (D7, PR-3), the TA-5 repair count is **local only** (TA-5, T5 "Repairs this month"), and `heartbeats` keeps one overwritten row per device (no history). So the gate cannot be measured ([[10 Round 2 to release]] R2-9).

**Proposed — owner to confirm** (this is R2-9 question 1, default option):

> #### NFR-7 Reliability self-check — v1 · iOS (replacement text)
> - **Given** every launch, **then** TA-5 runs and keeps its count on the device only.
> - **Given** a release candidate, **then** before submission the owner opens **Settings → Protection (T5)** on **every internal tester phone** (at least 3) that ran the candidate build for at least 3 days, and notes per phone: the T5 state and "Repairs this month" in a repo `docs/log/` entry.
> - **Given** any phone shows `T5-Failed`, or more than **{{N}} repairs** (proposal: 3) on the candidate build **without a known cause** (a known cause is, for example, an iOS update, a reinstall or a test that turns Screen Time off), **then** the release waits until the cause is found or fixed.
> - **No** telemetry is added for this gate (D7, PR-3).

Rejected alternatives: (a) reading `heartbeats.shields_expected_count` / `shields_applied_count` on the server for a beta metric: one row per device, overwritten, so no rate; and it would use server data for a new purpose (analytics), against PR-3; (b) a new launch/repair counter upload: new telemetry, against D7's spirit; (c) dropping the gate: loses the only pre-release reliability check.

If accepted, the spec-keeper changes [[04 PRD]] NFR-7, [[05 User Flows]] FL step "Beta gate" (row 7 of the TA-5 flow) and [[06 Wireframes]] T5 stories in one pass.

## 8. Open questions for the owner

Already listed in R2-9 / batch 2 (not new): R2-9 Q1 (NFR-7, §7), Q2 ("Proposed" retention defaults, L6), ~~Q3 (crash reporting)~~ ✅; ~~"Sensitive Info" on the label (§2)~~ ✅; ~~app name~~ ✅ Loggout; policy URL (`{{POLICY_URL}}`).
New from this pack (all **✅ answered 2026-12-15**, see the callout at the top):
1. ~~**Minimum age** in the policy~~ → follows the store rating.
2. ~~**Explicit consent for module kinds**~~ → separate consent step (✅ behaviour confirmed by the owner 2026-12-15, build step R2-13).
3. ~~**Review demo plan**~~ → video + single-user path, no demo accounts in the hosted DB.
4. ~~**Who reviews the legal text**, controller~~ → the owner; controller = the owner as a private person, details stay placeholders.
Also answered 2026-12-15: "Sensitive Info" (Yes) and R2-9 Q3 (label: Other Diagnostic Data Yes, Crash Data No).

Still open: R2-9 Q1 (NFR-7, §7), Q2 ("Proposed" defaults, L6); policy URL; the L2 design details (Proposed, above).

## Related
[[10 Round 2 to release]] · [[11 Squads]] · [[04 PRD]] · [[03 Tech Architecture]] · [[05 User Flows]] · [[06 Wireframes]] · [[research/platform-facts]] · [[research/weekly-log]]
