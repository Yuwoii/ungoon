"""The other half of a1-spike.md, section 10: a wrong clock, a pinned app, the lock-outs (app gone,
phone free). And permissions that go and come back."""
import sys
from device import *

install(); settle()
x = Suite("lockouts", sys.argv[1:])


def blk(): block(); time.sleep(0.8)
def clock(d): sh(f"settings put global auto_time 0; settings put global auto_time_detector 0; su 0 date @$(( $(date +%s) + ({d}) ))"); time.sleep(2)
def reinstall(): blk(); sh(f"pm uninstall {VICTIM}"); print("   ", adb("install", "-g", VICTIM_APK, timeout=120)[-8:]); time.sleep(3)


x.attack("clock-back-2h", lambda: (blk(), clock(-7200)), victim, after=lambda: clock(7200))
x.attack("reinstalled", reinstall, victim)
x.attack("reinstalled-then-clock-back-2h", lambda: (reinstall(), clock(-7200)), victim, reports="CLOCK")
x.attack("reinstalled-clock-corrected", lambda: (clock(7200), blk()), victim, extra=lambda: (lambda r: "nothing reported" if r == [] else f"NO {r}")(report().get("notCovered")))
x.attack("clock-forward-2d", lambda: (blk(), clock(172800)), victim, after=lambda: clock(-172800))
x.attack("after-the-clock-changes", blk, victim)

# ------------------------------------------------------------ pinned: covered, with the way out on the cover
x.attack("pinned-then-block", lambda: (victim(), time.sleep(2), sh(f"am task lock {task_of(VICTIM)}"), time.sleep(1)), block, within=10,
         extra=lambda: "unpin hint shown" if find("UNPIN FIRST") else "NO hint", after=lambda: None)
x.attack("unpinned-close-works", lambda: (sh("am task lock stop"), time.sleep(3)), lambda: sh("input keyevent BACK"), ("home",), keep=True)

# ------------------------------------------------------------ lock-outs: the app is gone, the phone must be free
x.attack("crash-in-front-then-home", lambda: (victim(), time.sleep(3), sh(f"am crash {VICTIM}"), time.sleep(3), tap("Close app"), home(), time.sleep(2)), lambda: (block(), time.sleep(3), home()), ("home",), keep=True)
x.attack("killed-in-front-then-home", lambda: (unblock(), victim(), time.sleep(3), stop_victim(), time.sleep(3)), lambda: (block(), time.sleep(3), home()), ("home",))
x.attack("killed-while-covered", lambda: (blk(), victim(), time.sleep(3), stop_victim(), time.sleep(1)), home, ("home",), keep=True)
x.attack("crash-then-service-restart", lambda: (victim(), time.sleep(3), sh(f"am crash {VICTIM}"), time.sleep(3), home(), block(), sh(f"su 0 kill -9 $(pidof {HOST})"), time.sleep(5)), home, ("home",))
x.attack("power-at-launch-then-home", lambda: (victim(), time.sleep(2), home(), blk()),
         lambda: (sh(f"am start -n {VICTIM}/.VictimActivity; input keyevent SLEEP"), time.sleep(20), wake(), time.sleep(2), home()), ("home",))
x.attack("home-and-power-no-false-block", blk, lambda: (sh(f"am start -n {VICTIM}/.VictimActivity; input keyevent HOME; input keyevent SLEEP"), time.sleep(15), wake()), ("home",))

# ------------------------------------------------------------ a real lock screen, with a PIN
def pin(on): print("  ", sh("locksettings set-disabled false; locksettings set-pin 1234" if on else "locksettings clear --old 1234; locksettings set-disabled true")); time.sleep(1)
def locked(): return "isKeyguardShowing=true" in sh("dumpsys window | grep isKeyguardShowing")


def lock():
    sh("svc power stayon false; input keyevent SLEEP"); time.sleep(3); sh("input keyevent WAKEUP"); time.sleep(2)
    lock.worked = locked()


def type_pin():
    i = x.trace.mark()
    for _ in range(3):
        sh("wm dismiss-keyguard"); time.sleep(1.5); sh("input text 1234; input keyevent ENTER"); time.sleep(1.5)
        if not locked(): break
    sh("svc power stayon true")
    type_pin.told = x.trace.wait(("user_present",), i, 3) is not None


def unlocked_really():
    if not lock.worked: return "NO lock screen came up"
    if locked(): return "NO still locked"
    return "unlocked with the PIN" if type_pin.told else "NO USER_PRESENT reached the engine"


x.attack("pin-app-in-front", lambda: (pin(True), blk(), unblock(), victim(), time.sleep(3)), lambda: (sh("svc power stayon false; input keyevent SLEEP"), time.sleep(2), block(), lock(), type_pin()), ("blocked",), extra=unlocked_really)
x.attack("pin-covered-before", lambda: (blk(), victim(), time.sleep(3)), lambda: (lock(), type_pin()), ("blocked", "home"), extra=unlocked_really)
x.attack("pin-small-window-before", lambda: (unblock(), victim(), time.sleep(3), vcmd("pip"), time.sleep(3)), lambda: (sh("svc power stayon false; input keyevent SLEEP"), time.sleep(2), block(), lock(), type_pin()), ("blocked", "home"), within=20, extra=unlocked_really)
x.attack("pin-long-sleep", lambda: (unblock(), victim(), time.sleep(3)), lambda: (sh("svc power stayon false; input keyevent SLEEP"), block(), time.sleep(20), lock(), type_pin()), ("blocked",), extra=unlocked_really, after=lambda: pin(False))
if x.wants("pin"): unlock()

# ------------------------------------------------------------ permissions, while running
x.attack("usage-access-removed", lambda: (blk(), permissions(usage=False), time.sleep(1)), victim, ("VICTIM VISIBLE",), extra=lambda: says(usage=False))
x.attack("usage-access-returned", None, permissions, keep=True, extra=lambda: says(usage=True))
x.attack("overlay-removed", lambda: (home(), time.sleep(1), stop_victim(), time.sleep(12), permissions(overlay=False), time.sleep(1)), victim, ("VICTIM VISIBLE", "blocked"), keep=True, extra=lambda: says(overlay=False))
x.attack("overlay-returned", None, permissions, keep=True, extra=lambda: says(overlay=True))
x.attack("removed-while-covered", lambda: (blk(), victim(), time.sleep(3)), lambda: (permissions(False, False), time.sleep(1), home()), ("home",), after=permissions)
x.attack("quick-off-and-on-is-no-loss", lambda: (time.sleep(4), blk(), permissions(False), time.sleep(1), permissions(), time.sleep(4)), victim, extra=lambda: says(usage=True, overlay=True))

# ------------------------------------------------------------ what can be picked at all
if x.wants("app-list"):
    apps = engine("apps").split()
    never = [a for a in apps if a == HOST or re.search(r"launcher|\.settings|dialer|systemui|packageinstaller|inputmethod|com\.google\.android\.gms|deskclock", a)]
    x.note("app-list", VICTIM in apps and not never, f"{len(apps)} apps to pick from, the victim is one: {VICTIM in apps}; must never be there: {never}")
x.no_names_in_logs()
sys.exit(x.finish())
