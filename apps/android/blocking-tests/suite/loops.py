"""60 launches cold and 60 warm: never missed, and how long it takes.

The delay runs from the app's "resumed" event to our first committed frame. It is the longest the app can have been
seen; the victim's own frame times are no use here, its first frame is reported too late."""
import random, statistics as st, sys
from device import *

install(); settle()
x = Suite("loops", sys.argv[1:])


def launch_loop(kind, n):
    if not x.wants(kind): return
    unblock(); victim(); time.sleep(2); block(); time.sleep(2)
    i0, rows = x.trace.mark(), []
    for k in range(n):
        home()
        if kind == "cold": stop_victim()
        time.sleep(random.uniform(0.9, 1.4))
        i = x.trace.mark(); victim()
        drawn = x.trace.wait(("overlay_drawn", "activity_drawn"), i, 8)
        time.sleep(0.5)
        s = screen(); ev = x.trace.since(i)
        front = next((int(d["at"]) for d in ev if d.get("ev") == "front" and int(d["at"]) > 0), None)
        act = next((d["t"] for d in ev if d.get("ev") == "activity_drawn"), None)
        cov = next((d["t"] for d in ev if d.get("ev") == "overlay_drawn"), None)
        rows.append(dict(ok=s["victim"] < 0.004 and s["block"] > 0.6, delay=drawn and front and drawn["t"] - front,
                         act=act and front and act - front, cov=cov and front and cov - front, screen=s))
        if not rows[-1]["ok"]: print("   MISS", k, rows[-1])
    looks = []
    for at in (3, 10):
        time.sleep(at - (looks and 3 or 0.5)); s = screen(f"loops-api{API}-{kind}-{at}s"); f, w = windows(); looks.append(state_of(s, f, w))
    missed = sum(not r["ok"] for r in rows)
    q = lambda key, p: (lambda v: v[min(len(v) - 1, round(p * (len(v) - 1)))] if v else None)(sorted(r[key] for r in rows if r[key] is not None))
    x.note(f"{kind}-{n}-launches", not missed and looks == ["blocked"] * 2,
           f"missed {missed}/{n}; block drawn after the app came to the front: median {q('delay', .5)} p95 {q('delay', .95)} max {q('delay', 1)} ms"
           f" (overlay median {q('cov', .5)}, activity median {q('act', .5)}); 3 s and 10 s after the last: {looks}", i0, rows=rows)


launch_loop("cold", 60)
launch_loop("warm", 60)
x.no_names_in_logs()
sys.exit(x.finish())
