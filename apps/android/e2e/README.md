# End-to-end tests (D1)

The shipped debug app (real blocking engine, live server clients) on one emulator, against a **local** Supabase stack,
with **simulated iPhone users** on the other side. One command:

```bash
apps/android/e2e/run.sh 36          # about 20 min; exit 1 when a check failed
```

| File | What it is |
|---|---|
| `run.sh` | starts the stack (`stack.sh`), builds `:app` + the victim app against it, runs `e2e.py` on a fresh emulator (`scripts/android/emulator.sh`), stops the stack if it started it |
| `stack.sh` | the local stack: a scratch copy of `backend/supabase` with its own project id and ports (see below) |
| `e2e.py` | the test: stages `setup`, `a1`–`a4`, `b1`, `b3`–`b7`, one `PASS/FAIL/BUG/SKIP` line per check |
| `iphone.py` | the simulated iPhone: the calls of `apps/ios/App/Sources/Services/Live` (`api/openapi.yaml`), heartbeats without `platform` (= ios), an APNs device row, sign-in by email code |
| `phone.py` | the emulator over adb: screen texts (`uiautomator dump`), taps by text, typing, pictures |

## What is covered

(a) blocking with the shipped app, dummy targets only (the victim test app, the emulator's Calendar and Gallery):

- `a1` Pause first: block screen, Close, the pause (and "Not now" during it), "Open for 10 minutes".
- `a2` Commit: block screen, the wait, a too-short reason does not open, a 15+ letter reason opens.
- `a3` Lockdown: block screen without a way in, "Ask partner to open" (5 min, Work), the simulated iPhone approves,
  the app opens.
- `a4` re-block: Lockdown ends while the app stays in front and is covered again; Pause first and Commit are blocked
  again after their 10 min.

(b) server flows:

- `b1` email-code sign-in (code read from the local Mailpit), name, kinds consent, invite shown on screen, iPhone
  `lookup` + `accept`, iPhone sees the modules (kinds and levels only); then the iPhone invites and Android enters the
  code: mutual.
- `a3` doubles as the unlock request Android -> iPhone; `b3` is the reverse: iPhone `unlock-request`, Android answers in
  P6 ("Approve 15 min"), the iPhone reads `approved`, 15 min.
- `b4` squad: Android starts one, two simulated users join with its codes, both sides see 3 people.
- `b5` tamper: usage access off (`appops`) -> iPhone `partner_tamper_events` has `auth_revoked`, `partner_overview`
  says `denied`; back on -> `approved`, blocking works.
- `b6` privacy: `pg_dump` of the whole database, the logs of every server container and the app's own logcat contain
  none of the dummy apps' package names or labels; Android heartbeats carry `platform = android`, the iPhone's `ios`.
- `b7` deletion: Android's T2 "Delete account" removes the user and profile, Ivy loses the pairing and gets
  `partner_unpaired`, blocking stays on the phone; the iPhone users call `revoke-apple` first (`409 not_apple_user`
  for an email account), then `delete_my_account` (204).

`BUG` lines are app defects the test works around so the run can go on (`E2E_STRICT=1` makes them fail).

## The local stack (`stack.sh`)

`backend/supabase/config.jsonc` stays as committed for the hosted project. The tests run a scratch copy in
`$E2E_OUT/stack` with these differences:

- `project_id` `ungoon-e2e` and ports `5532x` (API 55321, DB 55322, Mailpit 55324): it never touches a developer's own
  `ungoon` stack or a running `scripts/verify.sh`, and both can run at once.
- Mailpit (`local_smtp`) on, a sign-in mail template with the 6-digit code (`{{ .Token }}`), email rate limit 200/h.
- **PostgREST:** `scripts/verify.sh` starts with `-x postgrest` because the linked project's `supabase/.temp` pins a
  PostgREST tag that has no local image. The copy has no `.temp` folder, so the CLI starts its own default PostgREST
  image (CLI 3.5.0: `postgrest:v16.6`). No backend file changes.
- Studio, Storage, imgproxy, Logflare, Vector and Supavisor are not started (`supabase start -x …`).

`stack.sh up|env|down`. The keys printed by `env` are the CLI's well-known local keys; `run.sh` passes the publishable
key to Gradle on the command line (`-Ploggout.backendKey`) and the URL as `http://10.0.2.2:55321` (the computer as the
emulator sees it). Nothing is written into a file. While the stack runs, its ports are open on all interfaces (see
`backend/README.md`, "Ports"): run it only for the test.

## CI

Job `e2e` in `.github/workflows/android.yml`: Supabase CLI 3.5.0 (`supabase/setup-cli`), KVM and the emulator as in the
`engine` job, `run.sh 36`; pictures, `results.txt`, `logcat.txt` and the run log are uploaded as artifact
`e2e-36`. The APKs are built inside the job because the debug app needs the stack's key at build time.
