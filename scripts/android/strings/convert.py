#!/usr/bin/env python3
"""Turns the iPhone app's String Catalogs into Android string resources (EN + DE).

  convert.py            write the resources and names.json
  convert.py --check    fail if they are stale (also runs every check below)
  convert.py --report F also write the list of changed and dropped texts to F

Fails on: a missing language, placeholders that differ between the languages, a word that only makes sense on an
iPhone (rules.py) without a decision in overrides.json, an override without its key, a claim that websites are
blocked, a sharp s, a name collision. See README.md.
"""

import argparse
import fnmatch
import json
import pathlib
import re
import sys
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field

import names
import rules
import swift_usage
from catalog import LANGS, read_catalog
from texts import Message, Resource, TextError, parse, plain, render

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
RES = pathlib.Path("apps/android/app/src/main/res")
DIRS = {"en": "values", "de": "values-de"}
CATALOGS = {  # id -> (catalog, Swift sources that use it)
    "app": ("apps/ios/App/Resources/Localizable.xcstrings", ["apps/ios/App/Sources"]),
    "block": ("apps/ios/Extensions/Shared/Localizable.xcstrings", ["apps/ios/Extensions"]),
}
HANDWRITTEN = "strings_android.xml"
HANDWRITTEN_PUSH = "strings_push_generic.xml"  # argument-free push texts, checked like HANDWRITTEN
APP_FILE = "strings_generated.xml"
PUSH_FILE = "strings_push_generated.xml"


@dataclass
class Result:
    files: dict[str, str] = field(default_factory=dict)  # repo-relative path -> content
    problems: list[str] = field(default_factory=list)
    resources: list[Resource] = field(default_factory=list)
    changed: list[tuple] = field(default_factory=list)  # (key, reason, {lang: (old, new)}, signature changed)
    dropped: list[tuple] = field(default_factory=list)  # (key, reason, instead, {lang: old})
    allowed: int = 0


def text_of(msg: Message) -> str:
    return "\n".join(plain(seg) for _, seg in sorted(msg.forms.items(), reverse=True))


def load_overrides(data: dict, catalogs: dict, problems: list[str]) -> dict[tuple[str, str], dict]:
    """(catalog, key) -> entry; every key must exist and appear once."""
    found: dict[tuple[str, str], dict] = {}
    for entry in data["entries"]:
        cat = entry.get("catalog", "app")
        if entry.get("action") not in ("text", "swap", "drop", "allow") or not entry.get("reason", "").strip():
            problems.append(f"override needs an action and a reason: {entry}")
            continue
        keys = list(entry.get("keys", [])) or ([entry["key"]] if "key" in entry else [])
        for pattern in entry.get("match", []):
            hits = [
                k
                for k in catalogs[cat]
                if fnmatch.fnmatchcase(k, pattern) and any(rules.flagged(text_of(m)) for m in catalogs[cat][k].values())
            ]
            if not hits:
                problems.append(f"orphan override: nothing matches {pattern!r}")
            keys += hits
        for key in keys:
            if key not in catalogs[cat]:
                problems.append(f"orphan override: no key {key!r} in catalog {cat}")
            elif (cat, key) in found:
                problems.append(f"two overrides for {key!r}")
            else:
                found[cat, key] = entry
    return found


def override_message(value, count: int | None) -> Message:
    if isinstance(value, dict):
        if set(value) != {"one", "other"}:
            raise TextError("a plural needs exactly one and other")
        return Message({q: parse(t) for q, t in value.items()}, count=count or 1)
    return Message({"": parse(value)})


def swapped(found: dict[str, Message], words: dict[str, str]) -> dict[str, Message]:
    """The same texts with German words replaced, for `swap` entries."""

    def swap(segments):
        out = []
        for seg in segments:
            for old, new in words.items():
                seg = seg.replace(old, new) if isinstance(seg, str) else seg
            out.append(seg)
        return tuple(out)

    de = found["de"]
    return {"en": found["en"], "de": Message({q: swap(s) for q, s in de.forms.items()}, de.count)}


def check_args(key: str, en: Message, de: Message) -> None:
    if en.args != de.args:
        raise TextError(f"placeholders differ between en {en.args} and de {de.args}: {key!r}")
    if en.args and sorted(en.args) != list(range(1, len(en.args) + 1)):
        raise TextError(f"placeholder numbers have a gap: {key!r}")
    for msg in (en, de):
        if msg.is_plural and Message({"": msg.forms["other"]}).args != msg.args:
            raise TextError(f"the 'other' form misses a placeholder: {key!r}")


