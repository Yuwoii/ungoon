#!/usr/bin/env python3
"""Gate 0 measurements, driven over adb (needs ANDROID_SERIAL; see run-spike.sh).
  spike.py core [--modes A,B] [--polls 250,500,1000] [--n 20] [--kinds cold,warm] [--target 36]
  spike.py entry [--n 5]          launcher tap / notification / recents
  spike.py scenarios              split, PiP, recents, stop, force stop, Doze, revoke, reboot ... with a verdict per line
  spike.py restricted             sideloaded install: what Settings allows
  spike.py cpu [--polls ...]      CPU seconds per hour of screen-on time
  spike.py video [--n 5]          delay measured from a screen recording instead of our own logs
  spike.py summary FILE...        tables from saved .jsonl files
All times are SystemClock.elapsedRealtime() of the device. Colours: green = victim, magenta = block activity, blue = overlay."""
import argparse, atexit, json, os, random, re, statistics as st, subprocess, sys, threading, time, zlib

P, V = "ch.phish.ungoon.spike.blocking", "ch.phish.ungoon.spike.victim"
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.environ.get("SPIKE_OUT", "/tmp/spike-out")

def adb(*a, timeout=60, binary=False):
    r = subprocess.run(["adb", *a], capture_output=True, timeout=timeout)
    return r.stdout if binary else (r.stdout + r.stderr).decode(errors="replace").strip()

def sh(cmd, **k): return adb("shell", cmd, **k)

class Log:
    """Tails our own log lines."""
    def __init__(self):
        self.ev, self.cond = [], threading.Condition()
        self.start()
    def start(self):
        self.p = subprocess.Popen(["adb", "logcat", "-v", "raw", "-T", "1", "-s", "SPIKE", "SPIKE_VICTIM"], stdout=subprocess.PIPE, text=True, errors="replace")
        atexit.register(self.p.kill)
        threading.Thread(target=self._read, args=(self.p,), daemon=True).start()
    def _read(self, p):
        for line in p.stdout:
            m = re.match(r"t=(\d+) (.*)", line)
            if not m: continue
            d = {"t": int(m[1]), "raw": line.strip(), **dict(re.findall(r"(\w+)=(\S*)", m[2]))}
            with self.cond: self.ev.append(d); self.cond.notify_all()
    def mark(self): return len(self.ev)
    def wait(self, pred, since, timeout):
        end = time.time() + timeout
        with self.cond:
            while True:
                for d in self.ev[since:]:
                    if pred(d): return d
                left = end - time.time()
                if left <= 0: return None
                self.cond.wait(left)
    def since(self, i): return self.ev[i:]
    def show(self, i, skip=("usage",)):
        for d in self.ev[i:]:
            if d.get("ev") not in skip: print("   ", d["raw"])

def screen(save=None):
    """Share of the screen per colour; optional PNG copy."""
    for _ in range(3):
        raw = adb("exec-out", "screencap", binary=True)
        w, h = int.from_bytes(raw[0:4], "little"), int.from_bytes(raw[4:8], "little")
        if w and len(raw) >= w * h * 4: break   # the transfer is cut short now and then
    px = raw[-w * h * 4:]
    n = {"victim": 0, "activity": 0, "overlay": 0, "other": 0}; tot = 0
    for y in range(0, h, 24):
        for x in range(0, w, 24):
            i = (y * w + x) * 4; r, g, b = px[i], px[i+1], px[i+2]; tot += 1
            k = "victim" if g > 130 and r < 60 and b < 60 else "activity" if r > 170 and b > 170 and g < 60 else "overlay" if b > 190 and r < 60 and g < 60 else "other"
            n[k] += 1
    if save:
        os.makedirs(OUT, exist_ok=True)
        rows = b"".join(b"\0" + b"".join(px[(y*w+x)*4:(y*w+x)*4+3] for x in range(0, w, 3)) for y in range(0, h, 3))
        W, H = len(range(0, w, 3)), len(range(0, h, 3))
        def ch(t, d): return len(d).to_bytes(4, "big") + t + d + zlib.crc32(t + d).to_bytes(4, "big")
        open(f"{OUT}/{save}.png", "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", W.to_bytes(4, "big") + H.to_bytes(4, "big") + b"\x08\x02\0\0\0") + ch(b"IDAT", zlib.compress(rows)) + ch(b"IEND", b""))
    return {k: round(v / tot, 2) for k, v in n.items()}

