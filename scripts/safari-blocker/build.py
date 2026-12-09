#!/usr/bin/env python3
"""Safari blocker list pipeline, step 2: normalise, guard, diff, write the bundled lists (note 09 §5.1 steps 2-7).

Stdlib only; run with `python3 -I`. Reads only WORK/raw/ (from fetch.sh) and the reviewed inputs in this folder:

    python3 -I scripts/safari-blocker/build.py WORK [--install] [--accept-diff] [--previous DIR]

Writes WORK/out/{porn.txt, gambling.txt, porn-license.txt, manifest.json}, WORK/card.md (the diff card for the
owner) and WORK/diff/*.txt (every added / removed / flagged key). With --install, and only when every guard passes,
copies WORK/out/* into apps/ios/App/Resources/blocker/ (note 09 §5.1 "then copied into ... for a release").

Deterministic: the same raw/ + the same reviewed files + the same previous manifest give the same bytes.
Exit 0 = all guards passed; 1 = a guard failed (nothing installed, the card says why); 2 = bad input.
"""

import argparse
import csv
import hashlib
import importlib.util
import json
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BUNDLE = os.path.join(ROOT, "apps/ios/App/Resources/blocker")
CURATED = os.path.join(ROOT, "apps/ios/App/Resources/gambling-domains.json")
HELPLINES = os.path.join(ROOT, "apps/ios/App/Resources/helplines.json")
CATEGORIES = ("gambling", "porn")
LIST_FILES = {c: c + ".txt" for c in CATEGORIES}
NOTICE_FILES = ("porn-license.txt",)
MANIFEST = "manifest.json"
MANIFEST_FORMAT = 1
LABEL = re.compile(r"^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$")
HOSTS_IPS = {"0.0.0.0", "127.0.0.1", "::", "::1"}
HOSTS_SKIP = {"localhost", "localhost.localdomain", "local", "broadcasthost", "0.0.0.0", "ip6-localhost", "ip6-loopback"}
# Swiss/German spellings that sites use for their ASCII twin (bücher.de -> buecher.de, spike test 8).
TRANSLIT = {"ä": "ae", "ö": "oe", "ü": "ue", "ß": "ss", "é": "e", "è": "e", "ê": "e", "à": "a", "â": "a", "ç": "c",
            "ô": "o", "î": "i", "ï": "i", "û": "u", "ñ": "n", "ø": "oe", "å": "aa", "æ": "ae"}


def read_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def read_bytes(path):
    with open(path, "rb") as f:
        return f.read()


def read_text(path):
    return read_bytes(path).decode("utf-8")


# ---------------------------------------------------------------------------------------------------- normalising
def normalise(name):
    """Lowercase, trailing dot off, IDNA -> Punycode, one leading 'www.' off, valid hostname. None when invalid.

    Same validity rules as UngoonCore `DomainValidator.normalise` (labels 1-63 of a-z0-9-, no edge hyphen, >= 2
    labels, the last label has a letter, <= 253 characters), so the app's rule builder never meets a key it rejects.
    """
    text = name.strip().lower()
    if text.endswith("."):
        text = text[:-1]
    if not text or any(c in text for c in "/:@[]*? \t"):
        return None
    if not text.isascii():
        try:
            text = ".".join(label.encode("idna").decode("ascii") if not label.isascii() else label
                            for label in text.split("."))
        except UnicodeError:
            return None
    if text.startswith("www."):
        text = text[4:]
    labels = text.split(".")
    if len(text) > 253 or len(labels) < 2 or not all(LABEL.match(label) for label in labels):
        return None
    if not any(c.isalpha() for c in labels[-1]):
        return None
    return text


def parents(domain):
    """Proper parents with at least two labels: a.b.c.d -> b.c.d, c.d."""
    labels = domain.split(".")
    return [".".join(labels[i:]) for i in range(1, len(labels) - 1)]


