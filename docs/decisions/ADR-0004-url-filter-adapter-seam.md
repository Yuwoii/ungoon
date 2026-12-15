# ADR-0004: Apple URL filter behind a `UrlFilterAdapter` seam, dataset from the Safari list snapshot

- **Status:** Draft (lane U, slices U1 + U2; owner to confirm when lane U is unparked for U3/U4)
- **Date:** 2026-12-15
- **Deciders:** owner (phish); drafted by the lane U packet on the NUC
- **Context docs:** `docs/specs/08 Step 7 URL filter.md` §3.3, §3.5, §4.1, §5, §6, §7, §13 (owner answers
  2026-12-07), §14; `docs/specs/10 Round 2 to release.md` "URL filter: when and where" (U1–U6);
  `docs/specs/00 Product Brief.md` D7, D8, D9(b); platform facts PF-07, PF-16, PF-32, PF-41, PF-42; ADR-0001 and
  ADR-0003 (the pattern this follows)

## Context
The URL filter (`NEURLFilterManager`, iOS 26+) is the only supported way to block a big site list in every
WebKit and URLSession app on an unsupervised iPhone (PF-16, PF-32). It ships as **1.1** (plan 10 lane U), after the
Safari content blocker (ADR-0003, Safari only) and the 50-site Screen Time layer (PF-07). Its failure model differs
from both:

- The system asks our own PIR server through Apple's OHTTP relay for Bloom-prefilter hits; the app and the
  extension never see a URL. The app can read `isEnabled`, `status` and a possibly stale `lastDisconnectError`.
- A start needs the server: developer reports say a start during an outage loops (`serverSetupIncomplete`) and
  filters nothing (plan 08 §12, **UNVERIFIED**, device tests 7/7b).
- Whether a Settings switch-off reads as `isEnabled == false`, and whether `loadFromPreferences` works in a
  background launch, are **UNVERIFIED** (device test 5, Q8). Device test 5 is the hard gate for any partner copy
  and backend migration (plan 08 §6.2).
- NetworkExtension does not compile on Linux, where `UngoonCore` is tested, and the extension needs its own App ID
  and entitlement that must stay out of `project.yml` and `project.screentime.yml`.

## Decision
1. **Seam.** All URL filter access goes through `protocol UrlFilterAdapter: Sendable` in `UngoonCore`
   (`Sources/UngoonCore/UrlFilter/`): `status()`, `install(_:)`, `setEnabled(_:)`, `remove()`, `resetCache()`,
   `statusChanges()`. No Apple type crosses it. It is a **third, separate seam** (not part of `ScreenTimeAdapter` or
   `SafariBlockerAdapter`): other framework, other entitlement, other failure model; each layer keeps working when
   another is off or broken.
2. **States.** `UrlFilterState`: `notSetUp`, `starting`, `on`, `off`, `fault(UrlFilterFault)` with Ungoon-level
   faults (`serverNotReady`, `extensionFailed`, `invalidConfig`, `stateUnavailable`, `unknown`). A pure
   `UrlFilterState.resolve(UrlFilterReading)` maps the raw read (configured, `isEnabled`, run state, last disconnect)
   so the mapping is tested on Linux; a failed read is a fault, never "off". A start longer than
   `UrlFilterTamperClassifier.startingGrace` (15 min, engineering default until the spike measures cold start) is
   `fault(.serverNotReady)`.
3. **Fake.** `FakeUrlFilterAdapter` (in `UngoonCore`) serves the Simulator, previews and tests. It plays the
   plan's expectations: a running filter survives an outage until the next restart, a start during an outage stays
   broken until the service is back and it starts again, a Settings switch-off reads disabled, deleting the app
   removes the configuration, consent can be declined, saves can fail, the state read can fail.
4. **Real adapter (slice U5, not built).** `App/Sources/UrlFilter/NEURLFilterAdapter.swift` behind
   `#if UNGOON_URL_FILTER`, compiled only from a new `project.urlfilter.yml`, never from `project.yml` or
   `project.screentime.yml` before Apple shows "Successfully Onboarded" (plan 08 §4.4). `UrlFilterConfig` carries
   host-only `https://` URLs, the shared token, `failClosed = true` and `prefilterFetchInterval = 2700` explicitly,
   and has **no report endpoint field at all** (never `reportEndpoint` / `reportFormat` / `reportInterval`).
5. **Tamper rules** (`UrlFilterTamperClassifier`, owner answers 2026-12-07): switched off while wanted and seen on
   before → partner at once, once per episode; back on → quiet "restored"; a fault → user only, never the partner;
   a fault while the service-wide status is not `ok` → "service problem, not your phone" for the user, and the
   partner's quiet `web_filter_service_problem` notice comes from the **server** for the whole service, never from
   this device. Ungoon's own change goes through `UrlFilterMeta.expecting(_:)` before the adapter call.
   A configuration **removed** under Settings › VPN & Device Management (no configuration while the meta says
   "wanted and seen on") counts as a switch-off: partner alert once, heartbeat `off`, the row offers setup again.
   Deleting the app cannot look like that, because the App Group container (and the meta) goes with the app.
   (Owner confirmed 2026-12-15: removing the configuration in Settings is a switch-off and the partner is told. Device test 5 must cover "delete the configuration in Settings".)
   A failed state read (`fault(.stateUnavailable)`, e.g. `loadFromPreferences` in a background launch, Q8)
   decides nothing, changes no meta, leaves the heartbeat word out and shows a seventh, neutral row status
   `unknown` without a button (a small deviation from plan 08 §4.5's six statuses: "Not working · Try again" would
   re-install a configuration nothing is known to be wrong with). "Restored" is sent when the switch reads on again
   (`starting`, `on`, or a fault that implies "on"), not only when the filter runs: an open owner question
   (review 2026-12-15). A corrupt `meta.json` is read as unreadable, never as an empty meta, so nothing is saved over
   it. The neutral
   fallback rule (if device test 5 cannot tell a switch-off from an outage) is **not** built: it needs a new owner
   answer.