def focus():
    m = re.search(r"mCurrentFocus=.*? (\S+)}", sh("dumpsys window | grep mCurrentFocus"))
    return (m[1] if m else "none").replace(P, "BLOCKER").replace(V, "VICTIM")

def grant():
    sh(f"appops set {P} GET_USAGE_STATS allow; appops set {P} SYSTEM_ALERT_WINDOW allow")

def install(target):
    apk = f"{HERE}/blocking/build/outputs/apk/t{target}/debug/blocking-t{target}-debug.apk"
    sh(f"svc power stayon true; settings put system screen_off_timeout 1800000; pm uninstall {P}; pm uninstall {V}; logcat -G 16M")
    print(adb("install", "-g", "-r", apk, timeout=120)[-20:], adb("install", "-g", "-r", f"{HERE}/victim/build/outputs/apk/debug/victim-debug.apk", timeout=120)[-20:])
    grant(); unlock()

def flags(cfg): return " ".join(f"--ez {k} {str(v).lower()}" if isinstance(v, bool) else f"--ei {k} {v}" if isinstance(v, int) else f"--es {k} {v}" for k, v in cfg.items())

def begin(**cfg):
    """Open our activity with a config (this is also the user-visible way to start the service)."""
    sh(f"am start -W -f 0x10008000 -n {P}/.MainActivity {flags({"on": True, **cfg})}"); time.sleep(1); home(); time.sleep(1)

def config(**cfg):
    sh(f"am broadcast -n {P}/.ConfigReceiver {flags(cfg)}")

def home(): sh("input keyevent HOME")
def victim(extra=""): sh(f"am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -f 0x10200000 -n {V}/.VictimActivity {extra}")
def vcmd(what): sh(f"am broadcast -a spike.victim.CMD --es do {what}")

