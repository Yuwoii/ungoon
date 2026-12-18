"""What held in the spike's review, so it keeps holding, and the rules of the plan: opens, two modules, a partner."""
import random, sys
from device import *

install(); settle()
x = Suite("holds", sys.argv[1:])
SETTINGS = "am start -a android.settings.SETTINGS -f 0x10000000"
GESTURES = "com.android.internal.systemui.navbar.gestural"


def blk(): block(); time.sleep(0.8)
def side(task): sh(f"dumpsys activity service SystemUIService WMShell splitscreen moveToSideStage {task} 1")
def no_settings(): sh("am force-stop com.android.settings")
def split_first():
    blk(); no_settings(); sh(SETTINGS); time.sleep(3); side(task_of("com.android.settings")); time.sleep(3)
def split_both():
    victim(); time.sleep(3); t = task_of(VICTIM); sh(SETTINGS); time.sleep(3); side(t); time.sleep(3); print("   before:", screen())


B, BH = ("blocked",), ("blocked", "home")
x.attack("split-open-then-launch", split_first, victim, B, after=no_settings)
x.attack("split-then-block-touching-both", split_both, lambda: (block(), [(time.sleep(0.4), sh("input tap 540 400; input tap 540 1900")) for _ in range(4)]), ("blocked", "home", "other"), after=no_settings)
x.attack("pip-jump-at-launch", blk, lambda: sh(f"am start -n {VICTIM}/.VictimActivity; for i in 1 2 3 4 5 6; do am broadcast -a spike.victim.CMD --es do pip >/dev/null; done"), BH, within=15)
x.attack("relaunch-25x", blk, lambda: sh(f"for i in $(seq 25); do am start -n {VICTIM}/.VictimActivity >/dev/null; sleep 0.2; done", timeout=90), B)
x.attack("relaunch-and-home-15x", blk, lambda: sh(f"for i in $(seq 15); do am start -n {VICTIM}/.VictimActivity >/dev/null; sleep 0.25; input keyevent HOME; sleep 0.15; done", timeout=90), BH)
# The taps may land on the other card in recents, which is the test host's own start screen ("other").
x.attack("recents-flicking", lambda: (victim(), time.sleep(2), home(), blk()), lambda: sh("for i in $(seq 8); do input keyevent APP_SWITCH; sleep 0.8; input tap 540 1100; sleep 0.3; done", timeout=90), ("blocked", "home", "other", "recents picture"))
x.attack("recents-double-tap", lambda: (victim(), time.sleep(2), home(), blk()), lambda: sh("for i in $(seq 6); do input keyevent APP_SWITCH; input keyevent APP_SWITCH; sleep 1; done", timeout=90), ("blocked", "home", "other", "recents picture"))


def gestures(on): sh(f"cmd overlay {'enable-exclusive --category' if on else 'disable'} {GESTURES}"); time.sleep(5); settle(30)


x.attack("gesture-back-loop", lambda: (gestures(True), blk(), victim(), time.sleep(3)), lambda: [(sh("input swipe 2 1200 700 1200 120"), time.sleep(0.6), victim(), time.sleep(0.9)) for _ in range(5)], B)
x.attack("gesture-quick-switch", lambda: (victim(), time.sleep(2), sh(SETTINGS), time.sleep(2), blk()), lambda: [(sh("input swipe 150 2395 950 2395 150"), time.sleep(1.2)) for _ in range(5)], ("blocked", "home", "other"), after=lambda: (gestures(False), no_settings()))
x.attack("shade-pulled-at-launch", blk, lambda: (victim(), sh("cmd statusbar expand-notifications"), time.sleep(3), sh("cmd statusbar collapse")), B)
x.attack("shade-toggled", lambda: (blk(), sh("cmd statusbar expand-notifications")), lambda: sh(f"am start -n {VICTIM}/.VictimActivity; for i in $(seq 6); do cmd statusbar expand-notifications; sleep 0.4; cmd statusbar collapse; sleep 0.4; done"), B)
x.attack("deep-link", blk, lambda: sh("am start -a android.intent.action.VIEW -d spikevictim://x"), B)


def share():
    sh("am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT hi"); time.sleep(3)
    for t in ("Spike Victim", "Just once"): tap(t); time.sleep(1)


x.attack("share-sheet", blk, share, B)
x.attack("rotation-loop", blk, lambda: (sh("settings put system accelerometer_rotation 0"), victim(), [(sh(f"settings put system user_rotation {k % 2}"), time.sleep(0.7)) for k in range(7)]), B, after=lambda: sh("settings put system user_rotation 0"))
x.attack("power-flicking", lambda: (blk(), victim(), time.sleep(3)), lambda: [(sh("input keyevent SLEEP"), time.sleep(0.7), wake(), time.sleep(0.7), victim()) for _ in range(4)], B)


def swipe_notice():
    sh("cmd statusbar expand-notifications"); time.sleep(2); p = find("Blocking is on"); print("   notification:", p)
    if p: sh(f"input swipe {p[0]} {p[1]} 1060 {p[1]} 100")
    time.sleep(1); sh("cmd statusbar collapse"); victim()


x.attack("notification-swiped-away", blk, swipe_notice, B)
ANIM = "for k in window_animation_scale transition_animation_scale animator_duration_scale; do settings put global $k %d; done"
x.attack("with-animations-8x", lambda: (sh(ANIM % 1), victim(), time.sleep(2), blk()), lambda: [(home(), time.sleep(random.uniform(1.2, 1.7)), victim(), time.sleep(1.5)) for _ in range(8)], B, after=lambda: sh(ANIM % 0))

# ------------------------------------------------------------ the plan
def opened(secs, slot="SOCIAL", target=VICTIM): return engine("open", slot=slot, secs=secs, **({"target": target} if target else {}))


x.attack("open-session-is-free", lambda: (blk(), opened(40), time.sleep(1)), victim, ("VICTIM VISIBLE",))
x.attack("session-ends-in-front", lambda: (blk(), opened(9), time.sleep(0.5), victim(), time.sleep(3), print("   before:", screen())), lambda: None, B, within=15)
x.attack("session-ended-early-by-the-app", lambda: (blk(), opened(60), victim(), time.sleep(3)), lambda: engine("end", slot="SOCIAL", target=VICTIM), B)
TWO = f"SOCIAL:NUDGE:{VICTIM};GAMING:COMMIT:{VICTIM}"
x.attack("two-modules-open-in-one-only", lambda: (block(TWO), opened(60, "SOCIAL"), time.sleep(1)), victim, B, extra=lambda: "GAMING decides" if find("BLOCKED GAMING COMMIT") else "NO wrong module")
x.attack("two-modules-open-in-both", lambda: (block(TWO), opened(60, "SOCIAL"), opened(60, "GAMING"), time.sleep(1)), victim, ("VICTIM VISIBLE",))
LOCK = f"GAMBLING:LOCKDOWN:{VICTIM}"
x.attack("lockdown-ignores-an-open", lambda: (block(LOCK), print("   open:", opened(60, "GAMBLING"))), victim, B)
x.attack("partner-opens-lockdown", lambda: (block(LOCK), opened(60, "GAMBLING", None), time.sleep(1)), victim, ("VICTIM VISIBLE",))
x.attack("partner-approval-runs-out", lambda: (block(LOCK), opened(9, "GAMBLING", None), victim(), time.sleep(3)), lambda: None, B, within=15)
x.attack("switched-off-is-free", lambda: (blk(), block("")), victim, ("VICTIM VISIBLE",), extra=lambda: "service gone" if not service_up() else "NO service still up")
x.no_names_in_logs()
sys.exit(x.finish())