6. **Health to the heartbeat without domain data (D7).** The only thing the URL filter may ever add to the
   heartbeat is one word, `UrlFilterHeartbeatState` (`not_set_up`, `on`, `off`, `fault`, the same four words as
   `web_blocker_state`), from `UrlFilterTamperClassifier.heartbeatState`: "off" only while a switch-off episode is
   open, "starting" reported as "on", no word for `stateUnavailable`. The app's `UrlFilterHealthCheck` leaves the word out while the meta file is
   missing or could not be saved, so a fresh install or a locked phone never closes an open episode. The wire field
   (`url_filter_state`, not `web_filter_*`, which clashes with `weaken_change`), its migration and its
   `privacy-allowlist.json` entry ship together in U5; the type is not `Codable` and not in `OutboundPayloadKeys`
   until then. No site, key, category, dataset detail or server detail ever reaches the backend.
7. **Keys.** A key is a canonical host: lowercase ASCII (Punycode for IDNs), no trailing dot, `www.` stripped
   unless the rest is a public suffix, never a public suffix, TLD from the ICANN part of the Public Suffix List.
   Exactly the rules of `scripts/safari-blocker/pipeline.py` `normalise()`, plus an `xn--` round-trip check; shared
   vectors in `scripts/url-filter/testdata/` keep Swift (`UrlFilterKeys`, `UrlFilterHost`, `Punycode`,
   `PublicSuffixList`) and Python in step. IDNA is a strict UTS 46 subset: anything that needs bidi / CONTEXTJ
   rules, symbols, emoji, the four deviation characters and capital sigma are refused, never guessed. eTLD+1 uses a
   **bundled PSL snapshot** (written by the pipeline from the pinned commit), never a network fetch at runtime.
8. **Dataset = the Safari list snapshot.** `scripts/url-filter/build-dataset.py` reads the Safari blocker's shipped
   lists (already fetched, verified, guarded and owner-reviewed by `scripts/safari-blocker/`), so both layers ship
   one list version. It writes the per-category Bloom inputs (keys + canaries), the PIR key set and `input.txtpb`
   (value `"1"`), the compact PSL, a manifest with checksums, `SHA256SUMS` and a size report to
   `/mnt/data/ungoon/url-filter/<date>/` (root-disk rule). Same inputs = same bytes. Invariants checked on build and
   on `verify`: shardCount 1, canaries in every file, **every Bloom key in the PIR set** (a missing one would be a
   silent bypass), and the PIR set as a superset of the previous dataset except documented `allowlist.tsv`
   removals (plan 08 §5 step 9). A `--version` above 1 without `--previous` is refused (explicit
   `--first-dataset` only when no dataset was ever shipped). Retained keys currently stay forever; recording each
   retained key's origin version and dropping it once no supported app version ships it is a U4 item.
9. **Kept from plan 08 for U4 (not built here):** shardCount 1 (≤ 4 after the spike) and one active issuer key,
   checked daily; option B shared app token; the no-join rule (PIR cache resets never in the same moment as Supabase
   traffic, random delay of hours); no access logs; no `/report` route. `scripts/verify.sh` fails on any
   `reportEndpoint` / `reportFormat` / `reportInterval` in Swift code (comments excepted), so the U5 adapter and
   extension cannot set one.

## Consequences
- + The state mapping, the classifier, the heartbeat word, the M9 row, the fake, the normaliser and the dataset
  builder run in `swift test` / `python3 -I` on the NUC; views and stores will hold no filter logic.
- + One list version for Safari and the URL filter; a key the Safari pipeline would not accept never reaches PIR.
- + The real 46k-key list agrees between Swift and Python (optional test `UNGOON_URL_FILTER_DATASET=… swift test`).
- − Apple-format details are **UNVERIFIED**: the exact key form the system queries (host without scheme, the
  parent walk across multi-label suffixes, `www.` keys never matching), which canary form Apple's validation uses,
  the `input.txtpb` shape for `PIRProcessDatabase`, the `NEURLFilterManager.Status` / error spellings.
- − The Bloom bit arrays are **not built**: they need Apple's BloomFilterTool fixtures from a Mac (plan 08 §5 step
  8) before the FNV-1a + MurmurHash3 scheme can be implemented bit-exact. The manifest carries the size estimate
  only (~138 KB for 46k keys at p = 1e-5).
- − Signing the artefacts and the upload path belong to U4 (they need a signing key and the server).
- − One shipped Safari key (`xn--se-sha.com` = `se×.com`) is not valid under IDNA 2008; the URL-filter dataset
  drops it and reports it. The Safari pipeline still ships it (harmless: no browser can reach that host).

## Alternatives considered
- **Extend `ScreenTimeAdapter` or `SafariBlockerAdapter`:** mixes frameworks and failure models; rejected (as in
  ADR-0003).
- **A separate fetch of ESBK / Gespa / the porn list for the URL filter:** two list versions and two review cards
  for the same sites; rejected in favour of the Safari snapshot (plan 10 U2 proposal).
- **Fetching the PSL at runtime:** a network call that could reveal app use and fail offline; rejected. Bundled
  snapshot instead.
- **Full UTS 46 in Swift:** large tables and no dependency allowed in `UngoonCore`; a strict subset that refuses
  what it cannot decide is enough for list keys and own sites.
- **Partner alert on a fault, or the 4 h / "more than twice a week" escalations:** dropped by the owner on
  2026-12-07.