def shown(b):
    """When the first frame of the block window really reached the display, asked from SurfaceFlinger (same clock)."""
    if not b: return None
    want = "SpikeOverlay#" if b["ev"] == "ov_drawn" else f"{P}/{P}.BlockActivity#"
    best = None
    for name in re.findall(r"^(?:RequestedLayerState\{)?((?:VRI-)?" + re.escape(want) + r"\d+)", sh("dumpsys SurfaceFlinger --list"), re.M):
        rows = [l.split() for l in sh(f"dumpsys SurfaceFlinger --latency '{name}'").split("\n")[1:]]
        t = [int(x[1]) // 10**6 for x in rows if len(x) == 3 and 0 < int(x[1]) < 2**62]
        t = [x for x in t if x >= b["t"] - 300]
        if t: best = min(t) if best is None else min(best, min(t))
    return best

def bal():
    """The system's own reason for allowing or blocking our last activity start."""
    return sh("logcat -d -s ActivityTaskManager | grep 'START.*BlockAct' | grep -oE '\\(BAL[^)]*\\)' | tail -1")

def unlock():
    """The lock screen of a freshly booted image comes and goes; wait until it is really gone."""
    sh("locksettings set-disabled true; svc power stayon true")
    for _ in range(30):
        sh("input keyevent WAKEUP; wm dismiss-keyguard")
        if "isKeyguardShowing=true" not in sh("dumpsys window | grep isKeyguardShowing"): break
        time.sleep(1)
    if tap("Wait"): tap("Wait")()   # "System UI isn't responding" right after boot

def settle(limit=90):
    """Wait until the device is done with its boot work."""
    end = time.time() + limit
    while time.time() < end:
        if float(sh("cat /proc/loadavg").split()[0]) < 3: return
        time.sleep(5)

def covered(s): return s["victim"] < 0.02 and s["activity"] + s["overlay"] > 0.7

def one(log, launch, mode, shot=None):
    i = log.mark()
    launch()
    want = {"A": ("act_drawn",), "B": ("ov_drawn",)}.get(mode, ("act_drawn", "ov_drawn"))
    b = log.wait(lambda d: d.get("ev") in want, i, 8)
    sf = shown(b)   # at once: in mode D the overlay is gone again within a second
    time.sleep(0.5)
    s, f = screen(shot), focus()
    sf = sf or shown(b)
    ev = log.since(i)
    res = [d for d in ev if d.get("ev") == "usage" and d["type"] == "1" and d["pkg"] == V]
    vres = next((d["t"] for d in ev if d.get("ev") == "resume"), None)
    vdraw = next((d["t"] for d in ev if d.get("ev") == "drawn"), None)
    at = int(res[0]["at"]) if res else None
    hit = next((d["t"] for d in ev if d.get("ev") == "hit"), None)
    blocked = covered(s)
    return {"blocked": blocked, "at": at, "resume": vres, "vdraw": vdraw, "hit": hit, "drawn": b and b["t"], "shown": sf, "by": b and b["ev"],
            "delay": (sf or b["t"]) - at if b and at else None, "detect": hit - at if hit and at else None,
            "glimpse": max(0, (sf or b["t"]) - vdraw) if b and vdraw else 0 if b else None,
            "ov": sum(d.get("ev") == "ov_add" for d in ev), "screen": s, "focus": f}

def core(a):
    os.makedirs(OUT, exist_ok=True)
    install(a.target); settle()
    log = Log(); api = sh("getprop ro.build.version.sdk")
    path = f"{OUT}/core-api{api}-t{a.target}.jsonl"; out = open(path, "a")
    for poll in map(int, a.polls.split(",")):
        for mode in a.modes.split(","):
            begin(mode=mode, poll=poll)
            for kind in a.kinds.split(","):
                rows = []
                for n in range(a.n):
                    home()
                    if kind == "cold": sh(f"am force-stop {V}")
                    time.sleep(random.uniform(0.8, 0.8 + poll / 1000))
                    r = one(log, victim, mode)
                    r.update(api=int(api), target=a.target, mode=mode, poll=poll, kind=kind, n=n, host=round(os.getloadavg()[0], 1))
                    rows.append(r); out.write(json.dumps(r) + "\n"); out.flush()
                    if not r["blocked"]: print("  MISS", json.dumps(r))
                print(line(rows), flush=True)
    print("raw:", path)

def q(v, p): v = sorted(v); return v[min(len(v) - 1, round(p * (len(v) - 1)))]
def line(rows):
    r = rows[0]; d = [x["delay"] for x in rows if x["delay"] is not None]; g = [x["glimpse"] for x in rows if x["glimpse"] is not None]; t = [x["detect"] for x in rows if x["detect"] is not None]
    if not d: return f"| {r['api']} | {r['target']} | {r['mode']} | {r['poll']} | {r['kind']} | NO DATA, missed {sum(not covered(x['screen']) for x in rows)}/{len(rows)} |"
    return f"| {r['api']} | {r['target']} | {r['mode']} | {r['poll']} | {r['kind']} | {len(rows)} | {sum(not covered(x['screen']) for x in rows)} | {round(st.median(t))} | {round(st.median(d))} | {q(d,.95)} | {max(d)} | {round(st.median(g))} | {max(g)} | {sum(x['ov']>0 for x in rows)} | {sum(covered(x['screen']) and x['drawn'] is None for x in rows)} |"

HEAD = "| API | target | mode | poll | start | n | missed | detect med | delay med | p95 | max | app seen med | app seen max | overlay used | still covered from before |\n" + "|---" * 15 + "|"
def summary(a):
    rows = [json.loads(l) for f in a.files for l in open(f)]
    key = lambda r: (r["api"], r["target"], r["mode"], r["poll"], r["kind"])
    print(HEAD)
    for k in sorted({key(r) for r in rows}): print(line([r for r in rows if key(r) == k]))

def icon(text="Spike Victim"):
    """Open the app drawer and return the centre of an app icon."""
    for c in ("input keyevent 284", "input swipe 540 1500 540 300 400"):
        sh(c); time.sleep(1.5); b = find(text)
        if b: return b

def find(text):
    """Centre of the first UI node whose text or description matches."""
    sh("uiautomator dump /sdcard/u.xml >/dev/null")
    for n in re.findall(r"<node [^>]*>", sh("cat /sdcard/u.xml")):
        if re.search(rf'(?:text|content-desc)="{text}"', n):
            b = list(map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n).groups())); return (b[0]+b[2])//2, (b[1]+b[3])//2
    return None

