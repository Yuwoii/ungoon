"""End to end on one emulator: the shipped debug app (real blocking engine, live clients) against the LOCAL Supabase
stack, with simulated iPhone users (iphone.py) on the other side. Started by run.sh, which passes E2E_API, E2E_KEY,
E2E_SERVICE, E2E_MAIL, E2E_OUT and ANDROID_SERIAL.

Result lines: `PASS <id> ...`, `FAIL <id> ...`, `BUG <id> ...` (a known app defect, worked around so the run goes on;
E2E_STRICT=1 turns these into failures), `SKIP <id> ...` (an earlier step it needs failed). Exit 1 on any FAIL.

(a) blocking with the shipped app: a1 Pause first, a2 Commit, a3 Lockdown (with the partner's yes), a4 re-block
(b) server flows: b1 sign-in + pairing, b2 unlock Android -> iPhone, b3 unlock iPhone -> Android, b4 squad,
    b5 tamper report, b6 privacy (no app identity on the server), b7 account deletion (incl. not_apple_user 409)
Dummy apps: the victim test app (Social, Pause first), the emulator's Calendar (Gaming, Commit) and Gallery
(Gambling, Lockdown). No real user's apps, no personal data.
"""
import json, os, re, subprocess, sys, time, traceback, uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import iphone  # noqa: E402
from phone import (APP, VICTIM, adb, back, blocked, dump, find, focus, hide_keyboard, home, open_app, open_victim, scroll_to,  # noqa: E402
                   sh, shot, tap, texts, type_into, wait, wake)

OUT = os.environ.get("E2E_OUT", "/tmp/ungoon-e2e")
APKS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
APP_APK = f"{APKS}/app/build/outputs/apk/debug/app-debug.apk"
VICTIM_APK = f"{APKS}/spikes/victim/build/outputs/apk/debug/victim-debug.apk"
CALENDAR, GALLERY = "com.android.calendar", "com.android.gallery3d"
DB = os.environ.get("E2E_DB_CONTAINER", "supabase_db_ungoon-e2e")
STRICT = os.environ.get("E2E_STRICT") == "1"
# What must never reach the server or the app's own log: the dummy apps' package names and labels.
IDENTITY = re.compile(r"spike\.victim|Spike Victim|gallery3d|com\.android\.calendar|\bGallery\b|\bCalendar\b")

results, done = [], set()
t_start = time.time()


def line(kind, step, text):
    msg = f"{kind} {step}: {text}"
    results.append((kind, step)); print(msg, flush=True)
    with open(f"{OUT}/results.txt", "a") as f: f.write(msg + "\n")


def check(step, ok, text):
    line("PASS" if ok else "FAIL", step, text)
    if not ok: shot(f"fail-{step}")
    return ok


def bug(step, text):
    line("FAIL" if STRICT else "BUG", step, text); shot(f"bug-{step}")


def stage(name, needs=()):
    """Runs a stage once its needs passed; an exception is one FAIL line with a picture."""
    def wrap(fn):
        missing = [n for n in needs if n not in done]
        if missing:
            line("SKIP", name, f"needs {', '.join(missing)}"); return fn
        print(f"--- {name}: {fn.__doc__.strip().splitlines()[0]}  (+{int(time.time() - t_start)} s)", flush=True)
        failed_before = sum(1 for k, _ in results if k == "FAIL")
        try:
            fn()
            if sum(1 for k, _ in results if k == "FAIL") == failed_before: done.add(name)
        except Exception as e:  # noqa: BLE001
            traceback.print_exc()
            line("FAIL", name, f"stopped: {type(e).__name__}: {str(e)[:300]}"); shot(f"fail-{name}")
        return fn
    return wrap


def no_identity(step, what, text):
    hits = sorted(set(IDENTITY.findall(text)))
    check(step, not hits, f"{what}: no app identity ({len(text)} bytes checked)" if not hits else f"{what} carries {hits}")


def until(ok, limit, every=1.0):
    end = time.time() + limit
    while time.time() < end:
        v = ok()
        if v: return v
        time.sleep(every)
    return None


def start(pkg):
    act = {CALENDAR: f"{CALENDAR}/.AllInOneActivity", GALLERY: f"{GALLERY}/.app.GalleryActivity"}
    if pkg == VICTIM: open_victim()
    else: sh(f"am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -f 0x10200000 -n {act[pkg]}"); time.sleep(1.5)


