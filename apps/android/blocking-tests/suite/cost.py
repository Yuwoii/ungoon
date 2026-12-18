"""What watching costs: processor time of our process over 2 min, display on (home screen, 500 ms rounds) and off."""
import sys
from device import *

install(); settle()
x = Suite("cost", sys.argv[1:])


def cpu_ms():
    f = sh(f"cat /proc/$(pidof {HOST})/stat").rsplit(")", 1)[1].split()
    return (int(f[11]) + int(f[12])) * 10   # clock ticks of 10 ms


def measure(name, limit):
    time.sleep(15); a, t = cpu_ms(), time.time(); time.sleep(120)
    share = (cpu_ms() - a) / (time.time() - t) / 10
    x.note(name, share < limit, f"{share:.2f} % of one core")


block(); home()
measure("display-on", 8)
sh("svc power stayon false; input keyevent SLEEP")
measure("display-off", 0.5)
x.note("memory", True, re.search(r"TOTAL PSS:\s+\d+", sh(f"dumpsys meminfo {HOST}"))[0] + " kB")
wake()
sys.exit(x.finish())
