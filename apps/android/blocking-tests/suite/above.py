"""Windows that lie above our block screen or keep the app visible below them: bubbles, see-through screens of another
app, small windows of another app. And one gap that no app can see."""
import sys
from device import *

install(); print("helper:", adb("install", "-g", HELPER_APK, timeout=120)[-8:]); settle()
x = Suite("above", sys.argv[1:])
B, BH = ("blocked",), ("blocked", "home")


def blk(): block(); time.sleep(0.8)
def nothing_reported(): r = report().get("notCovered"); return "nothing reported" if r == [] else f"NO {r}"
def glass(): sh(f"am start -n {VICTIM}/.VictimActivity; am start -n {HELPER}/.GlassActivity")


# ------------------------------------------------------------ chat bubbles (Android 11+)
def bubble():
    """The victim leaves a closed bubble at the edge of the screen."""
    sh(f"settings put secure notification_bubbles 1; cmd notification set_bubbles {VICTIM} 1")
    victim(); time.sleep(2); vcmd("bubble"); time.sleep(4)
    bubble.was_open = "BubbleActivity" in windows()[1]
    sh("input keyevent BACK"); time.sleep(1); home(); time.sleep(2); blk()


def tap_bubble(): sh(f"input tap {tap_bubble.at}")
def bubble_resumes(i): return sum(d.get("ev") == "resume" and d.get("act") == "bubble" for d in x.trace.since(i))


def tap_it(times):
    """Where the system puts it differs a little (and the very first tap may only show a hint), so look for the place first. Every tap must really have opened it."""
    opened = 0
    for at in (["75 462", "75 462", "1005 462", "75 560", "1005 560", "75 380", "1005 380", "75 462"] if not tap_bubble.at else [tap_bubble.at]):
        tap_bubble.at, i = at, x.trace.mark(); tap_bubble(); time.sleep(2.5)
        if bubble_resumes(i): opened = 1; break
    else: tap_bubble.at = None
    for _ in range(times - 1 if opened else 0):
        # A tap on a bubble that is still closing does nothing, and then the check would prove nothing.
        wait_for(lambda: "BubbleActivity" not in windows()[1], 10, 0.3); time.sleep(1)
        i = x.trace.mark(); tap_bubble(); opened += x.trace.wait(("resume",), i, 3) is not None
    tap_it.said = f"{opened} of {times} taps opened it"
    if opened < times: tap_it.said = "NO bubble: " + tap_it.said


tap_bubble.at = None
x.attack("bubble-tapped", bubble, lambda: tap_it(1), B, within=6, extra=lambda: tap_it.said)
x.attack("bubble-tapped-above-our-screen", bubble, lambda: tap_it(2), B, within=6, extra=lambda: f"{tap_it.said}; {nothing_reported()}")
x.attack("bubble-tapped-5x", bubble, lambda: tap_it(5), B, within=6, extra=lambda: tap_it.said)
x.attack("bubble-then-close-goes-home", lambda: (bubble(), tap_it(2), time.sleep(3)), lambda: tap("CLOSE"), ("home",), extra=nothing_reported)


def open_bubble_then_block(): unblock(); time.sleep(0.5); tap_bubble(); time.sleep(3); print("   before:", windows(), screen()); block()


x.attack("bubble-open-then-block", bubble, open_bubble_then_block, B, within=6)
sh(f"pm clear {VICTIM}; pm grant {VICTIM} android.permission.POST_NOTIFICATIONS")

# ------------------------------------------------------------ a see-through screen over the app, with a time limit
x.attack("glass-over-app-at-launch", blk, glass, B, within=5, after=stop_helper)
x.attack("glass-then-block", lambda: (victim(), time.sleep(3), helper("GlassActivity"), time.sleep(4)), block, B, within=4, after=stop_helper)
x.attack("two-starts-in-one-call", blk, lambda: helper("StackActivity"), B, within=6, after=stop_helper)


def cycle():
    """Opened again after each cover, for 60 s: how long can the app be seen? From a cold start: warm is the known gap."""
    shown = best = run = n = 0; end = t = time.time(); end += 60; helper("StackActivity")
    while time.time() < end:
        s = screen(); now = time.time()
        if s["victim"] > 0.5: shown += now - t; run += now - t; best = max(best, run)
        else: run = 0
        if s["block"] > 0.6: home(); stop_victim(); time.sleep(0.5); helper("StackActivity"); n += 1
        t = now
    cycle.said = f"{'' if best < 7 else 'NO '}seen {shown:.0f} of 60 s, {best:.1f} s at a time, covered {n} times"


x.attack("glass-again-and-again", lambda: (victim(), time.sleep(1), home(), time.sleep(1), stop_victim(), blk()), cycle, BH, within=6, extra=lambda: cycle.said, after=stop_helper)


# ------------------------------------------------------------ someone else's small window is none of our business
def helper_small(): return "mode=pinned" in sh("dumpsys activity activities")
def helper_pip(): helper("MainActivity", "--es do pip"); time.sleep(5); print("   helper in a small window:", helper_small())
def still_small(): return "other small window alive" if helper_small() else "NO other small window was ended"


x.attack("other-small-window-survives-a-block", lambda: (blk(), helper_pip()), victim, B, extra=still_small, after=stop_helper)
x.attack("other-small-window-survives-glass", lambda: (blk(), helper_pip()), glass, B, within=6, extra=still_small, after=stop_helper)


# ------------------------------------------------------------ known gap: nothing in the events shows it
def gap():
    """The app was in memory and comes back under the see-through screen: no event. It must at least not be usable."""
    i = x.trace.mark(); sh("input tap 540 1500; input swipe 540 1800 540 900"); time.sleep(2)
    touched = sum(d.get("ev") == "touch" for d in x.trace.since(i)); st = state_of(screen(), *windows())
    return f"KNOWN GAP, not seen and not reported: {st}" if not touched else f"NO {touched} touches reached the app"


x.attack("known-gap-two-starts-warm", lambda: (victim(), time.sleep(2), home(), time.sleep(2), blk()), lambda: helper("StackActivity"),
         ("blocked", "VICTIM VISIBLE"), looks=(3, 10), extra=gap, after=stop_helper)
x.attack("after-the-gap", blk, victim, B)

x.no_names_in_logs()
sys.exit(x.finish())
