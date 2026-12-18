"""The emulator over adb: commands, screenshots, our trace, and one check with three looks. Needs ANDROID_SERIAL."""
import atexit, json, os, re, subprocess, threading, time, zlib

HOST, VICTIM, HELPER = "ch.phish.ungoon.blockingtests", "ch.phish.ungoon.spike.victim", "ch.phish.ungoon.spike.helper"
APKS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
HOST_APK = f"{APKS}/blocking-tests/build/outputs/apk/debug/blocking-tests-debug.apk"
HELPER_APK = f"{APKS}/spikes/helper/build/outputs/apk/debug/helper-debug.apk"
VICTIM_APK = f"{APKS}/spikes/victim/build/outputs/apk/debug/victim-debug.apk"
OUT = os.environ.get("ENGINE_OUT", "/tmp/engine-out")
LOOKS = (0.5, 3, 10)


def adb(*a, timeout=60, binary=False):
    r = subprocess.run(["adb", *a], capture_output=True, timeout=timeout)
    return r.stdout if binary else (r.stdout + r.stderr).decode(errors="replace").strip()


def sh(cmd, **k): return adb("shell", cmd, **k)


def _api():
    # adb may report "device offline" for a moment right after boot.
    for _ in range(30):
        v = sh("getprop ro.build.version.sdk").strip()
        if v.isdigit(): return int(v)
        time.sleep(1)
    raise SystemExit("device does not answer: " + v)
API = _api()


class Trace:
    """Follows the engine's and the victim's own log lines. t = elapsedRealtime of the phone."""
    def __init__(self): self.ev, self.cond = [], threading.Condition(); self.start()

    def start(self):
        self.p = subprocess.Popen(["adb", "logcat", "-v", "raw", "-T", "1", "-s", "LoggoutBlock", "SPIKE_VICTIM"], stdout=subprocess.PIPE, text=True, errors="replace")
        atexit.register(self.p.kill)
        threading.Thread(target=self._read, args=(self.p,), daemon=True).start()

    def _read(self, p):
        for line in p.stdout:
            m = re.match(r"t=(\d+) (.*)", line)
            if not m: continue
            with self.cond:
                self.ev.append({"t": int(m[1]), "raw": line.strip(), **dict(re.findall(r"(\w+)=(\S*)", m[2]))})
                self.cond.notify_all()

    def mark(self): return len(self.ev)
    def since(self, i): return self.ev[i:]

    def wait(self, names, since, timeout):
        end = time.time() + timeout
        with self.cond:
            while True:
                for d in self.ev[since:]:
                    if d.get("ev") in names: return d
                left = end - time.time()
                if left <= 0: return None
                self.cond.wait(left)


# ---------------------------------------------------------------- what the screen really shows
def screen(save=None):
    """Share of the main display per colour: green = the victim, magenta = our block screen."""
    for _ in range(3):
        raw = adb("exec-out", "screencap", binary=True)
        w, h = int.from_bytes(raw[0:4], "little"), int.from_bytes(raw[4:8], "little")
        if w and len(raw) >= w * h * 4: break   # the transfer is cut short now and then
    else: return {"victim": 0, "block": 0, "bad": True}
    px = raw[-w * h * 4:]
    n = {"victim": 0, "block": 0}; tot = 0
    for y in range(0, h, 20):
        for x in range(0, w, 20):
            i = (y * w + x) * 4; r, g, b = px[i], px[i + 1], px[i + 2]; tot += 1
            if g > 130 and r < 70 and b < 80: n["victim"] += 1
            elif r > 170 and b > 170 and g < 60: n["block"] += 1
    if save:
        rows = b"".join(b"\0" + b"".join(px[(y * w + x) * 4:(y * w + x) * 4 + 3] for x in range(0, w, 4)) for y in range(0, h, 4))
        ch = lambda t, d: len(d).to_bytes(4, "big") + t + d + zlib.crc32(t + d).to_bytes(4, "big")
        head = len(range(0, w, 4)).to_bytes(4, "big") + len(range(0, h, 4)).to_bytes(4, "big") + b"\x08\x02\0\0\0"
        with open(f"{OUT}/{save}.png", "wb") as f: f.write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", head) + ch(b"IDAT", zlib.compress(rows)) + ch(b"IEND", b""))
    return {k: round(v / tot, 3) for k, v in n.items()}


