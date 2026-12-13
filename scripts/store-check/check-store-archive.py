#!/usr/bin/env python3
"""R2-3: check an Xcode archive before it is signed (CI `ios-sign-check`, via scripts/ci-sign-check.sh).

  check-store-archive.py <Ungoon.xcarchive> store       App Store archive ("Ungoon" scheme, Release)
  check-store-archive.py <Ungoon.xcarchive> store --require-policy   same, and an empty privacy policy URL fails
                                                        (ci-sign-check.sh passes it when uploading a store build)
  check-store-archive.py <Ungoon.xcarchive> testflight  TestFlight archive ("Ungoon TestFlight" scheme)
  check-store-archive.py --self-test                    fake archives, runs on Linux (scripts/verify.sh)

store: the archive was made by the "Ungoon" scheme; no TestFlight-only string (testflight-markers.txt) in any
binary of the app or its extensions; no placeholder (placeholders.txt) in a binary, a string table or the app's
Info.plist. An empty privacy policy address (UngoonPrivacyPolicyURL) is a warning until R2-12 sets it, and an
error with --require-policy (an uploaded store build without the T7 link risks App Review 5.1.1(i)).
testflight: the archive was made by the "Ungoon TestFlight" scheme and the app binary DOES contain every marker,
which proves the search still sees Swift string literals (otherwise a store pass would mean nothing).
Pure Python (plistlib), no Xcode tools, so it is tested on the NUC.
"""
import os
import plistlib
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SCHEMES = {"store": "Ungoon", "testflight": "Ungoon TestFlight"}
TABLE_SUFFIXES = (".strings", ".stringsdict", ".loctable")


def read_list(name):
    with open(os.path.join(HERE, name), encoding="utf-8") as f:
        return [line.rstrip("\n") for line in f if line.strip() and not line.startswith("#")]


def placeholder_patterns():
    """(binary-safe patterns, table-only patterns), compiled case-insensitive."""
    raw, tables = [], []
    for line in read_list("placeholders.txt"):
        if line.startswith("@tables "):
            tables.append(re.compile(line[len("@tables "):], re.I))
        else:
            raw.append(re.compile(line, re.I))
    return raw, tables


def flatten(value):
    """Every string inside a plist value (keys included)."""
    if isinstance(value, str):
        yield value
    elif isinstance(value, dict):
        for k, v in value.items():
            yield from flatten(k)
            yield from flatten(v)
    elif isinstance(value, list):
        for v in value:
            yield from flatten(v)


def bundle_executables(app):
    """(label, path) of the app's executable and each extension's executable."""
    out = []
    bundles = [app]
    plugins = os.path.join(app, "PlugIns")
    if os.path.isdir(plugins):
        bundles += [os.path.join(plugins, n) for n in sorted(os.listdir(plugins)) if n.endswith(".appex")]
    for b in bundles:
        with open(os.path.join(b, "Info.plist"), "rb") as f:
            exe = plistlib.load(f).get("CFBundleExecutable")
        path = os.path.join(b, exe or "")
        if not exe or not os.path.isfile(path):
            raise SystemExit(f"FAIL {os.path.basename(b)}: no executable")
        out.append((os.path.basename(b), path))
    return out


def check(archive, kind, require_policy=False):
    """Returns a list of failure lines (empty = pass); prints warnings."""
    errs = []
    with open(os.path.join(archive, "Info.plist"), "rb") as f:
        scheme = plistlib.load(f).get("SchemeName")
    if scheme != SCHEMES[kind]:
        errs.append(f"archive scheme is {scheme!r}, want {SCHEMES[kind]!r}")
    app = os.path.join(archive, "Products", "Applications", "Ungoon.app")
    if not os.path.isdir(app):
        return errs + ["no Products/Applications/Ungoon.app"]
    markers = read_list("testflight-markers.txt")
    exes = bundle_executables(app)
    blobs = {}
    for label, path in exes:
        with open(path, "rb") as f:
            blobs[label] = f.read()

    if kind == "testflight":
        main = blobs[exes[0][0]]
        for m in markers:
            if m.encode() not in main:
                errs.append(f"marker {m!r} not found in the TestFlight app binary: the search is blind")
        return errs

    for label, blob in blobs.items():
        for m in markers:
            if m.encode() in blob:
                errs.append(f"{label}: TestFlight-only string {m!r} is in the store build")
    raw, tables = placeholder_patterns()
    for label, blob in blobs.items():
        text = blob.decode("utf-8", "replace")
        for p in raw:
            if p.search(text):
                errs.append(f"{label}: placeholder /{p.pattern}/ in the binary")
    for root, _, files in os.walk(app):
        for name in files:
            if not name.endswith(TABLE_SUFFIXES) and name != "Info.plist":
                continue
            path = os.path.join(root, name)
            try:
                with open(path, "rb") as f:
                    values = list(flatten(plistlib.load(f)))
            except Exception:
                with open(path, "rb") as f:  # an old-style text .strings file
                    data = f.read()
                values = [data.decode("utf-16" if data[:2] in (b"\xff\xfe", b"\xfe\xff") else "utf-8", "replace")]
            rel = os.path.relpath(path, app)
            for v in values:
                for p in raw + tables:
                    if p.search(v):
                        errs.append(f"{rel}: placeholder /{p.pattern}/ in {v[:60]!r}")
    with open(os.path.join(app, "Info.plist"), "rb") as f:
        policy = plistlib.load(f).get("UngoonPrivacyPolicyURL", "")
    if not policy and require_policy:
        errs.append("UngoonPrivacyPolicyURL is empty: an uploaded store build must show the T7 privacy policy row "
                    "(App Review 5.1.1(i)). Set UNGOON_PRIVACY_POLICY_URL (project.yml, R2-12).")
    elif not policy:
        print("::warning::UngoonPrivacyPolicyURL is empty: the T7 privacy policy row is hidden. "
              "Set UNGOON_PRIVACY_POLICY_URL (project.yml) before App Review (R2-12).")
    elif not policy.startswith("https://"):
        errs.append(f"UngoonPrivacyPolicyURL is not https: {policy!r}")
    return errs


