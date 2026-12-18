"""Everything that ends the service, and how blocking comes back (or that the engine says so)."""
import sys
from device import *

install(); settle()
x = Suite("recovery", sys.argv[1:])


def blk(): block(); time.sleep(0.8)
def dead(): return not service_up()
def back(limit): return wait_for(service_up, limit, 2)


# ------------------------------------------------------------ the process dies
x.attack("process-killed", lambda: (blk(), sh(f"su 0 kill -9 $(pidof {HOST})"), print("   back after", back(40), "s"), time.sleep(1)), victim)
x.attack("process-killed-while-covering", lambda: (blk(), victim(), time.sleep(3)), lambda: sh(f"su 0 kill -9 $(pidof {HOST})"), ("blocked", "home"), within=20)


def stop_app(then=None):
    blk(); home(); sh(f"cmd activity stop-app {HOST}"); time.sleep(1)
    if then: then()
    stop_app.gone = dead()


def direct():
    """How the watchdog got the service back: it has to be the overlay way, the direct one must have been refused."""
    ev = [d["raw"].split(" ", 1)[1] for d in x.trace.ev if d.get("ev") == "service_start"][-4:]
    return f"was gone: {stop_app.gone}; " + " | ".join(ev)


x.attack("stopped-in-active-apps", stop_app, lambda: (print("   back after", back(200), "s"), time.sleep(1), victim()), extra=direct)


def stopped_with_settings():
    blk(); sh("am start -a android.settings.SETTINGS -f 0x10000000"); time.sleep(2); sh(f"cmd activity stop-app {HOST}"); time.sleep(1)
    up = back(130)
    asked = "Tap to turn it back on" in sh("dumpsys notification --noredact") if not up else "-"
    print("   with the settings in front: back after", up, "s; notification asks:", asked)
    stopped_with_settings.said = bool(up) or asked is True
    home()


x.attack("stopped-with-settings-in-front", stopped_with_settings, lambda: (print("   then back after", back(200), "s"), time.sleep(1), victim()),
         extra=lambda: "back or asked" if stopped_with_settings.said else "NO notification while it was off", after=lambda: sh("am force-stop com.android.settings"))

# ------------------------------------------------------------ update, force stop
x.attack("app-update", lambda: (blk(), print("   ", adb("install", "-r", HOST_APK, timeout=180)[-8:]), print("   back after", back(60), "s"), time.sleep(1)), victim)


def force_stop():
    blk(); home(); sh(f"am force-stop {HOST}"); time.sleep(3)


x.attack("force-stop-is-the-end", force_stop, victim, ("VICTIM VISIBLE",), extra=lambda: "service gone" if dead() else "NO service still up")
x.attack("after-force-stop-our-app-opened", lambda: (home(), sh(f"am start -W -n {HOST}/.MainActivity"), time.sleep(3), home(), time.sleep(1)), victim, keep=True,
         extra=lambda: says(forceStopped=True) if API >= 35 else "")

# ------------------------------------------------------------ battery set to "Restricted" by the person
def restrict(on): sh(f"cmd appops set {HOST} RUN_ANY_IN_BACKGROUND {'ignore' if on else 'allow'}")


x.attack("battery-restricted-is-reported", lambda: (blk(), restrict(True), time.sleep(75), print("   service up after 75 s:", service_up())), home, ("home",), looks=(0.5,), extra=lambda: says(restricted=True))
x.attack("battery-allowed-again", lambda: (restrict(False), time.sleep(1), sh(f"am start -W -n {HOST}/.MainActivity"), time.sleep(2), home(), blk()), victim, extra=lambda: says(restricted=False, running=True))

# ------------------------------------------------------------ reboot, last: the trace has to start again
def reboot():
    blk(); time.sleep(1); adb("reboot"); time.sleep(12); adb("wait-for-device", timeout=240)
    while sh("getprop sys.boot_completed") != "1": time.sleep(1)
    x.trace.start(); unlock(); print("   back after boot_completed +", back(120), "s"); settle(); unlock()


x.attack("reboot", reboot, victim, within=12)
x.attack("home-after-reboot", None, home, ("home",), keep=True)
x.no_names_in_logs()
sys.exit(x.finish())