def build_resource(key: str, found: dict[str, Message], entry: dict | None, result: Result) -> Resource | None:
    """Applies the override and all text checks; None means: not on Android."""
    old = {lang: text_of(found[lang]) for lang in LANGS}
    flags = sorted({f for text in (key if not key.startswith("push.") else "", *old.values()) for f in rules.flagged(text)})
    action = entry["action"] if entry else None
    use = "push" if key.startswith("push.") else "as_is"
    new = found
    if action == "drop":
        result.dropped.append((key, entry["reason"], entry.get("instead"), old))
        return None
    if action in ("text", "swap"):
        if action == "text":
            new = {lang: override_message(entry[lang], found["en"].count) for lang in LANGS}
        else:
            new = swapped(found, entry["de"])
        if {lang: text_of(new[lang]) for lang in LANGS} == old:
            raise TextError(f"override changes nothing: {key!r}")
        declared = {i + 1: t for i, t in enumerate(entry["args"])} if "args" in entry else found["en"].args
        if new["en"].args != declared:
            raise TextError(f"override placeholders are {new['en'].args}, expected {declared}: {key!r}")
        left = sorted({f for lang in LANGS for f in rules.flagged(text_of(new[lang]))} - set(entry.get("keeps", [])))
        if left:
            raise TextError(f"override text still names {', '.join(left)} (add to `keeps` if meant): {key!r}")
        if use == "as_is":
            use = "android_text"
        signature = new["en"].args != found["en"].args
        result.changed.append((key, entry["reason"], {lang: (old[lang], text_of(new[lang])) for lang in LANGS}, signature))
    elif action == "allow":
        if not flags:
            raise TextError(f"needless allow, no special word in {key!r}")
        result.allowed += 1
    elif flags:
        raise TextError(f"needs a decision in overrides.json ({', '.join(flags)}): {key!r} | {old['de']!r}")
    for lang in LANGS:
        text = text_of(new[lang])
        if rules.SHARP_S.search(text):
            raise TextError(f"sharp s in {lang}: {key!r}")
        if not (entry or {}).get("partner_phone") and rules.false_claim(text):
            raise TextError(f"{lang} text claims that websites are blocked: {text!r}")
    check_args(key, new["en"], new["de"])
    wording = plain(new["en"].forms.get("other") or new["en"].forms[""]) if action == "text" else None
    return Resource("", new["en"], new["de"], use, key, wording)


def read_handwritten(path: pathlib.Path) -> dict[str, dict[str, str]]:
    """name -> {quantity or "": raw text}. Also rejects an unescaped apostrophe, which aapt2 drops silently."""
    found: dict[str, dict[str, str]] = {}
    for node in ET.parse(path).getroot():
        if node.tag not in ("string", "plurals"):
            raise TextError(f"{path.name}: unsupported element {node.tag}")
        name = node.get("name")
        if name in found:
            raise TextError(f"{path.name}: {name} appears twice")
        items = {i.get("quantity"): i.text or "" for i in node} if node.tag == "plurals" else {"": node.text or ""}
        for text in items.values():
            if re.search(r"(?<!\\)['\"]", text):
                raise TextError(f"{path.name}: unescaped quote in {name}")
            if not text.strip():
                raise TextError(f"{path.name}: {name} is empty")
        found[name] = items
    return found


def read_own(root: pathlib.Path, lang: str) -> dict[str, dict[str, str]]:
    """All hand-written texts of one language."""
    found = read_handwritten(root / RES / DIRS[lang] / HANDWRITTEN)
    push = root / RES / DIRS[lang] / HANDWRITTEN_PUSH
    for name, items in (read_handwritten(push) if push.exists() else {}).items():
        if name in found:
            raise TextError(f"{HANDWRITTEN_PUSH}: {name} is also in {HANDWRITTEN}")
        found[name] = items
    return found


def unescaped(text: str) -> str:
    return re.sub(r"\\(['\"@?])", r"\1", text).replace("\\n", "\n")