def shows(pkg): return focus().startswith(pkg + "/")


def psql(sql):
    r = subprocess.run(["docker", "exec", DB, "psql", "-U", "postgres", "-At", "-c", sql], capture_output=True, text=True, timeout=60)
    return r.stdout.strip()


def to_home():
    """Back to the app's Home tab, whatever is in front."""
    open_app()
    for _ in range(6):
        nodes = dump()
        if find(r"^Home$", nodes, last=True) and find(r"^Settings$", nodes): break
        if find(r"^Done$", nodes): tap(r"^Done$")
        elif find(r"^Go to Home$", nodes): tap(r"^Go to Home$")
        else: back(); open_app()
    tap(r"^Home$", last=True)


def add_module(kind, level, search, label):
    """M: Add module, level, pick one app by searching for it."""
    to_home()
    tap(r"^Add module$")
    tap(rf"^{kind}$", exact=False)
    tap(rf"^{level}\.")
    tap(r"^Continue$")
    type_into(r"^Search apps$", search); hide_keyboard()
    tap(rf"^{label}$", last=True)
    tap(r"^Add · 1 app$")
    return wait(rf"^{kind} is protected\.$", 15)


people = {}


# ====================================================================== set-up
@stage("setup")
def _setup():
    """fresh install, permissions, first run"""
    os.makedirs(OUT, exist_ok=True)
    sh(f"pm uninstall {APP}; pm uninstall {VICTIM}; logcat -G 16M; logcat -c")
    for apk in (APP_APK, VICTIM_APK):
        r = adb("install", "-g", apk, timeout=300); check("setup", "Success" in r, f"install {os.path.basename(apk)}: {r[-40:]}")
    # What the access screens (O3) end in: usage access and the block screen permission.
    sh(f"appops set {APP} GET_USAGE_STATS allow; appops set {APP} SYSTEM_ALERT_WINDOW allow")
    wake()
    for pkg in (CALENDAR, GALLERY):   # their own first-start screens, once, before any module exists
        start(pkg); time.sleep(2); home()
    open_app()
    tap(r"^Next$", 40); tap(r"^Continue$")
    check("setup", wait(r"^Protect your first app$", 20) is not None, "first run done, Home shows 'Protect your first app'")
    shot("setup-home")


# ====================================================================== (a) blocking, Pause first
@stage("a1", needs=["setup"])
def _a1():
    """Pause first (Nudge) on the victim app: block, close, pause, open"""
    check("a1", add_module("Social", "Pause first", "Spike", "Spike Victim") is not None, "Social protected at Pause first with the victim app")
    tap(r"^Go to Home$")
    home(); start(VICTIM)
    check("a1", until(blocked, 10) and wait(r"^Social: pause first$", 5) is not None, f"victim opened -> block screen 'Social: pause first' ({focus()})")
    shot("a1-block")
    tap(r"^Close$")
    check("a1", until(lambda: not blocked() and not shows(VICTIM), 8), f"Close -> neither block screen nor victim ({focus()})")
    start(VICTIM); until(blocked, 10)
    tap(r"^Open after \d+ seconds$")
    check("a1", wait(r"^\d+ s$", 5) is not None, "the pause counts down")
    tap(r"^Not now$")
    check("a1", until(lambda: not shows(VICTIM), 5), f"Not now during the pause -> victim not shown ({focus()})")
    start(VICTIM); until(blocked, 10)
    tap(r"^Open after \d+ seconds$")
    check("a1", wait(r"^Still want it\?$", 20) is not None, "after the pause: 'Still want it?'")
    tap(r"^Open for 10 minutes$")
    people["nudge_until"] = time.time() + 600
    check("a1", until(lambda: shows(VICTIM), 10), f"Open for 10 minutes -> victim in front ({focus()})")
    shot("a1-open")


