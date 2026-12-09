# Safari blocker list pipeline (Step 7)

Builds the two website lists the Safari content blocker ships with: `porn.txt` and `gambling.txt` plus
`manifest.json` in `apps/ios/App/Resources/blocker/`. Plan: `docs/specs/09 Step 7 Safari blocker.md` §5.1; list
design: `docs/specs/08 Step 7 URL filter.md` §5 (without Bloom filter and PIR). The app turns the lists into Safari
rules on the phone (`SafariBlockerRules` in UngoonCore). No rule JSON is built here.

The lists stay on the phone. Nothing in this folder talks to the backend (brief D7).

## Files

| File | What it is |
|---|---|
| `pipeline.py fetch [WORKDIR]` | Network stage. Downloads and verifies every source into the work dir. |
| `pipeline.py build [WORKDIR] --version N [--date D] [--install]` | Pure stage, no network. Same work dir + same repo files = same bytes. `--install` copies the result into the app bundle folder. |
| `check-lists.py` | Offline check of the bundled files. Run by `scripts/verify.sh` on both hosts. |
| `test-guards.sh WORKDIR` | Breaks one input at a time in a copy of the work dir and expects each guard to stop the build. |
| `probe-redirect.py DOMAIN` | Opt-in: where one listed gambling site forwards to. Never run by the pipeline. |
| `sources.json` | Pins: porn list commit + sha256, Public Suffix List commit + sha256, Tranco list ID + sha256, Gespa key hash. |
| `allowlist.tsv` | Keys that never ship: false positives and keys held for review. `domain, scope, reason`. |
| `confirmed-block.tsv` | Top-site keys that are confirmed porn / gambling sites and do ship. `domain, list, reason`. |
| `never-block.txt` | Hand list (Apple, Google, banks, Swiss government, news, help sites). No override. |
| `redirect-targets.tsv` | Known forward targets of listed sites. `list, source, target, reason`. |
| `spike-domains.py` | Slice 0 spike only (synthetic 100,000-domain test list). Not part of the pipeline. |

Tools: `python3` (stdlib only, runs on macOS system Python 3.9; always `python3 -I`), `curl`, `openssl`,
`pdftotext` (Linux: `poppler-utils`; macOS: `brew install poppler`).

## Work dir

Raw downloads never go into git. Default work dir: `/mnt/data/ungoon/safari-blocker/<UTC date>/` when `/mnt/data`
exists (NUC root-disk rule), otherwise `~/Library/Caches/ungoon/safari-blocker/<UTC date>/` (Mac). Pass another
path as the argument. A path inside the repo is refused.

`fetch` writes `fetch.json` (URL, sha256 and status per source). `build` writes `out/porn.txt`, `out/gambling.txt`,
`out/manifest.json` and the review card `review.md`. The card is not posted anywhere.

## Sources

| List | Source | How it is verified |
|---|---|---|
| gambling | Gespa `gespa_blocklist.txt` | RSA / SHA-256 signature with Gespa's public key; the key's hash is pinned. Checked at fetch and again at build. |
| gambling | ESBK "Sperrliste" PDF (newest dated file on the ESBK page) | sha256 recorded; `pdftotext -layout`; every row needs a date; newest row date = PDF date; at least 1,000 rows. |
| gambling | `gambling-domains.json`, entries `licensedCH` + `lotteryCH` | Legal Swiss sites, blocked too. The build fails if one is not covered. |
| porn | Sinfonietta `pornography-hosts` as mirrored in StevenBlack/hosts (`extensions/porn/sinfonietta/hosts`), MIT | Pinned by git commit and sha256. This is the "careful" list (owner decision, note 08 §13). |
| guard | Public Suffix List (publicsuffix/list) | Pinned by git commit and sha256. |
| guard | Tranco top 20,000 (tranco-list.eu, list ID) | Pinned by list ID and sha256. |

If a source cannot be fetched or verified, `fetch` marks it failed, keeps going with the rest and exits non-zero.
`build` then holds the list that needs it and writes nothing into the app bundle. With `--partial` it writes the
lists that passed and keeps the shipped file of the held one (never the default).

## What `build` does

1. Re-checks every raw file against `fetch.json` and the pins, and the Gespa signature again.
2. Normalises: lowercase, IDNA to Punycode, trailing dot and leading `www.` removed. Drops hosts that are not valid
   domains, have a TLD that does not exist, or are a public suffix (`co.uk`, `blogspot.com`). Hosts with `ß`, `ς`
   or zero-width joiners are dropped (old and new IDNA rules disagree on them; none on 2026-12-09).
