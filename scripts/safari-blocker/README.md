# Safari blocker lists (build 5, slice 2)

NUC pipeline for the lists the Safari content blocker ships with (note 09 §5.1, design from note 08 §5 without
Bloom/PIR). Lists ship **with app updates only**. Stdlib Python 3 (run with `-I`), plus `curl`, `openssl`,
`pdftotext` for the fetch.

## Output (in git): `apps/ios/App/Resources/blocker/`

| File | Content |
|---|---|
| `porn.txt` | Sinfonietta `pornography-hosts` (the careful list, ~42k) after normalising and review |
| `gambling.txt` | ESBK blocklist + Gespa blocklist + curated Swiss `gambling-domains.json` (licensed Swiss sites are blocked too) + forward targets |
| `porn-license.txt` | MIT notice of the porn list (must ship with it) |
| `manifest.json` | `format`, `version` (bumped only when a list's bytes change), `date` (fetch date), per list `file`/`sha256`/`count`/`bytes`, notice sha256, sources (URL + sha256) |

List format: one domain per line, lowercase ASCII (IDN as Punycode), no `www.`, no key whose parent is also listed,
sorted bytewise, unique, LF, final newline. No `*`, no rule JSON: the app's `SafariBlockerRules` adds `*` and builds
the rules on the device (note 09 §5.2–5.3).

## Run (per app release; ESBK changes quarterly: late Feb, May, Aug, Nov)

```bash
scripts/safari-blocker/fetch.sh                      # -> /mnt/data/ungoon/safari-blocker/<date>/raw (never the repo)
python3 -I scripts/safari-blocker/build.py /mnt/data/ungoon/safari-blocker/<date>          # guards + card.md
# read <date>/card.md and <date>/diff/*.txt; fix remove.txt / keep.txt / redirects.txt; rerun
python3 -I scripts/safari-blocker/build.py /mnt/data/ungoon/safari-blocker/<date> --install  # copies into the bundle
python3 -I scripts/safari-blocker/check_bundle.py   # also run by scripts/verify.sh
```

- `fetch.sh` reuses `scripts/gambling-list/build-candidates.sh` (ESBK PDF + `pdftotext`, Gespa RSA signature with
  the pinned key). Porn list, its licence, the Public Suffix List and the Tranco list are pinned by commit / list id
  **and sha256** in `config.json`; any mismatch stops the fetch. `raw/sources.json` is written last, so an
  interrupted fetch can never be built.
- `build.py` reads only `raw/` + the reviewed files here. Same inputs = same bytes (shown 2026-12-09: two runs, two
  work dirs, identical sha256). Exit 1 on any guard failure; then nothing is written to `out/` or installed.
- `--accept-diff` only after the owner has seen the card (diff guard: gambling ±15 %, porn ±10 % churn).
- To move to a newer porn list / PSL / Tranco list: change commit or id **and** sha256 in `config.json`.

## Guards (fail loudly)

- count bounds per list (`config.json`), ESBK/Gespa parse minimum;
- every curated `licensedCH` / `lotteryCH` key present;
- no key is a public suffix (PSL, incl. private section: `blogspot.com`, `github.io`, …);
- **never-block**: no key equals, contains or sits under a site in `never-block.txt` or a host linked from
  `helplines.json` (canary `example.com`, Apple/Google, Swiss banks, admin.ch, help sites, news). Fix with
  `remove.txt` (false positive) or `keep.txt` (reviewed adult subdomain of a big site, e.g. `nsfw.reddit.com`);
- diff guard against the bundled version (above).

Review aids in the card (never change the output): Tranco top-20k hits (popular sites on the list), IDN keys with an
unlisted ASCII twin (`xn--bcher-kva.de` → `buecher.de`), added/removed samples, stale lines in the reviewed files.

## Reviewed inputs (in git, one reason per line)

| File | Line |
|---|---|
| `never-block.txt` | `<domain> <reason>` |
| `remove.txt` | `<domain> <porn\|gambling\|*> <reason>` — also drops the key's subdomains |
| `keep.txt` | `<domain> <reason>` |
| `redirects.txt` | `<from> <to> <porn\|gambling> <reason + date>` — `<to>` is added when `<from>` is listed (note 09 §9.1) |

`probe_redirects.py DOMAINS OUT.tsv` follows HTTP redirects and lists forward-target candidates for a person to
copy into `redirects.txt`. It contacts every listed site; run it only on lists you mean to contact (2026-12-09: the
40 curated Swiss gambling entries only).

`spike-domains.py` is the slice-0 synthetic 100k test list, unrelated to the shipped lists.

Licences: Sinfonietta list MIT (notice shipped); ESBK/Gespa are official rulings (URG Art. 5 reading, no counsel);
no GPL lists. Note: `scripts/gambling-list/README.md` ("never bundle the full official lists") is about the
50-domain Screen Time list; bundling ESBK + Gespa in the Safari list is the owner's build-5 decision (note 09 §1).