# ====================================================================== (a) blocking, Commit
@stage("a2", needs=["setup"])
def _a2():
    """Commit on Calendar: block, the wait, a too-short reason, open"""
    check("a2", add_module("Gaming", "Commit", "Calendar", "Calendar") is not None, "Gaming protected at Commit with Calendar")
    tap(r"^Go to Home$"); home()
    start(CALENDAR)
    check("a2", until(blocked, 10) and wait(r"^Gaming: wait, then say why$", 5) is not None, f"Calendar -> block screen 'Gaming: wait, then say why' ({focus()})")
    shot("a2-block")
    tap(r"^Give a reason to open$")
    check("a2", wait(r"^\d+:\d\d$", 8) is not None, "the wait counts down")
    type_into(0, "short"); hide_keyboard()
    wait(r"^\d+:\d\d$", 150, gone=True)
    tap(r"^Open for 10 minutes$")
    time.sleep(2)
    check("a2", not shows(CALENDAR), f"a 5-letter reason does not open Calendar ({focus()})")
    type_into(0, " because I need one date"); hide_keyboard()
    tap(r"^Open for 10 minutes$")
    people["commit_until"] = time.time() + 600
    check("a2", until(lambda: shows(CALENDAR), 10), f"wait over + reason of 15+ letters -> Calendar in front ({focus()})")
    shot("a2-open")


# ====================================================================== (b) sign-in and pairing
@stage("b1", needs=["setup"])
def _b1():
    """email-code sign-in (Mailpit), invite, the simulated iPhone accepts, mutual pairing back"""
    to_home(); tap(r"^Partner$", last=True)
    tap(r"^Invite a partner$")
    email = f"andy-{uuid.uuid4().hex[:8]}@e2e.test"; people["andy_email"] = email
    t0 = time.time()
    type_into(r"^you@example\.com$", email); hide_keyboard()
    tap(r"^Send code$")
    check("b1", wait(r"^We sent a code to ", 20) is not None, "app asked the local stack for a code")
    code = iphone.mail_code(email, t0)
    check("b1", True, "code read from the local Mailpit")
    type_into(0, code); hide_keyboard(); tap(r"^Sign in$")
    check("b1", wait(r"^What should your partner see\?$", 20) is not None, "code accepted: name step")
    type_into(0, "Andy"); hide_keyboard(); tap(r"^Continue$")
    tap(r"^Show module kinds$", 20)
    n = wait(r"^\w(, \w){7}$", 20)
    check("b1", n is not None, "invite code on screen")
    invite = n.label.replace(", ", ""); shot("b1-invite")
    ivy = people["ivy"] = iphone.IPhone("Ivy").sign_in()
    look = ivy.lookup(invite)
    check("b1", look.status == 200 and look.get("display_name") == "Andy" and look.get("status") == "ok", f"iPhone lookup: {look.status} {look.get('status')} name={look.get('display_name')}")
    acc = ivy.accept(invite)
    check("b1", acc.status == 200 and acc.get("mutual") is False, f"iPhone accepts: {acc}")
    tap(r"^Done$")
    check("b1", wait(r"^Ivy · ", 20) is not None, "Android shows Ivy as partner")
    ov = ivy.overview()
    andy = (ov.body or [{}])[0]; people["andy_id"] = andy.get("user_id")
    check("b1", ov.status == 200 and andy.get("display_name") == "Andy", f"iPhone partner_overview lists Andy ({ov.status})")
    mods = until(lambda: (m := ivy.partner_modules(people["andy_id"])).body and len(m.body) >= 2 and m, 60, 3)
    got = sorted((m["module_kind"], m["level"]) for m in (mods.body if mods else []))
    check("b1", ("gaming", "commit") in got and ("social", "nudge") in got, f"iPhone sees Andy's modules {got}")
    no_identity("b1", "partner_modules answer", json.dumps(mods.body if mods else []))
    # The other way round: the iPhone user invites, Android enters the code (P4) -> mutual.
    inv = ivy.create_invite()
    check("b1", inv.status == 201, f"iPhone create_invite {inv.status}")
    tap(r"^I have a code$")
    type_into(0, inv.body["invite_code"]); hide_keyboard(); tap(r"^Continue$")
    check("b1", wait(r"^Be Ivy's partner\?$", 20) is not None, "P4 confirm 'Be Ivy's partner?'")
    tap(r"^Yes, I'm in$")
    check("b1", wait(r"^Ivy · mutual$", 20) is not None, "Android: mutual with Ivy")
    shot("b1-mutual")
    rows = ivy.partnerships().body or []
    check("b1", any(r.get("status") == "active" and r.get("mutual") for r in rows), f"iPhone's own pairing is active + mutual ({[(r.get('status'), r.get('mutual')) for r in rows]})")


