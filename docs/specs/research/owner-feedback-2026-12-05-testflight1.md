---
tags: [ungoon, feedback]
date: 2026-12-05
---
# Owner feedback — TestFlight build 1 (2026-12-05)

First on-device test (installed via TestFlight; cable data link on the phone is broken).

| # | Feedback | Area | Status |
|---|---|---|---|
| 1 | Shield icon on a blocked app is barely visible | Shields S1–S5 | Fix in design round |
| 2 | White "Close" on light-blue button clashes with the plain "Pause, then choose" below | Shields | Fix in design round (ShieldConfiguration limits apply) |
| 3 | Pause mechanics not understood: app closes, a pop-up appears, tapping it does nothing (Commit) | S5 hand-off, LV | Bug + flow rework; use iOS 26.5+ direct open (PF-10) |
| 4 | Lockdown → "ride it out" screen: no idea what to do or what the options mean | X1–X5 urge mode | Rework copy + flow |
| 5 | Website options look random; wants local-VPN style blocking for porn/gambling | MO-3 / web | Research (PF update) |
| 6 | "Get help" buttons differ between gaming and porn shields | Shields / SOS | One consistent help entry |
| 7 | Urge score at the end and "back home / ride out again" unclear | X urge mode | Rework |
| 8 | Add pictures/videos to the "reason why" | Why note (SO) | New feature; on device only (PR-2) |
| 9 | Red Lockdown lock next to a greyed lock on Home looks cheap | M1/M2 | Design round |
| 10 | Let people reach Home first; don't force picking a module (and a timer) before they can even add a partner; what does a partner-only user do? | Onboarding O1–O7 | Flow rework: Home first, modules optional, partner-only path |
| 11 | Overall looks bland, "like iOS Clock" | Visual identity | 3 design directions for owner to pick |
| 12 | Hard-set check-in to 36 h, hide the setting | Heartbeat | Decided: fixed 36 h, no UI |
| 13 | What is SOS for? Couldn't find the gambling hotline | SOS / X6 | Explain SOS on screen; helpline reachable from SOS for every module, not only Gambling |
| 14 | Asked about a viral "rune" design skill/repo ("like Electron but in Rust") | Tooling | Being identified |
