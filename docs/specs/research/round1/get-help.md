---
type: research
status: final
created: 2026-12-05
updated: 2026-12-05
project: Ungoon
tags: [ungoon, research, improvement-round-1, get-help]
---
# Round 1 research: One 'Get help' everywhere

> [!summary] For Step 3 · One Get help (owner feedback #4, #6, #7, #13). Research done 2026-12-05 (sources accessed 2026-12-05).
> Planned in [[07 Improvement Round 1#Step 3 — One Get help everywhere]]. Differences: the shield buttons ('Close' + 'Get help') are decided once, in Step 1; the Options-submenu variant is dropped; the emergency line reads '144 (ambulance) or 112' and stays **UNVERIFIED** until checked against an official Swiss source (PF-30).
> Every claim is marked **verified** (with source), **UNVERIFIED**, or **DISPUTED**. Do not treat UNVERIFIED items as facts in specs; see the 'Disputed / unverified platform facts' section of [[07 Improvement Round 1]].

## Current state (code and specs, 2026-12-05)

SPEC
- PRD SO-1 (04 PRD.md:470) says an SOS button is always on Home and that every shield shows "SOS" as a button or submenu item (PF-12). Wireframes 06:1646 weaken this: SOS is reached only through "Get help" on S1-CapReached, S2 and S3, and the S1 pause states have no SOS (W-Q1).
- SO-2 (PRD:476) is a 10:00 countdown with breathing and a prompt every 2 min, then "How's the urge now?" on a 1–5 scale, stored on the device. Only the session count may be shared.
- SO-5 (PRD:493) shows helplines only "Given SOS opened from the Gambling module". X1-Gambling (06 Wireframes:2950) adds "Talk to someone (helplines)" only when SOS comes from a Gambling shield or the Gambling module. X6 is SOS Spielsucht only (PF-30).
- S7 (06:2016) is a separate help sheet (Ask partner, SOS, Your why, lock info) that overlaps X1. The code has not built it; it jumps straight to X1 (AppModel.swift:891-893).  CODE (apps/ios)
- Owner item 13, gambling helpline not found: confirmed. SOSStore.swift:55 `var showsHelplines: Bool { context.fromGambling }`. The Home SOS button calls `openSOS()` with the default `fromGambling: false` (AppModel.swift:744), so SOS opened from Home never shows any helpline, even when a Gambling module is on.
- Owner item 6, help buttons differ: confirmed. ShieldConfigurationExtension.swift sets the secondary button by level, not by module: Nudge "Pause, then choose", Commit "Start the wait", Lockdown "Get help". So "Get help" exists only on Lockdown shields, and a Nudge shield (likely the gaming one) has no help entry at all. ShieldActionExtension.swift answers `.close` plus a local notification for everything and ignores the submenu cases (`default: return .close`). It does not yet use `.openParentalControlsApp` (Step 1 covers that).
- Owner items 4 and 7, ride it out unclear: SOSFlowView.swift hub has the title "You're here. That's the hard part done." with no sentence saying what SOS is. The buttons are "Ride it out · 10 minutes", "Read your why", "Ping {name}" or "Add a partner to ping someone", and helplines for Gambling only.
- The X3 check-out asks "How's the urge now?" with buttons 1–5 labelled "gone … still strong". 1 is the good end, and nothing explains why the question is asked.
- X3-Saved says "Saved. That's N urges ridden out this month" with "Back home" and "Ride it out again". The count includes "End early" sessions and skipped ratings.
- The 1–5 ratings are stored (`saveUrge`, AppModel.swift:766) but never shown back anywhere.
- helplines.json holds one entry (SOS Spielsucht, checked 2026-12-03) with no fields for module, age or channel. X6 also shows "Spielsperre guide: coming in a later version".

## Findings

- Bug: SOS opened from Home never shows helplines, because showsHelplines depends only on context.fromGambling and Home passes the default false. This explains owner item 13. — *verified*; source: /home/nucadmin/ungoon/apps/ios/App/Sources/Features/SOS/SOSStore.swift:55; /home/nucadmin/ungoon/apps/ios/App/Sources/Model/AppModel.swift:744
- The shield help entry depends on the protection level, not the module: Nudge 'Pause, then choose', Commit 'Start the wait', Lockdown 'Get help'. A gaming shield at Nudge and a porn shield at Lockdown therefore look different, and only Lockdown offers help. — *verified*; source: /home/nucadmin/ungoon/apps/ios/Extensions/ShieldConfiguration/ShieldConfigurationExtension.swift (configuration(level:slot:)); ShieldActionExtension.swift handoffKind(for:)
- The spec contradicts itself. SO-1 puts SOS on every shield; the wireframes (06:1646) put it only on S1-CapReached, S2 and S3, not on the S1 pause states. SO-5 limits helplines to the Gambling context. S7 and X1 are two overlapping help screens. — *verified*; source: Vault 04 PRD.md:470-497; 06 Wireframes.md:1646, 2016, 2912-2960
- The urge ratings from X3 are stored on the device but never shown back to the user. Only the monthly count appears in the X3-Saved line. — *verified*; source: grep of saveUrge and urgesThisMonth in apps/ios/App/Sources (AppModel.swift:173, :766; SOSStore.swift:126)
- Urge surfing (Bowen & Marlatt 2009, RCT, N=123 student smokers, cue exposure): brief mindfulness or urge-surfing instructions did NOT reduce urges compared with control, but the group smoked significantly fewer cigarettes over 7 days. The method changes the response to an urge, not its strength. — *verified*; source: Psychol Addict Behav 2009;23(4):666-671, PMID 20025372, https://pubmed.ncbi.nlm.nih.gov/20025372/ (abstract via Europe PMC)
- Ultra-brief mindfulness (11 min) vs relaxation in at-risk drinkers (N=68, double-blind RCT): relaxation reduced craving more right away, but only the mindfulness group drank less at 7 days. This again separates in-the-moment craving scores from behaviour. — *verified*; source: Kamboj et al. 2017, Int J Neuropsychopharmacol, doi:10.1093/ijnp/pyx064, PMID 29016995
- Monitoring progress works (meta-analysis, 138 RCTs, N=19,951): interventions that increase progress monitoring improve goal attainment (d=0.40), more so when the information is physically recorded or reported. This supports recording an outcome and showing it back, but it is about goal progress in general, not urge ratings. — *verified*; source: Harkin et al. 2016, Psychological Bulletin, doi:10.1037/bul0000025, PMID 26479070
- Gambling just-in-time app (GamblingLess: In-The-Moment, microrandomised trial, N=192 adults): tailored in-the-moment modules, including 'Curbing Cravings', were no better than brief encouragement at preventing the next gambling episode (OR 1.05). Large pre/post improvements had no control group. Compliance with ratings 3 times a day was only 31.7%. — *verified*; source: JMIR 2026, doi:10.2196/79852, PMID 43122669
- Online self-help for problematic porn use (Hands-off, RCT vs waitlist, N=264): lower use frequency (d=1.65) and lower craving (d=0.40) at 6 weeks. The programme mixed MI, CBT and mindfulness, so urge surfing alone was not isolated; the results are preliminary. — *verified*; source: Bőthe et al. 2021, J Behav Addict 10(4):1015-1035, doi:10.1556/2006.2021.00070; https://www.ncbi.nlm.nih.gov/pmc/articles/PMC8987418/
- No published RCT was found that tests urge surfing specifically for gambling, gaming or porn. A 'Surf the Urge' trial for 14–24-year-olds lists gambling but only a registry entry was found. The evidence for a 10-minute timer is extrapolated from smoking and alcohol studies. — ***UNVERIFIED***; source: Web and Europe PMC searches 2026-12-05; https://ctv.veeva.com/study/evaluation-of-a-brief-surf-the-urge-intervention
- The claim that urges peak and pass within a fixed number of minutes (folk figures of 3–20 min) has no source found that gives a duration in minutes. Marlatt's wave metaphor is real; the timing is not established. — ***UNVERIFIED***; source: Search 2026-12-05 (EMA craving literature); Marlatt & Gordon 1985 as cited in Bowen 2009
- The one sec PNAS study found that a one-tap dismiss option and a short delay reduce opens, while a reflection message alone did not work. This supports keeping 'Close' as the strong primary on every shield. — *verified*; source: PF-31; https://www.pnas.org/doi/10.1073/pnas.2213114120
- SOS Spielsucht / 'Spielen ohne Sucht': 0800 040 080, 24 h, free, anonymous. The FR site sos-jeu.ch lists the same number ('ligne d'aide gratuite et disponible 24h/24h'). Its contact page points to SafeZone.ch for online counselling. — *verified*; source: https://www.sos-spielsucht.ch/de/kontakt/ ; https://www.sos-jeu.ch/
- Ticino: the same 0800 040 080 is cited as the 24 h free anonymous gambling line ('Sos-gioco'), with Ingrado counselling centres and 143 as other first contacts. Source is press, not the operator. — ***UNVERIFIED***; source: https://www.tio.ch/ticino/attualita/1923655/sete-di-scommesse-sportive-in-vista-dei-mondiali-arriva-game-changer ; https://www.rsi.ch/info/svizzera/Oltre-8%E2%80%99000-autoesclusioni-dal-gioco-d%E2%80%99azzardo-nel-2025--3896438.html
- Die Dargebotene Hand 143: 'Wir sind immer für Sie da. Persönlich, anonym und vertraulich.' Chat and mail are also offered. FAQ: 'Das Gespräch ist kostenlos. Je nach Telefonanbieter:in fallen für Sie Verbindungsgebühren an.' Languages DE/FR/IT/EN; English line 0800 143 000, 6–11 pm. For everyone in Switzerland and Liechtenstein. — *verified*; source: https://www.143.ch/ ; https://www.143.ch/de/hilfe/faq/
- Pro Juventute 147: free and confidential, around the clock, and the call does not appear on the phone bill. WhatsApp counselling daily 7:30–22:00, peer chat Mon–Thu 19–22, email beratung@147.ch. Aimed at 'junge Menschen'; no explicit upper age limit was found (one third-party source conflicts). — *verified*; source: https://www.147.ch/de/
- SafeZone.ch (run by BAG and Infodrog with cantons): national online addiction counselling, free and anonymous, first reply within 3 working days. Topics include gaming, gambling, online addiction and shopping; porn or sex is not listed. Available in DE/FR/IT. — *verified*; source: https://www.safezone.ch/ ; https://www.bag.admin.ch/de/hilfsangebote-sucht
- Sucht Schweiz does not run a public helpline. Its site shows only an office number (021 321 29 11). It is therefore not a good 'call now' entry; Suchtindex (Infodrog) is the directory of local counselling centres. — *verified*; source: https://www.suchtschweiz.ch/ ; https://www.infodrog.ch/de/hilfe-finden/suchtindex.html
- Swiss medical emergency number 144 (and 145 Tox Info) are listed by the BAG as emergency contacts. — *verified*; source: https://www.bag.admin.ch/de/hilfsangebote-sucht
- Competitor I Am Sober (192k ratings): 'Remember why you quit — add reasons and photos', daily pledge, trigger analysis, withdrawal timeline. Its description mentions no panic button and no helplines. It supports photos in the why note (Step 6). — *verified*; source: https://apps.apple.com/us/app/i-am-sober/id672904239
- Competitor Brainbuddy: 100-day programme, daily checkup, blocker, community. Its App Store description mentions no panic button or helplines. — *verified*; source: https://apps.apple.com/us/app/brainbuddy-quit-pmo/id726780077
- Competitor QUITTR: its core feature is a 'panic button' that, according to The Week (21 Aug 2025), 'shames users about to relapse'. Dazed says it makes the phone vibrate. Its App Store page id6532588521 returned HTTP 404 on 2026-12-05; whether it was removed is unconfirmed. — ***UNVERIFIED***; source: https://theweek.com/health/the-app-tackling-porn-addiction ; https://www.dazeddigital.com/life-culture/article/70018/1/quitting-porn-addiction-self-improvement-young-men-quittr-app
- Competitor 'Fortitude' is probably Fortify (the vault competitor list says Fortify). The official listing 'Fortify - Find Freedom' mentions tools, coaching, teletherapy and community but no panic button. A separate listing 'Fortify: Quit Porn Addiction' by another developer advertises an 'Emergency panic button' and an AI coach and lists no helplines. — *verified*; source: https://apps.apple.com/us/app/fortify-find-freedom/id1304648824 ; https://apps.apple.com/us/app/-/id6739021562
- Competitor Remojo: no iOS App Store listing was found. The Android listing and press describe a blocker, accountability features and a 90-day reboot plan, with no confirmed panic or helpline feature. — ***UNVERIFIED***; source: https://techcrunch.com/2021/11/18/remojo-gets-funding-to-help-men-quit-porn/ ; https://apps.appfollow.io/android/remojo-quit-porn-for-good/app.remojo.android
- Comparable apps: Iron Will offers a '1-tap SOS signal' to the community, a 4-4-4 box-breathing pacer and 5- and 15-minute timers. No Nut lists a 'Panic Button' and breathing exercises. None of the porn-app listings checked mention Swiss or any national helplines, so a correct per-country helpline list is a gap Ungoon can fill. — *verified*; source: https://apps.apple.com/us/app/iron-will-quit-your-addiction/id1527861145 ; https://apps.apple.com/us/app/no-nut-quit-your-addiction/id1606029127
- Hypothesis, not evidence: people in a high-craving state overestimate how long and strong future urges will be, so showing their own past 'it faded' outcomes could help. No primary source was found for the craving-overprediction finding (a search snippet only). — ***UNVERIFIED***; source: Search snippet 2026-12-05; primary source not found

## Options

### Shield A: same secondary button 'Get help' on every level; the level action moves into the app
- **Pros:** Identical on every shield (fixes owner item 6). Two clear choices: 'Close' (strong, PF-31) or 'Get help'. On iOS 26.5+ it opens the help screen directly (PF-10). The help screen's top card carries the level action ('Still want it? Pause, then choose' / 'Start the wait' / 'Ask Sam to unlock'). Works on all iOS versions with no submenu.
- **Cons:** Puts the Nudge 'open anyway' path behind a button labelled help, which could read as odd. Changes Step 1's Pause/Commit wording, so it must be decided together with Step 1. Adds one screen to the Nudge open path.

### Shield B: secondary button opens a submenu on iOS 26.4+ (level action plus 'Get help', always in the same position)
- **Pros:** Keeps the level action one tap from the shield. 'Get help' sits in the same place on every shield. Uses the documented API (≤3 items, system Cancel).
- **Cons:** Help is hidden behind a menu, which the owner may not find (the problem he reported). The secondary label must be generic ('Options'). Below 26.4 it needs a fallback. The submenu cases are currently ignored in ShieldActionExtension (`default: .close`).

### Shield C: keep level-specific buttons; add the help line only to the subtitle
- **Pros:** No change to the button model.
- **Cons:** The subtitle cannot be tapped (PF-12), so it does not fix the inconsistency.

### Help screen 1: merge X1 + S7 + X6 into one 'Get help' screen (recommended)
- **Pros:** One entry and one layout everywhere: Home, every shield, module detail, weakening gate. Helplines are always visible and ordered by context, which fixes item 13. Removes the S7/X1 duplication and the separate 'SOS' concept.
- **Cons:** Spec rewrite across SO-1, SO-5, S7, X1, X6, M1 and the S5 copy. Must handle the shield-context top card variants (paired, solo, lock active).

### Urge check-out 1: drop the 1–5 score; ask one outcome question with an optional 3-way feeling
- **Pros:** Matches the evidence that urge surfing changes behaviour, not urge strength (Bowen 2009, Kamboj 2017). Plain question: 'Did you get through it?' Yes / Not this time, then optional 'The urge now: weaker / about the same / stronger'. Can be shown back honestly ('You got through 7 of 9 urges this month'), which monitoring research supports (Harkin 2016). Removes the reversed-scale confusion.
- **Cons:** Loses fine-grained data (only used on the device anyway). 'Not this time' must be worded without shame.

### Urge check-out 2: keep 1–5, explain it and show a before/after trend
- **Pros:** Least change.
- **Cons:** Needs a 'before' rating too (an extra step mid-urge). The urge may not drop even when the method works (Bowen 2009), so the trend can discourage. The owner already did not understand it.

### Helplines: one bundled list, always shown, context-ordered
- **Pros:** Every module gets a person to call. Gambling context puts SOS Spielsucht first; others put 143 first. 147 for young people, SafeZone for written counselling, 144 for emergencies. No backend event (D7, PF-30).
- **Cons:** More entries to re-check each release. 143 and 147 are general crisis and support lines, not addiction specialists, so the copy must say what each is for. No dedicated Swiss porn or gaming helpline was found.

## Recommendation (research view)

Build one "Get help" screen for every entry point and drop the word "SOS". Fix the helpline bug either way. Rebuild ride it out with a plain purpose and a yes/no outcome instead of the 1–5 score.  1. NAMING. Replace "SOS" with "Get help" in the Home pill, shields, notifications and VoiceOver. On iPhone, "SOS" already means calling emergency services (Apple support 104992), and the owner did not understand it. Keep the Home pill always visible, labelled "Get help" with a hand or lifebuoy icon. VoiceOver: "Get help. Tools for a strong urge, your partner and helplines."  2. SHIELDS (decide together with Step 1). Prefer option A: every shield has primary "Close" and secondary "Get help", identical across modules and levels. On iOS 26.5+ "Get help" answers `.openParentalControlsApp` and lands on the help screen; below 26.5 the notification text is "Tap for help" (S5-Help). The subtitle stays level-specific and says in one sentence what is possible: "Close it, or get help and choose what to do." If the owner wants the Nudge open path one tap from the shield, fall back to option B: secondary "Options", whose submenu is [level action, "Get help"] with "Get help" always last.  3. ONE HELP SCREEN. Merge X1 + S7 + X6 into a full-screen cover.
- Title: "Get help".
- Line: "A strong urge feels urgent, but it rises and falls. Pick one thing below. You can close this any time."
- Block 0, only when opened from a shield: "{Module} is {paused/locked}", then the level action ("Pause, then choose" / "Start the wait" / "Ask Sam to unlock · 5–60 min" / "Locked until 2 Jan" / "Lower the level · 24 h wait").
- Block 1, "Ride out the urge": button "Wait it out · 10 min". Subtext: "Breathe along while the urge rises and falls. You don't have to fight it, just don't act on it yet."
- Block 2, "Remember why": the first line of the why note, tappable (photos later, Step 6).
- Block 3, "Reach someone":  
- "Message Sam" with subtext "Sam gets: '{name} is having a hard moment.' Nothing else." If there is no partner: "Add a partner".  
- Helplines, always shown, ordered by context.  
- Footer: "In danger right now? Call 144."  4. HELPLINE LIST. Make helplines.json v2 with fields modules, channels, ageNote, languages and checked.
- SOS Spielsucht, 0800 040 080: "Gambling. 24 h, free, anonymous" (DE/FR, Ticino per press), links sos-spielsucht.ch and sos-jeu.ch. First in the Gambling context; also listed for everyone.
- Die Dargebotene Hand 143: "Talk to someone now, about anything. Day and night, anonymous" (chat and mail at 143.ch; EN 0800 143 000, 18–23). First for porn, gaming, social and custom.
- Pro Juventute 147: "For young people. Free, confidential, around the clock; WhatsApp too". Shown to all with that label, since there is no age data.
- SafeZone.ch: "Prefer to write? Free, anonymous addiction counselling online (reply within 3 working days)".
- Calls and links open from the device only, with no backend event (D7). Re-check before each release.  5. RIDE IT OUT REBUILD (X2/X3).
- Before starting, one sentence: "For the next 10 minutes, just breathe and notice the urge. Most urges ease if you don't feed them." Avoid a promise that it "will" pass (App Review 1.4.1; Bowen 2009 found urges did not drop).
- Keep breathing and the 2-minute prompts. Add a visible "Stop" that is not shaming. Keep the 10:00 default for now: no evidence supports a specific length, so record that as an assumption.
- Replace the 1–5 score with X3 "Did you get through it?" [Yes, I did] [Not this time]. Then optional: "The urge now:" weaker / about the same / stronger. Stored on the device only.
- Show it back: "You got through 7 of 9 urges this month" (Harkin 2016). Share only the session count, as before.
- Replace "Back home / Ride it out again" with "Done" and "Still strong? Get help" (back to the help screen, where 143 and the partner are visible).  6. SPEC CHANGES TO DRAFT AFTER OWNER OK: SO-1 (entry everywhere, renamed), SO-2 (outcome question instead of 1–5), SO-5 → "Helplines for all modules", S7 merged into X1, X6 list, wireframes 06:1646 W-Q1 resolved, S5-Help copy. Code bug to fix in any case: SOSStore.showsHelplines must not depend on fromGambling.

## Risks

- Showing general crisis lines (143, 147) on an addiction app could suggest crisis capacity Ungoon does not have. Each line needs a plain sentence saying what it is for, plus the 144 emergency line.
- Helpline data changes over time (numbers, hours, WhatsApp windows). It needs a 'checked' date and a re-check before each release, as PF-30 already requires. The Ticino coverage of 0800 040 080 rests on press sources, not the operator.
- Pro Juventute 147 has no documented upper age limit, so labelling it 'under 25' would be unverified. Use 'for young people'.
- Option A changes the Nudge open path that Step 1 is redesigning. Steps 1 and 3 must be decided together or the shield copy will change twice.
- Option B depends on the iOS 26.4+ submenu. ShieldActionExtension currently ignores submenu taps (`default: .close`), and the repo still targets iOS 26.0, so older devices need a fallback.
- Over-claiming: copy like 'the urge will pass in 10 minutes' or 'science-backed' is not supported for gambling, porn or gaming (no specific RCT found; GamblingLess MRT was null for in-the-moment modules) and risks App Review 1.4.1 scrutiny.
- Privacy D7/PR-2: helpline taps, outcomes and the why note must stay on the device. The partner ping must stay sender + time, with the module kind opt-in only. A per-module helpline order must never send module identity anywhere.
- Removing the 1–5 data changes SO-2/ST wording and the existing previews and tests (X3 variants). The test suite and spec IDs must be updated together.
- A 'Not this time' answer can make someone feel worse after a relapse. The copy needs to be shame-free; QUITTR's panic button has been criticised for shaming users (The Week, 2025).

## Questions the research raised for the owner

> [!note] The plan in [[07 Improvement Round 1]] reduces these to at most 3 per step; the rest became defaults.

- Rename 'SOS' to 'Get help' everywhere (Home, shields, notifications)? It avoids confusion with the iPhone's own Emergency SOS.
- Shields: should every shield show 'Close' + 'Get help' (A, simplest and identical everywhere, with the pause or wait options inside the app), or 'Close' + an 'Options' menu (B, one tap closer to opening the app but help is hidden in a menu)?
- Urge check-out: replace the 1–5 score with 'Did you get through it? Yes / Not this time' plus an optional 'weaker / same / stronger'?
- Which helplines should every user see: SOS Spielsucht 0800 040 080, Die Dargebotene Hand 143, Pro Juventute 147 (young people), SafeZone.ch (write instead of call), plus 'In danger right now? Call 144'? Should any be dropped or added?
- Keep the timer at 10 minutes, or offer a shorter '2 minutes' option with 'keep going'? There is no hard evidence for any exact length.
- Should the help screen still mention 'Swiss casino self-exclusion (Spielsperre) guide: coming later', or hide it until v1.1?
- App language: should help copy and helpline names ship in German (and French) for v1, given the Basel audience, or English first?

## Platform claims checked

| # | Claim | Status | Source | Verifier note |
|---|---|---|---|---|
| 1 | A shield has 2 buttons. Since iOS 26.4 the secondary button can carry a submenu of up to 3 items (secondaryButtonSubmenuItems); the system adds Cancel automatically, and taps arrive as first/second/thirdSecondarySubmenuItemPressed. | verified | https://developer.apple.com/tutorials/data/documentation/managedsettingsui/shieldconfiguration/secondarybuttonsubmenuitems.json (introducedAt iOS 26.4); PF-12 | I found nothing that contradicts the claim, and Apple's own documentation confirms it. Checked on 2026-12-05 against Apple's documentation JSON.  - **Verified (submenu items):** ShieldConfiguration.secondaryButtonSubmenuItems is declared as `let secondaryButtonSubmenuItems: [String]?`. It is available from iOS, iPadOS and Mac Catalyst 26.4. The docs say: "Add up to three array elements". They also say: "The system automatically adds a Cancel button to dismiss the menu." - **Verified (button taps):** each item tap arrives as ManagedSettings.ShieldAction .firstSecondarySubmenuItemPressed, .secondSecondarySubmenuItemPressed or .thirdSecondarySubmenuItemPressed.  Three details to add:  1. **"2 b… |
| 2 | On iOS 26.5+ a shield button can answer .openParentalControlsApp, which opens Ungoon directly, so 'Get help' can land on the help screen with no notification step. | verified | https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldactionresponse/openparentalcontrolsapp.json (iOS 26.5); PF-10 | Not refuted. Two parts are confirmed and three are not.  VERIFIED: Apple's documentation lists `ShieldActionResponse.openParentalControlsApp` as a case of `ShieldActionResponse`, available from iOS, iPadOS and Mac Catalyst 26.5. Its description reads: "An instruction for the system to open your parental controls app that is responsible for shielding the application or web browser". The other cases are `.close`, `.defer` and `.none`. Because the response opens the app straight from the shield button, no notification step is needed on 26.5+.  UNCONFIRMED, so the design must not rely on these: (1) Landing on the help screen. The case takes no parameters, so there is no URL, deep link or user in… |
| 3 | 'SOS' is already an iPhone system term. Emergency SOS ('Use SOS to contact emergency services on your iPhone') calls emergency services and alerts emergency contacts. Using 'SOS' for an urge tool can be confused with it, and the owner did not understand what SOS meant. | verified | https://support.apple.com/en-us/104992 | I could not refute the claim. Apple's own wording backs it up. The cited page is titled "Use SOS to contact emergency services on your iPhone". It says: "By default, iPhone plays a warning sound, starts a countdown, then calls the emergency services." It also says: "After an emergency call ends, your iPhone alerts your emergency contacts with a text message, unless you choose to cancel." iPhone also sends your current location, and keeps updating contacts for a while. So 'SOS' is an established iPhone system term for calling emergency services and alerting contacts.  The owner's confusion is confirmed by the owner's TestFlight feedback file (row 13, "What is SOS for? Couldn't find the gambli… |
| 4 | App Review Guideline 1.4.1: medical apps that could give inaccurate information or be used for treatment 'may be reviewed with greater scrutiny'; accuracy claims must be supported and apps should remind users to check with a doctor. Help copy should therefore not promise clinical outcomes such as 'the urge will go away'. | verified | https://developer.apple.com/app-store/review/guidelines/ (1.4.1) | Not refuted. I checked it against the current live text of Guideline 1.4.1, fetched 2026-12-05. The quoted parts are accurate. The guideline says: "Medical apps that could provide inaccurate data or information, or that could be used for diagnosing or treating patients may be reviewed with greater scrutiny." It also says: "Apps should remind users to check with a doctor in addition to using the app and before making medical decisions." Both are verified.  Three nuances (each verified against the same text): (1) The disclosure rule covers accuracy claims about health measurements only. The exact wording is "Apps must clearly disclose data and methodology to support accuracy claims relating to… |

## Sources (accessed 2026-12-05)

- https://apps.appfollow.io/android/remojo-quit-porn-for-good/app.remojo.android
- https://apps.apple.com/us/app/-/id6739021562
- https://apps.apple.com/us/app/brainbuddy-quit-pmo/id726780077
- https://apps.apple.com/us/app/fortify-find-freedom/id1304648824
- https://apps.apple.com/us/app/i-am-sober/id672904239
- https://apps.apple.com/us/app/iron-will-quit-your-addiction/id1527861145
- https://apps.apple.com/us/app/no-nut-quit-your-addiction/id1606029127
- https://ctv.veeva.com/study/evaluation-of-a-brief-surf-the-urge-intervention
- https://developer.apple.com/app-store/review/guidelines/
- https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldactionresponse/openparentalcontrolsapp.json
- https://developer.apple.com/tutorials/data/documentation/managedsettingsui/shieldconfiguration/secondarybuttonsubmenuitems.json
- https://pubmed.ncbi.nlm.nih.gov/20025372/
- https://support.apple.com/en-us/104992
- https://techcrunch.com/2021/11/18/remojo-gets-funding-to-help-men-quit-porn/
- https://theweek.com/health/the-app-tackling-porn-addiction
- https://www.143.ch/
- https://www.143.ch/de/hilfe/faq/
- https://www.147.ch/de/
- https://www.bag.admin.ch/de/hilfsangebote-sucht
- https://www.dazeddigital.com/life-culture/article/70018/1/quitting-porn-addiction-self-improvement-young-men-quittr-app
- https://www.infodrog.ch/de/hilfe-finden/suchtindex.html
- https://www.ncbi.nlm.nih.gov/pmc/articles/PMC8987418/
- https://www.pnas.org/doi/10.1073/pnas.2213114120
- https://www.rsi.ch/info/svizzera/Oltre-8%E2%80%99000-autoesclusioni-dal-gioco-d%E2%80%99azzardo-nel-2025--3896438.html
- https://www.safezone.ch/
- https://www.sos-jeu.ch/
- https://www.sos-spielsucht.ch/de/kontakt/
- https://www.suchtschweiz.ch/
- https://www.tio.ch/ticino/attualita/1923655/sete-di-scommesse-sportive-in-vista-dei-mondiali-arriva-game-changer

## Related

- [[07 Improvement Round 1]]
- [[research/platform-facts]]
- [[research/owner-feedback-2026-12-05-testflight1]]
