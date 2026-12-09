# Licences of the bundled website lists

`porn.txt`, `gambling.txt` and `manifest.json` in this folder are built by `scripts/safari-blocker/pipeline.py`.
They stay on the phone: the lists are read by the app and by Safari's content blocker and are never sent anywhere.

## porn.txt

Built from Sinfonietta's "pornography-hosts" file as mirrored in StevenBlack/hosts
(`extensions/porn/sinfonietta/hosts`, pinned commit in `manifest.json` → `sources`). Changes made here: hosts
normalised (lowercase, Punycode, `www.` removed), subdomains of listed domains dropped, invalid entries dropped,
well-known general sites removed. Both projects are under the MIT License:

```
The MIT License (MIT)

Copyright (c) 2016 Sinfonietta

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

```
The MIT License (MIT)

Copyright © 2026 Steven Black

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the “Software”), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
of the Software, and to permit persons to whom the Software is furnished to do
so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

## gambling.txt

Built from the two official Swiss blocklists of online gambling offers that are not licensed in Switzerland, plus
the licensed Swiss sites picked by hand in `gambling-domains.json` (the Gambling module blocks all gambling):

- ESBK / CFMJ (Federal Gaming Board), "Sperrliste" PDF, Art. 86 BGS. Source URL in `manifest.json`.
- Gespa (Swiss Gambling Supervisory Authority), `gespa_blocklist.txt`, signature checked (RSA / SHA-256, pinned key).

Both lists are official rulings published by Swiss authorities. Reuse is very likely free under Art. 5 of the
Swiss Copyright Act (URG). This is our reading, not legal advice from counsel.

## Not in the app

The Public Suffix List (MPL-2.0) and the Tranco top-sites list are used only while the lists are built, as guards.
Nothing of them is bundled. No GPL-licensed list (HaGeZi, OISD) is used.
