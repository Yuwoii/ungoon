"""What watching costs, over 2 min each: processor time of our process, and of system_server, which answers our
binder calls (usage events, permissions, display state). system_server is also measured with the service off, so the
difference is our share there. Display on with the home screen in front, display on with an app in front that is not
blocked and keeps changing screens (more usage events), and display off."""
import sys
from device import *

install(); settle()
x = Suite("cost", sys.argv[1:])


def cpu_ms(pkg):
    f = sh(f"cat /proc/$(pidof {pkg})/stat").rsplit(")", 1)[1].split()
    return (int(f[11]) + int(f[12])) * 10   # clock ticks of 10 ms


def shares(busy=False):
    """Percent of one core over 120 s: (ours, system_server). [busy]: the victim app comes to the front every 2 s."""
    time.sleep(15)
    ours = cpu_ms(HOST) if service_up() else None
    system, t = cpu_ms("system_server"), time.time()
    end = t + 120
    while time.time() < end:
        if busy: victim(); time.sleep(1); home(); time.sleep(1)
        else: time.sleep(min(5, end - time.time()))
    took = time.time() - t
    s = (cpu_ms("system_server") - system) / took / 10
    o = (cpu_ms(HOST) - ours) / took / 10 if ours is not None else None
    return o, s


def measure(name, limit, busy=False, base=None):
    o, s = shares(busy)
    x.note(name, o < limit, f"{o:.2f} % of one core")
    extra = f", {s - base:+.2f} against the service off" if base is not None else ""
    x.note(f"{name}-system_server", True, f"{s:.2f} % of one core{extra}")
    return s


home()
_, base = shares()
x.note("system_server-service-off", True, f"{base:.2f} % of one core")
_, busy_base = shares(busy=True)
x.note("system_server-service-off-busy-app", True, f"{busy_base:.2f} % of one core")
block(); home()
measure("display-on", 8, base=base)
unblock(); home()
measure("display-on-busy-app", 8, busy=True, base=busy_base)
block(); home()
sh("svc power stayon false; input keyevent SLEEP")
measure("display-off", 0.5)
x.note("memory", True, re.search(r"TOTAL PSS:\s+\d+", sh(f"dumpsys meminfo {HOST}"))[0] + " kB")
wake()
sys.exit(x.finish())