# ====================================================================== (a)+(b) Lockdown, unlock asked on Android
@stage("a3", needs=["setup", "b1"])
def _a3():
    """Lockdown on Gallery: block without a way in, ask partner, the simulated iPhone approves 5 min"""
    ivy = people["ivy"]
    check("a3", add_module("Gambling", "Lockdown", "Gallery", "Gallery") is not None, "Gambling protected at Lockdown with Gallery")
    tap(r"^Go to Home$"); home()
    start(GALLERY)
    check("a3", until(blocked, 10) and wait(r"^Gambling is locked$", 5) is not None, f"Gallery -> 'Gambling is locked' ({focus()})")
    words = texts()
    check("a3", not any(re.match(r"^(Open after|Give a reason)", t) for t in words), "no way to open it oneself")
    shot("a3-block")
    tap(r"^Ask partner to open$")
    tap(r"^5 min$"); tap(r"^Work$")
    words = " ".join(texts())
    check("a3", "Never which app." in words and "Gallery" not in words, "S8 says what Ivy sees, never the app")
    tap(r"^Send$")
    check("a3", wait(r"^Waiting for Ivy$", 20) is not None, "S9 waiting")
    pr = until(lambda: (r := ivy.partner_requests()).body and r, 20)
    req = (pr.body if pr else [{}])[0]
    check("a3", req.get("status") == "pending" and req.get("requested_minutes") == 5 and req.get("reason_code") == "work",
          f"iPhone partner_requests: {req.get('status')} {req.get('requested_minutes')} min reason {req.get('reason_code')}")
    no_identity("a3", "partner_requests answer", json.dumps(pr.body if pr else []))
    ans = ivy.respond(req["id"], "approve")
    check("a3", ans.status == 200 and ans.body["request"]["status"] == "approved", f"iPhone approves: {ans.status} {ans.body['request']['status'] if ans.status == 200 else ans}")
    people["lock_until"] = time.time() + 300
    opened = until(lambda: shows(GALLERY) or find(r"^Gambling is open until "), 25)
    if not opened:
        bug("a3", "S9 stays at 'Ivy said yes. Opening Gambling... (checking with the server)' for 25 s after the approval "
            "while the screen is in front; the opening only applies on the next return to the app. Likely cause: the poll's "
            "refresh stores the approved row, the phase leaves Waiting, PollWhileResumed(enabled=false) leaves the "
            "composition and cancels that refresh before UnlockRequests.apply runs. Workaround: leave the app, come back.")
        home(); open_app()
        opened = until(lambda: shows(GALLERY) or find(r"^Gambling is open until "), 20)
    check("a3", bool(opened), "the approval opened Gambling")
    shot("a3-approved")
    start(GALLERY)
    check("a3", until(lambda: shows(GALLERY), 10), f"Gallery in front while the 5 min run ({focus()})")


# ====================================================================== (b) unlock asked on the iPhone
@stage("b3", needs=["b1"])
def _b3():
    """the simulated iPhone asks, Android (as its partner) approves in P6"""
    ivy = people["ivy"]
    pub = ivy.publish_modules([{"module_kind": "porn", "module_slot": 0, "enabled": True, "level": "lockdown", "lock_until": None}])
    check("b3", pub.status in (200, 204), f"iPhone publish_module_states {pub.status}")
    check("b3", ivy.heartbeat().status == 200, "iPhone heartbeat (no platform field = ios)")
    r = ivy.ask(kind="porn", minutes=15, reason="talking")
    check("b3", r.status == 201, f"iPhone unlock-request {r.status}")
    rid = r.body["request"]["id"]
    to_home(); tap(r"^Partner$", last=True)
    tap(r"^Requests( \(\d+\))?$")
    tap(r"^Ivy asks to unlock a module for 15 min", 30)
    check("b3", wait(r"^Approve 15 min$", 10) is not None, "P6 offers 'Approve 15 min'")
    shot("b3-answer")
    no_identity("b3", "P6 screen", " ".join(texts()))
    tap(r"^Approve 15 min$")
    check("b3", wait(r"^You approved 15 min", 20) is not None, "Android: 'You approved 15 min'")
    row = (ivy.request(rid).body or [{}])[0]
    check("b3", row.get("status") == "approved" and row.get("granted_minutes") == 15, f"iPhone reads its request: {row.get('status')} {row.get('granted_minutes')} min")
    tap(r"^Close$")


