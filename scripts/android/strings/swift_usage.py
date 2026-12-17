"""Finds which Swift file uses which String Catalog key.

Xcode derives the key from the literal: `Text("Hi \\(name)")` becomes `Hi %@`. The value type behind an
interpolation is not visible in the source, so literals and keys are compared with every placeholder as a wildcard.
"""

import functools
import pathlib
import re

HOLE = "\x00"
_KEY_SPEC = re.compile(r"%(?:\d+\$)?(?:lld|@|d)")
_ESCAPES = {"n": "\n", "t": "\t", '"': '"', "\\": "\\", "'": "'", "0": "\0"}


def shape_of_key(key: str) -> str:
    """The key with each placeholder replaced by the wildcard."""
    return _KEY_SPEC.sub(HOLE, key).replace("%%", "%")


def _skip_interpolation(src: str, i: int) -> int:
    """`i` is just after `\\(`; returns the index just after the matching `)`."""
    depth = 1
    while i < len(src) and depth:
        c = src[i]
        if c == '"':
            _, i = _read_literal(src, i + 1)
            continue
        depth += (c == "(") - (c == ")")
        i += 1
    return i


def _read_literal(src: str, i: int, end: str = '"') -> tuple[str, int]:
    """Reads a string literal whose opening quote ends at `i`; returns its shape and the index after it."""
    out = []
    while i < len(src) and not src.startswith(end, i):
        c = src[i]
        if c == "\\":
            n = src[i + 1 : i + 2]
            if n == "(":
                out.append(HOLE)
                i = _skip_interpolation(src, i + 2)
                continue
            if n == "u":
                m = re.match(r"\\u\{([0-9a-fA-F]+)\}", src[i:])
                if m:
                    out.append(chr(int(m.group(1), 16)))
                    i += m.end()
                    continue
            if n == "\n":  # line continuation in """ literals
                i += 2
                while src[i : i + 1] in (" ", "\t"):
                    i += 1
                continue
            out.append(_ESCAPES.get(n, n))
            i += 2
            continue
        if c == "\n" and end == '"':
            break  # not a literal after all
        out.append(c)
        i += 1
    return "".join(out), i + len(end)


@functools.cache  # the tests convert the whole repository twice
def literals(src: str) -> frozenset[str]:
    """Shapes of all string literals of a Swift source, also those nested in interpolations."""
    found: set[str] = set()
    i = 0
    while i < len(src):
        if src.startswith("//", i):
            i = src.find("\n", i)
            if i < 0:
                break
        elif src.startswith("/*", i):
            i = src.find("*/", i) + 2
            if i < 2:
                break
        elif src.startswith('"""', i):
            text, stop = _read_literal(src, i + 3, '"""')
            lines = text.split("\n")[1:]
            indent = len(lines[-1]) if lines and not lines[-1].strip() else 0
            found.add("\n".join(line[indent:] for line in lines[:-1]))
            i = stop
        elif src[i] == '"':
            text, stop = _read_literal(src, i + 1)
            found.add(text)
            # Literals inside `\( … )` (ternaries, nested String(localized:)) count too.
            inner = src[i + 1 : stop - 1]
            for m in re.finditer(r"\\\(", inner):
                end = _skip_interpolation(inner, m.end())
                found |= literals(inner[m.end() : end])
            i = stop
        else:
            i += 1
    return frozenset(found)


def usage(roots: list[pathlib.Path], base: pathlib.Path, skip: str = "\0") -> dict[str, list[str]]:
    """shape -> sorted repo-relative Swift files containing it."""
    result: dict[str, list[str]] = {}
    for root in roots:
        for path in sorted(root.rglob("*.swift")):
            if skip in path.as_posix():
                continue
            for shape in literals(path.read_text(encoding="utf-8")):
                result.setdefault(shape, []).append(path.relative_to(base).as_posix())
    return {shape: sorted(set(files)) for shape, files in result.items()}
