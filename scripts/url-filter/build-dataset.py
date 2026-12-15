#!/usr/bin/env python3
"""URL filter dataset builder (lane U, slice U2; note 08 §5, note 10 U2). Stdlib only, no network; run with `python3 -I`.

  python3 -I scripts/url-filter/build-dataset.py build --version N [--date YYYY-MM-DD] [--lists DIR]
                                                      [--psl FILE] [--previous DIR | --first-dataset] [WORKDIR]
  python3 -I scripts/url-filter/build-dataset.py verify WORKDIR

build   reads the Safari blocker's shipped lists (the same source snapshot, so both layers ship one list version) and
        the pinned Public Suffix List, and writes WORKDIR/out/: the Bloom prefilter inputs per category, the PIR key
        set and its `input.txtpb`, a compact PSL for the app bundle, manifest.json, SHA256SUMS, and WORKDIR/size-report.md.
        Same inputs = same bytes (no timestamps; the date comes from the Safari manifest unless --date is given).
verify  re-checks a built dataset: checksums, manifest counts, canaries, every Bloom key in the PIR set, shardCount 1.

Not done here (later slices): the Bloom bit arrays (gated on Apple BloomFilterTool fixtures from a Mac, note 08 §5
step 8), running PIRProcessDatabase, signing and upload (U4). Apple-format details are marked UNVERIFIED in the
manifest. The lists never leave the NUC/app through this script; nothing here talks to the backend (D7).
"""

import argparse
import glob
import hashlib
import importlib.util
import json
import math
import os
import re
import shutil
import sys
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SAFARI_DIR = os.path.join(ROOT, "scripts", "safari-blocker")
DEFAULT_LISTS = os.path.join(ROOT, "apps", "ios", "App", "Resources", "blocker")
CATEGORIES = ("gambling", "porn")
FORMAT = 1

# note 08 §5 step 8: Bloom sized for the union at p ≈ 1e-5.
BLOOM_FALSE_POSITIVE_RATE = 1e-5
# note 08 §3.3: shardCount 1 (at most 4 after the spike); iOS 27.3: power-of-two shard counts only.
PIR_SHARD_COUNT = 1
PIR_VALUE = "1"
PIR_USE_CASE = "ch.phish.ungoon.url.filtering"
KEY_CHARS = re.compile(r"^[a-z0-9./-]+$")

UNVERIFIED = [
    "Key form: host without scheme, `www.` stripped, parent domains walked by the system's default parser (note 08 §14).",
    "Canary form: Apple's validation may use `www.apple.com/url-filter-test` or `apple.com/url-filter-test`; both ship.",
    "pir/input.txtpb follows the KeywordDatabase text format of apple/pir-service-example (`rows { keyword value }`); "
    "not yet run through PIRProcessDatabase.",
    "Bloom scheme (FNV-1a 32 + seeded MurmurHash3 32) and seed: not built; needs BloomFilterTool fixtures (note 08 §5 step 8).",
]


class GuardError(Exception):
    """A guard held the dataset. The message says what to review."""


