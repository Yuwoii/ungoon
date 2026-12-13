#!/usr/bin/env python3
"""List pipeline for the Safari content blocker (Step 7, note 09 §5.1). Stdlib only; run with `python3 -I`.

  python3 -I scripts/safari-blocker/pipeline.py fetch [WORKDIR]
  python3 -I scripts/safari-blocker/pipeline.py build [WORKDIR] --version N [--date YYYY-MM-DD] [--install]

fetch  (network)  downloads and verifies every source into WORKDIR (outside the repo, see default_work()).
build  (no network, deterministic)  turns WORKDIR + the reviewed files next to this script into
       WORKDIR/out/{porn.txt,gambling.txt,manifest.json} and WORKDIR/review.md. `--install` also copies the three
       files into apps/ios/App/Resources/blocker/, and only when every guard passed.

Every guard exits non-zero and writes nothing into the app bundle. Tools: curl, openssl, pdftotext (poppler).
Runs on macOS system Python 3.9 and on Linux. See README.md.
"""

import argparse
import base64
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BUNDLE = os.path.join(ROOT, "apps", "ios", "App", "Resources", "blocker")
CURATED = os.path.join(ROOT, "apps", "ios", "App", "Resources", "gambling-domains.json")
HELPLINES = os.path.join(ROOT, "apps", "ios", "App", "Resources", "helplines.json")
LISTS = ("gambling", "porn")

# Hard count limits per list (the lists had 5,0xx and 4x,xxx keys on 2026-12-09). Far outside = a parser or source broke.
COUNT_LIMITS = {"gambling": (3500, 8000), "porn": (30000, 60000)}
# Largest accepted churn against the shipped list, (added + removed) / shipped (note 08 §5 step 7).
DIFF_LIMITS = {"gambling": 0.15, "porn": 0.10}
# Raw-source sanity (both official lists had thousands / about a thousand rows on 2026-12-05).
ESBK_MIN_ROWS = 1000
GESPA_MIN_ROWS = 300
PORN_MIN_ROWS = 40000
PORN_MAX_UNPARSED = 20  # lines of the hosts file that are neither a comment nor "0.0.0.0 host"

LABEL = re.compile(r"^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$")
TLD = re.compile(r"^([a-z]{2,63}|xn--[a-z0-9-]{1,59})$")
# One ESBK row in `pdftotext -layout`: "  domain.tld      24.11.2026" (same as scripts/gambling-list/candidates.py).
ESBK_ROW = re.compile(r"^\s*(\S+\.\S+)\s+(\d{2})\.(\d{2})\.(\d{4})\s*$")
ESBK_DOMAINISH = re.compile(r"^\s*[A-Za-z0-9][A-Za-z0-9.-]*\.[A-Za-z]{2,}\s*$")
# IDNA 2003 (Python's codec) and IDNA 2008 / UTS 46 (Safari) disagree on these four characters. Never guess: hold.
IDNA_DEVIATIONS = set("ßς‌‍")


class GuardError(Exception):
    """A guard held the list. The message says what to review."""


def log(message):
    print(message, flush=True)


