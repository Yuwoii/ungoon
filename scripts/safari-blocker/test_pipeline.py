#!/usr/bin/env python3
"""Tests for the Safari blocker list pipeline (note 09 §10 "Pipeline"). Stdlib unittest, no network.

    python3 -I scripts/safari-blocker/test_pipeline.py
"""
import hashlib
import importlib.util
import json
import os
import shutil
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, file))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


build = load("safari_build", "build.py")
check_bundle = load("safari_check_bundle", "check_bundle.py")

CURATED = [e["domain"] for e in build.read_json(build.CURATED)["entries"]]
CONFIG = {
    "parse_min": {"esbk": 1, "gespa": 1},
    "bounds": {"porn": {"min": 3, "max": 100, "max_change": 0.10},
               "gambling": {"min": 3, "max": 100, "max_change": 0.15}},
}


class Fixture:
    """A fake fetch.sh work dir plus reviewed files in a temp dir."""

    def __init__(self, root, porn=None, esbk=None, gespa=None, never="", remove="", keep="", redirects=""):
        self.work = os.path.join(root, "work")
        self.reviewed = os.path.join(root, "reviewed")
        raw = os.path.join(self.work, "raw")
        os.makedirs(os.path.join(raw, "gambling"))
        os.makedirs(self.reviewed)
        porn = porn if porn is not None else ["pornsite.com", "www.pornsite.com", "cdn.pornsite.com", "other-x.net",
                                              "bücher-porn.de", "1.2.3.4", "localhost"]
        esbk = esbk if esbk is not None else ["casino-a.com", "casino-b.net"]
        gespa = gespa if gespa is not None else ["gespa-only.com"] + CURATED
        files = {
            "porn.hosts": "# comment\n" + "".join(f"0.0.0.0 {d}\n" for d in porn),
            "porn-license.txt": "MIT test notice\n",
            "psl.dat": "// psl\ncom\nnet\nde\nch\nblogspot.com\n*.ck\n!www.ck\n",
            "tranco.csv": "1,google.com\n2,pornsite.com\n",
            "gambling/esbk.txt": "ESBK header\n" + "".join(f"   {d}      24.11.2026\n" for d in esbk),
            "gambling/gespa_blocklist.txt": "#Serial: 1\n" + "".join(d + "\n" for d in gespa),
            "gambling/esbk.pdf": "pdf",
        }
        sources = []
        for name, text in files.items():
            with open(os.path.join(raw, name), "w", encoding="utf-8") as f:
                f.write(text)
            sources.append({"id": name, "url": "test://" + name, "file": name, "note": "test",
                            "sha256": hashlib.sha256(text.encode()).hexdigest()})
        with open(os.path.join(raw, "sources.json"), "w") as f:
            json.dump({"fetched": "2026-12-09", "sources": sources}, f)
        for name, text in (("never-block.txt", never), ("remove.txt", remove), ("keep.txt", keep),
                           ("redirects.txt", redirects)):
            with open(os.path.join(self.reviewed, name), "w", encoding="utf-8") as f:
                f.write(text)

    def run(self, previous=None, accept=False):
        return build.build(self.work, previous, accept, config=CONFIG, reviewed=self.reviewed)

    def read(self, name):
        return build.read_bytes(os.path.join(self.work, "out", name))


class NormaliseTests(unittest.TestCase):
    def test_normalise(self):
        cases = {
            "WWW.Bet365.COM.": "bet365.com",
            "bücher.de": "xn--bcher-kva.de",
            "  m.Example.CH ": "m.example.ch",
            "1.2.3.4": None, "en": None, "a_b.com": None, "-a.com": None, "a-.com": None,
            "www.sex": None, "http://x.com": None, "*.x.com": None, "x." + "a" * 64 + ".com": None,
        }
        for raw, expected in cases.items():
            self.assertEqual(build.normalise(raw), expected, raw)

    def test_transliterated_twin(self):
        self.assertEqual(build.transliterated("xn--bcher-kva.de"), "buecher.de")
        self.assertIsNone(build.transliterated("plain.de"))

    def test_drop_children_and_public_suffix(self):
        self.assertEqual(build.drop_children({"a.com", "b.a.com", "c.b.a.com", "x.net"}), {"a.com", "x.net"})
        psl = ({"com", "blogspot.com"}, {"ck"}, {"www.ck"})
        self.assertTrue(build.is_public_suffix("blogspot.com", psl))
        self.assertTrue(build.is_public_suffix("foo.ck", psl))
        self.assertFalse(build.is_public_suffix("www.ck", psl))
        self.assertFalse(build.is_public_suffix("me.blogspot.com", psl))