def covered(domain, keys):
    return domain in keys or any(p in keys for p in parents(domain))


def drop_children(keys):
    """Drop every key whose parent is also listed (`*parent` already matches it in an if-domain rule)."""
    return {d for d in keys if not any(p in keys for p in parents(d))}


def write_lines(path, items):
    with open(path, "w", encoding="ascii", newline="\n") as f:
        f.write("".join(item + "\n" for item in items))


def list_bytes(keys):
    return "".join(d + "\n" for d in sorted(keys)).encode("ascii")


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def spread_sample(keys, n=10):
    """Deterministic sample spread over the alphabet (ordered by sha256 of the key)."""
    return sorted(sorted(keys, key=lambda d: sha256(d.encode()))[:n])


def transliterated(domain):
    """ASCII twin of an IDN key (xn--bcher-kva.de -> buecher.de), or None."""
    if "xn--" not in domain:
        return None
    try:
        unicode = ".".join(label.encode("ascii").decode("idna") if label.startswith("xn--") else label
                           for label in domain.split("."))
    except UnicodeError:
        return None
    ascii_twin = normalise("".join(TRANSLIT.get(c, c) for c in unicode))
    return ascii_twin if ascii_twin and ascii_twin != domain else None


# -------------------------------------------------------------------------------------------------------- inputs
def read_reviewed(path, min_fields):
    """Repo-reviewed inputs: whitespace-separated fields, '#' comment lines, the last field is free text (reason)."""
    rows = []
    with open(path, encoding="utf-8") as f:
        for number, line in enumerate(f, 1):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            fields = line.split(None, min_fields - 1)
            if len(fields) < min_fields:
                raise SystemExit(f"{os.path.basename(path)}:{number}: needs {min_fields} fields: {line!r}")
            rows.append((number, fields))
    return rows


def read_hosts(path):
    names = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            fields = line.split("#", 1)[0].split()
            if len(fields) >= 2 and fields[0] in HOSTS_IPS:
                names.extend(n for n in fields[1:] if n.lower() not in HOSTS_SKIP)
    return names


