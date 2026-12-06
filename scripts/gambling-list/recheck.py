"""Per-release re-check of apps/ios/App/Resources/gambling-domains.json (WB-3). Stdlib only; run with python3 -I.

Checks, and exits 1 on any failure:
  1. every domain still resolves (DNS over HTTPS at Cloudflare, so the NUC's AdGuard blocklists and Swiss ISP
     blocking cannot hide a live site);
  2. every `licensedCH` domain is still on the ESBK page of licensed online casinos;
  3. with --work <dir from build-candidates.sh>: every `esbk` / `gespa` domain is still on that list.
`lotteryCH` and `manual` entries are only resolved: confirm them by hand on the operator's own site (README.md).
"""

import argparse
import csv
import json
import sys
import urllib.parse
import urllib.request

LICENSED_PAGE = "https://www.esbk.admin.ch/de/online-spielbanken"
DOH = "https://cloudflare-dns.com/dns-query?"
USER_AGENT = "ungoon-gambling-list-recheck"


def fetch(url, accept=None):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, **({"Accept": accept} if accept else {})})
    with urllib.request.urlopen(request, timeout=20) as response:
        return response.read().decode("utf-8", errors="replace")


def resolves(domain):
    for record in ("A", "AAAA"):
        answer = json.loads(fetch(DOH + urllib.parse.urlencode({"name": domain, "type": record}), "application/dns-json"))
        if answer.get("Status") == 0 and answer.get("Answer"):
            return True
    return False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("json", help="apps/ios/App/Resources/gambling-domains.json")
    parser.add_argument("--work", help="output dir of build-candidates.sh (enables check 3)")
    args = parser.parse_args()

    with open(args.json, encoding="utf-8") as handle:
        resource = json.load(handle)
    entries = resource["entries"]
    failures = []

    licensed_page = fetch(LICENSED_PAGE).lower()
    listed = None
    if args.work:
        with open(f"{args.work}/candidates.csv", encoding="utf-8") as handle:
            listed = {row["domain"]: row["source"].split("+") for row in csv.DictReader(handle)}

    for entry in entries:
        domain, source = entry["domain"], entry["source"]
        notes = []
        try:
            if not resolves(domain):
                notes.append("does not resolve")
        except OSError as error:
            notes.append(f"DNS check failed: {error}")
        if source == "licensedCH" and domain.lower() not in licensed_page:
            notes.append("no longer on the ESBK licensed-casino page")
        if listed is not None and source in ("esbk", "gespa") and source not in listed.get(domain, []):
            notes.append(f"no longer on the {source} list")
        status = "OK " if not notes else "FAIL"
        print(f"{status} {entry['priority']:>3} {source:<10} {domain} {'; '.join(notes)}")
        if notes:
            failures.append(domain)

    print(f"\n{len(entries)} entries, {len(failures)} failing (list version {resource['version']}, "
          f"checked {resource['checked']})")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