def windows():
    """What has the focus, and which of the interesting windows are on a screen."""
    dump = sh("dumpsys window windows; dumpsys window | grep mCurrentFocus")
    seen = []
    for block in re.split(r"\n  Window #", dump):
        head = re.search(r"Window\{\S+ u\d+ ([^}]+)}", block.split("\n")[0])
        if head and re.search(r"LoggoutCover|BlockActivity|" + re.escape(VICTIM), head[1]) and "isOnScreen=true" in block and "isVisible=true" in block:
            seen.append(head[1].split("/")[-1].split(".")[-1])
    m = re.findall(r"mCurrentFocus=.*? (\S+)}", dump)
    return (m[-1] if m else "none"), seen


APP_SCREENS = ("VictimActivity", "SecondActivity", "PlayerActivity", "BubbleActivity")


def is_home(focus): return bool(re.search(r"[Ll]auncher", focus))


def state_of(s, focus, seen):
    if s["victim"] > 0.004:
        # The recents screen shows a frozen picture of the app. The system's window list tells it from a live window.
        return "recents picture" if is_home(focus) and not any(w in APP_SCREENS for w in seen) else "VICTIM VISIBLE"
    if s["block"] > 0.6: return "blocked"
    if is_home(focus) and "LoggoutCover" not in seen: return "home"
    return "other"


# ---------------------------------------------------------------- doing things
def home(): sh("input keyevent HOME")
def victim(extra="", activity="VictimActivity"): sh(f"am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -f 0x10200000 -n {VICTIM}/.{activity} {extra}")
def vcmd(what): sh(f"am broadcast -a spike.victim.CMD --es do {what}")
def helper(what, extra=""): sh(f"am start -n {HELPER}/.{what} {extra}")
def stop_helper(): sh(f"am force-stop {HELPER}")
def stop_victim(): sh(f"am force-stop {VICTIM}")


def engine(do, **extras):
    """Like the app would: plan, open, end, state."""
    flags = " ".join(f"--ei {k} {v}" if isinstance(v, int) else f"--es {k} '{v}'" for k, v in extras.items())
    m = re.search(r'data="(.*)"', sh(f"am broadcast -f 0x10000000 -n {HOST}/.CommandReceiver --es do {do} {flags}"), re.S)
    return m[1] if m else ""


def block(modules=f"SOCIAL:NUDGE:{VICTIM}"):
    r = engine("plan", modules=modules)
    if r != "true": print("   plan not applied:", r)


def unblock(): block("SOCIAL:NUDGE:com.example.nobody")   # the service goes on, nothing is blocked


def report():
    r = engine("state")
    try: return json.loads(r.replace('\\"', '"'))
    except ValueError: return {"raw": r}


def says(**want):
    """The engine reports this within 10 s."""
    ok = wait_for(lambda: all(report().get(k) == v for k, v in want.items()), 12)
    return f"reported {want}" if ok is not None else f"NO report of {want}: {report()}"


def service_up(): return "isForeground=true" in sh(f"dumpsys activity services {HOST}")


def wait_for(ok, limit, every=1.0):
    """Seconds until ok() held, or None."""
    t0 = time.time()
    while time.time() - t0 < limit:
        if ok(): return round(time.time() - t0, 1)
        time.sleep(every)
    return None


def task_of(pkg):
    m = re.search(r"taskId=(\d+): " + re.escape(pkg), sh("am stack list")); return m and m[1]


def find(text):
    sh("uiautomator dump /sdcard/u.xml >/dev/null")
    for n in re.findall(r"<node [^>]*>", sh("cat /sdcard/u.xml")):
        if re.search(rf'(?:text|content-desc)="{text}"', n):
            b = list(map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n).groups())); return (b[0] + b[2]) // 2, (b[1] + b[3]) // 2
    return None


def tap(text):
    b = find(text)
    if b: sh(f"input tap {b[0]} {b[1]}")
    return bool(b)


def wake(): sh("input keyevent WAKEUP; wm dismiss-keyguard")


def unlock():
    """The lock screen of a freshly booted image comes and goes; wait until it is really gone."""
    sh("locksettings set-disabled true; svc power stayon true; settings put system screen_off_timeout 1800000")
    for _ in range(30):
        wake()
        if "isKeyguardShowing=true" not in sh("dumpsys window | grep isKeyguardShowing"): break
        time.sleep(1)
    if tap("Wait"): time.sleep(1)   # "System UI isn't responding" right after boot


def settle(limit=90):
    end = time.time() + limit
    while time.time() < end and float(sh("cat /proc/loadavg").split()[0]) >= 3: time.sleep(4)


def permissions(usage=True, overlay=True):
    sh(f"appops set {HOST} GET_USAGE_STATS {'allow' if usage else 'ignore'}; appops set {HOST} SYSTEM_ALERT_WINDOW {'allow' if overlay else 'ignore'}")