def load_candidates_module():
    path = os.path.join(ROOT, "scripts/gambling-list/candidates.py")
    spec = importlib.util.spec_from_file_location("gambling_candidates", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def read_psl(path):
    rules, wildcards, exceptions = set(), set(), set()
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("//"):
                continue
            rule = line.split()[0]
            if rule.startswith("!"):
                exceptions.add(normalise_any(rule[1:]))
            elif rule.startswith("*."):
                wildcards.add(normalise_any(rule[2:]))
            else:
                rules.add(normalise_any(rule))
    return rules, wildcards, exceptions


def normalise_any(name):
    """PSL / never-block entries may be single labels or Unicode; lowercase + Punycode only."""
    name = name.strip().lower().rstrip(".")
    try:
        return ".".join(label.encode("idna").decode("ascii") if not label.isascii() else label for label in name.split("."))
    except UnicodeError:
        return name


def is_public_suffix(domain, psl):
    rules, wildcards, exceptions = psl
    if domain in rules:
        return True
    head, _, rest = domain.partition(".")
    return bool(rest) and rest in wildcards and domain not in exceptions


def read_tranco(path):
    ranks = {}
    with open(path, encoding="utf-8") as f:
        for row in csv.reader(f):
            if len(row) >= 2 and row[0].isdigit():
                ranks.setdefault(row[1].strip().lower(), int(row[0]))
    return ranks


def helpline_hosts():
    """Hosts of every help/support link in helplines.json: these sites must never be blocked."""
    text = read_text(HELPLINES)
    hosts = set()
    for host in re.findall(r"https?://([^/\s\"'?#:]+)", text):
        d = normalise(host)
        if d:
            hosts.add(d)
    return hosts


# ---------------------------------------------------------------------------------------------------------- main
def build(work, previous_dir, accept_diff, config=None, reviewed=HERE):
    raw = os.path.join(work, "raw")
    sources_path = os.path.join(raw, "sources.json")
    if not os.path.isfile(sources_path):
        raise SystemExit(f"{sources_path} missing: run fetch.sh first (an incomplete fetch never has it)")
    sources = read_json(sources_path)
    for s in sources["sources"]:
        with open(os.path.join(raw, s["file"]), "rb") as f:
            if sha256(f.read()) != s["sha256"]:
                raise SystemExit(f"raw/{s['file']} changed since fetch (sha256 differs from sources.json)")
    if config is None:
        config = read_json(os.path.join(HERE, "config.json"))
    bounds = config["bounds"]

    fails, warnings, stats = [], [], {c: {} for c in CATEGORIES}
    raw_names, invalid = {c: [] for c in CATEGORIES}, {c: set() for c in CATEGORIES}

    # 1. Sources -> raw names per category.
    candidates = load_candidates_module()
    esbk = candidates.read_esbk(os.path.join(raw, "gambling/esbk.txt"))
    gespa = candidates.read_gespa(os.path.join(raw, "gambling/gespa_blocklist.txt"))
    curated = read_json(CURATED)["entries"]
    if len(esbk) < config["parse_min"]["esbk"] or len(gespa) < config["parse_min"]["gespa"]:
        fails.append(f"ESBK/Gespa parse looks broken (esbk={len(esbk)}, gespa={len(gespa)}; 4,102/1,041 on 2026-12-09)")
    raw_names["gambling"] = sorted(esbk) + sorted(gespa) + [e["domain"] for e in curated]
    raw_names["porn"] = read_hosts(os.path.join(raw, "porn.hosts"))
    stats["gambling"].update(esbk=len(esbk), gespa=len(gespa), curated=len(curated))
    stats["porn"].update(sinfonietta_lines=len(raw_names["porn"]))

    # 2. Reviewed repo inputs.
    removes = {}  # (category, domain) -> reason
    for number, (domain, category, reason) in read_reviewed(os.path.join(reviewed, "remove.txt"), 3):
        d = normalise(domain)
        if d is None or category not in CATEGORIES + ("*",):
            raise SystemExit(f"remove.txt:{number}: bad domain or category: {domain} {category}")
        for c in CATEGORIES if category == "*" else (category,):
            removes[(c, d)] = reason
    keeps = {}
    for number, (domain, reason) in read_reviewed(os.path.join(reviewed, "keep.txt"), 2):
        d = normalise(domain)
        if d is None:
            raise SystemExit(f"keep.txt:{number}: bad domain {domain}")
        keeps[d] = reason
    redirects = []
    for number, (src, dst, category, reason) in read_reviewed(os.path.join(reviewed, "redirects.txt"), 4):
        s, t = normalise(src), normalise(dst)
        if s is None or t is None or category not in CATEGORIES:
            raise SystemExit(f"redirects.txt:{number}: bad line")
        redirects.append((category, s, t, reason))
    never = {}
    for number, (domain, reason) in read_reviewed(os.path.join(reviewed, "never-block.txt"), 2):
        d = normalise(domain)
        if d is None:
            raise SystemExit(f"never-block.txt:{number}: bad domain {domain}")
        never[d] = reason
    for host in helpline_hosts():
        never.setdefault(host, "helplines.json link")
    psl = read_psl(os.path.join(raw, "psl.dat"))
    tranco = read_tranco(os.path.join(raw, "tranco.csv"))

    lists, flagged = {}, {}
    for c in CATEGORIES:
        keys = set()
        for name in raw_names[c]:
            d = normalise(name)
            if d is None:
                invalid[c].add(name.strip())
            else:
                keys.add(d)
        stats[c]["normalised"] = len(keys)
        stats[c]["invalid"] = len(invalid[c])

        # Forward targets (spike finding: bücher.de -> buecher.de, only the first was blocked).
        added_targets = []
        for category, s, t, reason in redirects:
            if category != c:
                continue
            if covered(s, keys):
                if not covered(t, keys):
                    added_targets.append(t)
                keys.add(t)
            else:
                warnings.append(f"redirects.txt: {s} is not on the {c} list any more (stale line)")
        stats[c]["redirect_targets_added"] = len(added_targets)

        # Owner-reviewed false positives.
        # A removal also drops the key's subdomains, else drop_children would bring them back.
        removed_fp = sorted(d for d in keys if (c, d) in removes or any((c, p) in removes for p in parents(d)))
        keys -= set(removed_fp)
        for (cat, d), reason in sorted(removes.items()):
            if cat == c and d not in removed_fp:
                warnings.append(f"remove.txt: {d} ({c}) is not on the list any more (stale line)")
        stats[c]["removed_false_positives"] = len(removed_fp)

        keys = drop_children(keys)
        stats[c]["final"] = len(keys)

        # Guards.
        for d in sorted(keys):
            if is_public_suffix(d, psl):
                fails.append(f"{c}: {d} is a public suffix (would block every site under it)")
        for nb, reason in sorted(never.items()):
            if nb in keys or any(p in keys for p in parents(nb)):
                hit = nb if nb in keys else next(p for p in parents(nb) if p in keys)
                fails.append(f"{c}: {hit} blocks never-block site {nb} ({reason}); add it to remove.txt")
        for d in sorted(keys):
            under = next((p for p in parents(d) if p in never), None)
            if under and d not in keeps:
                fails.append(f"{c}: {d} is under never-block site {under}; review it into remove.txt or keep.txt")
        b = bounds[c]
        if not b["min"] <= len(keys) <= b["max"]:
            fails.append(f"{c}: {len(keys)} keys, outside the guard {b['min']}..{b['max']}")
        if c == "gambling":
            for e in curated:
                d = normalise(e["domain"])
                if e["source"] in ("licensedCH", "lotteryCH") and not covered(d, keys):
                    fails.append(f"gambling: curated {e['source']} key {d} missing")

        # Review aids (never change the output).
        flagged[c] = {
            "tranco": sorted(((min(tranco[x] for x in [d] + parents(d) if x in tranco), d) for d in keys
                              if any(x in tranco for x in [d] + parents(d)))),
            "idn": sorted((d, t) for d in keys for t in [transliterated(d)] if t and not covered(t, keys)),
            "removed_false_positives": removed_fp,
            "redirect_targets_added": sorted(added_targets),
        }
        lists[c] = keys

    # 3. Diff against the previous (bundled) lists.
    previous = read_previous(previous_dir)
    diffs = {}
    for c in CATEGORIES:
        old = previous["lists"].get(c)
        if old is None:
            diffs[c] = None
            continue
        added, removed = lists[c] - old, old - lists[c]
        change = (len(lists[c]) - len(old)) / len(old) if old else 1.0
        churn = (len(added) + len(removed)) / len(old) if old else 1.0
        diffs[c] = {"added": added, "removed": removed, "change": change, "churn": churn}
        limit = bounds[c]["max_change"]
        if churn > limit and not accept_diff:
            fails.append(f"{c}: {len(added)} added + {len(removed)} removed = {churn:.1%} of {len(old)} "
                         f"(guard ±{limit:.0%}); review the card, then rerun with --accept-diff")
        flagged[c]["tranco_new"] = [(r, d) for r, d in flagged[c]["tranco"] if d in added]

    # 4. Outputs.
    out = os.path.join(work, "out")
    diff_dir = os.path.join(work, "diff")
    for d in (out, diff_dir):
        if os.path.isdir(d):
            shutil.rmtree(d)
        os.makedirs(d)
    files = {c: list_bytes(lists[c]) for c in CATEGORIES}
    with open(os.path.join(raw, "porn-license.txt"), "rb") as f:
        notices = {"porn-license.txt": f.read()}
    version = 1
    if previous["manifest"]:
        same = all(previous["manifest"]["lists"].get(c, {}).get("sha256") == sha256(files[c]) for c in CATEGORIES)
        version = previous["manifest"]["version"] + (0 if same else 1)
    manifest = {
        "format": MANIFEST_FORMAT,
        "version": version,
        "date": sources["fetched"],
        "lists": {c: {"file": LIST_FILES[c], "sha256": sha256(files[c]), "count": len(lists[c]),
                      "bytes": len(files[c])} for c in CATEGORIES},
        "notices": {n: {"sha256": sha256(b), "bytes": len(b)} for n, b in notices.items()},
        "sources": [{k: s[k] for k in ("id", "url", "sha256", "note")} for s in sources["sources"]],
        "format_note": "Each list: one domain per line, lowercase ASCII (IDN as Punycode), no 'www.', no key whose "
                       "parent is listed, sorted bytewise, unique, LF, final newline. Rule builder adds '*' itself.",
    }
    manifest_bytes = (json.dumps(manifest, indent=2, sort_keys=True, ensure_ascii=True) + "\n").encode("ascii")
    if not fails:
        for c in CATEGORIES:
            with open(os.path.join(out, LIST_FILES[c]), "wb") as f:
                f.write(files[c])
        for n, b in notices.items():
            with open(os.path.join(out, n), "wb") as f:
                f.write(b)
        with open(os.path.join(out, MANIFEST), "wb") as f:
            f.write(manifest_bytes)
    for c in CATEGORIES:
        write_lines(os.path.join(diff_dir, f"{c}-invalid.txt"), sorted(invalid[c]))
        write_lines(os.path.join(diff_dir, f"{c}-tranco.txt"), [f"{r}\t{d}" for r, d in flagged[c]["tranco"]])
        write_lines(os.path.join(diff_dir, f"{c}-idn-twins.txt"), [f"{d}\t{t}" for d, t in flagged[c]["idn"]])
        if diffs[c]:
            write_lines(os.path.join(diff_dir, f"{c}-added.txt"), sorted(diffs[c]["added"]))
            write_lines(os.path.join(diff_dir, f"{c}-removed.txt"), sorted(diffs[c]["removed"]))
    card = render_card(manifest, stats, diffs, flagged, fails, warnings, previous)
    with open(os.path.join(work, "card.md"), "w", encoding="utf-8") as f:
        f.write(card)
    return fails, card, out


def read_previous(directory):
    result = {"manifest": None, "lists": {}}
    path = os.path.join(directory, MANIFEST) if directory else None
    if not path or not os.path.isfile(path):
        return result
    result["manifest"] = read_json(path)
    for c in CATEGORIES:
        p = os.path.join(directory, LIST_FILES[c])
        if os.path.isfile(p):
            result["lists"][c] = set(read_text(p).split())
    return result


def render_card(manifest, stats, diffs, flagged, fails, warnings, previous):
    lines = [f"# Safari blocker lists: version {manifest['version']} ({manifest['date']})", ""]
    lines.append("**Result: " + ("FAILED, nothing written or installed**" if fails else "all guards passed**"))
    lines.append("")
    if previous["manifest"]:
        lines.append(f"Previous: version {previous['manifest']['version']} ({previous['manifest']['date']})")
    else:
        lines.append("Previous: none (first build, no diff guard)")
    lines.append("")
    lines.append("| List | Final | Change | Added | Removed | Invalid dropped | False positives removed | Forward targets added |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|---:|")
    for c in CATEGORIES:
        d = diffs[c]
        lines.append(f"| {c} | {stats[c]['final']:,} | " + (f"{d['change']:+.1%} | {len(d['added']):,} | "
                     f"{len(d['removed']):,}" if d else "n/a | n/a | n/a") +
                     f" | {stats[c]['invalid']} | {stats[c]['removed_false_positives']} | "
                     f"{stats[c]['redirect_targets_added']} |")
    lines.append("")
    lines.append(f"Inputs: ESBK {stats['gambling']['esbk']:,}, Gespa {stats['gambling']['gespa']:,}, curated Swiss "
                 f"{stats['gambling']['curated']}; Sinfonietta {stats['porn']['sinfonietta_lines']:,} host lines.")
    for s in manifest["sources"]:
        lines.append(f"- {s['id']}: {s['note']} — `{s['sha256'][:16]}…`")
    lines.append("")
    if fails:
        lines.append("## Guard failures")
        lines.extend(f"- {f}" for f in fails[:200])
        if len(fails) > 200:
            lines.append(f"- … and {len(fails) - 200} more")
        lines.append("")
    if warnings:
        lines.append("## Warnings")
        lines.extend(f"- {w}" for w in warnings)
        lines.append("")
    for c in CATEGORIES:
        d = diffs[c]
        lines.append(f"## {c}")
        if d:
            lines.append(f"- added sample: {', '.join(spread_sample(d['added'])) or '—'}")
            lines.append(f"- removed sample: {', '.join(spread_sample(d['removed'])) or '—'}")
            lines.append(f"- full lists: `diff/{c}-added.txt`, `diff/{c}-removed.txt`")
        t = flagged[c]["tranco"]
        lines.append(f"- Tranco top-20k hits (popular sites, check for false positives): {len(t)}; top 15: "
                     + ", ".join(f"{dm} (#{r})" for r, dm in t[:15]) + f"; all in `diff/{c}-tranco.txt`")
        if flagged[c].get("tranco_new"):
            lines.append("- **new** Tranco hits since the previous list: "
                         + ", ".join(f"{dm} (#{r})" for r, dm in flagged[c]["tranco_new"][:30]))
        if flagged[c]["idn"]:
            lines.append(f"- IDN keys with an unlisted ASCII twin (possible forward target, not added; review into "
                         f"redirects.txt): {len(flagged[c]['idn'])} in `diff/{c}-idn-twins.txt`")
        if flagged[c]["redirect_targets_added"]:
            lines.append("- forward targets added: " + ", ".join(flagged[c]["redirect_targets_added"]))
        if flagged[c]["removed_false_positives"]:
            fp = flagged[c]["removed_false_positives"]
            direct = [d for d in fp if not any(p in fp for p in parents(d))]
            lines.append(f"- removed as false positives (remove.txt): {len(fp)} keys incl. subdomains: "
                         + ", ".join(direct))
        lines.append("")
    return "\n".join(lines)


def install(out):
    os.makedirs(BUNDLE, exist_ok=True)
    names = sorted(LIST_FILES.values()) + list(NOTICE_FILES) + [MANIFEST]
    for name in names:
        shutil.copyfile(os.path.join(out, name), os.path.join(BUNDLE, name))
    print(f"installed {', '.join(names)} into {os.path.relpath(BUNDLE, ROOT)}/")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("work", help="work dir from fetch.sh (contains raw/)")
    parser.add_argument("--previous", default=BUNDLE, help="dir with the previous manifest + lists (default: bundle)")
    parser.add_argument("--accept-diff", action="store_true", help="owner reviewed the card: allow a big change")
    parser.add_argument("--install", action="store_true", help="copy out/ into the app bundle resources")
    args = parser.parse_args()
    fails, card, out = build(args.work, args.previous, args.accept_diff)
    print(card)
    if fails:
        print(f"\nFAILED: {len(fails)} guard failure(s); nothing written to out/ or installed.", file=sys.stderr)
        sys.exit(1)
    for name in sorted(os.listdir(out)):
        with open(os.path.join(out, name), "rb") as f:
            print(f"{sha256(f.read())}  out/{name}")
    if args.install:
        install(out)


if __name__ == "__main__":
    main()
