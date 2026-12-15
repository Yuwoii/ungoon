# URL filter dataset (lane U, slice U2)

Builds the inputs of Apple's URL filter (plan `docs/specs/08 Step 7 URL filter.md` §5, `10 Round 2 to release.md`
U2, ADR-0004 draft) from the **same list snapshot as the Safari blocker**: the shipped
`apps/ios/App/Resources/blocker/{gambling,porn}.txt`, which `scripts/safari-blocker/` already fetched, verified,
guarded and had reviewed. No network, stdlib only, always `python3 -I`. Nothing here talks to the backend (D7).

## Files

| File | What it is |
|---|---|
| `build-dataset.py build [WORKDIR] --version N [--date D] [--lists DIR] [--psl FILE] [--previous DIR \| --first-dataset]` | Writes `WORKDIR/out/` and `WORKDIR/size-report.md`. Default WORKDIR `/mnt/data/ungoon/url-filter/<date>/` (root-disk rule); a path inside the repo is refused. |
| `build-dataset.py verify WORKDIR` | Re-checks a built dataset (checksums, counts, canaries, Bloom ⊆ PIR, shardCount 1). |
| `test_build_dataset.py` | Unit tests (temp dirs, fixture PSL). `python3 -I scripts/url-filter/test_build_dataset.py` |
| `canary.txt` | Canary keys, in every dataset forever (plan 08 §5 step 6). Must equal `UrlFilterKeys.canaries` in UngoonCore (tested on both sides). |
| `testdata/host-vectors.tsv` | List entry → key or `!reason`. Read by the Python tests and UngoonCore `UrlFilterNormaliserTests`. |
| `testdata/punycode-vectors.tsv` | RFC 3492 vectors, checked against Python's codec and the Swift `Punycode`. |
| `testdata/psl-excerpt.dat` | A small PSL in the real format for the tests. Not the real list. |

## Inputs

- Safari lists + `manifest.json` (default: the app bundle folder). Every file is checked against the manifest's
  count and sha256 and the fixed format.
- Public Suffix List: by default the newest `/mnt/data/ungoon/safari-blocker/<date>/psl/public_suffix_list.dat`
  (from `scripts/safari-blocker/pipeline.py fetch`); its sha256 must equal the pin in
  `scripts/safari-blocker/sources.json`.
- `--previous`: the last published dataset, for the PIR superset rule.
- `--version` above 1 without `--previous` is refused (it would drop keys older app versions still carry in their
  Bloom filter). `--first-dataset` overrides that only when no earlier dataset was ever shipped; it cannot be
  combined with `--previous`.

## What `build` does

1. Verifies the PSL pin and the Safari lists against their manifest.
2. Checks every key is already a URL-filter key: the Safari pipeline's `normalise()` (lowercase, IDNA → Punycode,
   no `www.`, never a public suffix, known TLD) gives the key back unchanged, its `xn--` labels decode to letters /
   marks / digits and encode back to themselves, and no listed parent covers it. Any other difference **stops the
   build** (both layers must ship the same keys). A key whose `xn--` label decodes to a character IDNA 2008
   disallows (today only `xn--se-sha.com` = `se×.com`) can never be a reachable host: it is dropped and listed in
   the size report.
3. Adds the canaries to every Bloom input and to the PIR set.
4. PIR set = this list ∪ canaries ∪ keys of `--previous` that this list no longer has (older app versions still
   ship them in their Bloom filter, plan 08 §5 step 9), except keys `allowlist.tsv` removes (false positives
   leave at once).
5. Writes `out/` atomically and `size-report.md`.

## Output (`WORKDIR/out/`)

| File | Content |
|---|---|
| `bloom/gambling.txt`, `bloom/porn.txt` | Keys + canaries per category, sorted bytewise, LF. The input of the per-category Bloom files the extension bundles. |
| `pir/keys.txt` | The PIR key set, sorted, LF. |
| `pir/input.txtpb` | `rows { keyword: "<key>" value: "1" }` per key, for `PIRProcessDatabase` (shape **UNVERIFIED**). |
| `device/public_suffix_list.dat` | The pinned PSL without comments (ICANN markers kept) for the app bundle: eTLD+1 on the device without a network fetch (`PublicSuffixList` in UngoonCore). |
| `manifest.json` | Version, date, source pins (Safari list version, manifest sha256, PSL commit + sha256), canaries, per-file sha256 / bytes / count, PIR parameters (shardCount 1, power-of-two shards, use case `ch.phish.ungoon.url.filtering`), Bloom size estimate, the UNVERIFIED list. |
| `SHA256SUMS` | `sha256sum -c` compatible, every file above. |

Same inputs = same bytes (no timestamps; the date is the Safari manifest's unless `--date` is given).

## Not done here (later slices)

- **Bloom bit arrays:** gated on Apple BloomFilterTool fixtures from a Mac (plan 08 §5 step 8); the manifest
  holds only the size estimate (bitCount, hashCount at p = 1e-5; about 138 KB for 46k keys) and `"built": false`.
- **Running `PIRProcessDatabase`, signing, upload with a forced-command key:** U4 (server).
- **Copying the PSL snapshot and Bloom files into the app / extension bundle:** U5 (`project.urlfilter.yml`).

## UNVERIFIED (Apple format)

The key form the system queries (host without scheme, parent walk, multi-label suffixes, `www.` keys never
matching), which canary form Apple's validation uses (both ship), the `input.txtpb` shape, the Bloom hash scheme and
seed. All are settled by the dev-build spike (U3) and the BloomFilterTool fixtures, not by this script.

## Per release

1. Run the Safari pipeline first (`scripts/safari-blocker/README.md`); the owner reviews its card.
2. `python3 -I scripts/url-filter/build-dataset.py build --version <last + 1> --previous /mnt/data/ungoon/url-filter/<last>`
3. `python3 -I scripts/url-filter/build-dataset.py verify /mnt/data/ungoon/url-filter/<date>`; read `size-report.md`.
4. Optional cross-check with Swift:
   `UNGOON_URL_FILTER_DATASET=/mnt/data/ungoon/url-filter/<date>/out swift test --filter realDataset` in
   `apps/ios/Packages/UngoonCore`.
