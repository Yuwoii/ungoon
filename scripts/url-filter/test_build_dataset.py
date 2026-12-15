#!/usr/bin/env python3
"""Tests for build-dataset.py (lane U, U2). Stdlib unittest, no network, temp dirs only.

  python3 -I scripts/url-filter/test_build_dataset.py
"""

import contextlib
import hashlib
import io
import importlib.util
import json
import os
import shutil
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("build_dataset", os.path.join(HERE, "build-dataset.py"))
BD = importlib.util.module_from_spec(spec)
spec.loader.exec_module(BD)
_main = BD.main


def quiet_main(argv):
    """BD.main without its progress and FAIL lines (verify.sh shows only the unittest summary)."""
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
        return _main(argv)


BD.main = quiet_main

PSL = os.path.join(HERE, "testdata", "psl-excerpt.dat")
REASONS = {"invalid", "idna-ambiguous", "unknown-tld", "public-suffix"}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read_tsv(name):
    rows = []
    with open(os.path.join(HERE, "testdata", name), encoding="utf-8") as handle:
        for line in handle:
            line = line.rstrip("\n")
            if line and not line.startswith("#"):
                rows.append(line.split("\t"))
    return rows


class Fixture:
    """A Safari list folder in a temp dir, as the Safari pipeline writes it."""

    def __init__(self, lists):
        self.root = tempfile.mkdtemp(prefix="url-filter-test-")
        self.lists = os.path.join(self.root, "blocker")
        os.makedirs(self.lists)
        self.write(lists)

    def write(self, lists, version=3, date="2026-12-09", tamper=None):
        manifest = {"date": date, "lists": {}, "sources": ["test"], "version": version}
        for name, keys in lists.items():
            data = BD.lines_bytes(keys)
            with open(os.path.join(self.lists, name + ".txt"), "wb") as handle:
                handle.write(data + (tamper.encode() if tamper == name else b""))
            manifest["lists"][name] = {"count": len(keys), "file": name + ".txt", "sha256": sha(data)}
        with open(os.path.join(self.lists, "manifest.json"), "w") as handle:
            json.dump(manifest, handle, indent=2, sort_keys=True)

    def build(self, work="w1", version=1, previous=None, expect_ok=True, first_dataset=False):
        argv = ["build", os.path.join(self.root, work), "--version", str(version), "--lists", self.lists,
                "--psl", PSL, "--psl-sha256", sha(open(PSL, "rb").read()), "--psl-min-rules", "1"]
        if previous:
            argv += ["--previous", os.path.join(self.root, previous)]
        if first_dataset:
            argv += ["--first-dataset"]
        code = BD.main(argv)
        if expect_ok:
            assert code == 0, "build failed"
        return code

    def out(self, work="w1"):
        return os.path.join(self.root, work, "out")

    def read(self, path, work="w1"):
        with open(os.path.join(self.out(work), path), "rb") as handle:
            return handle.read()

    def close(self):
        shutil.rmtree(self.root, ignore_errors=True)


BASE = {"gambling": ["bet365.com", "loro.ch", "xn--bcher-kva.de"], "porn": ["example.co.uk", "foo.github.io"]}


