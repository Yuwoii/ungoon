# Gambling list helper (WB-2, WB-3)

NUC tooling for `apps/ios/App/Resources/gambling-domains.json`, the curated list the Gambling module blocks through
`webContent.blockedByFilter` (PF-13: at most 50 string domains per device, split 40 list + 10 own sites, see
`WebFilterPlanner`). Decided in Improvement Round 1, Step 4 (decision 2 = (A)).

**Never bundle the full official lists.** ESBK (~4,100 domains) and Gespa (~1,040) are far over the 50-domain budget,
and bundling them rests on an unconfirmed reading of URG Art. 5. Everything these scripts download stays in the work
directory (default `/mnt/data/ungoon/gambling-list/<date>/`, outside the repo). Only the hand-picked entries go into
the JSON.

## Files

| File | What it does |
|---|---|
| `build-candidates.sh [WORKDIR]` | Downloads the newest dated ESBK blocklist PDF (found on https://www.esbk.admin.ch/de/nicht-bewilligte-online-spiele) and extracts it with `pdftotext -layout`; downloads `gespa_blocklist.txt` + `.sign` + `blocklist.gespa.ch.pub` from https://blocklist.gespa.ch/, checks the key against the pinned SHA-256 and verifies the RSA/SHA-256 signature; then writes `candidates.csv`. |
| `candidates.py` | Merges both lists into `candidates.csv`: `domain, source (esbk / gespa / esbk+gespa), esbk_listed_since, shipped`. |
| `recheck.py JSON [--work WORKDIR]` | The per-release re-check (below). Exit code 1 when anything fails. |

Tools: `curl`, `openssl`, `pdftotext` (poppler-utils), `python3` (stdlib only; run with `-I`).

## The JSON

```json
{ "version": 1, "checked": "2026-12-05", "sources": ["https://…"],
  "entries": [ { "domain": "mycasino.ch", "priority": 7, "source": "licensedCH", "note": "…" } ] }
```

- `priority`: 1 = applied first. The app keeps the first 40 valid domains (`GamblingListLoader.orderedDomains`,
  `WebFilterPlanner.cappedGamblingDomains`).
- `source`: `licensedCH` (ESBK page of licensed Swiss online casinos) · `lotteryCH` (Swisslos / Loterie Romande, each
  checked on the operator's own site) · `esbk` · `gespa` (official blocklists) · `manual`.
- Order (A): licensed Swiss online casinos → Swisslos / Loterie Romande → the largest foreign brands on the ESBK /
  Gespa lists. Swiss ISPs already block the listed foreign sites on their DNS, but never the legal Swiss ones (and not
  over iCloud Private Relay, a VPN or roaming).
- Bare domains only. Whether blocking `example.com` also blocks `www.` / `m.` is **open** (PF-13, Step 4 device
  check 1). Do not add `www.` duplicates until that check is done; if it turns out each brand needs two entries,
  re-pick the 40.
- Bump `version` and `checked` on every change. M9 shows both.

## Per-release re-check (WB-3)

Before every TestFlight / App Store build that ships the list:

1. `scripts/gambling-list/build-candidates.sh` (fresh lists, signature verified).
2. `python3 -I scripts/gambling-list/recheck.py apps/ios/App/Resources/gambling-domains.json --work /mnt/data/ungoon/gambling-list/<date>`
   - every domain still resolves (DNS over HTTPS, so AdGuard on the NUC or Swiss ISP blocking does not hide it);
   - every `licensedCH` domain is still on https://www.esbk.admin.ch/de/online-spielbanken — and look at that page
     for **new** licensed casinos (there were exactly 10 on 2026-12-05) and add them;
   - every `esbk` / `gespa` entry is still on its list.
3. By hand: open each `lotteryCH` domain and confirm it is still a Swisslos / Loterie Romande site (follow redirects;
   note the date in `note`).
4. Replace dead or delisted entries from `candidates.csv` (prefer well-known brands' main domains), update `checked`
   and `version`, run `swift test` in UngoonCore (`GamblingListTests`).

## Checked 2026-12-05

All 40 entries passed `recheck.py` (ESBK list of 24 Nov 2026, Gespa serial 20261124, Gespa signature verified).
Left out because they could not be verified on an operator's site (no HTTPS answer): `sporttip.ch`, `jouezsport.ch`,
`swissloto.ch`. Sporttip is on `swisslos.ch`, Jouez Sport on `jeux.loro.ch`.
