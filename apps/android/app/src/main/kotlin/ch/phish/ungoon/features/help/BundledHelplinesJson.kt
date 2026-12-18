package ch.phish.ungoon.features.help

/**
 * A copy of the bundled helpline file of the iPhone app (`apps/ios/App/Resources/helplines.json`, version 2).
 * `BundledHelplinesTest` fails when the two differ, so the copy cannot drift. Kept as code because only this feature
 * reads it and the app has no asset for it yet (see the report: it belongs in the build as an asset).
 */
internal const val BUNDLED_HELPLINES_JSON: String = """{
  "version": 2,
  "checked": "2026-12-05",
  "_sources": [
    "Re-check every entry against the operator's site before each release (PF-30); scripts/check-helplines-fresh.sh fails when 'checked' is older than 90 days.",
    "SOS Spielsucht: https://www.sos-spielsucht.ch/de/kontakt/ and https://www.sos-jeu.ch/ (0800 040 080, 24 h, free, anonymous). Ticino coverage of 0800 040 080 is UNVERIFIED (press only: tio.ch, rsi.ch).",
    "Die Dargebotene Hand: https://www.143.ch/de/ and https://www.143.ch/de/hilfe/faq/ (chat, mail, English line 0800 143 000 6-11 pm). Not labelled free: BAKOM lists 143 at up to CHF 0.20 per call (CHF 0.70 from a call box).",
    "Pro Juventute 147: https://www.147.ch/de/ and https://www.147.ch/de/beratung/whatsapp/ (WhatsApp wa.me/41800147000 daily 7:30-22:00, beratung@147.ch).",
    "SafeZone.ch: https://www.safezone.ch/ (online addiction counselling, BAG + Infodrog + cantons, free, anonymous, first reply within 3 working days).",
    "Emergency 144 ambulance, 112 European emergency number: https://www.ch.ch/en/safety-and-justice/emergencies-and-danger/ ; free per BAKOM."
  ],
  "helplines": [
    {
      "id": "sos-spielsucht",
      "name": "SOS Spielsucht",
      "purpose": {
        "en": "For gambling problems: talk to someone who knows them.",
        "de": "Bei Problemen mit Glücksspiel: Sprich mit jemandem, der sich damit auskennt."
      },
      "modules": ["social", "gaming", "gambling", "porn", "custom"],
      "primaryFor": ["gambling"],
      "channels": [
        { "kind": "phone", "phone": "0800040080", "phoneDisplay": "0800 040 080" },
        {
          "kind": "web",
          "url": "https://www.sos-spielsucht.ch/de/",
          "label": { "en": "Website (German)", "de": "Website (Deutsch)" },
          "languages": ["de"]
        },
        {
          "kind": "web",
          "url": "https://www.sos-jeu.ch/",
          "label": { "en": "Website (French)", "de": "Website (Französisch)" },
          "languages": ["fr"]
        }
      ],
      "hours": { "en": "24 h", "de": "24 h" },
      "free": true,
      "anonymous": true,
      "languages": ["de", "fr"]
    },
    {
      "id": "dargebotene-hand-143",
      "name": "Die Dargebotene Hand",
      "purpose": {
        "en": "Talk to someone now, about anything.",
        "de": "Sprich jetzt mit jemandem, über alles, was dich beschäftigt."
      },
      "modules": ["social", "gaming", "gambling", "porn", "custom"],
      "primaryFor": ["home", "social", "gaming", "porn", "custom"],
      "channels": [
        { "kind": "phone", "phone": "143", "phoneDisplay": "143" },
        {
          "kind": "phone",
          "phone": "0800143000",
          "phoneDisplay": "0800 143 000",
          "label": { "en": "English line", "de": "Auf Englisch" },
          "hours": { "en": "6–11 pm", "de": "18–23 Uhr" },
          "languages": ["en"]
        },
        { "kind": "chat", "url": "https://www.143.ch/hilfesuchende/hilfesuchende-kontakt#chat-beratung" },
        { "kind": "mail", "url": "https://www.143.ch/hilfesuchende/hilfesuchende-kontakt#mail-beratung" },
        { "kind": "web", "url": "https://www.143.ch/de/" }
      ],
      "hours": { "en": "Day and night", "de": "Tag und Nacht" },
      "free": false,
      "anonymous": true,
      "languages": ["de", "fr", "it", "en"]
    },
    {
      "id": "pro-juventute-147",
      "name": "Pro Juventute 147",
      "purpose": {
        "en": "Advice for young people, by phone, WhatsApp or mail.",
        "de": "Beratung für junge Menschen, per Telefon, WhatsApp oder Mail."
      },
      "audienceNote": { "en": "For young people", "de": "Für junge Menschen" },
      "modules": ["social", "gaming", "gambling", "porn", "custom"],
      "primaryFor": [],
      "channels": [
        { "kind": "phone", "phone": "147", "phoneDisplay": "147" },
        {
          "kind": "whatsapp",
          "url": "https://wa.me/41800147000",
          "hours": { "en": "Daily 7:30 am–10 pm", "de": "Täglich 7.30–22 Uhr" }
        },
        { "kind": "mail", "address": "beratung@147.ch" },
        { "kind": "web", "url": "https://www.147.ch/de/" }
      ],
      "hours": { "en": "Day and night", "de": "Rund um die Uhr" },
      "free": true,
      "anonymous": false,
      "languages": ["de"]
    },
    {
      "id": "safezone",
      "name": "SafeZone.ch",
      "purpose": {
        "en": "Prefer to write? Addiction counselling online.",
        "de": "Lieber schreiben? Suchtberatung online."
      },
      "modules": ["social", "gaming", "gambling", "porn", "custom"],
      "primaryFor": [],
      "channels": [
        { "kind": "web", "url": "https://www.safezone.ch/" }
      ],
      "hours": { "en": "Reply within 3 working days", "de": "Antwort innert 3 Arbeitstagen" },
      "free": true,
      "anonymous": true,
      "languages": ["de", "fr", "it"]
    }
  ],
  "emergency": {
    "channels": [
      {
        "kind": "phone",
        "phone": "144",
        "phoneDisplay": "144",
        "label": { "en": "Ambulance", "de": "Sanität" }
      },
      {
        "kind": "phone",
        "phone": "112",
        "phoneDisplay": "112",
        "label": { "en": "Emergency number", "de": "Notruf" }
      }
    ]
  }
}
"""
