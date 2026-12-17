"""Words that need a decision on Android, and claims the Android app must never make."""

import re

_I = re.IGNORECASE

# Any hit in EN or DE needs an entry in overrides.json. Deliberately broad: a needless `allow` costs a line,
# a missed "Screen Time" costs trust.
WORDS = {
    "Screen Time": re.compile(r"screen[ -]?time|bildschirmzeit|family ?controls", _I),
    "Apple device or system": re.compile(r"iphone|ipad|\bios\b|\bios-|\bmac\b|macos", _I),
    "Apple service": re.compile(
        r"apple|face ?id|touch ?id|icloud|testflight|(?-i:App[ -]Store)|voiceover|\bsiri\b|sealed token|versiegelte", _I
    ),
    "Safari": re.compile(r"safari|allow extension|erweiterung erlauben|private browsing|privates surfen", _I),
    "Settings path": re.compile(
        r"\bsettings\b.*›|›.*\bsettings\b|einstellungen\b.*›|\b(?:in|open) settings\b"
        r"|in den einstellungen|einstellungen öffnen",
        _I,
    ),
    "Home Screen": re.compile(r"home[ -]?screen|home-bildschirm|control cent(?:er|re)|kontrollzentrum", _I),
    "website": re.compile(
        r"web ?sites?\b|websites?|webseiten?|\bsites?\b|pornoseiten|glücksspielseiten|web ?filter|web blocking"
        r"|adult filter|example\.com|every browser|jeder browser|gambling list|glücksspiel-liste|the list\b|die liste\b",
        _I,
    ),
    "category": re.compile(r"\bcategor|\bkategori", _I),
    "re-pick": re.compile(r"re-?pick|neu aus(?:zu)?wähl|neu auswähl|of each kind|one kind:", _I),
    "iOS word for notification": re.compile(r"\bmitteilung", _I),
    "iPhone build": re.compile(r"simulat|\bbuild\b|no third-party code|keinen code von dritten|open mail\b|^mail ", _I),
    "SOS": re.compile(r"\bSOS\b(?! Spielsucht)"),
}

# Never allowed in what ships, except in texts about the partner's phone, which may be an iPhone (`partner_phone`).
CLAIMS = re.compile(
    r"(?:block(?:s|ed|ing)?|shield(?:s|ed|ing)?|filter(?:s|ed|ing)?)\s+(?:\w+\s+){0,2}(?:web ?)?sites?\b"
    r"|(?:web ?)?sites?\b[^.,;]{0,20}\b(?:is|are)\s+(?:now\s+)?(?:blocked|filtered|shielded)"
    r"|protect(?:s|ed|ing)?\b[^.,;]{0,20}\bfrom\s+(?:\w+\s+){0,2}(?:web ?)?sites?\b"
    r"|(?:websites?|\w*seiten?)\s+(?:\w+\s+){0,3}(?:sperren|gesperrt|filtern|gefiltert|blockieren|blockiert|blocken|geblockt)\b"
    r"|\b(?:sperr(?:t|en)|filter(?:t|n)|blockier(?:t|en)|block(?:t|en))\s+(?:[\w-]+\s+){0,3}(?:[\w-]*websites?|\w*seiten?)\b"
    r"|\bschütz(?:t|en)\s+(?:\w+\s+){0,2}vor\s+(?:[\w-]+\s+){0,3}(?:[\w-]*websites?|\w*seiten?)\b",
    _I,
)
# An honest denial is the one way to name it.
DENIAL = re.compile(r"\b(?:not|never|can't|cannot|no|nicht|nie|keine)\b", _I)

SHARP_S = re.compile("[\u00df\u1e9e]")


def flagged(text: str) -> list[str]:
    return [label for label, pattern in WORDS.items() if pattern.search(text)]


def false_claim(text: str) -> bool:
    """True if a sentence says that websites are blocked."""
    return any(
        CLAIMS.search(sentence) and not DENIAL.search(sentence) for sentence in re.split(r"(?<=[.!?:])\s+|\n", text)
    )