# ====================================================================== (b) squad
@stage("b4", needs=["b1"])
def _b4():
    """Android starts a squad, two simulated iPhone users join with its codes"""
    ivy = people["ivy"]
    to_home(); tap(r"^Partner$", last=True)
    scroll_to(r"^Start a squad$"); tap(r"^Start a squad$")
    tap(r"^Start a squad$", last=True)
    tap(r"squad · 1 person$", 20)
    tap(r"^Invite 2 more$")
    n = wait(r"^\w(, \w){7}$", 20); check("b4", n is not None, "squad code on screen")
    j = ivy.squad("join", code=n.label.replace(", ", ""))
    check("b4", j.status == 200, f"Ivy joins {j.status}")
    tap(r"^New code$"); time.sleep(2)
    n2 = wait(r"^\w(, \w){7}$", 20)
    jo = people["jo"] = iphone.IPhone("Jo").sign_in()
    j2 = jo.squad("join", code=n2.label.replace(", ", ""))
    check("b4", j2.status == 200 and j2.get("squad_id") == j.get("squad_id"), f"Jo joins the same squad {j2.status}")
    tap(r"^Back$")
    check("b4", wait(r"^3 people", 20) is not None and find(r"^Ivy, member") is not None and find(r"^Jo, member") is not None,
          "Android squad home: 3 people, Ivy and Jo members")
    shot("b4-squad")
    ov = ivy.squad_overview()
    check("b4", ov.status == 200 and len(ov.body.get("members", [])) == 3, f"iPhone squad_overview: {len(ov.body.get('members', [])) if ov.status == 200 else ov}")
    no_identity("b4", "squad_overview answer", json.dumps(ov.body))


# ====================================================================== (a) re-block after the opens end
@stage("a4", needs=["a1"])
def _a4():
    """every open ends by itself: blocked again, also while the app stays in front"""
    if "lock_until" in people:
        home(); start(GALLERY)
        left = people["lock_until"] - time.time()
        if left > 10: check("a4", shows(GALLERY), f"Gallery in front with {int(left)} s of the open left ({focus()})")
        print(f"   waiting {max(0, int(left)) + 30} s with Gallery in front")
        time.sleep(max(0, left) + 30)
        check("a4", until(blocked, 15), f"Lockdown: 5 min over -> blocked without reopening ({focus()})")
        shot("a4-gallery")
    left = max(people.get("nudge_until", 0), people.get("commit_until", 0)) - time.time()
    if left > 0: print(f"   waiting {int(left) + 20} s for the 10-min opens to end"); time.sleep(left + 20)
    home(); start(VICTIM)
    check("a4", until(blocked, 10), f"Pause first: 10 min over -> victim blocked again ({focus()})")
    shot("a4-victim")
    if "commit_until" in people:
        home(); start(CALENDAR)
        check("a4", until(blocked, 10), f"Commit: 10 min over -> Calendar blocked again ({focus()})")
    home()


# ====================================================================== (b) tamper
@stage("b5", needs=["b1"])
def _b5():
    """usage access off -> partner sees 'auth_revoked' and 'denied', never an app; back on -> restored"""
    ivy, andy = people["ivy"], people["andy_id"]
    home(); sh(f"appops set {APP} GET_USAGE_STATS ignore")
    ev = until(lambda: (e := ivy.partner_tamper_events(andy)).body and any(x["kind"] == "auth_revoked" for x in e.body) and e, 180, 5)
    check("b5", bool(ev), "iPhone partner_tamper_events: auth_revoked" if ev else "no auth_revoked within 180 s")
    st = until(lambda: next((o for o in ivy.overview().body if o["user_id"] == andy), {}).get("auth_status") == "denied", 60, 5)
    check("b5", bool(st), "iPhone partner_overview: auth_status denied")
    no_identity("b5", "tamper events + overview", json.dumps(ev.body if ev else []) + json.dumps(ivy.overview().body))
    open_app()
    check("b5", wait(r"^Usage access is off\.$", 30) is not None, "Android tells its user: 'Usage access is off.'")
    shot("b5-off")
    sh(f"appops set {APP} GET_USAGE_STATS allow")
    back_on = wait(r"^Protection is back on\.$", 30)
    check("b5", back_on is not None, "Android: 'Protection is back on.'")
    n = find(r"^\d+ modules? protected")
    if n and n.label.startswith("0 "):
        bug("b5", f"T6-Restored says '{n.label}' while 3 modules are on and blocking works")
    shot("b5-on")
    ok = until(lambda: next((o for o in ivy.overview().body if o["user_id"] == andy), {}).get("auth_status") == "approved", 120, 5)
    check("b5", bool(ok), "iPhone partner_overview: auth_status approved again")
    tap(r"^Go to Home$", 5) if find(r"^Go to Home$") else None
    home(); start(VICTIM)
    check("b5", until(blocked, 10), f"blocking works again ({focus()})")
    home()


