# Android texts from the iPhone String Catalogs

`convert.py` (Python standard library only) turns the two String Catalogs of the iPhone app into Android resources.

```bash
scripts/android/strings/convert.py                       # write
scripts/android/strings/convert.py --check               # fail if stale or if any rule is broken
scripts/android/strings/convert.py --report changed.md   # also list every changed and dropped text
python3 -m unittest discover -s scripts/android/strings  # tests, includes --check
```

| File | What |
|---|---|
| `app/src/main/res/values{,-de}/strings_generated.xml` | app and block-screen texts (`block_*`); never edit |
| `app/src/main/res/values{,-de}/strings_push_generated.xml` | server push texts, `push.a.b` -> `push_a_b`; never edit |
| `app/src/main/res/values{,-de}/strings_android.xml` | hand-written texts only Android needs, `android_*` |
| `app/src/main/res/values{,-de}/strings_push_generic.xml` | hand-written push texts without arguments (`backend/android-push-keys.json`) |
| `names.json` | iPhone key -> Android name. Written by the converter, committed, so names never move |
| `overrides.json` | every decision about a text that does not fit Android |

**Finding a text:** search the English iPhone sentence in `names.json`. Not there: it is dropped; the entry in
`overrides.json` says why, and `instead` names the replacement.

**Names:** `<feature>_<slug>` by the Swift feature folder that uses the key; `common_` if several or shared code do. A name may be
improved by hand in `names.json` before code uses it; later runs keep it.

**Arguments:** positional, `%1$s` for `%@` and `%1$d` for `%lld` (pass an `Int` or `Long`). Plurals: the quantity is
argument 1, else a comment above the resource says which. Without arguments a text must not be formatted.

## Overrides
A word that only fits an iPhone (`rules.py`: Screen Time, Safari, iOS, Settings paths, websites, categories, ...) in
either language needs one of these, always with a `reason`:

| `action` | Use |
|---|---|
| `text` | new `en` and `de` with Android placeholders; `args` if they differ from the key's; `keeps` for special words left on purpose |
| `swap` | same text, only German words replaced (`de`: old -> new) |
| `drop` | not on Android; `instead` optional |
| `allow` | used as it is. `match` takes a pattern for push keys |

`partner_phone: true` marks texts about the partner's phone, which may be an iPhone. Only those may speak of blocked
websites. The check knows the common wordings, not every one: still read a text before you allow it. Special words in `strings_android.xml` need a reason under `android`.

**New iPhone text:** run the converter, decide what it asks for, commit the resources and `names.json` together.
