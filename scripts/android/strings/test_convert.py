"""python3 -m unittest discover -s scripts/android/strings"""

import copy
import json
import pathlib
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import convert  # noqa: E402
import names  # noqa: E402
import rules  # noqa: E402
import swift_usage  # noqa: E402
from texts import Arg, TextError, parse, to_resource  # noqa: E402

RES = "apps/android/app/src/main/res"
ANDROID = "<resources>{}</resources>"


def unit(text):
    return {"stringUnit": {"state": "translated", "value": text}}


def plural(one, other):
    return {"variations": {"plural": {"one": unit(one), "other": unit(other)}}}


class Project:
    """A tiny repository: catalogs, one Swift file per feature, hand-written Android texts."""

    def __init__(self, folder):
        self.root = pathlib.Path(folder)
        self.strings, self.block, self.swift = {}, {}, {"Modules/A.swift": ""}
        self.android = {"en": "", "de": ""}

    def add(self, key, en, de, swift=None, file="Modules/A.swift"):
        both = {lang: unit(text) if isinstance(text, str) else text for lang, text in (("en", en), ("de", de))}
        self.strings[key] = {"localizations": both}
        self.swift[file] = self.swift.get(file, "") + f'\nlet x = String(localized: "{swift or key}")'
        return self

    def write(self, path, text):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text, encoding="utf-8")

    def run(self, entries=(), android=None, old=None):
        for path, strings in ((convert.CATALOGS["app"][0], self.strings), (convert.CATALOGS["block"][0], self.block)):
            self.write(path, json.dumps({"sourceLanguage": "en", "strings": strings}))
        for path, code in self.swift.items():
            self.write(f"apps/ios/App/Sources/Features/{path}", code)
        for lang, folder in convert.DIRS.items():
            self.write(f"{RES}/{folder}/strings_android.xml", ANDROID.format(self.android[lang]))
        return convert.convert(self.root, {"entries": list(entries), "android": android or {}}, old or {})