def check_handwritten(root: pathlib.Path, allowed: dict[str, str], problems: list[str]) -> set[str]:
    paths = {lang: root / RES / DIRS[lang] / HANDWRITTEN for lang in LANGS}
    if not all(p.exists() for p in paths.values()):
        problems.append(f"{HANDWRITTEN} is missing in {' or '.join(DIRS.values())}")
        return set()
    try:
        texts = {lang: read_own(root, lang) for lang in LANGS}
    except (TextError, ET.ParseError) as error:
        problems.append(str(error))
        return set()
    for name in sorted(set(texts["en"]) ^ set(texts["de"])):
        problems.append(f"{HANDWRITTEN}: {name} is in one language only")
    used = set()
    for name in sorted(set(texts["en"]) & set(texts["de"])):
        try:
            msgs = {lang: Message({q: parse(unescaped(t)) for q, t in texts[lang][name].items()}) for lang in LANGS}
            if set(msgs["en"].forms) != set(msgs["de"].forms):
                raise TextError("plural in one language only")
            check_args(name, msgs["en"], msgs["de"])
            joined = "\n".join(text_of(m) for m in msgs.values())
            if rules.SHARP_S.search(joined):
                raise TextError("sharp s")
            if any(rules.false_claim(text_of(m)) for m in msgs.values()):
                raise TextError("claims that websites are blocked")
            flags = rules.flagged(joined)
            if flags and name not in allowed:
                raise TextError(f"needs a reason under `android` in overrides.json ({', '.join(flags)})")
            if flags:
                used.add(name)
        except TextError as error:
            problems.append(f"{HANDWRITTEN}: {name}: {error}")
    used |= check_feature_files(root, allowed, problems)
    problems += [f"orphan `android` entry in overrides.json: {name}" for name in sorted(set(allowed) - used)]
    return set(texts["en"])


def feature_files(root: pathlib.Path) -> list[str]:
    """The other hand-written files (strings_settings.xml, strings_modules.xml, ...): every strings_*.xml in values/
    that is neither generated nor one of the two above."""
    skip = {HANDWRITTEN, HANDWRITTEN_PUSH, APP_FILE, PUSH_FILE}
    return sorted(p.name for p in (root / RES / DIRS["en"]).glob("strings_*.xml") if p.name not in skip)


def check_feature_files(root: pathlib.Path, allowed: dict[str, str], problems: list[str]) -> set[str]:
    """The same text rules as for HANDWRITTEN: no sharp s, no website-blocking claim, iPhone words only with a reason.
    Returns the names whose words needed their `android` entry."""
    used = set()
    for file in feature_files(root):
        try:
            texts = {lang: read_handwritten(root / RES / DIRS[lang] / file) for lang in LANGS}
        except (TextError, ET.ParseError, FileNotFoundError) as error:
            problems.append(f"{file}: {error}")
            continue
        fixed = {n.get("name") for n in ET.parse(root / RES / DIRS["en"] / file).getroot() if n.get("translatable") == "false"}
        for name in sorted((set(texts["en"]) ^ set(texts["de"])) - fixed):
            problems.append(f"{file}: {name} is in one language only")
        for name in sorted(set(texts["en"]) & set(texts["de"])):
            said = {lang: "\n".join(unescaped(t) for t in texts[lang][name].values()) for lang in LANGS}
            joined = "\n".join(said.values())
            if rules.SHARP_S.search(joined):
                problems.append(f"{file}: {name}: sharp s")
            if any(rules.false_claim(t) for t in said.values()):
                problems.append(f"{file}: {name}: claims that websites are blocked")
            flags = rules.flagged(joined)
            if flags and name not in allowed:
                problems.append(f"{file}: {name}: needs a reason under `android` in overrides.json ({', '.join(flags)})")
            if flags:
                used.add(name)
    return used


def assign_names(resources: dict, usage: dict, old: dict, reserved: set[str], problems: list[str]) -> dict[str, dict[str, str]]:
    """Keeps every name of an earlier run; new keys get the next free one."""
    result: dict[str, dict[str, str]] = {cat: {} for cat in CATALOGS}
    taken = set(reserved)
    for cat, key in resources:
        name = old.get(cat, {}).get(key)
        if name:
            if name in taken:
                problems.append(f"name collision: {name}")
            taken.add(name)
            result[cat][key] = name
    for cat, key in resources:
        if key in result[cat]:
            continue
        files = usage[cat].get(swift_usage.shape_of_key(key), [])
        if not files and not key.startswith("push."):
            problems.append(f"no Swift file uses this key, drop it with a reason: {key!r}")
            continue
        try:
            name = names.name_for(key, names.feature_of(files), taken, resources[cat, key].wording)
        except ValueError as error:
            problems.append(str(error))
            continue
        taken.add(name)
        result[cat][key] = name
    return {cat: dict(sorted(found.items())) for cat, found in result.items()}