class BuildTests(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp()

    def tearDown(self):
        shutil.rmtree(self.root)

    def fixture(self, name="f", **kwargs):
        return Fixture(os.path.join(self.root, name), **kwargs)

    def test_happy_path_format(self):
        f = self.fixture(redirects="pornsite.com pornsite-new.com porn test\n")
        fails, _, out = f.run()
        self.assertEqual(fails, [])
        porn = f.read("porn.txt").decode().split("\n")
        self.assertEqual(porn, ["other-x.net", "pornsite-new.com", "pornsite.com", "xn--bcher-porn-9db.de", ""])
        gambling = f.read("gambling.txt").decode().splitlines()
        self.assertEqual(gambling, sorted(set(gambling)))
        self.assertIn("casino-a.com", gambling)
        manifest = json.loads(f.read("manifest.json"))
        self.assertEqual(manifest["version"], 1)
        self.assertEqual(manifest["lists"]["porn"]["sha256"], hashlib.sha256(f.read("porn.txt")).hexdigest())
        self.assertEqual(check_bundle.check(out), [])

    def test_deterministic_bytes(self):
        a, b = self.fixture("a"), self.fixture("b")
        a.run()
        b.run()
        for name in ("porn.txt", "gambling.txt", "manifest.json", "porn-license.txt"):
            self.assertEqual(a.read(name), b.read(name), name)

    def test_version_kept_when_unchanged_and_bumped_on_change(self):
        a = self.fixture("a")
        _, _, out = a.run()
        b = self.fixture("b")
        b.run(previous=out)
        self.assertEqual(json.loads(b.read("manifest.json"))["version"], 1)
        self.assertEqual(a.read("manifest.json"), b.read("manifest.json"))
        c = self.fixture("c", porn=["pornsite.com", "other-x.net", "bücher-porn.de", "new-one.com"])
        fails, _, _ = c.run(previous=out, accept=True)
        self.assertEqual(fails, [])
        self.assertEqual(json.loads(c.read("manifest.json"))["version"], 2)

    def test_never_block_guard_fails_loudly(self):
        f = self.fixture(porn=["pornsite.com", "other-x.net", "google.com", "porn.reddit.com", "z.com"],
                         never="google.com search\nreddit.com social\n")
        fails, card, out = f.run()
        self.assertTrue(any("google.com" in x for x in fails))
        self.assertTrue(any("porn.reddit.com" in x for x in fails))
        self.assertFalse(os.listdir(out), "nothing may be written on failure")
        self.assertIn("FAILED", card)

    def test_parent_of_never_block_fails(self):
        f = self.fixture(porn=["pornsite.com", "other-x.net", "co.example-isp.com", "z.com"],
                         never="mail.co.example-isp.com mail\n")
        fails, _, _ = f.run()
        self.assertTrue(any("blocks never-block" in x for x in fails))

    def test_keep_and_remove_resolve_conflicts(self):
        f = self.fixture(porn=["pornsite.com", "other-x.net", "porn.reddit.com", "m.vk.com", "a.m.vk.com", "z.com"],
                         never="reddit.com social\nvk.com social\n",
                         keep="porn.reddit.com adult section\n", remove="m.vk.com porn mobile site\n")
        fails, _, _ = f.run()
        self.assertEqual(fails, [])
        porn = f.read("porn.txt").decode().split()
        self.assertIn("porn.reddit.com", porn)
        self.assertNotIn("m.vk.com", porn)
        self.assertNotIn("a.m.vk.com", porn, "a removal also drops its subdomains")

    def test_public_suffix_fails(self):
        f = self.fixture(porn=["pornsite.com", "other-x.net", "blogspot.com", "z.com"])
        fails, _, _ = f.run()
        self.assertTrue(any("public suffix" in x for x in fails))

    def test_count_bounds(self):
        f = self.fixture(porn=["only.com"])
        fails, _, _ = f.run()
        self.assertTrue(any("outside the guard" in x for x in fails))

    def test_curated_swiss_keys_required(self):
        curated_licensed = [e["domain"] for e in build.read_json(build.CURATED)["entries"] if e["source"] == "licensedCH"]
        f = self.fixture(remove=f"{curated_licensed[0]} gambling test\n")
        fails, _, _ = f.run()
        self.assertTrue(any("curated licensedCH" in x for x in fails))

    def test_diff_guard(self):
        a = self.fixture("a", porn=[f"site{i}.com" for i in range(20)])
        _, _, out = a.run()
        b = self.fixture("b", porn=[f"site{i}.com" for i in range(25)])
        fails, card, _ = b.run(previous=out)
        self.assertTrue(any("guard ±10%" in x for x in fails))
        self.assertIn("added sample", card)
        fails, _, _ = b.run(previous=out, accept=True)
        self.assertEqual(fails, [])

    def test_incomplete_or_changed_fetch_refused(self):
        f = self.fixture()
        os.remove(os.path.join(f.work, "raw", "sources.json"))
        with self.assertRaises(SystemExit):
            f.run()
        g = self.fixture("g")
        with open(os.path.join(g.work, "raw", "porn.hosts"), "a") as h:
            h.write("0.0.0.0 injected.com\n")
        with self.assertRaises(SystemExit):
            g.run()

    def test_check_bundle_detects_tampering(self):
        f = self.fixture()
        _, _, out = f.run()
        with open(os.path.join(out, "porn.txt"), "a") as h:
            h.write("zzz.com\n")
        errors = check_bundle.check(out)
        self.assertTrue(any("sha256" in e for e in errors))
        open(os.path.join(out, "stray.txt"), "w").close()
        self.assertTrue(any("not named" in e for e in check_bundle.check(out)))


if __name__ == "__main__":
    unittest.main(verbosity=1)