def sha256_file(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def read_json(path):
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def write_bytes_atomic(path, data):
    tmp = path + ".tmp"
    with open(tmp, "wb") as handle:
        handle.write(data)
    os.replace(tmp, path)


def default_work():
    """NUC root-disk rule: /mnt/data/ungoon/…; on a host without /mnt/data (the Mac) the user cache folder."""
    date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d")
    if os.path.isdir("/mnt/data"):
        return os.path.join("/mnt/data/ungoon/safari-blocker", date)
    return os.path.join(os.path.expanduser("~"), "Library", "Caches", "ungoon", "safari-blocker", date)


def checked_work(path):
    work = os.path.realpath(path or default_work())
    root = os.path.realpath(ROOT)
    if work == root or work.startswith(root + os.sep):
        sys.exit("refusing a work dir inside the repo (raw downloads never go into git): " + work)
    return work


def need_tools(*tools):
    missing = [tool for tool in tools if shutil.which(tool) is None]
    if missing:
        sys.exit("missing tool(s): " + ", ".join(missing) + " (macOS: brew install poppler for pdftotext)")


# ---------------------------------------------------------------- fetch (network)


def curl(url, dest=None):
    cmd = ["curl", "-fsSL", "--proto", "=https", "--max-time", "180", "--retry", "2", url]
    if dest:
        cmd[1:1] = ["-o", dest]
    result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if result.returncode != 0:
        raise RuntimeError("download failed: %s (%s)" % (url, result.stderr.decode("utf-8", "replace").strip()))
    return result.stdout


def gespa_verify(folder, pinned_key_sha256):
    """Key pin, then RSA/SHA-256 signature, before a line of the list is read. Raises GuardError."""
    pub = os.path.join(folder, "blocklist.gespa.ch.pub")
    txt = os.path.join(folder, "gespa_blocklist.txt")
    sign = os.path.join(folder, "gespa_blocklist.txt.sign")
    der = subprocess.run(
        ["openssl", "pkey", "-pubin", "-in", pub, "-outform", "DER"],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False,
    )
    if der.returncode != 0:
        raise GuardError("Gespa public key does not parse")
    key_sha = hashlib.sha256(der.stdout).hexdigest()
    if key_sha != pinned_key_sha256:
        raise GuardError("Gespa public key changed (%s). Check it with Gespa before re-pinning sources.json." % key_sha)
    sig = os.path.join(folder, "gespa_blocklist.sig")
    try:
        with open(sign, "rb") as handle:
            raw_sig = base64.b64decode(handle.read(), validate=False)
    except ValueError:
        raise GuardError("Gespa signature file is not base64")
    with open(sig, "wb") as handle:
        handle.write(raw_sig)
    check = subprocess.run(
        ["openssl", "dgst", "-sha256", "-verify", pub, "-signature", sig, txt],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False,
    )
    if check.returncode != 0:
        raise GuardError("Gespa signature does NOT verify (RSA/SHA-256). The list is not used.")


def gespa_serial(path):
    with open(path, encoding="utf-8", errors="replace") as handle:
        for line in handle:
            if line.lower().startswith("#serial"):
                return line.strip().lstrip("#").strip()
    return ""


def fetch_gespa(work, pins):
    folder = os.path.join(work, "gespa")
    incoming = os.path.join(work, "incoming-gespa")
    os.makedirs(incoming, exist_ok=True)
    names = ("gespa_blocklist.txt", "gespa_blocklist.txt.sign", "blocklist.gespa.ch.pub")
    try:
        for name in names:
            curl(pins["base"] + "/" + name, os.path.join(incoming, name))
        gespa_verify(incoming, pins["key_der_sha256"])
        read_gespa(os.path.join(incoming, "gespa_blocklist.txt"))  # row sanity
        shutil.rmtree(folder, ignore_errors=True)
        os.replace(incoming, folder)
    finally:
        shutil.rmtree(incoming, ignore_errors=True)  # an unverified download never stays in the work dir
    txt = os.path.join(folder, "gespa_blocklist.txt")
    return {"url": pins["base"] + "/gespa_blocklist.txt", "file": "gespa/gespa_blocklist.txt",
            "sha256": sha256_file(txt), "serial": gespa_serial(txt), "signature": "verified"}


def fetch_esbk(work, pins):
    page = curl(pins["page"]).decode("utf-8", "replace")
    links = set(re.findall(pins["pdf_regex"], page))
    if not links:
        raise RuntimeError("no ESBK PDF link found on %s (page layout changed?)" % pins["page"])
    url = max(links, key=lambda link: link.rsplit("/", 1)[-1])  # sperrliste-YYYY-MM-DD-dfi.pdf sorts by date
    folder = os.path.join(work, "esbk")
    os.makedirs(folder, exist_ok=True)
    pdf, txt = os.path.join(folder, "esbk.pdf.part"), os.path.join(folder, "esbk.txt.part")
    curl(url, pdf)
    converted = subprocess.run(["pdftotext", "-layout", pdf, txt], stderr=subprocess.PIPE, check=False)
    if converted.returncode != 0:
        raise RuntimeError("pdftotext failed: " + converted.stderr.decode("utf-8", "replace").strip())
    rows = read_esbk(txt, url)  # date-column sanity; raises GuardError
    os.replace(pdf, os.path.join(folder, "esbk.pdf"))
    os.replace(txt, os.path.join(folder, "esbk.txt"))
    return {"url": url, "file": "esbk/esbk.txt", "sha256": sha256_file(os.path.join(folder, "esbk.txt")),
            "pdf_sha256": sha256_file(os.path.join(folder, "esbk.pdf")), "rows": len(rows),
            "newest_row": max(rows.values())}


def fetch_pinned(work, name, url, filename, pinned_sha256):
    folder = os.path.join(work, name)
    os.makedirs(folder, exist_ok=True)
    part = os.path.join(folder, filename + ".part")
    curl(url, part)
    got = sha256_file(part)
    if got != pinned_sha256:
        os.remove(part)
        raise GuardError("%s: sha256 %s does not match the pin %s in sources.json (%s)" % (name, got, pinned_sha256, url))
    os.replace(part, os.path.join(folder, filename))
    return {"url": url, "file": name + "/" + filename, "sha256": got}


def github_raw(pin):
    return "https://raw.githubusercontent.com/%s/%s/%s" % (pin["repo"], pin["commit"], pin["path"])


def cmd_fetch(args):
    need_tools("curl", "openssl", "pdftotext")
    work = checked_work(args.work)
    os.makedirs(work, exist_ok=True)
    pins = read_json(os.path.join(HERE, "sources.json"))
    jobs = {
        "gespa": lambda: fetch_gespa(work, pins["gespa"]),
        "esbk": lambda: fetch_esbk(work, pins["esbk"]),
        "porn": lambda: fetch_pinned(work, "porn", github_raw(pins["porn"]), "hosts", pins["porn"]["sha256"]),
        "psl": lambda: fetch_pinned(work, "psl", github_raw(pins["psl"]), "public_suffix_list.dat", pins["psl"]["sha256"]),
        "tranco": lambda: fetch_pinned(
            work, "tranco", "https://tranco-list.eu/download/%s/%d" % (pins["tranco"]["id"], pins["tranco"]["top"]),
            "top.csv", pins["tranco"]["sha256"]),
    }
    record = {"date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d"), "sources": {}}
    failed = []
    for name in sorted(jobs):
        try:
            entry = jobs[name]()
            entry["ok"] = True
            log("ok     %-7s %s  sha256 %s" % (name, entry["url"], entry["sha256"]))
        except (GuardError, RuntimeError, OSError) as error:
            entry = {"ok": False, "error": str(error)}
            failed.append(name)
            log("FAILED %-7s %s" % (name, error))
        record["sources"][name] = entry
    write_bytes_atomic(os.path.join(work, "fetch.json"),
                       (json.dumps(record, indent=2, sort_keys=True) + "\n").encode("utf-8"))
    log("work dir: " + work)
    if failed:
        sys.exit("fetch: FAILED for %s. Lists that need them are not built; the shipped lists stay as they are."
                 % ", ".join(failed))


