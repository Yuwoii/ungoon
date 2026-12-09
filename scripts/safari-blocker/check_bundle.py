#!/usr/bin/env python3
"""verify.sh check: the bundled Safari blocker lists match their manifest (note 09 §5.1 step 7, §6.3).

    python3 -I scripts/safari-blocker/check_bundle.py [BUNDLE_DIR]   (default apps/ios/App/Resources/blocker)

Fails (exit 1) when a file named in manifest.json is missing, empty, or its sha256 / byte size / line count differs;
when a list line is not a normalised domain (lowercase ASCII, Punycode, no 'www.', valid labels); when a list is not
sorted + unique or a key's parent is also listed; or when the folder holds a file the manifest does not name.
"""
import hashlib
import importlib.util
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("safari_build", os.path.join(HERE, "build.py"))
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)


def check(directory):
    errors = []
    path = os.path.join(directory, build.MANIFEST)
    if not os.path.isfile(path):
        return [f"{path} missing"]
    manifest = build.read_json(path)
    if manifest.get("format") != build.MANIFEST_FORMAT:
        errors.append(f"manifest format {manifest.get('format')} != {build.MANIFEST_FORMAT}")
    named = {build.MANIFEST}
    for category in build.CATEGORIES:
        entry = manifest.get("lists", {}).get(category)
        if not entry:
            errors.append(f"manifest has no '{category}' list")
            continue
        named.add(entry["file"])
        file_path = os.path.join(directory, entry["file"])
        if not os.path.isfile(file_path):
            errors.append(f"{entry['file']} missing")
            continue
        data = build.read_bytes(file_path)
        if not data:
            errors.append(f"{entry['file']} is empty")
            continue
        if hashlib.sha256(data).hexdigest() != entry["sha256"]:
            errors.append(f"{entry['file']}: sha256 does not match manifest.json")
        if len(data) != entry["bytes"]:
            errors.append(f"{entry['file']}: {len(data)} bytes, manifest says {entry['bytes']}")
        try:
            text = data.decode("ascii")
        except UnicodeDecodeError:
            errors.append(f"{entry['file']}: not ASCII")
            continue
        if not text.endswith("\n") or "\r" in text:
            errors.append(f"{entry['file']}: must be LF lines with a final newline")
        lines = text.split("\n")[:-1]
        if len(lines) != entry["count"]:
            errors.append(f"{entry['file']}: {len(lines)} lines, manifest says {entry['count']}")
        bad = [line for line in lines if build.normalise(line) != line]
        if bad:
            errors.append(f"{entry['file']}: {len(bad)} non-normalised lines, e.g. {bad[:3]}")
        if lines != sorted(set(lines)):
            errors.append(f"{entry['file']}: not sorted + unique")
        keys = set(lines)
        nested = [d for d in lines if any(p in keys for p in build.parents(d))]
        if nested:
            errors.append(f"{entry['file']}: {len(nested)} keys whose parent is listed, e.g. {nested[:3]}")
    for name, entry in manifest.get("notices", {}).items():
        named.add(name)
        file_path = os.path.join(directory, name)
        if not os.path.isfile(file_path):
            errors.append(f"{name} missing")
        elif hashlib.sha256(build.read_bytes(file_path)).hexdigest() != entry["sha256"]:
            errors.append(f"{name}: sha256 does not match manifest.json")
    extra = sorted(set(os.listdir(directory)) - named)
    if extra:
        errors.append(f"files not named in manifest.json: {extra}")
    return errors


def main():
    directory = sys.argv[1] if len(sys.argv) > 1 else build.BUNDLE
    errors = check(directory)
    for error in errors:
        print(f"FAIL: {error}", file=sys.stderr)
    if errors:
        sys.exit(1)
    m = build.read_json(os.path.join(directory, build.MANIFEST))
    print(f"blocker lists v{m['version']} ({m['date']}): "
          + ", ".join(f"{c} {m['lists'][c]['count']:,}" for c in build.CATEGORIES) + "; sha256 match manifest")


if __name__ == "__main__":
    main()