class VectorTests(unittest.TestCase):
    def test_host_vectors_match_the_pipeline_normaliser(self):
        psl = BD.load_psl(PSL, minimum_rules=1)
        rows = read_tsv("host-vectors.tsv")
        self.assertGreater(len(rows), 40)
        for raw, expected in rows:
            key, reason = BD.url_filter_key(raw, psl)
            if expected.startswith("!"):
                self.assertIn(expected[1:], REASONS)
                self.assertIsNone(key, raw)
                self.assertEqual(reason, expected[1:], raw)
            else:
                self.assertEqual(key, expected, raw)

    def test_punycode_vectors_match_pythons_codec(self):
        for text, encoded in read_tsv("punycode-vectors.tsv"):
            self.assertEqual(text.encode("punycode").decode("ascii"), encoded)
            self.assertEqual(encoded.encode("ascii").decode("punycode"), text)

    def test_bad_xn_labels_are_refused(self):
        psl = BD.load_psl(PSL, minimum_rules=1)
        self.assertEqual(BD.url_filter_key("xn--abc.com", psl), (None, "invalid"))  # decodes to control characters
        self.assertEqual(BD.url_filter_key("xn--999999999999.com", psl), (None, "invalid"))  # not Punycode
        self.assertEqual(BD.url_filter_key("xn--zca.com", psl), (None, "invalid"))  # ß, a deviation
        self.assertEqual(BD.url_filter_key("xn--ab-7tb.com", psl), (None, "invalid"))  # starts with U+0301
        self.assertEqual(BD.url_filter_key("xn--bcher-kva.de", psl), ("xn--bcher-kva.de", None))

    def test_canaries_match_ungooncore(self):
        swift = os.path.join(HERE, "..", "..", "apps", "ios", "Packages", "UngoonCore", "Sources", "UngoonCore",
                             "UrlFilter", "UrlFilterKeys.swift")
        text = open(swift, encoding="utf-8").read()
        self.assertIn("canaries = [%s]" % ", ".join('"%s"' % c for c in BD.read_canaries()), text)

    def test_bloom_parameters(self):
        bits, hashes = BD.bloom_parameters(46165)
        self.assertEqual(bits % 8, 0)
        self.assertEqual(hashes, 17)
        self.assertLess(bits // 8, 200_000)  # note 08 §5: about 0.2 MB at 47k keys
        self.assertEqual(BD.bloom_parameters(0), BD.bloom_parameters(1))


class BuildTests(unittest.TestCase):
    def setUp(self):
        self.fx = Fixture(BASE)

    def tearDown(self):
        self.fx.close()

    def test_build_writes_every_output_and_verifies(self):
        self.fx.build()
        manifest = json.loads(self.fx.read("manifest.json"))
        self.assertEqual(manifest["pir"]["shardCount"], 1)
        self.assertEqual(manifest["source"]["safariListVersion"], 3)
        self.assertEqual(manifest["date"], "2026-12-09")
        pir = self.fx.read("pir/keys.txt").decode().split()
        self.assertEqual(pir, sorted(set(sum(BASE.values(), [])) | set(BD.read_canaries())))
        gambling = self.fx.read("bloom/gambling.txt").decode().split()
        self.assertIn("apple.com/url-filter-test", gambling)
        self.assertNotIn("foo.github.io", gambling)
        self.assertIn('keyword: "bet365.com"\n  value: "1"', self.fx.read("pir/input.txtpb").decode())
        self.assertIn("co.uk", self.fx.read("device/public_suffix_list.dat").decode().split("\n"))
        self.assertNotIn("//", self.fx.read("device/public_suffix_list.dat").decode().replace(
            "// ===BEGIN ICANN DOMAINS===", "").replace("// ===END ICANN DOMAINS===", ""))
        self.assertEqual(BD.main(["verify", os.path.join(self.fx.root, "w1")]), 0)
        self.assertTrue(os.path.exists(os.path.join(self.fx.root, "w1", "size-report.md")))

    def test_build_is_deterministic(self):
        self.fx.build("a")
        self.fx.build("b")
        for path in ("SHA256SUMS", "manifest.json", "pir/input.txtpb", "bloom/porn.txt"):
            self.assertEqual(self.fx.read(path, "a"), self.fx.read(path, "b"), path)

    def test_list_checksum_mismatch_stops_the_build(self):
        self.fx.write(BASE, tamper="porn")
        self.assertEqual(self.fx.build(expect_ok=False), 1)
        self.assertFalse(os.path.exists(self.fx.out()))

    def test_psl_pin_mismatch_stops_the_build(self):
        argv = ["build", os.path.join(self.fx.root, "w1"), "--version", "1", "--lists", self.fx.lists,
                "--psl", PSL, "--psl-sha256", "0" * 64, "--psl-min-rules", "1"]
        self.assertEqual(BD.main(argv), 1)

    def test_non_canonical_key_stops_the_build(self):
        for bad in (["www.bet365.com"], ["co.uk"], ["bet365.com", "m.bet365.com"]):
            self.fx.write({"gambling": bad, "porn": ["foo.github.io"]})
            self.assertEqual(self.fx.build(expect_ok=False), 1, bad)

    def test_disallowed_xn_key_is_dropped_and_reported(self):
        self.fx.write({"gambling": ["bet365.com"], "porn": ["foo.github.io", "xn--se-sha.com"]})
        self.fx.build()
        self.assertNotIn("xn--se-sha.com", self.fx.read("pir/keys.txt").decode().split())
        manifest = json.loads(self.fx.read("manifest.json"))
        self.assertEqual(manifest["pir"]["droppedNotIdna2008"], 1)
        report = open(os.path.join(self.fx.root, "w1", "size-report.md")).read()
        self.assertIn("`xn--se-sha.com` (porn)", report)

    def test_work_dir_inside_the_repo_is_refused(self):
        argv = ["build", os.path.join(HERE, "out-test"), "--version", "1", "--lists", self.fx.lists,
                "--psl", PSL, "--psl-sha256", sha(open(PSL, "rb").read()), "--psl-min-rules", "1"]
        self.assertEqual(BD.main(argv), 1)
        self.assertFalse(os.path.exists(os.path.join(HERE, "out-test")))

    def test_previous_keys_stay_in_pir_unless_allowlisted(self):
        self.fx.write({"gambling": ["bet365.com", "gone-casino.com"], "porn": ["foo.github.io"]})
        self.fx.build("v1", version=1)
        # A key the next list drops stays in PIR (older apps still ship it in their Bloom filter).
        self.fx.write({"gambling": ["bet365.com"], "porn": ["foo.github.io"]})
        self.fx.build("v2", version=2, previous="v1")
        pir = self.fx.read("pir/keys.txt", "v2").decode().split()
        self.assertIn("gone-casino.com", pir)
        self.assertNotIn("gone-casino.com", self.fx.read("bloom/gambling.txt", "v2").decode().split())
        manifest = json.loads(self.fx.read("manifest.json", "v2"))
        self.assertEqual(manifest["pir"]["retainedFromPrevious"], 1)
        self.assertEqual(manifest["source"]["previousVersion"], 1)
        # The version must go up.
        self.assertEqual(self.fx.build("v3", version=2, previous="v2", expect_ok=False), 1)

    def test_later_version_without_previous_is_refused(self):
        # Without --previous the superset rule cannot run (note 08 §5 step 9): refuse instead of dropping keys.
        self.assertEqual(self.fx.build("v2", version=2, expect_ok=False), 1)
        self.assertFalse(os.path.exists(os.path.join(self.fx.root, "v2", "out", "manifest.json")))
        self.fx.build("v2", version=2, first_dataset=True)
        self.fx.build("v1", version=1)
        self.assertEqual(self.fx.build("v3", version=3, previous="v1", first_dataset=True, expect_ok=False), 1)

    def test_allowlisted_previous_key_leaves_pir(self):
        psl = BD.load_psl(PSL, minimum_rules=1)
        sites = [d for d, scope in sorted(BD.read_allowlist().items())
                 if scope == "site" and BD.url_filter_key(d, psl)[0] == d]
        self.assertTrue(sites, "allowlist.tsv has a site row valid under the test PSL")
        site = sites[0]
        self.fx.write({"gambling": sorted(["bet365.com", site]), "porn": ["foo.github.io"]})
        self.fx.build("v1", version=1)
        self.fx.write({"gambling": ["bet365.com"], "porn": ["foo.github.io"]})
        self.fx.build("v2", version=2, previous="v1")
        self.assertNotIn(site, self.fx.read("pir/keys.txt", "v2").decode().split())
        self.assertEqual(json.loads(self.fx.read("manifest.json", "v2"))["pir"]["removedByAllowlist"], 1)

    def test_verify_catches_a_bloom_key_missing_from_pir(self):
        self.fx.build()
        out = self.fx.out()
        files = {}
        for base, _dirs, names in os.walk(out):
            for name in names:
                path = os.path.join(base, name)
                files[os.path.relpath(path, out)] = open(path, "rb").read()
        files["bloom/porn.txt"] = BD.lines_bytes(sorted(files["bloom/porn.txt"].decode().split() + ["zz-new.com"]))
        problems = BD.check_dataset(files)
        self.assertTrue(any("silent bypass" in p for p in problems), problems)
        self.assertTrue(any("SHA256SUMS" in p for p in problems), problems)

    def test_verify_catches_a_shard_count_change(self):
        self.fx.build()
        path = os.path.join(self.fx.out(), "manifest.json")
        manifest = json.loads(open(path).read())
        manifest["pir"]["shardCount"] = 4
        with open(path, "w") as handle:
            json.dump(manifest, handle)
        self.assertEqual(BD.main(["verify", os.path.join(self.fx.root, "w1")]), 1)


if __name__ == "__main__":
    unittest.main(verbosity=1)