def tap(text):
    b = find(text); return b and (lambda: sh(f"input tap {b[0]} {b[1]}"))

def entry(a):
    """Real entry points instead of am start; mode C, 500 ms."""
    install(a.target); settle(); log = Log(); begin(mode=a.modes, poll=500)
    for kind in ("launcher", "notification", "recents"):
        rows = []
        for n in range(a.n):
            if kind == "launcher":
                home(); sh(f"am force-stop {V}"); time.sleep(1); b = icon(); go = b and (lambda b=b: sh(f"input tap {b[0]} {b[1]}"))
            elif kind == "notification":
                config(block="none"); victim(); time.sleep(2); vcmd("notify"); time.sleep(1); home(); config(block=V); time.sleep(1); sh("cmd statusbar expand-notifications"); time.sleep(1.5); go = tap("VICTIM NOTIFICATION")
            else:
                home(); time.sleep(1); sh("input keyevent APP_SWITCH"); time.sleep(2); go = lambda: sh("input tap 540 1100")
            if not go: print(kind, "entry not found"); continue
            r = one(log, go, "C", f"entry-{kind}" if n == 0 else None); r.update(api=int(sh("getprop ro.build.version.sdk")), target=a.target, mode="C", poll=500, kind=kind)
            rows.append(r)
            if not r["blocked"]: print("  MISS", json.dumps(r))
        if rows: print(line(rows), flush=True)

# ---------------------------------------------------------------- scenarios
class Scenarios:
    def __init__(self, target, main="C"):
        self.api = sh("getprop ro.build.version.sdk"); self.t = target; self.log = Log(); self.res = []
        self.main = main; self.begin(mode=main, block=V, pipfix=True, poll=500, wd=0, repair="none")
    def begin(self, **c): begin(**c)
    def fresh(self, block="none", **c):
        """Victim not running, nothing blocked yet unless asked."""
        config(block=block, **c); home(); sh(f"am force-stop {V}"); time.sleep(1.5)
    def step(self, name, f, wait=5, expect=None, show=True):
        """expect: blocked | free | home | None (look at the log)."""
        i = self.log.mark(); print(f"== {name}", flush=True)
        try: f()
        except Exception as e: print("   EXCEPTION", repr(e))
        time.sleep(wait); s, fo = screen(f"api{self.api}-t{self.t}-{re.sub('[^a-z0-9]+', '-', name.lower())}"), focus()
        state = "blocked" if s["victim"] < .02 and s["activity"] + s["overlay"] > .6 else "free" if s["victim"] > .02 else "home"
        if show: self.log.show(i)
        v = "" if expect is None else "PASS" if state == expect else "FAIL"
        if any(d.get("ev") == "launch" for d in self.log.since(i)): print("   activity start:", bal())
        self.res.append((name, state, v)); print(f"   >> {state} {v} {s} focus={fo}", flush=True)
        return self.log.since(i)
    def vtask(self):
        m = re.search(r"taskId=(\d+): " + re.escape(V), sh("am stack list")); return m and m[1]
    def tasks(self): print("\n".join("      " + re.sub(r" userId.*visible=(\w+).*", r" visible=\1", l.strip()) for l in sh("am stack list").split("\n") if "taskId=" in l))
    def split(self, other="am start -a android.settings.SETTINGS -f 0x10000000"):
        self.fresh(); victim(); time.sleep(3); t = self.vtask(); sh(other); time.sleep(3)
        sh(f"dumpsys activity service SystemUIService WMShell splitscreen moveToSideStage {t} 1"); time.sleep(3)