# ---------------------------------------------------------------- parsing and normalising (pure)


class PublicSuffixList:
    def __init__(self, path):
        self.rules, self.wildcards, self.exceptions, self.tlds = set(), set(), set(), set()
        icann = False
        with open(path, encoding="utf-8") as handle:
            for line in handle:
                line = line.strip()
                if "===BEGIN ICANN DOMAINS===" in line:
                    icann = True
                elif "===END ICANN DOMAINS===" in line:
                    icann = False
                if not line or line.startswith("//"):
                    continue
                rule = line.split()[0].lower()
                target = self.rules
                if rule.startswith("!"):
                    rule, target = rule[1:], self.exceptions
                elif rule.startswith("*."):
                    rule, target = rule[2:], self.wildcards
                rule = rule.encode("idna").decode("ascii")  # a rule that does not encode stops the build
                target.add(rule)
                if icann:
                    self.tlds.add(rule.rsplit(".", 1)[-1])
        if len(self.rules) < 5000 or "com" not in self.rules or "co.uk" not in self.rules or "ch" not in self.tlds:
            raise GuardError("Public Suffix List looks wrong (%d rules)" % len(self.rules))

    def suffix_labels(self, labels):
        """Number of labels of the public suffix of the host `labels`."""
        best = 1
        for index in range(len(labels)):
            candidate = ".".join(labels[index:])
            if candidate in self.exceptions:
                return len(labels) - index - 1
            if candidate in self.rules or ".".join(labels[index + 1:]) in self.wildcards:
                best = max(best, len(labels) - index)
        return best

    def is_public_suffix(self, host):
        labels = host.split(".")
        return self.suffix_labels(labels) >= len(labels)


