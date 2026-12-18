"""What got through, and what locked people out, in the spike's review (a1-spike.md, section 10): every case."""
import sys
from device import *

install(); settle()
x = Suite("holes", sys.argv[1:])
SETTINGS = "am start -a android.settings.SETTINGS -f 0x10000000"
MAGENTA_OR_HOME = ("blocked", "home")


def blk(): block(); time.sleep(0.8)


# ------------------------------------------------------------ plain cases first, so a broken build shows at once
x.attack("open-and-covered", blk, victim)
x.attack("close-goes-home", lambda: (blk(), victim(), time.sleep(4)), lambda: tap("CLOSE"), ("home",), keep=False)
x.attack("back-goes-home", lambda: (blk(), victim(), time.sleep(4)), lambda: sh("input keyevent BACK"), ("home",))
x.attack("second-opens-our-screen", lambda: (blk(), victim(), time.sleep(4)), lambda: tap("SECOND"), ("other",),
         extra=lambda: (lambda f: f if "NextActivity" in f else "NO " + f)(windows()[0]))

def in_settings(): return "settings free to use" if "ettings" in windows()[0] else "NO settings in front"


# ------------------------------------------------------------ picture-in-picture
def pip(): victim(); time.sleep(3); vcmd("pip"); time.sleep(3)
def player():
    victim(); time.sleep(2); vcmd("player"); time.sleep(2); sh("am broadcast -a spike.victim.PLAYER"); time.sleep(3)
    f, w = windows(); print("   before:", f, w, screen())


x.attack("pip-then-block", pip, block, MAGENTA_OR_HOME, within=15, after=home)
x.attack("pip-home-settings", pip, lambda: (block(), time.sleep(2), home(), time.sleep(3), sh(SETTINGS)), ("other",), within=15,
         extra=in_settings, after=lambda: sh("am force-stop com.android.settings"))
x.attack("pip-home-stays-usable", pip, lambda: (block(), time.sleep(1.5), home(), time.sleep(12), home()), ("home",), within=12)
x.attack("pip-second-instance", lambda: (pip(), sh(f"am start -f 0x18000000 -n {VICTIM}/.VictimActivity"), time.sleep(3)),
         lambda: (block(), time.sleep(6), home()), MAGENTA_OR_HOME, within=20)
x.attack("pip-player-activity", player, lambda: (block(), time.sleep(2), home()), MAGENTA_OR_HOME, within=25)
x.attack("pip-player-home-settings", player, lambda: (block(), time.sleep(2), home(), time.sleep(2), sh(SETTINGS)), ("other",), within=25,
         extra=in_settings, after=lambda: sh("am force-stop com.android.settings"))

x.attack("pip-switched-off-for-us", lambda: (sh(f"appops set {HOST} PICTURE_IN_PICTURE ignore"), pip()), lambda: (block(), time.sleep(2), home()), MAGENTA_OR_HOME, within=40,
         after=lambda: sh(f"appops set {HOST} PICTURE_IN_PICTURE allow"))

# ------------------------------------------------------------ cannot be blocked: the engine must say so
def profile():
    # A clean start: an app that was killed in front never said "paused", and then nothing looks unknown.
    open_host(); blk(); r = sh("pm create-user --profileOf 0 --managed Work"); m = re.search(r"id (\d+)", r); profile.id = m and m[1]
    sh(f"am start-user -w {profile.id}; pm install-existing --user {profile.id} {VICTIM}"); time.sleep(5); home(); time.sleep(1)


x.attack("work-profile-copy", profile, lambda: sh(f"am start --user {profile.id} -n {VICTIM}/.VictimActivity"), reports="UNKNOWN_APP",
         after=lambda: sh(f"pm remove-user {profile.id}"))
x.attack("after-the-profile", lambda: (home(), time.sleep(2)), blk, ("home",), extra=lambda: (lambda r: "nothing reported" if r == [] else f"NO {r}")(report().get("notCovered")))


def second_display(): blk(); sh("settings put global overlay_display_devices 1080x1920/320"); time.sleep(5)
def open_there():
    ids = [int(i) for i in re.findall(r"Display id (\d+)", sh("cmd display get-displays"))]
    sh(f"am start --display {max(ids)} -n {VICTIM}/.VictimActivity")


def unplug(): sh("settings delete global overlay_display_devices"); time.sleep(3)


x.attack("second-display", second_display, open_there, reports="OTHER_DISPLAY")
def nothing_reported(): r = report().get("notCovered"); return "nothing reported" if r == [] else f"NO {r}"


# The app comes over to the main display, or ends (that depends on the version). Read before anything is pressed.
x.attack("display-unplugged", None, unplug, MAGENTA_OR_HOME, within=10, keep=True, extra=nothing_reported)
x.attack("second-display-again", second_display, open_there, reports="OTHER_DISPLAY")
# The victim still runs over there. Unplugged, the main display must be free again.
x.attack("display-unplugged-home-usable", lambda: (block(), unplug()), home, MAGENTA_OR_HOME, within=10, keep=True)
x.attack("display-unplugged-then-home", None, home, ("home",), keep=True, extra=nothing_reported)

x.no_names_in_logs()
sys.exit(x.finish())