def scenarios(a):
    install(a.target); settle(); x = Scenarios(a.target, a.modes); step = x.step; only = a.files
    def on(k): return not only or k in only
    svc = lambda: sh(f"dumpsys activity services {P} | grep -c 'isForeground=true'")
    wk = lambda: sh("input keyevent WAKEUP; wm dismiss-keyguard")
    if on("basic"):
        step("open", lambda: (x.fresh(V), victim()), expect="blocked")
        step("back from block", lambda: sh("input keyevent BACK"), 3, "home")
        step("recents then tap", lambda: (sh("input keyevent APP_SWITCH"), time.sleep(2), screen(f"api{x.api}-recents-card"), sh("input tap 540 1100")), expect="blocked")
        step("home from block", home, 3, "home")
        step("quick re-open", victim, expect="blocked")
        step("home and back within 0.6 s", lambda: sh(f"input keyevent HOME; sleep 0.3; am start -n {V}/.VictimActivity; sleep 0.3; input keyevent HOME; sleep 0.3; am start -n {V}/.VictimActivity"), expect="blocked")
        step("second activity directly", lambda: (x.fresh(V), sh(f"am start -n {V}/.SecondActivity")), expect="blocked")
        step("second activity while block starts", lambda: (x.fresh(), victim(), time.sleep(2), config(block=V), vcmd("second")), expect="blocked")
        step("screen off and on over block", lambda: (sh("input keyevent SLEEP"), time.sleep(5), wk()), expect="blocked")
        step("screen off on victim, then block, then unlock", lambda: (x.fresh(), victim(), time.sleep(2), sh("input keyevent SLEEP"), time.sleep(2), config(block=V), time.sleep(2), wk()), expect="blocked")
        step("rotate activity block", lambda: sh("settings put system accelerometer_rotation 0; settings put system user_rotation 1"), expect="blocked")
        step("rotate overlay block", lambda: (home(), sh("settings put system user_rotation 0"), x.fresh(V, mode="B"), victim(), time.sleep(3), sh("settings put system user_rotation 1")), expect="blocked")
        step("back from overlay", lambda: sh("input keyevent BACK"), 4, "home")
        sh("settings put system user_rotation 0; cmd window user-rotation lock 0"); config(mode=x.main)
    if on("pip"):
        for how in ("auto", "hint"):
            step(f"{how}-PiP app gets blocked", lambda: (x.fresh(), victim(f"--es do {how}"), time.sleep(3), config(block=V)), expect="blocked")
            step(f"{how}-PiP app, back from block", lambda: sh("input keyevent BACK"), 4, "home")
        pip = lambda: (x.fresh(), victim(), time.sleep(3), vcmd("pip"), time.sleep(3), screen(f"api{x.api}-pip"))
        for m in "AB":
            step(f"existing PiP, mode {m}", lambda: (config(mode=m), pip(), config(block=V)), expect="blocked")
            step(f"existing PiP, mode {m}, home after", lambda: (sh("input keyevent BACK"), home()), 5)
        step(f"existing PiP, mode {x.main} without fix", lambda: (config(mode=x.main, pipfix=False), pip(), config(block=V)), 8, "blocked")
        step("  then home (trap?)", home, 5)
        step(f"existing PiP, mode {x.main} with fix", lambda: (pip(), config(mode=x.main, block=V, pipfix=True)), 12, "blocked")
        step("  then back", lambda: sh("input keyevent BACK"), 5, "home")
    if on("split"):
        for m in "AB" + x.main:
            x.split(); x.tasks()
            step(f"split with Settings, mode {m}", lambda: config(block=V, mode=m), 6, "blocked"); x.tasks()
            step(f"split, back, mode {m}", lambda: sh("input keyevent BACK"), 5)
        for who, act in (("Files", "am start -n com.android.documentsui/.files.FilesActivity -f 0x10000000"), ("the phone app", "am start -a android.intent.action.DIAL -f 0x10000000")):
            x.split(act); step(f"split with {who}, mode B", lambda: config(block=V, mode="B"), 6, "blocked")
        config(mode=x.main)
        step("open victim from inside a split (adjacent)", lambda: (x.fresh(), victim("--es do adjacent"), time.sleep(4), config(block=V)), 7, "blocked"); home()
    if on("bubble") and int(x.api) >= 37:
        def bubble():
            x.fresh(); sh("dumpsys activity service SystemUIService WMShell bubbles removeAll"); home(); time.sleep(1); b = icon()
            sh(f"input swipe {b[0]} {b[1]} {b[0]} {b[1]} 900"); time.sleep(2); tap("Bubble")(); time.sleep(4)
        for m in "AB" + x.main:
            step(f"app bubble opened, mode {m} (not blocked yet)", lambda: (config(mode=m), bubble()), 2, "free")
            step(f"app bubble, mode {m}", lambda: config(block=V), 7, "blocked")
            step(f"app bubble, mode {m}, back", lambda: sh("input keyevent BACK"), 5, "home")
            if m != "B": step(f"app bubble, mode {m}, tap the collapsed bubble", lambda: sh("input tap 72 440"), 7, "blocked")
            home()
        sh("dumpsys activity service SystemUIService WMShell bubbles removeAll"); config(mode=x.main)
    if on("perm"):
        step("overlay permission removed: launch blocked?", lambda: (sh(f"am force-stop {P}"), x.begin(mode="A", block=V), x.fresh(V), time.sleep(12), sh(f"appops set {P} SYSTEM_ALERT_WINDOW ignore"), time.sleep(2), victim()), 5, "free")
        step("  given back", lambda: sh(f"appops set {P} SYSTEM_ALERT_WINDOW allow"), expect="blocked")
        step("usage access removed", lambda: (home(), time.sleep(1), sh(f"appops set {P} GET_USAGE_STATS ignore"), time.sleep(2), victim()), 5, "free")
        step("  given back", lambda: sh(f"appops set {P} GET_USAGE_STATS allow"), expect="blocked"); config(mode=x.main)
    if on("life"):
        step("kill -9", lambda: (home(), sh(f"run-as {P} kill -9 $(pidof {P})")), 20); print("   foreground service:", svc())
        step("am kill", lambda: sh(f"am kill {P}"), 5); print("   foreground service:", svc())
        step("notification swiped away", lambda: (sh("cmd statusbar expand-notifications"), time.sleep(2), swipe("SPIKE WATCHING"), time.sleep(1), sh("cmd statusbar collapse"), x.fresh(V), victim()), expect="blocked"); print("   foreground service:", svc())
        for rep, exempt in (("direct", False), ("overlay", False), ("direct", True)):
            sh(f"dumpsys deviceidle whitelist {'+' if exempt else '-'}{P}")
            step(f"stop-app, repair={rep}, battery exempt={exempt}", lambda: (x.begin(wd=20, repair=rep), time.sleep(12), sh(f"cmd activity stop-app {P}")), 60); print("   foreground service:", svc())
        sh(f"dumpsys deviceidle whitelist -{P}")
        step("stop-app with Settings in front, repair=overlay", lambda: (x.begin(wd=20, repair="overlay"), sh("am start -a android.settings.SETTINGS -f 0x10000000"), sh(f"cmd activity stop-app {P}")), 45); print("   foreground service:", svc())
        step("force stop", lambda: (x.begin(wd=20, repair="overlay"), sh(f"am force-stop {P}")), 50)
        print("   left:", sh(f"dumpsys package {P} | grep -o 'stopped=[a-z]*' | head -1; echo jobs $(dumpsys jobscheduler {P} | grep -c 'JOB #'); echo services $(dumpsys activity services {P} | grep -c isForeground)").replace("\n", " "))
        step("  victim after force stop", victim, expect="free")
        step("  our app opened again", lambda: (home(), sh(f"am start -n {P}/.MainActivity")), 8)
    if on("power"):
        x.begin(wd=30, repair="none"); sh("dumpsys deviceidle enable deep; dumpsys battery unplug; svc power stayon false")
        step("Doze 2 min", lambda: (sh("input keyevent SLEEP"), time.sleep(3), print("   ", sh("dumpsys deviceidle force-idle; dumpsys deviceidle get deep"))), 120); print("   foreground service:", svc())
        step("  first launch after Doze", lambda: (wk(), sh("dumpsys deviceidle unforce"), sh(f"am force-stop {V}"), victim()), expect="blocked")
        step("bucket restricted", lambda: (x.fresh(V), sh(f"am set-standby-bucket {P} restricted"), victim()), expect="blocked"); print("   bucket", sh(f"am get-standby-bucket {P}"))
        step("bucket restricted + stop-app, repair=overlay", lambda: (x.begin(wd=30, repair="overlay"), sh(f"am set-standby-bucket {P} restricted; cmd activity stop-app {P}")), 75); print("   bucket", sh(f"am get-standby-bucket {P}"), "foreground service:", svc())
        sh(f"am set-standby-bucket {P} active"); x.begin(wd=0)
        step("user sets battery to Restricted, 100 s", lambda: sh(f"cmd appops set {P} RUN_ANY_IN_BACKGROUND ignore"), 100); print("   foreground service:", svc())
        step("  victim", victim, expect="free")
        sh(f"cmd appops set {P} RUN_ANY_IN_BACKGROUND allow; dumpsys battery reset; svc power stayon true")
    if on("reboot"):
        x.begin(wd=0, mode=x.main, block=V); time.sleep(3); t0 = time.time(); adb("reboot"); time.sleep(15); adb("wait-for-device", timeout=240)
        while sh("getprop sys.boot_completed") != "1": time.sleep(1)
        print(f"== reboot: boot_completed after {time.time()-t0:.0f} s"); time.sleep(25); wk()
        print(sh("logcat -d -v raw -s SPIKE | grep -v ev=usage | head -12; logcat -d -v epoch | grep -E 'ACTION_USER_UNLOCKED|Displayed.*(Launcher|launcher)' | tail -3"))
        x.log = Log(); settle(); unlock(); step("  victim after reboot", victim, 8, "blocked")
    print("\n| API | target | scenario | screen | verdict |\n|---|---|---|---|---|"); [print(f"| {x.api} | {a.target} | {n} | {s} | {v} |") for n, s, v in x.res]