def normalise(raw, psl):
    """One raw host -> (key, None) or (None, reason). Lowercase ASCII (Punycode), no `www.`, never a public suffix."""
    host = raw.strip().lower().rstrip(".")
    if not host or any(ch in host for ch in "/:*@ \t_"):
        return None, "invalid"
    if not host.isascii():
        if any(ch in IDNA_DEVIATIONS for ch in host):
            return None, "idna-ambiguous"
        try:
            host = host.encode("idna").decode("ascii")
        except UnicodeError:
            return None, "invalid"
    labels = host.split(".")
    if len(labels) < 2 or len(host) > 253 or not all(LABEL.match(label) for label in labels) or not TLD.match(labels[-1]):
        return None, "invalid"
    if labels[-1] not in psl.tlds:
        return None, "unknown-tld"
    if labels[0] == "www" and len(labels) > 2 and not psl.is_public_suffix(".".join(labels[1:])):
        labels = labels[1:]
        host = ".".join(labels)
    if psl.is_public_suffix(host):
        return None, "public-suffix"
    return host, None


def ancestors(host):
    """Strict parents of a host, nearest first: a.b.c.com -> b.c.com, c.com, com."""
    labels = host.split(".")
    return [".".join(labels[index:]) for index in range(1, len(labels))]


def read_esbk(path, url=""):
    """ESBK PDF text -> {raw domain: 'YYYY-MM-DD'}. Date column required on every row (note 08 §5 step 1)."""
    rows, undated = {}, []
    with open(path, encoding="utf-8", errors="replace") as handle:
        for line in handle:
            match = ESBK_ROW.match(line)
            if match:
                domain, day, month, year = match.groups()
                try:
                    datetime.date(int(year), int(month), int(day))
                except ValueError:
                    raise GuardError("ESBK: impossible date in row %r" % line.strip())
                rows[domain.lower()] = "%s-%s-%s" % (year, month, day)
            elif ESBK_DOMAINISH.match(line):
                undated.append(line.strip())
    if undated:
        raise GuardError("ESBK: %d row(s) without a date column, e.g. %s (PDF layout changed?)" % (len(undated), undated[:5]))
    if len(rows) < ESBK_MIN_ROWS:
        raise GuardError("ESBK: only %d rows parsed (expected thousands): check the parser" % len(rows))
    newest = max(rows.values())
    stamp = re.search(r"sperrliste-(\d{4}-\d{2}-\d{2})-", url)
    if stamp and newest != stamp.group(1):
        raise GuardError("ESBK: newest row date %s is not the PDF date %s" % (newest, stamp.group(1)))
    return rows


def read_gespa(path):
    found = set()
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            line = line.strip()
            if line and not line.startswith("#"):
                found.add(line.lower())
    if len(found) < GESPA_MIN_ROWS:
        raise GuardError("Gespa: only %d rows (expected about a thousand): check the parser" % len(found))
    return found


def read_porn_hosts(path):
    hosts, unparsed = set(), []
    with open(path, encoding="utf-8", errors="replace") as handle:
        for line in handle:
            line = line.split("#", 1)[0].strip()
            if not line:
                continue
            fields = line.split()
            if len(fields) >= 2 and fields[0] in ("0.0.0.0", "127.0.0.1"):
                hosts.add(fields[1].lower())
            else:
                unparsed.append(line)
    if len(unparsed) > PORN_MAX_UNPARSED:
        raise GuardError("porn list: %d lines are not '0.0.0.0 host' (format changed?), e.g. %s" % (len(unparsed), unparsed[:5]))
    if len(hosts) < PORN_MIN_ROWS:
        raise GuardError("porn list: only %d hosts parsed: check the source" % len(hosts))
    return hosts


def read_curated_swiss():
    """licensedCH + lotteryCH entries of the curated list: legal Swiss sites, blocked too (note 09 §5.1 step 4)."""
    data = read_json(CURATED)
    swiss = sorted(e["domain"].lower() for e in data["entries"] if e["source"] in ("licensedCH", "lotteryCH"))
    if len(swiss) < 10:
        raise GuardError("gambling-domains.json has only %d licensedCH/lotteryCH entries" % len(swiss))
    others = sorted(e["domain"].lower() for e in data["entries"] if e["source"] not in ("licensedCH", "lotteryCH"))
    return swiss, others, [s for s in data.get("sources", []) if isinstance(s, str)]