3. Removes `allowlist.tsv` keys (scope `site`: the domain and every listed subdomain; scope `exact`: only the key).
4. Adds `redirect-targets.tsv` targets whose source is still on the list.
5. **Never-block guard.** Stops the build when a key equals, is a parent of, or is a subdomain of a domain in
   `never-block.txt` or a site named in `helplines.json`. Only an `allowlist.tsv` row gets past it.
6. **Top-site guard.** Stops the build when a key is in the Tranco top 20,000, or is a subdomain of such a site,
   and has no row in `confirmed-block.tsv`. (A top site that is itself a public suffix, like `eu.com`, does not
   count. Subdomains of a confirmed top site are fine: the parent's rule covers them.)
7. Drops keys whose parent is listed (the Safari rule `*parent` covers them).
8. **Licensed Swiss guard:** every `licensedCH` / `lotteryCH` site must be covered.
9. **Count guard:** gambling 3,500 to 8,000 keys, porn 30,000 to 60,000 (`COUNT_LIMITS`).
10. **Diff guard** against the shipped list: (added + removed) / shipped over 15 % (gambling) or 10 % (porn) stops
    the build. The card lists every added and removed key. After the owner's OK: `--owner-approved-diff`.
11. Writes the outputs only when every guard passed.

Every guard prints what to review, exits non-zero and leaves `apps/ios/App/Resources/blocker/` as it was.

## Output format (fixed; the Swift parser in UngoonCore reads exactly this)

- `porn.txt`, `gambling.txt`: one lowercase ASCII (Punycode) domain per line, sorted bytewise, unique,
  LF-terminated, no comments, no blank lines. A key covers its subdomains, so `jeux.loro.ch` is not listed next
  to `loro.ch`.
- `manifest.json`: `{"version": Int, "date": "YYYY-MM-DD", "lists": {"gambling": {"file", "count", "sha256"},
  "porn": {…}}, "sources": [String]}`, sorted keys, 2-space indent, trailing LF.
- `LICENSES.md` next to the lists is written by hand (MIT notices, ESBK / Gespa note). Update it when a source changes.

## Per release

1. Re-pin when a newer porn list, Public Suffix List or Tranco list is wanted: put the new commit / list ID into
   `sources.json`, run `fetch`, read the sha256 it reports in the mismatch message, check the download, pin it.
   (`git ls-remote https://github.com/StevenBlack/hosts.git HEAD`,
   `curl https://tranco-list.eu/api/lists/date/latest`.)
2. `python3 -I scripts/safari-blocker/pipeline.py fetch`
3. `python3 -I scripts/safari-blocker/pipeline.py build --version <shipped version + 1>`
4. If a guard stops the build: review each named key. False positive or unsure → `allowlist.tsv`; really a porn
   or gambling site → `confirmed-block.tsv`. Every row needs a reason. Do not open the sites to find out.
5. Read `review.md` (counts, every added and removed key, top-site keys that ship). The owner OKs it.
6. `… build --version N --install`, then `scripts/safari-blocker/test-guards.sh <WORKDIR>` and
   `python3 -I scripts/safari-blocker/check-lists.py`. Commit the three bundle files with the changed hand files.
7. Also run the Screen Time list re-check: `scripts/gambling-list/README.md`.

Bump `--version` whenever the lists change (M9 shows version and date). ESBK publishes about quarterly (late Feb,
May, Aug, Nov); Gespa irregularly. Lists ship with app updates only (owner decision, note 09 §13 answer 2).

## Redirect targets

`bücher.de` forwarded to `buecher.de` in the spike and only the first was blocked. When a listed site forwards to
an address that is not on the list, add a row to `redirect-targets.tsv`. Listed sites are **not** probed in bulk.
`probe-redirect.py` checks one gambling domain when a person asks for it. The file has no rows yet: no such pair
is known in the current lists.

## Licences

- Porn list: MIT (Sinfonietta/hostfiles, StevenBlack/hosts). Notices in `apps/ios/App/Resources/blocker/LICENSES.md`.
- ESBK / Gespa lists: official rulings, very likely free under URG Art. 5 (our reading, not counsel).
- Public Suffix List (MPL-2.0) and Tranco: build-time guards only, not bundled.
- No GPL lists (HaGeZi, OISD). The 937k Block List Project list stays out (owner decision).

## State on 2026-12-09 (version 1)

gambling 4,817 keys (ESBK list of 2026-11-24 with 4,102 rows, Gespa serial 20261124 with 1,041 rows, 16 Swiss
sites); porn 41,346 keys (61,164 hosts in the source). `allowlist.tsv` and `confirmed-block.tsv` were seeded by the
build 5 agent from the domain names alone, without opening a site: **the owner's review is pending.**