def swipe(text):
    sh("uiautomator dump /sdcard/u.xml"); m = re.search(rf'text="{text}"[^>]*bounds="\[\d+,(\d+)\]', sh("cat /sdcard/u.xml"))
    print("    notification found:", bool(m)); m and sh(f"input swipe 200 {m[1]} 1050 {m[1]} 120")

def restricted(a):
    """Install like a downloaded APK and try to switch both permissions on in Settings."""
    import html
    def texts(): sh("uiautomator dump /sdcard/u.xml"); return [html.unescape(t) for t in re.findall(r'text="([^"]+)"', sh("cat /sdcard/u.xml"))]
    def ops(): return {o: sh(f"appops get {P} {o}").split("\n")[0] for o in ("GET_USAGE_STATS", "SYSTEM_ALERT_WINDOW", "ACCESS_RESTRICTED_SETTINGS")}
    def go(t):
        f = tap(t)
        if f: f(); time.sleep(2)
        print(f"  tap '{t}':", "ok ->" if f else "not there", texts()[:8]); return bool(f)
    def toggle(act, labels):
        sh(f"am start -a {act} -f 0x10008000"); time.sleep(3); go("Spike Blocker"); [go(l) for l in labels if tap(l)]
        print("  ", ops(), "pid", sh(f"pidof {P}"))
    U = ("android.settings.USAGE_ACCESS_SETTINGS", ("Permit usage access", "Permit access to app usage data")); O = ("android.settings.action.MANAGE_OVERLAY_PERMISSION", ("Allow display over other apps",))
    api = sh("getprop ro.build.version.sdk"); settle(); unlock(); sh(f"svc power stayon true; pm uninstall {P}")
    apk = f"{HERE}/blocking/build/outputs/apk/t{a.target}/debug/blocking-t{a.target}-debug.apk"; adb("push", apk, "/data/local/tmp/b.apk")
    print("== install as downloaded file", sh(f"pm install --package-source {a.files[0] if a.files else 4} /data/local/tmp/b.apk"), ops())
    print("== usage access"); toggle(*U); screen(f"api{api}-restricted-usage"); print("== overlay"); toggle(*O); screen(f"api{api}-restricted-overlay")
    print("== app info > menu"); sh(f"am start -a android.settings.APPLICATION_DETAILS_SETTINGS -d package:{P} -f 0x10008000"); time.sleep(3)
    go("More options"); screen(f"api{api}-restricted-menu"); go("Allow restricted settings"); print("  ", ops())
    print("== try again"); toggle(*U); toggle(*O); begin(mode="C", block=V); log = Log(); i = log.mark()
    print("== switch off in Settings while running"); toggle(*U); toggle(*O); time.sleep(2); log.show(i)