class Case(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.project = Project(folder.name)

    def xml(self, result, lang="en", file=convert.APP_FILE):
        self.assertEqual(result.problems, [])
        return result.files[f"{RES}/{convert.DIRS[lang]}/{file}"]

    def assertProblem(self, result, part):
        self.assertTrue(any(part in p for p in result.problems), f"{part!r} not in {result.problems}")


class Texts(unittest.TestCase):
    def test_placeholders_become_positional_with_types(self):
        self.assertEqual(to_resource(parse("%@ has %lld"), True), "%1$s has %2$d")
        self.assertEqual(to_resource(parse("%2$lld von %1$@"), True), "%2$d von %1$s")

    def test_escaping(self):
        self.assertEqual(to_resource(parse("It's \"a\" & <b>\n\\"), False), "It\\'s \\\"a\\\" &amp; &lt;b&gt;\\n\\\\")
        self.assertEqual(to_resource(parse("@name"), False), "\\@name")
        self.assertEqual(to_resource(parse("?"), False), "\\?")
        self.assertEqual(to_resource(parse(" a  b "), False), '" a  b "')

    def test_percent_is_doubled_only_when_formatted(self):
        self.assertEqual(to_resource(parse("100%%"), False), "100%")
        self.assertEqual(to_resource(parse("%lld%%"), True), "%1$d%%")

    def test_bad_placeholders_fail(self):
        for text in ("50% off", "%f", "%1$@ and %@"):
            with self.assertRaises(TextError, msg=text):
                parse(text)

    def test_parse_merges_text(self):
        self.assertEqual(parse("a%%b%@"), ("a%b", Arg(1, "s")))


class Names(unittest.TestCase):
    def test_feature(self):
        features = "apps/ios/App/Sources/Features/"
        self.assertEqual(names.feature_of([features + "Help/A.swift"]), "help")
        self.assertEqual(names.feature_of([features + "Help/A.swift", features + "Squad/B.swift"]), "common")
        self.assertEqual(names.feature_of(["apps/ios/App/Sources/Components/C.swift"]), "common")
        self.assertEqual(names.feature_of(["apps/ios/Extensions/Shared/S.swift"]), "block")

    def test_slug(self):
        self.assertEqual(names.slug("You're offline."), "youre_offline")
        self.assertEqual(names.slug("%@ min"), "x_min")
        self.assertEqual(names.slug("%lld min"), "n_min")
        self.assertEqual(names.slug("%@ → %@"), "x_to_x")

    def test_collision_gets_a_number(self):
        self.assertEqual(names.name_for("Open.", "help", {"help_open", "help_open_2"}), "help_open_3")

    def test_push_collision_fails(self):
        with self.assertRaises(ValueError):
            names.name_for("push.a.b", "", {"push_a_b"})


class Swift(unittest.TestCase):
    def test_literals(self):
        hole = swift_usage.HOLE
        source = r'''
          // "comment"
          Text("Hi \(user.name(of: "x")) \u{2019}ok\"")
          let a = on ? "On" : "Off"
          let b = "A \(x ? "in" : "out")"
          let c = """
            Two
            lines
            """
        '''
        found = swift_usage.literals(source)
        for text in (f"Hi {hole} ’ok\"", "On", "Off", f"A {hole}", "in", "out", "Two\nlines"):
            self.assertIn(text, found)
        self.assertNotIn("comment", found)


class Convert(Case):
    def test_plain_text(self):
        result = self.project.add("Hi %@", "Hi %@", "Hallo %@", swift=r"Hi \(name)").run()
        self.assertIn('<string name="modules_hi_x">Hi %1$s</string>', self.xml(result))
        self.assertIn('<string name="modules_hi_x">Hallo %1$s</string>', self.xml(result, "de"))

    def test_plural(self):
        self.project.add("%lld days", plural("%lld day", "%lld days"), plural("%lld Tag", "%lld Tage"), swift=r"\(n) days")
        root = ET.fromstring(self.xml(self.project.run(), "de").encode())
        self.assertEqual([(i.get("quantity"), i.text) for i in root.find("plurals")], [("one", "%1$d Tag"), ("other", "%1$d Tage")])

    def test_substitution_becomes_plural_in_both_languages(self):
        en = unit("%1$lld of %#@arg2@") | {
            "substitutions": {"arg2": {"argNum": 2, "formatSpecifier": "lld"} | plural("%arg urge", "%arg urges")}
        }
        self.project.add("%lld of %lld urges", en, "%1$lld von %2$lld", swift=r"\(a) of \(b) urges")
        result = self.project.run()
        self.assertIn('<item quantity="one">%1$d of %2$d urge</item>', self.xml(result))
        self.assertIn("The quantity is argument 2.", self.xml(result))
        self.assertIn('<item quantity="one">%1$d von %2$d</item>', self.xml(result, "de"))

    def test_missing_german_fails(self):
        self.project.add("Hi", "Hi", "Hallo").strings["Hi"]["localizations"].pop("de")
        self.assertProblem(self.project.run(), "no de text")

    def test_placeholder_mismatch_fails(self):
        self.assertProblem(self.project.add("Hi %@", "Hi %@", "Hallo", swift=r"Hi \(n)").run(), "placeholders differ")
        self.assertProblem(self.project.add("No %lld", "No %lld", "Nr. %@", swift=r"No \(n)").run(), "placeholders differ")

    def test_sharp_s_fails(self):
        self.assertProblem(self.project.add("Great", "Great", "Groß").run(), "sharp s")

    def test_unused_key_fails(self):
        self.project.add("Hi", "Hi", "Hallo").swift["Modules/A.swift"] = ""
        self.assertProblem(self.project.run(), "no Swift file uses this key")

    def test_names_stay(self):
        old = {"app": {"Hi": "modules_old_name", "Gone": "modules_gone"}}
        result = self.project.add("Hi", "Hi", "Hallo").run(old=old)
        self.assertIn("modules_old_name", self.xml(result))
        self.assertNotIn("Gone", result.files["scripts/android/strings/names.json"])

    def test_new_key_does_not_take_an_old_name(self):
        self.project.add("Hi", "Hi", "Hallo").add("Hi!", "Hi!", "Hallo!")
        result = self.project.run(old={"app": {"Hi!": "modules_hi"}})
        self.assertIn('"Hi": "modules_hi_2"', result.files["scripts/android/strings/names.json"])

    def test_push_names(self):
        self.project.strings["push.sos.none"] = {"localizations": {"en": unit("%@ writes"), "de": unit("%@ schreibt")}}
        self.assertIn('name="push_sos_none"', self.xml(self.project.run(), file=convert.PUSH_FILE))

    def test_deterministic(self):
        self.project.add("B", "B", "B").add("A", "A", "A")
        first = self.project.run().files
        self.project.strings = dict(reversed(self.project.strings.items()))
        self.assertEqual(first, self.project.run().files)


class Overrides(Case):
    KEY = "Uses Screen Time"

    def setUp(self):
        super().setUp()
        self.project.add(self.KEY, self.KEY, "Nutzt Bildschirmzeit")

    def text(self, **more):
        return {"action": "text", "key": self.KEY, "en": "Uses a permission", "de": "Nutzt eine Berechtigung", "reason": "r"} | more

    def test_special_word_needs_a_decision(self):
        self.assertProblem(self.project.run(), "needs a decision in overrides.json (Screen Time)")

    def test_special_word_only_in_german(self):
        self.project.add("This phone", "This phone", "Dieses iPhone")
        self.assertProblem(self.project.run([self.text()]), "needs a decision in overrides.json (Apple device or system): 'This phone'")

    def test_text_gives_name_and_both_languages(self):
        result = self.project.run([self.text()])
        self.assertIn('<string name="modules_uses_a_permission">Uses a permission</string>', self.xml(result))
        self.assertIn("Nutzt eine Berechtigung", self.xml(result, "de"))

    def test_text_is_checked_too(self):
        self.assertProblem(self.project.run([self.text(en="Uses Face ID")]), "override text still names Apple service")
        self.assertProblem(self.project.run([self.text(de="Nutzt %1$s")]), "placeholders differ")
        both = {"en": "Uses %1$s", "de": "Nutzt %1$s"}
        self.assertProblem(self.project.run([self.text(**both)]), "override placeholders")
        self.assertEqual(self.project.run([self.text(**both, args=["s"])]).problems, [])

    def test_allow_and_needless_allow(self):
        self.assertEqual(self.project.run([{"action": "allow", "keys": [self.KEY], "reason": "r"}]).problems, [])
        self.project.add("Plain", "Plain", "Einfach")
        self.assertProblem(self.project.run([{"action": "allow", "keys": [self.KEY, "Plain"], "reason": "r"}]), "needless allow")

    def test_swap(self):
        entry = {"action": "swap", "keys": [self.KEY], "de": {"Bildschirmzeit": "Zugriff"}, "reason": "r", "keeps": ["Screen Time"]}
        self.assertIn("Nutzt Zugriff", self.xml(self.project.run([entry]), "de"))

    def test_drop(self):
        result = self.project.run([{"action": "drop", "keys": [self.KEY], "reason": "r"}])
        self.assertNotIn("modules_", self.xml(result))
        bad = {"action": "drop", "keys": [self.KEY], "reason": "r", "instead": "nope"}
        self.assertProblem(self.project.run([bad]), "`instead` names an unknown text")

    def test_orphans_doubles_and_missing_reason_fail(self):
        self.assertProblem(self.project.run([self.text(), self.text(key="Gone")]), "orphan override: no key 'Gone'")
        self.assertProblem(self.project.run([self.text(), self.text()]), "two overrides")
        self.assertProblem(self.project.run([self.text(reason=" ")]), "needs an action and a reason")
        self.assertProblem(self.project.run([self.text(), {"action": "allow", "match": ["push.*"], "reason": "r"}]), "nothing matches")

    def test_website_claim_fails_even_when_allowed(self):
        self.project.add("Blocks websites", "Blocks websites", "Sperrt Websites")
        entry = {"action": "allow", "keys": ["Blocks websites"], "reason": "r"}
        self.assertProblem(self.project.run([self.text(), entry]), "claims that websites are blocked")
        self.assertEqual(self.project.run([self.text(), entry | {"partner_phone": True}]).problems, [])


class Claims(unittest.TestCase):
    def test_claims(self):
        for text in (
            "It blocks gambling sites.", "Adult websites are blocked.", "Sperrt diese Website.", "Websites werden gesperrt.",
            "Never mind. It blocks websites.", "Webseiten sind gesperrt", "Glücksspielseiten sind gesperrt.",
            "Pornoseiten werden gesperrt.", "Sperrt Glücksspielseiten.", "Protects you from porn sites.",
            "Schützt dich vor Pornoseiten.", "Wir blockieren Internetseiten.", "Filtert jede Webseite.",
        ):
            self.assertTrue(rules.false_claim(text), text)
        for text in (
            "It can't block single websites.", "Websites sind nicht gesperrt.", "Browsers are blocked.",
            "Glücksspielseiten sind nicht gesperrt.", "Browser sind gesperrt.", "Seite 1 von 3", "Sperrt die Apps, die du auswählst.",
        ):
            self.assertFalse(rules.false_claim(text), text)

    def test_sos(self):
        self.assertIn("SOS", rules.flagged("Send SOS"))
        self.assertEqual(rules.flagged("SOS Spielsucht"), [])


class Handwritten(Case):
    def run_with(self, en, de, **more):
        self.project.android = {"en": en, "de": de}
        return self.project.run(**more)

    def test_good(self):
        text = '<string name="android_a">{}</string>'
        self.assertEqual(self.run_with(text.format("It\\'s %1$s"), text.format("Es ist %1$s")).problems, [])

    def test_bad(self):
        text = '<string name="android_a">{}</string>'
        for en, de, problem in (
            ("It's", "Es", "unescaped quote"),
            ("A %1$s", "A", "placeholders differ"),
            ("Street", "Straße", "sharp s"),
            ("Blocks websites", "Gut", "claims that websites are blocked"),
            ("Open Safari", "Los", "needs a reason under `android`"),
            ("", "Los", "is empty"),
        ):
            with self.subTest(en=en):
                self.assertProblem(self.run_with(text.format(en), text.format(de)), problem)
        self.assertProblem(self.run_with(text.format("A"), ""), "in one language only")
        self.assertProblem(self.run_with("", "", android={"android_x": "r"}), "orphan `android` entry")

    def test_feature_files_follow_the_same_rules(self):
        """strings_modules.xml and the other hand-written feature files: a later edit must not ship these."""
        text = '<string name="modules_android_a">{}</string>'
        for en, de, problem in (
            ("Street", "Straße", "sharp s"),
            ("Blocks all adult websites.", "Gut", "claims that websites are blocked"),
            ("Open Screen Time on your iPhone.", "Los", "needs a reason under `android`"),
        ):
            with self.subTest(en=en):
                for lang, said in (("en", en), ("de", de)):
                    self.project.write(f"{RES}/{convert.DIRS[lang]}/strings_modules.xml", ANDROID.format(text.format(said)))
                self.assertProblem(self.run_with("", ""), "strings_modules.xml: modules_android_a")
        self.project.write(f"{RES}/{convert.DIRS['de']}/strings_modules.xml", ANDROID.format(""))
        self.assertProblem(self.run_with("", ""), "in one language only")

    def test_generated_name_never_shadows_a_handwritten_one(self):
        text = '<string name="modules_hi">x</string>'
        self.project.add("Hi", "Hi", "Hallo")
        result = self.run_with(text, text)
        self.assertIn('"modules_hi_2"', self.xml(result))


class Repository(unittest.TestCase):
    """The committed files themselves."""

    def committed(self, name, file=convert.HANDWRITTEN):
        return {
            lang: convert.read_handwritten(convert.ROOT / RES / folder / file)[name][""]
            for lang, folder in convert.DIRS.items()
        }

    def assertSays(self, texts, en, de):
        self.assertIn(en, texts["en"])
        self.assertIn(de, texts["de"])

    def test_usage_access_is_fully_disclosed(self):
        """The permission shows every opened app, not only the picked ones (in-app disclosure before access)."""
        self.assertSays(self.committed("android_usage_why"), "for all apps", "bei allen Apps")
        privacy = self.committed("onboarding_sees_which_apps_you_pick_but_only", convert.APP_FILE)
        self.assertSays(privacy, "picked or not", "ausgewählt oder nicht")

    def test_battery_steps_fit_android_10_and_11(self):
        """“Unrestricted” exists only since Android 12."""
        self.assertSays(self.committed("android_battery_steps_api29_30"), "“Don\\'t optimize”", "«Nicht optimieren»")

    def test_stopped_app_text_names_the_silence_alarm(self):
        self.assertSays(self.committed("android_paused_partner_not_told"), "%1$d hours", "%1$d Stunden")

    def test_up_to_date(self):
        self.assertEqual(convert.main(["--check"]), 0)

    def test_stale_and_lost_names_are_found(self):
        overrides = json.loads((convert.HERE / "overrides.json").read_text(encoding="utf-8"))
        old = json.loads((convert.HERE / "names.json").read_text(encoding="utf-8"))
        shifted = copy.deepcopy(old)
        shifted["app"]["Close Get help"] = "help_other_name"
        result = convert.convert(convert.ROOT, overrides, shifted)
        self.assertEqual(result.problems, [])
        path = f"{RES}/values/{convert.APP_FILE}"
        self.assertNotEqual(result.files[path], (convert.ROOT / path).read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
