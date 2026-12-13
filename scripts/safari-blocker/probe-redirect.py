#!/usr/bin/env python3
"""Opt-in helper: where does ONE listed gambling site forward to? Never run by the pipeline. Stdlib + curl.

  python3 -I scripts/safari-blocker/probe-redirect.py DOMAIN

Spike finding (note 09 §9.1): a block on the first address does not cover the address a site forwards to. This sends
one HEAD request (at most 5 forwards) to a single domain that is already in the shipped gambling.txt and prints the
final host. If that host is not covered by the list, a person checks it and adds a row to redirect-targets.tsv.

Rules: one domain per call, gambling list only (never the porn list), no loops over the list. It runs on the
developer's machine, not on a user's phone, and nothing it prints goes to a backend or a log file.
"""

import os
import subprocess
import sys
from urllib.parse import urlsplit

HERE = os.path.dirname(os.path.abspath(__file__))
SHIPPED = os.path.join(os.path.dirname(os.path.dirname(HERE)), "apps", "ios", "App", "Resources", "blocker", "gambling.txt")


def covered(host, keys):
    labels = host.split(".")
    return any(".".join(labels[index:]) in keys for index in range(len(labels)))


def main():
    if len(sys.argv) != 2 or sys.argv[1].startswith("-"):
        sys.exit(__doc__)
    domain = sys.argv[1].strip().lower()
    with open(SHIPPED, encoding="ascii") as handle:
        keys = set(handle.read().split())
    if not covered(domain, keys):
        sys.exit("%s is not in the shipped gambling.txt: this tool only probes listed gambling sites" % domain)
    result = subprocess.run(
        ["curl", "-sS", "-I", "-L", "--max-redirs", "5", "--max-time", "20", "--proto", "=http,https",
         "-o", os.devnull, "-w", "%{url_effective}", "https://" + domain + "/"],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False,
    )
    if result.returncode != 0:
        sys.exit("no answer from %s (%s)" % (domain, result.stderr.decode("utf-8", "replace").strip()))
    final = (urlsplit(result.stdout.decode("ascii", "replace")).hostname or "").lower()
    final = final[4:] if final.startswith("www.") else final
    if not final:
        sys.exit("could not read the final address")
    if covered(final, keys):
        print("%s ends at %s: already covered by the list, nothing to add" % (domain, final))
    else:
        print("%s ends at %s: NOT on the list. Check it by hand, then add to redirect-targets.tsv:" % (domain, final))
        print("gambling\t%s\t%s\t<who checked, date>" % (domain, final))


if __name__ == "__main__":
    main()