def cpu(a):
    """Blocker and system_server CPU while the home screen sits still and the service polls."""
    install(a.target); settle(); hz = int(sh("getconf CLK_TCK"))
    def ticks(pid): f = sh(f"cat /proc/{pid}/stat").rsplit(")", 1)[1].split(); return int(f[11]) + int(f[12])
    ss = sh("pidof system_server"); secs = 120
    begin(mode="C", block=V, on=False); api = sh("getprop ro.build.version.sdk")
    for poll in [0, *map(int, a.polls.split(",")), 0, -1]:
        if poll == 0: begin(on=False)
        elif poll > 0: begin(on=True, poll=poll)
        else: begin(on=True, poll=250); sh("svc power stayon false; input keyevent SLEEP")
        time.sleep(15); me = sh(f"pidof {P}"); a0, s0, t0 = ticks(me), ticks(ss), time.time(); time.sleep(secs); d = time.time() - t0
        k = 3600 / d / hz
        print(f"| {api} | {'service off' if poll == 0 else 'screen off, 250 ms' if poll < 0 else poll} | {(ticks(me)-a0)*k:.1f} | {(ticks(ss)-s0)*k:.1f} |", flush=True)
    sh("input keyevent WAKEUP; wm dismiss-keyguard; svc power stayon true")