# ====================================================================== (b) privacy
@stage("b6", needs=["b1"])
def _b6():
    """no app identity anywhere on the server or in the app's log; platforms right"""
    dump_sql = subprocess.run(["docker", "exec", DB, "pg_dump", "-U", "postgres", "--data-only", "postgres"],
                              capture_output=True, text=True, timeout=120).stdout
    check("b6", len(dump_sql) > 10000, f"database dump read ({len(dump_sql)} bytes)")
    no_identity("b6", "whole database (pg_dump)", dump_sql)
    for c in ("edge_runtime", "kong", "rest", "auth", "db", "realtime"):
        logs = subprocess.run(["docker", "logs", f"supabase_{c}_ungoon-e2e"], capture_output=True, text=True, timeout=60)
        no_identity("b6", f"server log {c}", logs.stdout + logs.stderr)
    pid = sh(f"pidof {APP}").split()
    applog = adb("logcat", "-d", f"--pid={pid[0]}") if pid else ""
    no_identity("b6", "the app's own logcat", applog)
    plat = psql(f"select distinct platform from heartbeats where user_id = '{people['andy_id']}'")
    check("b6", plat == "android", f"Android's heartbeats carry platform '{plat}'")
    plat = psql(f"select distinct platform from heartbeats where user_id = '{people['ivy'].user_id}'")
    check("b6", plat == "ios", f"the simulated iPhone's heartbeats carry platform '{plat}'")


# ====================================================================== (b) delete account
@stage("b7", needs=["b1"])
def _b7():
    """Android deletes its account in T2; the iPhone users delete theirs (revoke-apple 409 not_apple_user, then delete)"""
    ivy = people["ivy"]
    to_home(); tap(r"^Settings$", last=True); tap(r"^Account$"); tap(r"^Delete account$")
    tap(r"^Delete everything$")
    check("b7", wait(r"^Your account is being deleted\.$", 30) is not None, "Android: 'Your account is being deleted.'")
    shot("b7-deleted")
    gone = until(lambda: psql(f"select count(*) from auth.users where id = '{people['andy_id']}'") == "0", 30)
    check("b7", bool(gone), "Android's user is gone from auth.users")
    check("b7", psql(f"select count(*) from profiles where id = '{people['andy_id']}'") == "0", "and its profile")
    check("b7", ivy.overview().body == [] and ivy.partnerships().body == [], "Ivy: no pairing left either way")
    notes = ivy.rpc("list_partner_notices").body or []
    check("b7", any(n.get("kind") == "partner_unpaired" for n in notes), f"Ivy got the partner_unpaired notice ({len(notes)})")
    home(); start(VICTIM)
    check("b7", until(blocked, 10), f"blocking on this phone stays after deletion ({focus()})")
    home()
    for p in [ivy, people.get("jo")]:
        if not p: continue
        revoke, deleted = p.delete_account()
        check("b7", revoke.status == 409 and revoke.get("error") == "not_apple_user", f"{p.name}: revoke-apple {revoke}")
        check("b7", deleted.status in (200, 204), f"{p.name}: delete_my_account {deleted.status}")
        check("b7", psql(f"select count(*) from auth.users where id = '{p.user_id}'") == "0", f"{p.name}: user gone")


# ====================================================================== end
fails = sum(1 for k, _ in results if k == "FAIL")
bugs = sum(1 for k, _ in results if k == "BUG")
skips = sum(1 for k, _ in results if k == "SKIP")
passes = sum(1 for k, _ in results if k == "PASS")
adb("logcat", "-d", "-f", "/sdcard/e2e-logcat.txt"); adb("pull", "/sdcard/e2e-logcat.txt", f"{OUT}/logcat.txt")
summary = f"e2e: {passes} passed, {fails} failed, {bugs} known bugs, {skips} skipped; stages done: {' '.join(sorted(done))} ({int(time.time() - t_start)} s)"
print(summary)
with open(f"{OUT}/results.txt", "a") as f: f.write(summary + "\n")
sys.exit(1 if fails or skips else 0)
