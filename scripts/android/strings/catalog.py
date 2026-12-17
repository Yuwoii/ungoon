"""Reads an Xcode String Catalog."""

import json
import pathlib

from texts import Arg, Message, TextError, parse

LANGS = ("en", "de")


def _unit(node: dict, key: str, lang: str) -> str:
    unit = node.get("stringUnit", {})
    value = unit.get("value", "")
    if not value.strip():
        raise TextError(f"no {lang} text: {key!r}")
    if unit.get("state") != "translated":
        raise TextError(f"{lang} text is not marked translated: {key!r}")
    return value


def _plural_forms(variations: dict, key: str, lang: str) -> dict:
    if list(variations) != ["plural"] or set(variations["plural"]) != {"one", "other"}:
        raise TextError(f"unsupported variation in {lang}: {key!r}")
    return variations["plural"]


def read_message(node: dict | None, key: str, lang: str) -> Message:
    if not node:
        raise TextError(f"no {lang} text: {key!r}")
    if "variations" in node:
        forms = {q: parse(_unit(n, key, lang)) for q, n in _plural_forms(node["variations"], key, lang).items()}
        msg = Message(forms)
        counts = [i for i, t in sorted(msg.args.items()) if t == "d"]
        if len(counts) != 1:
            raise TextError(f"cannot tell which argument is the quantity: {key!r}")
        msg.count = counts[0]
        return msg
    text = _unit(node, key, lang)
    subs = node.get("substitutions", {})
    if not subs:
        return Message({"": parse(text)})
    if len(subs) != 1:
        raise TextError(f"more than one substitution: {key!r}")
    ((name, sub),) = subs.items()
    if sub["formatSpecifier"] != "lld":
        raise TextError(f"substitution is not a number: {key!r}")
    arg = Arg(sub["argNum"], "d")
    units = _plural_forms(sub["variations"], key, lang)
    forms = {q: parse(text, {name: parse(_unit(n, key, lang), arg=arg)}) for q, n in units.items()}
    return Message(forms, count=arg.index)


def read_catalog(path: pathlib.Path) -> tuple[dict[str, dict[str, Message]], list[str]]:
    """key -> language -> message, and the problems found."""
    result: dict[str, dict[str, Message]] = {}
    problems: list[str] = []
    data = json.loads(path.read_text(encoding="utf-8"))
    for key, entry in sorted(data["strings"].items()):
        try:
            found = {lang: read_message(entry.get("localizations", {}).get(lang), key, lang) for lang in LANGS}
            align_plurals(found)
            result[key] = found
        except TextError as error:
            problems.append(f"{path.name}: {error}")
    return result, problems


def align_plurals(found: dict[str, Message]) -> None:
    """Android needs the same resource type in both languages: repeat a plain text for both quantities."""
    en, de = found["en"], found["de"]
    if en.is_plural == de.is_plural:
        return
    plural, single = (en, de) if en.is_plural else (de, en)
    single.forms = {"one": single.forms[""], "other": single.forms[""]}
    single.count = plural.count