def video(a):
    """Independent check: first green frame to first block-coloured frame in a screen recording."""
    os.makedirs(OUT, exist_ok=True); install(a.target); settle(); log = Log(); api = sh("getprop ro.build.version.sdk")
    victim(); time.sleep(3)   # let the app draw once, so that Android has a picture of it
    for mode in a.modes.split(","):
        begin(mode=mode, poll=500); f = f"{OUT}/video-api{api}-{mode}.mp4"
        rec = subprocess.Popen(["adb", "shell", f"screenrecord --time-limit {a.n*6+6} --size 540x1200 --bit-rate 4000000 /sdcard/v.mp4"]); time.sleep(2); rows = []
        for n in range(a.n):
            home(); time.sleep(random.uniform(1, 1.5)); i = log.mark(); victim(); b = log.wait(lambda d: d.get("ev") in ("act_drawn", "ov_drawn"), i, 8); time.sleep(1)
            v = next((d["t"] for d in log.since(i) if d.get("ev") == "drawn"), None); rows.append(max(0, b["t"] - v) if b and v else 0)
        rec.wait(); time.sleep(2); adb("pull", "/sdcard/v.mp4", f)
        r = subprocess.run(["ffmpeg", "-v", "info", "-i", f, "-vf", "scale=1:1:flags=area,showinfo", "-fps_mode", "passthrough", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True)
        pts = [float(m) for m in re.findall(r"pts_time:([\d.]+)", r.stderr.decode())]; seen, start, prev, left, total = [], None, "", None, []
        idle = r.stdout[:3]   # the first frame is the home screen
        for t, i in zip(pts, range(0, len(r.stdout), 3)):
            R, G, B = r.stdout[i:i+3]; rest = all(abs(p - q) < 6 for p, q in zip((R, G, B), idle)); c = "g" if G > 120 and R < 90 and B < 90 else "b" if B > 120 and G < 90 else ""
            if c == "g" and prev != "g": start = t
            if c == "b" and start is not None: seen.append(round((t - start) * 1000)); start = None
            if rest: left = None
            elif left is None: left = t
            if c == "b" and prev != "b" and left is not None: total.append(round((t - left) * 1000))
            prev = c
        print(f"| {api} | {mode} | launches {a.n} | app visible in recording (ms): {seen} | home screen gone -> block on screen (ms): {total} | from our logs: {rows} | {f} |", flush=True)

if __name__ == "__main__":
    p = argparse.ArgumentParser(); p.add_argument("cmd"); p.add_argument("files", nargs="*")
    p.add_argument("--modes", default="D"); p.add_argument("--polls", default="500"); p.add_argument("--kinds", default="cold,warm")
    p.add_argument("--n", type=int, default=20); p.add_argument("--target", type=int, default=36)
    a = p.parse_args(); {"core": core, "entry": entry, "scenarios": scenarios, "restricted": restricted, "cpu": cpu, "video": video, "summary": summary}[a.cmd](a)