def main(argv):
    if argv[1:] == ["--self-test"]:
        return self_test()
    require_policy = len(argv) == 4 and argv[3] == "--require-policy" and argv[2] == "store"
    if len(argv) not in (3, 4) or argv[2] not in SCHEMES or (len(argv) == 4 and not require_policy):
        print(__doc__.strip().splitlines()[2], file=sys.stderr)
        return 2
    errs = check(argv[1], argv[2], require_policy)
    for e in errs:
        print(f"::error::{e}")
    if not errs:
        print(f"{argv[2]} archive check ok ({len(read_list('testflight-markers.txt'))} markers)")
    return 1 if errs else 0


def self_test():
    markers = read_list("testflight-markers.txt")

    def make(root, scheme, app_bytes, ext_bytes=b"\0ext\0", strings=None, policy=""):
        app = os.path.join(root, "Products", "Applications", "Ungoon.app")
        appex = os.path.join(app, "PlugIns", "ShieldAction.appex")
        os.makedirs(appex)
        os.makedirs(os.path.join(app, "en.lproj"))
        with open(os.path.join(root, "Info.plist"), "wb") as f:
            plistlib.dump({"SchemeName": scheme}, f)
        with open(os.path.join(app, "Info.plist"), "wb") as f:
            plistlib.dump({"CFBundleExecutable": "Ungoon", "UngoonPrivacyPolicyURL": policy}, f)
        with open(os.path.join(appex, "Info.plist"), "wb") as f:
            plistlib.dump({"CFBundleExecutable": "ShieldAction"}, f)
        with open(os.path.join(app, "Ungoon"), "wb") as f:
            f.write(app_bytes)
        with open(os.path.join(appex, "ShieldAction"), "wb") as f:
            f.write(ext_bytes)
        with open(os.path.join(app, "en.lproj", "Localizable.strings"), "wb") as f:
            plistlib.dump(strings or {"Privacy policy": "Privacy policy"}, f, fmt=plistlib.FMT_BINARY)

    tf_bin = b"\0".join([b"\xcf\xfa\xed\xfe"] + [m.encode() for m in markers] + [b"rest"])
    clean = b"\xcf\xfa\xed\xfe\0Settings\0Privacy policy\0TODO-ish lib text TODO\0"
    cases = [
        ("testflight archive with markers passes", "testflight", "Ungoon TestFlight", dict(app_bytes=tf_bin), True),
        ("testflight archive without markers fails", "testflight", "Ungoon TestFlight", dict(app_bytes=clean), False),
        ("clean store archive passes", "store", "Ungoon", dict(app_bytes=clean), True),
        ("store archive from the TestFlight scheme fails", "store", "Ungoon TestFlight", dict(app_bytes=clean), False),
        ("store archive with a marker fails", "store", "Ungoon", dict(app_bytes=clean + markers[0].encode()), False),
        ("marker in an extension fails", "store", "Ungoon",
         dict(app_bytes=clean, ext_bytes=markers[-1].encode()), False),
        ("placeholder in a binary fails", "store", "Ungoon",
         dict(app_bytes=clean + b"coming before release\0"), False),
        ("placeholder in a string table fails", "store", "Ungoon",
         dict(app_bytes=clean, strings={"x": "TBD"}), False),
        ("app-name token in a string table fails", "store", "Ungoon",
         dict(app_bytes=clean, strings={"x": "Open {{APP}}"}), False),
        ("http privacy URL fails", "store", "Ungoon", dict(app_bytes=clean, policy="http://example.org/p"), False),
        ("https privacy URL passes", "store", "Ungoon", dict(app_bytes=clean, policy="https://example.org/p"), True),
        ("empty privacy URL with --require-policy fails", "store", "Ungoon", dict(app_bytes=clean), False, True),
        ("https privacy URL with --require-policy passes", "store", "Ungoon",
         dict(app_bytes=clean, policy="https://example.org/p"), True, True),
    ]
    bad = 0
    with tempfile.TemporaryDirectory() as tmp:
        for i, (name, kind, scheme, kw, want_pass, *req) in enumerate(cases):
            root = os.path.join(tmp, f"a{i}.xcarchive")
            make(root, scheme, **kw)
            got_pass = not check(root, kind, bool(req and req[0]))
            ok = got_pass == want_pass
            bad += not ok
            print(("ok   " if ok else "FAIL ") + name)
    print(f"check-store-archive self-test: {len(cases) - bad}/{len(cases)} ok")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