def convert(root: pathlib.Path, overrides: dict, old_names: dict) -> Result:
    result = Result()
    catalogs, usage = {}, {}
    for cat, (path, sources) in CATALOGS.items():
        catalogs[cat], problems = read_catalog(root / path)
        result.problems += problems
        usage[cat] = swift_usage.usage([root / s for s in sources], root, skip="/Previews/")
    entries = load_overrides(overrides, catalogs, result.problems)
    resources: dict[tuple[str, str], Resource] = {}
    for cat, found in catalogs.items():
        for key, messages in found.items():
            try:
                res = build_resource(key, messages, entries.get((cat, key)), result)
                if res:
                    resources[cat, key] = res
            except TextError as error:
                result.problems.append(str(error))
    reserved = check_handwritten(root, overrides.get("android", {}), result.problems) | {"app_name"}
    mapping = assign_names(resources, usage, old_names, reserved, result.problems)
    for (cat, key), res in resources.items():
        res.name = mapping[cat].get(key, "")
    result.resources = [r for r in resources.values() if r.name]
    known = {r.name for r in result.resources} | reserved
    for key, _, instead, _ in result.dropped:
        if instead and instead not in known:
            result.problems.append(f"`instead` names an unknown text {instead!r} for {key!r}")
    app = [r for r in result.resources if r.use != "push"]
    push = [r for r in result.resources if r.use == "push"]
    for lang in LANGS:
        folder = RES / DIRS[lang]
        result.files[f"{folder}/{APP_FILE}"] = render(app, lang, "the iPhone app's String Catalogs")
        result.files[f"{folder}/{PUSH_FILE}"] = render(push, lang, "the push.* keys of the iPhone app")
    result.files[(HERE / "names.json").relative_to(ROOT).as_posix()] = (
        json.dumps(mapping, ensure_ascii=False, indent=1) + "\n"
    )
    return result


def report(result: Result, root: pathlib.Path) -> str:
    def cell(text: str) -> str:
        return text.replace("|", "\\|").replace("\n", " / ")

    by_key = {r.key: r.name for r in result.resources}
    lines = ["## Changed texts (iPhone -> Android)", ""]
    for key, reason, langs, signature in result.changed:
        lines.append(f"**{by_key.get(key, '?')}** {cell(reason)}{' (placeholders changed)' if signature else ''}")
        for lang, (old, new) in langs.items():
            lines.append(f"- {lang.upper()} old: {cell(old)}")
            lines.append(f"- {lang.upper()} new: {cell(new)}")
        lines.append("")
    lines += ["## Dropped: not on Android", "", "| iPhone text (EN) | Reason | Instead |", "|---|---|---|"]
    lines += [f"| {cell(old['en'])} | {cell(reason)} | {instead or ''} |" for _, reason, instead, old in result.dropped]
    own = {lang: read_own(root, lang) for lang in LANGS}
    lines += ["", "## New: only on Android", "", "| Name | EN | DE |", "|---|---|---|"]
    for name in own["en"]:
        en, de = (cell(unescaped(" / ".join(own[lang][name].values()))) for lang in LANGS)
        lines.append(f"| {name} | {en} | {de} |")
    return "\n".join(lines) + "\n"


def summary(result: Result) -> str:
    uses = {use: sum(r.use == use for r in result.resources) for use in ("as_is", "android_text", "push")}
    return (
        f"{uses['as_is']} as is, {uses['android_text']} with Android text, {len(result.dropped)} dropped, "
        f"{uses['push']} push ({result.allowed} texts keep a special word on purpose)"
    )


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--report", type=pathlib.Path)
    options = parser.parse_args(argv)
    overrides = json.loads((HERE / "overrides.json").read_text(encoding="utf-8"))
    names_file = HERE / "names.json"
    old_names = json.loads(names_file.read_text(encoding="utf-8")) if names_file.exists() else {}
    result = convert(ROOT, overrides, old_names)
    if options.check:
        for path, content in result.files.items():
            file = ROOT / path
            if not file.exists() or file.read_text(encoding="utf-8") != content:
                result.problems.append(f"stale, run scripts/android/strings/convert.py: {path}")
    if result.problems:
        for problem in result.problems:
            print(f"  {problem}", file=sys.stderr)
        print(f"FAIL: {len(result.problems)} problem(s) with the Android texts", file=sys.stderr)
        return 1
    if not options.check:
        for path, content in result.files.items():
            file = ROOT / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(content, encoding="utf-8")
    if options.report:
        options.report.write_text(report(result, ROOT), encoding="utf-8")
    print(f"Android texts {'are up to date' if options.check else 'written'}: {summary(result)}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
