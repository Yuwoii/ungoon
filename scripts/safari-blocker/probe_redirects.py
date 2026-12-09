#!/usr/bin/env python3
"""Find forward targets for redirects.txt (note 09 §9.1). Stdlib only; run with python3 -I. Review aid, never input.

    python3 -I scripts/safari-blocker/probe_redirects.py DOMAINS.txt OUT.tsv [--max 100]

For each domain (one per line) it requests https://<domain>/ and follows up to 5 redirects (Location header,
also http->https) WITHOUT loading page content beyond the headers. Writes `from <TAB> final host <TAB> status` for
every domain whose final host is a different site (ignoring a leading 'www.'). A person checks each candidate and
copies the real ones into redirects.txt with a reason and date. Run it only on lists you are allowed to contact
(e.g. the curated Swiss gambling sites); it opens a connection to every listed site from this machine.
"""
import argparse
import http.client
import ssl
import sys
import urllib.parse

UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"


def site(host):
    host = (host or "").lower().rstrip(".")
    return host[4:] if host.startswith("www.") else host


def follow(domain, hops=5, timeout=10):
    url = f"https://{domain}/"
    for _ in range(hops):
        parts = urllib.parse.urlsplit(url)
        conn_cls = http.client.HTTPSConnection if parts.scheme == "https" else http.client.HTTPConnection
        kwargs = {"timeout": timeout}
        if parts.scheme == "https":
            kwargs["context"] = ssl.create_default_context()
        conn = conn_cls(parts.hostname, parts.port, **kwargs)
        try:
            conn.request("GET", (parts.path or "/") + (f"?{parts.query}" if parts.query else ""),
                         headers={"User-Agent": UA, "Accept-Language": "de-CH,de;q=0.9,en;q=0.8"})
            response = conn.getresponse()
            location, status = response.getheader("Location"), response.status
        finally:
            conn.close()
        if status in (301, 302, 303, 307, 308) and location:
            url = urllib.parse.urljoin(url, location)
            continue
        return parts.hostname, status
    return urllib.parse.urlsplit(url).hostname, "too many redirects"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("domains")
    parser.add_argument("out")
    parser.add_argument("--max", type=int, default=100, help="refuse longer inputs (be polite)")
    args = parser.parse_args()
    domains = [line.strip() for line in open(args.domains, encoding="utf-8") if line.strip() and not line.startswith("#")]
    if len(domains) > args.max:
        sys.exit(f"{len(domains)} domains > --max {args.max}")
    rows = []
    for domain in domains:
        try:
            host, status = follow(domain)
        except (OSError, http.client.HTTPException, ValueError) as error:
            print(f"{domain}: {type(error).__name__}", file=sys.stderr)
            continue
        if site(host) != site(domain):
            rows.append(f"{domain}\t{host}\t{status}")
    with open(args.out, "w", encoding="utf-8") as f:
        f.write("".join(r + "\n" for r in sorted(rows)))
    print(f"{len(rows)} forward candidates of {len(domains)} domains -> {args.out}")


if __name__ == "__main__":
    main()
