"""The emulator over adb for the end-to-end tests: the screen as a list of texts, taps by text, typing, pictures.
Needs ANDROID_SERIAL. Never logs what is typed into the email or code fields."""
import os, re, subprocess, time

APP, VICTIM = "ch.phish.ungoon", "ch.phish.ungoon.spike.victim"
OUT = os.environ.get("E2E_OUT", "/tmp/ungoon-e2e")


def adb(*a, timeout=90, binary=False):
    r = subprocess.run(["adb", *a], capture_output=True, timeout=timeout)
    return r.stdout if binary else (r.stdout + r.stderr).decode(errors="replace").strip()


def sh(cmd, **k): return adb("shell", cmd, **k)


class Node:
    def __init__(self, raw):
        g = lambda k: (re.search(rf' {k}="([^"]*)"', raw) or [None, ""])[1]
        self.text, self.desc, self.rid = unesc(g("text")), unesc(g("content-desc")), g("resource-id")
        self.clickable, self.checked, self.enabled = g("clickable") == "true", g("checked") == "true", g("enabled") == "true"
        self.cls, self.pkg = g("class"), g("package")
        x1, y1, x2, y2 = map(int, re.findall(r"\d+", g("bounds")))
        self.box = (x1, y1, x2, y2); self.x, self.y = (x1 + x2) // 2, (y1 + y2) // 2
        self.label = self.text or self.desc

    def __repr__(self): return f"{self.label!r}{' [click]' if self.clickable else ''} @{self.x},{self.y}"


def unesc(s): return s.replace("&quot;", '"').replace("&apos;", "'").replace("&lt;", "<").replace("&gt;", ">").replace("&#10;", "\n").replace("&amp;", "&")


def dump():
    for _ in range(4):
        out = sh("uiautomator dump /sdcard/u.xml >/dev/null 2>&1; cat /sdcard/u.xml", timeout=60)
        if "<hierarchy" in out: return [Node(n) for n in re.findall(r"<node [^>]*>", out)]
        time.sleep(1)
    return []


def texts(nodes=None): return [n.label for n in (nodes if nodes is not None else dump()) if n.label]


def find(pattern, nodes=None, exact=False, last=False):
    """The first (or last) node whose text or description matches."""
    rx = re.compile(pattern if not exact else re.escape(pattern) + "$", re.I | re.S)
    hits = [n for n in (nodes if nodes is not None else dump()) if n.label and (rx.match(n.label) if exact else rx.search(n.label))]
    return (hits[-1] if last else hits[0]) if hits else None


def wait(pattern, timeout=20, gone=False):
    """The first node whose text matches, once it is on screen (or None after timeout). gone=True waits for it to leave."""
    end = time.time() + timeout
    while True:
        nodes = dump()
        n = find(pattern, nodes)
        if n is None and not gone and interrupted(nodes): continue
        if (n is None) == gone: return n if not gone else True
        if time.time() > end: return None if not gone else False
        time.sleep(0.7)


# Screens that may come up in between: answered the same way every time, and logged.
INTERRUPTIONS = (
    (r"isn't responding", r"^Wait$"),                 # the system's ANR dialog right after boot
    (r"^Show “.+” to .+ too\?$", r"^Show$"),          # a new module kind while paired (PA-8 consent sheet)
)


def interrupted(nodes=None):
    nodes = nodes if nodes is not None else dump()
    for sign, answer in INTERRUPTIONS:
        if find(sign, nodes) and (n := find(answer, nodes)):
            print(f"   (answered {sign!r} with {answer!r})"); sh(f"input tap {n.x} {n.y}"); time.sleep(1); return True
    return False


def tap(pattern, timeout=15, exact=False, last=False):
    end = time.time() + timeout
    while True:
        nodes = dump()
        n = find(pattern, nodes, exact=exact, last=last)
        if n:
            sh(f"input tap {n.x} {n.y}"); time.sleep(0.8); return n
        if interrupted(nodes): continue
        if time.time() > end: raise AssertionError(f"nothing to tap matching {pattern!r}; screen: {texts()[:40]}")
        time.sleep(0.7)


def tap_at(x, y): sh(f"input tap {x} {y}"); time.sleep(0.8)


def scroll_to(pattern, tries=8, up=False):
    for _ in range(tries):
        n = find(pattern)
        if n: return n
        sh("input swipe 540 1500 540 700 400" if not up else "input swipe 540 700 540 1500 400"); time.sleep(0.8)
    return find(pattern)


def fields(): return [n for n in dump() if "EditText" in n.cls]


def type_into(field, value):
    """Taps the field (a text pattern of its hint, or the index of the n-th text field) and types."""
    if isinstance(field, int):
        end = time.time() + 15
        while len(f := fields()) <= field:
            if time.time() > end: raise AssertionError(f"no text field #{field}; screen: {texts()[:30]}")
            time.sleep(0.7)
        n = f[field]; tap_at(n.x, n.y)
    else: n = tap(field)
    sh("input keyevent KEYCODE_MOVE_END"); sh("input keyevent --longpress " + " ".join(["KEYCODE_DEL"] * 1))
    for chunk in re.findall(r".{1,20}", value):
        sh("input text " + chunk.replace("@", "\\@").replace(" ", "%s").replace("'", "\\'"))
    time.sleep(0.5)
    return n


def back(): sh("input keyevent BACK"); time.sleep(0.8)
def home(): sh("input keyevent HOME"); time.sleep(0.8)
def hide_keyboard():
    if "mInputShown=true" in sh("dumpsys input_method | grep mInputShown"): back()


def focus():
    m = re.findall(r"mCurrentFocus=.*? (\S+)}", sh("dumpsys window | grep mCurrentFocus"))
    return m[-1] if m else "none"


def shot(name):
    os.makedirs(OUT, exist_ok=True)
    png = adb("exec-out", "screencap", "-p", binary=True)
    with open(f"{OUT}/{name}.png", "wb") as f: f.write(png)
    return f"{OUT}/{name}.png"


def open_app(): sh(f"am start -n {APP}/.MainActivity"); time.sleep(2)
def open_victim(): sh(f"am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -f 0x10200000 -n {VICTIM}/.VictimActivity"); time.sleep(1.5)


def victim_visible():
    """The victim's own window has the focus (not our block screen on top)."""
    f = focus()
    return VICTIM in f and "Block" not in f


def blocked():
    """Our block screen is in front: the block activity has the focus, or the overlay window covers the victim."""
    f = focus()
    if APP in f and re.search(r"Block|Shield|Cover", f): return True
    return "LoggoutCover" in sh("dumpsys window windows | grep -E 'Window #.*LoggoutCover'")


def wake():
    sh("locksettings set-disabled true; svc power stayon true; settings put system screen_off_timeout 1800000")
    for _ in range(30):
        sh("input keyevent WAKEUP; wm dismiss-keyguard")
        if "isKeyguardShowing=true" not in sh("dumpsys window | grep isKeyguardShowing"): break
        time.sleep(1)
    for _ in range(3):
        if find("isn't responding") and tap("^Wait$", timeout=2): time.sleep(1)
