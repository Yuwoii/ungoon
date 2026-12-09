#!/usr/bin/env python3
"""Check the bundled Safari blocker lists (Step 7, note 09 §5.1 step 7 and §10). Stdlib only, no network.

  python3 -I scripts/safari-blocker/check-lists.py [BUNDLE_DIR]

Run by scripts/verify.sh on both hosts. Exit 1 and one "FAIL:" line per problem when
- porn.txt, gambling.txt, manifest.json or LICENSES.md is missing or empty;
- a list is not in the fixed format the Swift parser reads: one lowercase ASCII (Punycode) domain per line,
  sorted bytewise, unique, LF-terminated, no comments, no blank lines, no key whose parent is listed;
- a count or sha256 differs from manifest.json, or the manifest is not in its fixed form;
- a licensed Swiss site of gambling-domains.json is not covered, or a never-block domain would be blocked;
- apps/ios/project.yml (Simulator spec) mentions the Safari blocker extension.
"""

import hashlib
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
RESOURCES = os.path.join(ROOT, "apps", "ios", "App", "Resources")
LISTS = ("gambling", "porn")
DOMAIN = re.compile(rb"^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$")
FORBIDDEN_IN_SIMULATOR_SPEC = ("Extensions/SafariBlocker", "Safari.content-blocker")


def ancestors(host):
    labels = host.split(".")
    return [".".join(labels[index:]) for index in range(1, len(labels))]


def never_block():
    found = set()
    with open(os.path.join(HERE, "never-block.txt"), encoding="utf-8") as handle:
        for line in handle:
            line = line.split("#", 1)[0].strip().lower()
            if line:
                found.add(line)
    with open(os.path.join(RESOURCES, "helplines.json"), encoding="utf-8") as handle:
        for host in re.findall(r"https?://([A-Za-z0-9.-]+)", handle.read()):
            host = host.lower()
            found.add(host[4:] if host.startswith("www.") else host)
    return found


def check_list(name, folder, fails):
    path = os.path.join(folder, name + ".txt")
    if not os.path.isfile(path) or os.path.getsize(path) == 0:
        fails.append("%s.txt is missing or empty" % name)
        return None, None
    with open(path, "rb") as handle:
        data = handle.read()
    if not data.endswith(b"\n") or b"\r" in data:
        fails.append("%s.txt must be LF-terminated, without CR" % name)
    lines = data[:-1].split(b"\n") if data.endswith(b"\n") else data.split(b"\n")
    bad = [line for line in lines if not DOMAIN.match(line) or len(line) > 253]
    if bad:
        fails.append("%s.txt: %d line(s) are not a lowercase ASCII domain, e.g. %r" % (name, len(bad), bad[:3]))
    unsorted = sum(1 for index in range(1, len(lines)) if lines[index - 1] >= lines[index])
    if unsorted:
        fails.append("%s.txt: %d line(s) out of bytewise order or duplicated" % (name, unsorted))
    keys = {line.decode("ascii", "replace") for line in lines}
    covered = [key for key in keys if any(parent in keys for parent in ancestors(key))]
    if covered:
        fails.append("%s.txt: %d key(s) whose parent is listed too, e.g. %s" % (name, len(covered), sorted(covered)[:3]))
    return data, keys


def main():
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.join(RESOURCES, "blocker")
    fails = []
    lists = {name: check_list(name, folder, fails) for name in LISTS}

    manifest_path = os.path.join(folder, "manifest.json")
    manifest = None
    if not os.path.isfile(manifest_path) or os.path.getsize(manifest_path) == 0:
        fails.append("manifest.json is missing or empty")
    else:
        with open(manifest_path, "rb") as handle:
            raw = handle.read()
        try:
            manifest = json.loads(raw.decode("utf-8"))
        except ValueError as error:
            fails.append("manifest.json does not parse: %s" % error)
    if manifest is not None:
        if raw != (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode("ascii", "replace"):
            fails.append("manifest.json is not in its fixed form (sorted keys, 2-space indent, trailing LF)")
        if not isinstance(manifest, dict) or sorted(manifest) != ["date", "lists", "sources", "version"]:
            fails.append("manifest.json: keys must be exactly date, lists, sources, version")
        else:
            version, sources = manifest["version"], manifest["sources"]
            if isinstance(version, bool) or not isinstance(version, int) or version < 1:
                fails.append("manifest.json: version must be an integer >= 1")
            if not isinstance(manifest["date"], str) or not re.match(r"^\d{4}-\d{2}-\d{2}$", manifest["date"]):
                fails.append("manifest.json: date must be YYYY-MM-DD")
            if not isinstance(sources, list) or not sources or not all(isinstance(s, str) and s for s in sources):
                fails.append("manifest.json: sources must be a non-empty list of strings")
            entries = manifest["lists"]
            if not isinstance(entries, dict) or sorted(entries) != sorted(LISTS):
                fails.append("manifest.json: lists must be exactly gambling and porn")
            else:
                for name in LISTS:
                    entry, (data, _keys) = entries[name], lists[name]
                    if not isinstance(entry, dict) or sorted(entry) != ["count", "file", "sha256"] or entry["file"] != name + ".txt":
                        fails.append("manifest.json: lists.%s must be {file: %s.txt, count, sha256}" % (name, name))
                    elif data is not None:
                        if entry["sha256"] != hashlib.sha256(data).hexdigest():
                            fails.append("%s.txt: sha256 differs from manifest.json (file changed by hand? rebuild)" % name)
                        if entry["count"] != data.count(b"\n"):
                            fails.append("%s.txt: %d lines, manifest.json says %r" % (name, data.count(b"\n"), entry["count"]))

    if not os.path.isfile(os.path.join(folder, "LICENSES.md")) or os.path.getsize(os.path.join(folder, "LICENSES.md")) == 0:
        fails.append("LICENSES.md is missing next to the lists (MIT notice of the porn list source)")

    gambling_keys = lists["gambling"][1]
    if gambling_keys is not None:
        with open(os.path.join(RESOURCES, "gambling-domains.json"), encoding="utf-8") as handle:
            curated = json.load(handle)["entries"]
        for entry in curated:
            domain = entry["domain"].lower()
            if entry["source"] in ("licensedCH", "lotteryCH") and not any(c in gambling_keys for c in [domain] + ancestors(domain)):
                fails.append("gambling.txt does not cover the licensed Swiss site %s" % domain)

    never = never_block()
    never_parents = {parent for domain in never for parent in ancestors(domain)}
    for name in LISTS:
        for key in sorted(lists[name][1] or ()):
            if key in never_parents or any(c in never for c in [key] + ancestors(key)):
                fails.append("%s.txt would block a never-block domain: %s" % (name, key))

    with open(os.path.join(ROOT, "apps", "ios", "project.yml"), encoding="utf-8") as handle:
        simulator_spec = handle.read()
    for needle in FORBIDDEN_IN_SIMULATOR_SPEC:
        if needle in simulator_spec:
            fails.append("apps/ios/project.yml mentions '%s': the Safari blocker extension belongs in project.screentime.yml only" % needle)

    if fails:
        for fail in fails:
            print("   FAIL: " + fail, file=sys.stderr)
        sys.exit(1)
    print("   lists ok: " + ", ".join("%s %d keys" % (name, len(lists[name][1])) for name in LISTS)
          + "; version %s, %s; sha256 match the manifest" % (manifest["version"], manifest["date"]))
    print("   project.yml has no Safari blocker extension")


if __name__ == "__main__":
    main()