def load_safari_pipeline():
    spec = importlib.util.spec_from_file_location("safari_pipeline", os.path.join(SAFARI_DIR, "pipeline.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


SB = load_safari_pipeline()


def sha256_bytes(data):
    return hashlib.sha256(data).hexdigest()


def sha256_file(path):
    with open(path, "rb") as handle:
        return sha256_bytes(handle.read())


def lines_bytes(items):
    return ("".join(item + "\n" for item in items)).encode("ascii")


def load_psl(path, minimum_rules=5000):
    """The Safari pipeline's PublicSuffixList (same matching code), with a configurable sanity floor for test lists."""
    psl = SB.PublicSuffixList.__new__(SB.PublicSuffixList)
    psl.rules, psl.wildcards, psl.exceptions, psl.tlds = set(), set(), set(), set()
    icann = False
    with open(path, encoding="utf-8") as handle:
        text = handle.read()
    has_markers = "===BEGIN ICANN DOMAINS===" in text
    icann = not has_markers
    for line in text.splitlines():
        line = line.strip()
        if "===BEGIN ICANN DOMAINS===" in line:
            icann = True
        elif "===END ICANN DOMAINS===" in line:
            icann = False
        if not line or line.startswith("//"):
            continue
        rule = line.split()[0].lower()
        target = psl.rules
        if rule.startswith("!"):
            rule, target = rule[1:], psl.exceptions
        elif rule.startswith("*."):
            rule, target = rule[2:], psl.wildcards
        rule = rule.encode("idna").decode("ascii")
        target.add(rule)
        if icann:
            psl.tlds.add(rule.rsplit(".", 1)[-1])
    if len(psl.rules) < minimum_rules or "com" not in psl.rules:
        raise GuardError("Public Suffix List looks wrong (%d rules)" % len(psl.rules))
    psl.compact = compact_psl(text)
    return psl


def compact_psl(text):
    """The .dat without comments and blank lines, ICANN/PRIVATE markers kept (UngoonCore `PublicSuffixList` reads it)."""
    out = []
    for line in text.splitlines():
        line = line.strip()
        if "===BEGIN ICANN DOMAINS===" in line or "===END ICANN DOMAINS===" in line:
            out.append("// " + line.lstrip("/ ").strip())
        elif line and not line.startswith("//"):
            out.append(line.split()[0])
    return ("\n".join(out) + "\n").encode("utf-8")


def punycode_label_ok(label):
    """An `xn--` label must decode and encode back to itself (Python's idna codec does not check this)."""
    if not label.startswith("xn--"):
        return True
    try:
        decoded = label[4:].encode("ascii").decode("punycode")
    except (UnicodeError, ValueError):
        return False
    if decoded.isascii() or any(ch in SB.IDNA_DEVIATIONS for ch in decoded):
        return False
    # A label must not start with a combining mark (UTS #46 validity; UrlFilterHost refuses it too).
    if unicodedata.category(decoded[0]).startswith("M"):
        return False
    # Same character rule as UngoonCore's UrlFilterHost: LDH for ASCII, otherwise letters, marks and decimal digits.
    for ch in decoded:
        if ch.isascii():
            if not (ch.islower() or ch.isdigit() or ch == "-"):
                return False
        elif unicodedata.category(ch) not in ("Ll", "Lo", "Lm", "Mn", "Mc", "Nd"):
            return False
    try:
        return decoded.encode("punycode").decode("ascii") == label[4:]
    except UnicodeError:
        return False


def url_filter_key(raw, psl):
    """One list entry -> (key, None) or (None, reason). The Safari pipeline's rules plus the xn-- round trip."""
    key, reason = SB.normalise(raw, psl)
    if key is not None and not all(punycode_label_ok(label) for label in key.split(".")):
        return None, "invalid"
    return key, reason


def read_canaries():
    with open(os.path.join(HERE, "canary.txt"), encoding="ascii") as handle:
        canaries = [line.strip() for line in handle if line.strip()]
    if canaries != sorted(set(canaries)) or not canaries:
        raise GuardError("canary.txt must be sorted, unique and non-empty")
    return canaries


def read_allowlist():
    allow = {}
    for domain, scope, _reason in SB.read_tsv("allowlist.tsv", 3):
        allow[domain.lower()] = scope
    return allow


def read_list(folder, entry, category):
    path = os.path.join(folder, entry["file"])
    with open(path, "rb") as handle:
        data = handle.read()
    if sha256_bytes(data) != entry["sha256"]:
        raise GuardError("%s: sha256 differs from the Safari manifest" % entry["file"])
    keys = data.decode("ascii").split("\n")
    if keys and keys[-1] == "":
        keys.pop()
    if len(keys) != entry["count"]:
        raise GuardError("%s: %d lines, manifest says %d" % (entry["file"], len(keys), entry["count"]))
    if keys != sorted(set(keys)) or lines_bytes(keys) != data:
        raise GuardError("%s: not in the fixed format (sorted, unique, LF-terminated)" % entry["file"])
    return keys


def check_keys(category, keys, psl):
    """Every shipped Safari key must already be a URL-filter key, and none may be covered by a listed parent.

    Returns the keys to drop: an `xn--` label that decodes to a character IDNA 2008 / UTS 46 disallows (for example
    `xn--se-sha.com` = `se×.com`) can never be a reachable host, so it is dropped from this dataset and listed in the
    size report. Any other difference stops the build: both layers must ship the same keys.
    """
    problems, dropped = [], []
    listed = set(keys)
    for key in keys:
        normal, reason = url_filter_key(key, psl)
        if normal is None and SB.normalise(key, psl)[0] == key:
            dropped.append(key)
        elif normal != key:
            problems.append("%s: %s is not a URL-filter key (%s)" % (category, key, reason or "normalises to " + normal))
        elif any(parent in listed for parent in SB.ancestors(key)):
            problems.append("%s: %s is covered by a listed parent" % (category, key))
    if problems:
        raise GuardError("\n".join(problems[:50]) + ("\n… %d more" % (len(problems) - 50) if len(problems) > 50 else ""))
    return dropped


def bloom_parameters(count, rate=BLOOM_FALSE_POSITIVE_RATE):
    """Optimal bitCount (rounded up to whole bytes) and hashCount for `count` keys at false-positive `rate`."""
    count = max(1, count)
    bits = math.ceil(-count * math.log(rate) / (math.log(2) ** 2))
    bits = (bits + 7) // 8 * 8
    hashes = max(1, round(bits / count * math.log(2)))
    return bits, hashes


def txtpb(keys):
    """KeywordDatabase text proto (UNVERIFIED shape, see UNVERIFIED). Keys are plain ASCII: no escaping needed."""
    out = ["# URL filter PIR input. Generated by scripts/url-filter/build-dataset.py; do not edit.\n"]
    for key in keys:
        if not KEY_CHARS.match(key):
            raise GuardError("key needs escaping in txtpb: %r" % key)
        out.append('rows {\n  keyword: "%s"\n  value: "%s"\n}\n' % (key, PIR_VALUE))
    return "".join(out).encode("ascii")


def read_previous(folder):
    """The previous dataset's PIR keys (its out/ folder or the folder holding out/)."""
    if folder is None:
        return None, None
    out = folder if os.path.exists(os.path.join(folder, "manifest.json")) else os.path.join(folder, "out")
    problems = verify_out(out)
    if problems:
        raise GuardError("--previous does not verify:\n" + "\n".join(problems))
    with open(os.path.join(out, "manifest.json"), encoding="utf-8") as handle:
        manifest = json.load(handle)
    with open(os.path.join(out, manifest["pir"]["keys"]["file"]), encoding="ascii") as handle:
        return manifest, [line for line in handle.read().split("\n") if line]


def checked_work(path, date):
    work = os.path.realpath(path or os.path.join("/mnt/data/ungoon/url-filter", date))
    root = os.path.realpath(ROOT)
    if work == root or work.startswith(root + os.sep):
        raise GuardError("refusing a work dir inside the repo (datasets never go into git): " + work)
    return work


def default_psl():
    """Newest PSL fetched by the Safari pipeline (/mnt/data/ungoon/safari-blocker/<date>/psl/)."""
    found = sorted(glob.glob("/mnt/data/ungoon/safari-blocker/*/psl/public_suffix_list.dat"))
    if not found:
        raise GuardError("no fetched Public Suffix List; run scripts/safari-blocker/pipeline.py fetch, or pass --psl")
    return found[-1]


def build(args):
    with open(os.path.join(SAFARI_DIR, "sources.json"), encoding="utf-8") as handle:
        pins = json.load(handle)
    psl_path = args.psl or default_psl()
    psl_sha = sha256_file(psl_path)
    expected_psl = args.psl_sha256 or pins["psl"]["sha256"]
    if psl_sha != expected_psl:
        raise GuardError("Public Suffix List sha256 %s is not the pinned %s" % (psl_sha, expected_psl))
    psl = load_psl(psl_path, args.psl_min_rules)

    lists_dir = args.lists or DEFAULT_LISTS
    manifest_path = os.path.join(lists_dir, "manifest.json")
    with open(manifest_path, "rb") as handle:
        safari_manifest_bytes = handle.read()
    safari = json.loads(safari_manifest_bytes)
    date = args.date or safari["date"]
    if not re.match(r"^\d{4}-\d{2}-\d{2}$", date):
        raise GuardError("bad date: " + date)
    if args.version < 1:
        raise GuardError("--version must be >= 1")
    work = checked_work(args.workdir, date)

    canaries = read_canaries()
    categories, dropped = {}, []
    for category in CATEGORIES:
        entry = safari["lists"].get(category)
        if not entry:
            raise GuardError("Safari manifest has no %s list" % category)
        keys = read_list(lists_dir, entry, category)
        for key in check_keys(category, keys, psl):
            keys.remove(key)
            dropped.append((category, key))
        if set(keys) & set(canaries):
            raise GuardError("%s: a list key equals a canary" % category)
        categories[category] = keys

    current = sorted(set().union(*categories.values()))
    previous_manifest, previous_keys = read_previous(args.previous)
    allow = read_allowlist()
    retained, removed = [], []
    if previous_keys is None and args.version > 1 and not args.first_dataset:
        # The superset rule (note 08 §5 step 9) needs the previous PIR keys; building a later version without them
        # would silently drop keys that older app versions still carry in their Bloom filter.
        raise GuardError("--version %d needs --previous (or --first-dataset if no earlier dataset was ever "
                         "shipped)" % args.version)
    if previous_keys is not None and args.first_dataset:
        raise GuardError("--first-dataset and --previous exclude each other")
    if previous_keys is not None:
        if args.version <= previous_manifest["version"]:
            raise GuardError("--version must be above the previous dataset's %d" % previous_manifest["version"])
        current_set = set(current) | set(canaries)
        for key in previous_keys:
            if key in current_set:
                continue
            # The superset rule (note 08 §5 step 9): keys stay in the PIR DB while older app versions ship them in
            # their Bloom filter. Only a documented allowlist removal leaves at once.
            (removed if SB.is_allowed(key, allow) else retained).append(key)
    pir_keys = sorted(set(current) | set(canaries) | set(retained))

    files = {}
    for category in CATEGORIES:
        files["bloom/%s.txt" % category] = lines_bytes(sorted(set(categories[category]) | set(canaries)))
    files["pir/keys.txt"] = lines_bytes(pir_keys)
    files["pir/input.txtpb"] = txtpb(pir_keys)
    files["device/public_suffix_list.dat"] = psl.compact

    bloom_union = sorted(set(current) | set(canaries))
    bits, hashes = bloom_parameters(len(bloom_union))

    def described(path):
        data = files[path]
        return {"file": path, "sha256": sha256_bytes(data), "bytes": len(data)}

    manifest = {
        "format": FORMAT,
        "version": args.version,
        "date": date,
        "source": {
            "safariListVersion": safari["version"],
            "safariListDate": safari["date"],
            "safariManifestSha256": sha256_bytes(safari_manifest_bytes),
            "pslCommit": pins["psl"]["commit"] if not args.psl_sha256 else None,
            "pslSha256": psl_sha,
            "previousVersion": previous_manifest["version"] if previous_manifest else None,
        },
        "canaries": canaries,
        "bloom": {
            "categories": {c: dict(described("bloom/%s.txt" % c), count=len(set(categories[c]) | set(canaries)))
                           for c in CATEGORIES},
            "unionCount": len(bloom_union),
            "targetFalsePositiveRate": BLOOM_FALSE_POSITIVE_RATE,
            "bitCount": bits,
            "hashCount": hashes,
            "estimatedBytes": bits // 8,
            "hashScheme": "FNV-1a 32 (h1) + seeded MurmurHash3 32 (h2), (h1 + i*h2) % bitCount, UInt32, UTF-8",
            "seed": None,
            "built": False,
        },
        "pir": {
            "keys": dict(described("pir/keys.txt"), count=len(pir_keys)),
            "input": described("pir/input.txtpb"),
            "value": PIR_VALUE,
            "useCase": PIR_USE_CASE,
            "shardCount": PIR_SHARD_COUNT,
            "requirePowerOfTwoShardCount": True,
            "retainedFromPrevious": len(retained),
            "removedByAllowlist": len(removed),
            "droppedNotIdna2008": len(dropped),
        },
        "device": {"publicSuffixList": described("device/public_suffix_list.dat")},
        "unverified": UNVERIFIED,
    }
    files["manifest.json"] = (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode("utf-8")
    sums = "".join("%s  %s\n" % (sha256_bytes(files[path]), path) for path in sorted(files))
    files["SHA256SUMS"] = sums.encode("ascii")

    problems = check_dataset(files)
    if problems:
        raise GuardError("built dataset fails its own checks:\n" + "\n".join(problems))

    tmp = os.path.join(work, "out.tmp")
    shutil.rmtree(tmp, ignore_errors=True)
    for path, data in files.items():
        target = os.path.join(tmp, path)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with open(target, "wb") as handle:
            handle.write(data)
    out = os.path.join(work, "out")
    shutil.rmtree(out, ignore_errors=True)
    os.replace(tmp, out)
    report = size_report(manifest, categories, retained, removed, dropped)
    with open(os.path.join(work, "size-report.md"), "w", encoding="utf-8") as handle:
        handle.write(report)
    print("url-filter dataset v%d (%s) -> %s" % (args.version, date, out))
    print("  keys: %s; PIR %d (retained %d, removed by allowlist %d); Bloom ~%d bytes"
          % (", ".join("%s %d" % (c, len(categories[c])) for c in CATEGORIES), len(pir_keys), len(retained),
             len(removed), bits // 8))
    return out


def size_report(manifest, categories, retained, removed, dropped):
    bloom, pir = manifest["bloom"], manifest["pir"]
    rows = ["# URL filter dataset v%d (%s): size report\n" % (manifest["version"], manifest["date"]),
            "Built from Safari list v%d (%s). Counts only; review the Safari pipeline's card for every key.\n"
            % (manifest["source"]["safariListVersion"], manifest["source"]["safariListDate"]),
            "| What | Count | Bytes |", "|---|---|---|"]
    for category in CATEGORIES:
        entry = bloom["categories"][category]
        rows.append("| Bloom input `%s` (keys + canaries) | %d | %d |" % (category, entry["count"], entry["bytes"]))
    rows.append("| Bloom union | %d | ~%d (estimate: %d bits, %d hashes, p = %g) |"
                % (bloom["unionCount"], bloom["estimatedBytes"], bloom["bitCount"], bloom["hashCount"],
                   bloom["targetFalsePositiveRate"]))
    rows.append("| PIR keys (shardCount %d) | %d | %d |" % (pir["shardCount"], pir["keys"]["count"], pir["keys"]["bytes"]))
    rows.append("| PIR input.txtpb | %d rows | %d |" % (pir["keys"]["count"], pir["input"]["bytes"]))
    rows.append("| kept in PIR from the previous dataset (superset rule) | %d | |" % len(retained))
    rows.append("| removed from PIR by allowlist.tsv | %d | |" % len(removed))
    rows.append("| dropped: `xn--` label not valid under IDNA 2008 (never a reachable host) | %d | |" % len(dropped))
    rows.append("| device PSL snapshot | | %d |" % manifest["device"]["publicSuffixList"]["bytes"])
    if dropped:
        rows.append("\nDropped keys (fix them in the Safari pipeline too):\n")
        rows.extend("- `%s` (%s)" % (key, category) for category, key in dropped)
    rows.append("\nUNVERIFIED (Apple format):\n")
    rows.extend("- " + item for item in manifest["unverified"])
    return "\n".join(rows) + "\n"


def check_dataset(files):
    """Invariants of a dataset held as {path: bytes}. Returns a list of problems."""
    problems = []
    try:
        manifest = json.loads(files["manifest.json"])
    except (KeyError, ValueError):
        return ["manifest.json missing or not JSON"]
    for path, data in files.items():
        if path in ("manifest.json", "SHA256SUMS"):
            continue
        if not re.match(r"^[a-z]+/[a-z_.]+$", path):
            problems.append("unexpected file " + path)
    expected_sums = "".join("%s  %s\n" % (sha256_bytes(files[path]), path)
                            for path in sorted(p for p in files if p != "SHA256SUMS")).encode("ascii")
    if files.get("SHA256SUMS") is not None and files["SHA256SUMS"] != expected_sums:
        problems.append("SHA256SUMS does not match the files")

    def keys_of(path):
        data = files.get(path)
        if data is None:
            problems.append("missing " + path)
            return []
        keys = data.decode("ascii").split("\n")[:-1]
        if keys != sorted(set(keys)) or lines_bytes(keys) != data:
            problems.append(path + " is not sorted / unique / LF-terminated")
        return keys

    pir = keys_of(manifest["pir"]["keys"]["file"])
    pir_set = set(pir)
    if manifest["pir"]["keys"]["count"] != len(pir):
        problems.append("PIR key count differs from the manifest")
    if manifest["pir"]["shardCount"] != PIR_SHARD_COUNT:
        problems.append("shardCount must be %d (note 08 §3.3)" % PIR_SHARD_COUNT)
    if txtpb(pir) != files.get(manifest["pir"]["input"]["file"]):
        problems.append("input.txtpb does not match the PIR keys")
    for canary in manifest["canaries"]:
        if canary not in pir_set:
            problems.append("canary missing from PIR: " + canary)
    for category, entry in manifest["bloom"]["categories"].items():
        keys = keys_of(entry["file"])
        if entry["count"] != len(keys):
            problems.append("%s: Bloom input count differs from the manifest" % category)
        missing = [key for key in keys if key not in pir_set]
        if missing:
            problems.append("%s: %d Bloom keys are not in the PIR set (silent bypass), e.g. %s"
                            % (category, len(missing), missing[0]))
        for canary in manifest["canaries"]:
            if canary not in keys:
                problems.append("%s: canary missing from the Bloom input" % category)
    for section in (manifest["pir"]["keys"], manifest["pir"]["input"], manifest["device"]["publicSuffixList"],
                    *manifest["bloom"]["categories"].values()):
        data = files.get(section["file"])
        if data is None or sha256_bytes(data) != section["sha256"] or len(data) != section["bytes"]:
            problems.append("%s: sha256 or size differs from the manifest" % section["file"])
    return problems


def verify_out(out):
    files = {}
    for base, _dirs, names in os.walk(out):
        for name in names:
            path = os.path.join(base, name)
            with open(path, "rb") as handle:
                files[os.path.relpath(path, out).replace(os.sep, "/")] = handle.read()
    if "SHA256SUMS" not in files:
        return ["SHA256SUMS missing in " + out]
    return check_dataset(files)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    b = sub.add_parser("build")
    b.add_argument("workdir", nargs="?")
    b.add_argument("--version", type=int, required=True)
    b.add_argument("--date")
    b.add_argument("--lists", help="Safari list folder (default: the app bundle's blocker/)")
    b.add_argument("--psl", help="public_suffix_list.dat (default: newest Safari pipeline fetch)")
    b.add_argument("--psl-sha256", help="tests only: accept this PSL hash instead of the sources.json pin")
    b.add_argument("--psl-min-rules", type=int, default=5000, help=argparse.SUPPRESS)
    b.add_argument("--previous", help="previous dataset (WORKDIR or its out/) for the PIR superset rule")
    b.add_argument("--first-dataset", action="store_true",
                   help="allow --version above 1 without --previous (no earlier dataset was ever shipped)")
    v = sub.add_parser("verify")
    v.add_argument("workdir")
    args = parser.parse_args(argv)
    try:
        if args.command == "build":
            build(args)
        else:
            out = os.path.join(args.workdir, "out") if os.path.isdir(os.path.join(args.workdir, "out")) else args.workdir
            problems = verify_out(out)
            if problems:
                raise GuardError("\n".join(problems))
            print("url-filter dataset ok: " + out)
    except GuardError as error:
        print("FAIL: " + str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