def read_tsv(name, columns):
    """Reviewed hand file next to this script: tab-separated, `#` comments, every column required."""
    rows = []
    path = os.path.join(HERE, name)
    with open(path, encoding="utf-8") as handle:
        for number, line in enumerate(handle, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.startswith("#"):
                continue
            fields = [field.strip() for field in line.split("\t")]
            if len(fields) != columns or not all(fields):
                raise GuardError("%s line %d: need %d tab-separated, non-empty columns (a reason is required)" % (name, number, columns))
            rows.append(fields)
    return rows


def is_allowed(key, allow):
    """True when allowlist.tsv removes `key`: its own row, or a parent's row with scope `site`."""
    return key in allow or any(allow.get(parent) == "site" for parent in ancestors(key))


def read_never_block():
    """Hand list (one domain per line, `#` comments) plus every site named in helplines.json."""
    found = {}
    with open(os.path.join(HERE, "never-block.txt"), encoding="utf-8") as handle:
        for line in handle:
            line = line.split("#", 1)[0].strip().lower()
            if line:
                found[line] = "never-block.txt"
    with open(HELPLINES, encoding="utf-8") as handle:
        for host in re.findall(r"https?://([A-Za-z0-9.-]+)", handle.read()):
            host = host.lower()
            host = host[4:] if host.startswith("www.") else host
            found.setdefault(host, "helplines.json")
    if len(found) < 50:
        raise GuardError("never-block.txt is nearly empty (%d domains)" % len(found))
    return found


def read_tranco(path, top):
    ranks = {}
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            rank, _, domain = line.strip().partition(",")
            if rank.isdigit() and domain and int(rank) <= top:
                ranks.setdefault(domain.lower(), int(rank))
    if len(ranks) < top * 0.95 or "google.com" not in ranks:
        raise GuardError("Tranco list looks wrong (%d rows, expected %d)" % (len(ranks), top))
    return ranks


def read_shipped(name):
    path = os.path.join(BUNDLE, name + ".txt")
    if not os.path.isfile(path):
        return None
    with open(path, encoding="ascii") as handle:
        return set(handle.read().split())


# ---------------------------------------------------------------- build (pure, deterministic)


class Context:
    def __init__(self, work, fetch, pins):
        self.work, self.fetch, self.pins = work, fetch, pins

    def source(self, name, pinned_sha256=None):
        """Path of a fetched file after re-checking its sha256 against fetch.json (and the pin)."""
        entry = self.fetch["sources"].get(name) or {"ok": False, "error": "not fetched"}
        if not entry.get("ok"):
            raise GuardError("source '%s' was not fetched or not verified: %s" % (name, entry.get("error", "?")))
        path = os.path.join(self.work, entry["file"])
        got = sha256_file(path)
        if got != entry["sha256"]:
            raise GuardError("source '%s': %s changed since fetch (sha256 %s, fetch.json has %s)" % (name, entry["file"], got, entry["sha256"]))
        if pinned_sha256 and got != pinned_sha256:
            raise GuardError("source '%s': %s does not match the pin in sources.json (sha256 %s)" % (name, entry["file"], got))
        return path


def build_list(name, raw_by_source, required, ctx_data, card):
    """Raw hosts -> final sorted keys for one list. Raises GuardError listing every held key."""
    psl, tranco, never, allow, confirmed, redirects, approved_diff = ctx_data
    problems = []
    dropped = {"invalid": [], "idna-ambiguous": [], "unknown-tld": [], "public-suffix": []}
    keys = {}
    for source in sorted(raw_by_source):
        for raw in sorted(raw_by_source[source]):
            key, reason = normalise(raw, psl)
            if key is None:
                dropped[reason].append(raw)
            else:
                keys.setdefault(key, source)
    card.append("## %s\n" % name)
    card.append("| Step | Count |\n|---|---|")
    for source in sorted(raw_by_source):
        card.append("| raw rows from %s | %d |" % (source, len(raw_by_source[source])))
    card.append("| distinct keys after normalising (lowercase, Punycode, `www.` stripped) | %d |" % len(keys))
    for reason in sorted(dropped):
        card.append("| dropped: %s | %d |" % (reason, len(dropped[reason])))

    # Allowlist: reviewed false positives and held keys. Scope `site` = the key and everything under it, `exact` = the key only.
    allowed = sorted(key for key in keys if is_allowed(key, allow))
    for key in allowed:
        del keys[key]
    card.append("| removed by allowlist.tsv (rows and, for scope `site`, their subdomains) | %d |" % len(allowed))

    # Known forward targets (note 09 §9.1): added only while the source is still blocked by this list.
    added_targets, stale_targets = [], []
    for list_name, source, target, _reason in redirects:
        if list_name != name:
            continue
        source_key, _ = normalise(source, psl)
        target_key, target_reason = normalise(target, psl)
        if target_key is None:
            problems.append("redirect-targets.tsv: target %s is not a usable domain (%s)" % (target, target_reason))
        elif source_key is None or not any(c in keys for c in [source_key] + ancestors(source_key)):
            stale_targets.append("%s -> %s" % (source, target))
        elif is_allowed(target_key, allow):
            problems.append("redirect-targets.tsv: target %s is on allowlist.tsv" % target_key)
        elif target_key not in keys:
            keys[target_key] = "redirect-targets.tsv"
            added_targets.append(target_key)
    card.append("| added forward targets (redirect-targets.tsv) | %d |" % len(added_targets))

    # Never-block guard 1: hand list. Equal, parent of, or subdomain of a never-block domain. No override but allowlist.tsv.
    never_parents = {}
    for domain in never:
        for parent in ancestors(domain):
            never_parents.setdefault(parent, domain)
    for key in sorted(keys):
        hit = next((c for c in [key] + ancestors(key) if c in never), None)
        if hit is None and key in never_parents:
            hit = never_parents[key]
        if hit is not None:
            problems.append("NEVER-BLOCK: %s would block %s (%s). Remove it through allowlist.tsv." % (key, hit, never[hit]))

    # Never-block guard 2: Tranco top sites. Held unless confirmed for this list in confirmed-block.tsv.
    # A key that IS a top site, or a subdomain of one (my.mail.ru, blogs.icrc.org were in the porn source). A top
    # site that is itself a public suffix (blogspot.com, eu.com) does not count: its subdomains are separate sites.
    tranco_hits = []
    for key in sorted(keys):
        site = next((c for c in [key] + ancestors(key) if c in tranco and (c == key or not psl.is_public_suffix(c))), None)
        if site is None or (site != key and site in keys and (site, name) in confirmed):
            continue  # not a top site, or under a confirmed top site that ships anyway (`*site` covers it)
        tranco_hits.append((tranco[site], key, site))
    tranco_hits.sort()
    unconfirmed = [hit for hit in tranco_hits if (hit[1], name) not in confirmed]
    for rank, key, site in unconfirmed:
        what = "is rank %d of the top sites" % rank if key == site else "is a subdomain of %s, rank %d of the top sites" % (site, rank)
        problems.append("TRANCO: %s %s. Confirm it in confirmed-block.tsv (list '%s') or remove it through "
                        "allowlist.tsv%s." % (key, what, name, "" if key == site else " (a row for %s with scope site removes all its listed subdomains)" % site))
    card.append("| keys that are a Tranco top-%d site or a subdomain of one (all confirmed in confirmed-block.tsv) | %d |" % (len(tranco), len(tranco_hits)))

    # Drop keys whose parent is listed (the rule `*parent` covers them).
    final = sorted(key for key in keys if not any(parent in keys for parent in ancestors(key)))
    card.append("| dropped: parent already listed | %d |" % (len(keys) - len(final)))
    card.append("| **final keys** | **%d** |\n" % len(final))
    final_set = set(final)

    for domain in required:
        key, _ = normalise(domain, psl)
        if key is None or not any(c in final_set for c in [key] + ancestors(key)):
            problems.append("REQUIRED: licensed Swiss site %s is not covered by the list" % domain)

    low, high = COUNT_LIMITS[name]
    if not low <= len(final) <= high:
        problems.append("COUNT: %d keys, allowed %d to %d (COUNT_LIMITS in pipeline.py)" % (len(final), low, high))

    shipped = read_shipped(name)
    if shipped is None:
        card.append("No shipped %s.txt yet: all %d keys are new (see out/%s.txt).\n" % (name, len(final), name))
    else:
        added, removed = sorted(final_set - shipped), sorted(shipped - final_set)
        churn = (len(added) + len(removed)) / max(len(shipped), 1)
        card.append("Against the shipped list (%d keys): +%d / -%d, churn %.2f %% (limit %.0f %%).\n"
                    % (len(shipped), len(added), len(removed), churn * 100, DIFF_LIMITS[name] * 100))
        for title, items in (("Added", added), ("Removed", removed)):
            if items:
                card.append("<details><summary>%s (%d)</summary>\n\n%s\n\n</details>\n" % (title, len(items), "\n".join(items)))
        if churn > DIFF_LIMITS[name] and not approved_diff:
            problems.append("DIFF: churn %.2f %% against the shipped list is over %.0f %% (+%d / -%d). Review the card; "
                            "after the owner's OK rerun with --owner-approved-diff."
                            % (churn * 100, DIFF_LIMITS[name] * 100, len(added), len(removed)))

    for title, items in (
        ("Removed by allowlist.tsv", allowed),
        ("Added forward targets", added_targets),
        ("Stale redirect-targets.tsv rows (source no longer listed, target not added)", stale_targets),
        ("Tranco top-site keys that ship (rank, key)", ["%d %s" % hit[:2] for hit in tranco_hits if hit not in unconfirmed]),
        ("Dropped: public suffix", dropped["public-suffix"]),
        ("Dropped: unknown TLD", dropped["unknown-tld"]),
        ("Dropped: invalid host", dropped["invalid"]),
        ("Dropped: IDNA-ambiguous", dropped["idna-ambiguous"]),
    ):
        if items:
            card.append("<details><summary>%s (%d)</summary>\n\n%s\n\n</details>\n" % (title, len(items), "\n".join(sorted(items))))
    if problems:
        card.append("**HELD (%d problems):**\n\n%s\n" % (len(problems), "\n".join("- " + p for p in problems)))
        raise GuardError("\n".join(problems))
    data = ("\n".join(final) + "\n").encode("ascii")
    return final, data


def cmd_build(args):
    need_tools("openssl")
    work = checked_work(args.work)
    fetch_path = os.path.join(work, "fetch.json")
    if not os.path.isfile(fetch_path):
        sys.exit("no fetch.json in %s: run `pipeline.py fetch` first" % work)
    fetch = read_json(fetch_path)
    pins = read_json(os.path.join(HERE, "sources.json"))
    date = args.date or fetch["date"]
    if not re.match(r"^\d{4}-\d{2}-\d{2}$", date):
        sys.exit("bad --date: " + date)
    ctx = Context(work, fetch, pins)
    card = ["# Safari blocker lists: review card\n", "Version %d, date %s. Not posted anywhere; the owner reviews it.\n" % (args.version, date)]
    results, failures, sources = {}, {}, []

    try:  # inputs every list needs
        psl = PublicSuffixList(ctx.source("psl", pins["psl"]["sha256"]))
        tranco = read_tranco(ctx.source("tranco", pins["tranco"]["sha256"]), pins["tranco"]["top"])
        never = read_never_block()
        allow = {}
        for domain, scope, _reason in read_tsv("allowlist.tsv", 3):
            if scope not in ("site", "exact"):
                raise GuardError("allowlist.tsv: scope of %s must be 'site' or 'exact'" % domain)
            allow[domain.lower()] = scope
        confirmed = {(domain.lower(), list_name) for domain, list_name, _ in read_tsv("confirmed-block.tsv", 3)}
        redirects = read_tsv("redirect-targets.tsv", 4)
        for row in redirects:
            if row[0] not in LISTS:
                raise GuardError("redirect-targets.tsv: unknown list '%s'" % row[0])
        shared = (psl, tranco, never, allow, confirmed, redirects, args.owner_approved_diff)
    except (GuardError, OSError, UnicodeError) as error:
        sys.exit("build: FAILED before any list was built, nothing written.\n" + str(error))

    card.append("| Source | Pinned / verified |\n|---|---|")
    for name in sorted(fetch["sources"]):
        entry = fetch["sources"][name]
        card.append("| %s | %s |" % (name, ("%s sha256 `%s` %s" % (entry["url"], entry["sha256"], entry.get("serial", ""))).strip()
                                     if entry.get("ok") else "FAILED: " + entry.get("error", "?")))
    card.append("")

    def gambling():
        esbk_entry = fetch["sources"].get("esbk", {})
        esbk = read_esbk(ctx.source("esbk"), esbk_entry.get("url", ""))
        gespa_path = ctx.source("gespa")
        gespa_verify(os.path.dirname(gespa_path), pins["gespa"]["key_der_sha256"])  # again, offline: the work dir is not trusted
        swiss, curated_other, curated_sources = read_curated_swiss()
        raw = {"esbk": set(esbk), "gespa": read_gespa(gespa_path), "gambling-domains.json (licensedCH + lotteryCH)": set(swiss)}
        final, data = build_list("gambling", raw, swiss, shared, card)
        final_set = set(final)
        uncovered = [d for d in curated_other if not any(c in final_set for c in [d] + ancestors(d))]
        if uncovered:
            card.append("Note: curated Screen Time entries not on the ESBK/Gespa lists any more (run "
                        "scripts/gambling-list/recheck.py): %s\n" % ", ".join(uncovered))
        sources.extend([esbk_entry["url"], fetch["sources"]["gespa"]["url"]] + curated_sources)
        return data, len(final)

    def porn():
        raw = {"porn hosts file": read_porn_hosts(ctx.source("porn", pins["porn"]["sha256"]))}
        final, data = build_list("porn", raw, [], shared, card)
        sources.append("https://github.com/%s/blob/%s/%s" % (pins["porn"]["repo"], pins["porn"]["commit"], pins["porn"]["path"]))
        return data, len(final)

    for name, job in (("gambling", gambling), ("porn", porn)):
        try:
            results[name] = job()
        except (GuardError, OSError, UnicodeError, KeyError) as error:
            failures[name] = str(error) or repr(error)

    out = os.path.join(work, "out")
    shutil.rmtree(out, ignore_errors=True)  # out/ only ever holds the result of this run
    os.makedirs(out)
    write_bytes_atomic(os.path.join(work, "review.md"), ("\n".join(card) + "\n").encode("utf-8"))
    log("review card: " + os.path.join(work, "review.md"))
    for name in sorted(failures):
        print("\nHELD: %s list\n%s" % (name, failures[name]), file=sys.stderr)
    if failures and not args.partial:
        sys.exit("\nbuild: FAILED (%s). Nothing written to out/ or the app bundle; the shipped lists stay as they are."
                 % ", ".join(sorted(failures)))

    manifest_lists = {}
    for name in LISTS:
        if name in results:
            data, count = results[name]
        else:  # --partial: keep the last good shipped file of a held list
            shipped_path = os.path.join(BUNDLE, name + ".txt")
            if not os.path.isfile(shipped_path):
                sys.exit("\nbuild: FAILED. %s is held and no shipped %s.txt exists, so no manifest can be written." % (name, name))
            with open(shipped_path, "rb") as handle:
                data = handle.read()
            count = data.count(b"\n")
            sources.extend(read_json(os.path.join(BUNDLE, "manifest.json")).get("sources", []))  # its sources stay named
        manifest_lists[name] = {"file": name + ".txt", "count": count, "sha256": hashlib.sha256(data).hexdigest()}
        if name in results:
            write_bytes_atomic(os.path.join(out, name + ".txt"), data)
    manifest = {"version": args.version, "date": date, "lists": manifest_lists, "sources": sorted(set(sources))}
    write_bytes_atomic(os.path.join(out, "manifest.json"), (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode("ascii"))

    targets = [out]
    if args.install:
        os.makedirs(BUNDLE, exist_ok=True)
        for name in sorted(results):
            shutil.copyfile(os.path.join(out, name + ".txt"), os.path.join(BUNDLE, name + ".txt.tmp"))
            os.replace(os.path.join(BUNDLE, name + ".txt.tmp"), os.path.join(BUNDLE, name + ".txt"))
        shutil.copyfile(os.path.join(out, "manifest.json"), os.path.join(BUNDLE, "manifest.json.tmp"))
        os.replace(os.path.join(BUNDLE, "manifest.json.tmp"), os.path.join(BUNDLE, "manifest.json"))
        targets.append(BUNDLE)
    for name in LISTS:
        entry = manifest_lists[name]
        log("%-8s %6d keys  sha256 %s%s" % (name, entry["count"], entry["sha256"], "" if name in results else "  (HELD: shipped file kept)"))
    log("manifest sha256 " + sha256_file(os.path.join(out, "manifest.json")))
    log("written: " + ", ".join(targets))
    if failures:
        sys.exit("\nbuild: PARTIAL (%s held). Do not release before it is fixed." % ", ".join(sorted(failures)))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="stage", required=True)
    fetch = sub.add_parser("fetch", help="download and verify the sources (network)")
    fetch.add_argument("work", nargs="?", help="work dir outside the repo (default: see default_work())")
    fetch.set_defaults(run=cmd_fetch)
    build = sub.add_parser("build", help="build the lists from the work dir (no network)")
    build.add_argument("work", nargs="?")
    build.add_argument("--version", type=int, required=True, help="list version (bump on every change that ships)")
    build.add_argument("--date", help="YYYY-MM-DD (default: the fetch date)")
    build.add_argument("--install", action="store_true", help="copy the outputs into apps/ios/App/Resources/blocker/")
    build.add_argument("--owner-approved-diff", action="store_true", help="the owner accepted a churn over the limit")
    build.add_argument("--partial", action="store_true", help="write the lists that passed; keep the shipped file of a held list")
    build.set_defaults(run=cmd_build)
    args = parser.parse_args()
    args.run(args)


if __name__ == "__main__":
    main()
