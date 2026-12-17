"""Stable Android names: `<feature>_<slug>` by the Swift file that uses the key, `push_*` for push texts."""

import re
import unicodedata

_PLACEHOLDER = re.compile(r"%(?:\d+\$)?(lld|@|d|s)")
_SYMBOLS = {"→": " to ", "+": " plus ", "·": " ", "&": " and ", "✕": " x "}
_FEATURES = "App/Sources/Features/"
MAX_WORDS = 7
MAX_LENGTH = 48


def feature_of(files: list[str]) -> str:
    """One feature folder gives its name; shared or general code gives `common`."""
    found = set()
    for path in files:
        if "/Extensions/" in path:
            found.add("block")
        elif _FEATURES in path:
            found.add(path.split(_FEATURES, 1)[1].split("/", 1)[0].lower())
        else:
            found.add("common")
    return found.pop() if len(found) == 1 else "common"


def _words(text: str) -> list[str]:
    for symbol, word in _SYMBOLS.items():
        text = text.replace(symbol, word)
    text = text.replace("’", "").replace("'", "")
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode()
    return re.findall(r"[a-z0-9]+", text.lower())


def slug(key: str, words: int = MAX_WORDS) -> str:
    found = _words(_PLACEHOLDER.sub(" ", key))
    if len(found) < 2:  # "%@ min" and "%lld min" need their placeholders to be readable and distinct
        found = _words(_PLACEHOLDER.sub(lambda m: " x " if m.group(1) in "@s" else " n ", key))
    out = ""
    for word in found[:words]:
        if out and len(out) + 1 + len(word) > MAX_LENGTH:
            break
        out = f"{out}_{word}" if out else word
    return out


def push_name(key: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", key.lower())


def name_for(key: str, feature: str, taken: set[str], text: str | None = None) -> str:
    """`text` is the Android wording, if it differs: a name must not speak of Apple where the text does not."""
    if key.startswith("push."):
        name = push_name(key)
        if name in taken:
            raise ValueError(f"push name collision: {name}")
        return name
    base = f"{feature}_{slug(text or key)}"
    if base not in taken:
        return base
    number = 2
    while f"{base}_{number}" in taken:
        number += 1
    return f"{base}_{number}"