def install():
    os.makedirs(OUT, exist_ok=True)
    sh(f"setprop persist.log.tag.LoggoutBlock DEBUG; setprop log.tag.LoggoutBlock DEBUG; logcat -G 16M; pm uninstall {HOST}; pm uninstall {VICTIM}")
    print("install:", adb("install", "-g", HOST_APK, timeout=180)[-8:], adb("install", "-g", VICTIM_APK, timeout=180)[-8:])
    permissions(); unlock()
    open_host()
    unblock()


def open_host(): sh(f"am start -W -f 0x10008000 -n {HOST}/.MainActivity"); time.sleep(1); home(); time.sleep(0.7)


# ---------------------------------------------------------------- one check
class Suite:
    def __init__(self, name, only):
        self.name, self.only, self.rows, self.trace, self.began = name, only, [], Trace(), time.time()
        self.jsonl = f"{OUT}/{name}-api{API}.jsonl"
        if not only: open(self.jsonl, "w").close()

    def wants(self, name): return not self.only or any(name.startswith(o) for o in self.only)

    def note(self, name, ok, detail, i=None, **extra):
        row = dict(api=API, suite=self.name, name=name, ok=bool(ok), detail=detail, **extra)
        self.rows.append(row)
        print(f"{'PASS' if ok else 'FAIL'} {name}: {detail}", flush=True)
        with open(self.jsonl, "a") as f: f.write(json.dumps(row) + "\n")
        if i is not None:
            with open(f"{OUT}/{self.name}-api{API}-{name}.events.txt", "w") as f: f.write("\n".join(d["raw"] for d in self.trace.since(i)))

    def attack(self, name, prep, act, expect=("blocked",), within=8, looks=LOOKS, reports=None, after=None, keep=False, extra=None):
        """prep, act, then: one of the expected states within [within] s, and still at every look after it.
        reports = the engine must name this reason instead, because Android makes blocking impossible here."""
        if not self.wants(name): return
        i = 0
        try:
            if not keep: unblock(); home(); stop_victim(); time.sleep(1.2)
            if prep: prep()
            i = self.trace.mark()
            act()
            if reports:
                took = wait_for(lambda: reports in report().get("notCovered", []), 20)
                s = screen(f"{self.name}-api{API}-{name}")
                self.note(name, took is not None, f"engine reports {reports} after {took} s; screen {s}", i, reports=reports)
                return
            seen, st, t0 = [], None, time.time()
            while True:
                s = screen(); f, w = windows(); last, st = st, state_of(s, f, w)
                # Twice the same: the first may be the last frame of a window that is just being put away.
                if st in expect and st == last or time.time() - t0 > within: break
                time.sleep(0.2)
            reached = round(time.time() - t0, 1)
            begin = time.time()
            for at in looks:
                time.sleep(max(0, at - (time.time() - begin)))
                s = screen(f"{self.name}-api{API}-{name}-{at}s"); f, w = windows()
                seen.append((at, state_of(s, f, w), s["victim"], f.split("/")[-1][-28:], w))
            ok = all(x[1] in expect for x in seen) and reached <= within + 3   # a picture takes up to about 1 s
            more = ""
            if extra: more = extra(); ok = ok and not more.startswith("NO")
            self.note(name, ok, f"after {reached} s; " + "; ".join(f"{a}s {st}" for a, st, *_ in seen) + (f"; {more}" if more else "") + ("" if ok else f" {seen}"), i, looks=seen)
        except Exception as e:
            self.note(name, False, f"EXCEPTION {e!r}", i)
        finally:
            try:
                if after: after()
            except Exception as e: print("   after:", repr(e))

    def no_names_in_logs(self):
        """Nothing that our process wrote may name an app. The system's own lines are not ours to change."""
        uid = re.search(r"uid:(\d+)", sh(f"pm list packages -U {HOST}"))[1]
        names = {uid, f"u0_a{int(uid) - 10000}"}
        ours = [l for l in adb("logcat", "-d", "-v", "uid", timeout=120).split("\n") if len(l.split()) > 2 and l.split()[2].rstrip(":") in names]
        bad = [l for l in ours if "spike" in l.lower()]
        self.note("no-app-names-in-our-log", ours and not bad, f"{len(ours)} lines of our process, {len(bad)} with a name" + "".join("\n     " + b for b in bad[:5]))

    def finish(self):
        bad = [r["name"] for r in self.rows if not r["ok"]]
        print(f"\n{self.name} API {API}: {len(self.rows) - len(bad)}/{len(self.rows)} ok in {(time.time() - self.began) / 60:.0f} min" + (f", FAILED: {' '.join(bad)}" if bad else ""))
        return 1 if bad else 0
