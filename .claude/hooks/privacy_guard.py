"""Brief D7 privacy guard (see privacy-guard.sh). Simple identifier matching, tuned to be robust, not clever.

Scope: backend/, api/ and the client side of the boundary (CLIENT_DIRS). camelCase Swift names are matched
after snake-casing, so `appName`, `bundleIdentifier`, `webDomain` block and `domain`, `url` warn."""
import json
import os
import re
import sys

# Block: names that can only exist to carry app/site identity, browsing data or screenshots.
STRONG = re.compile(
    r"^(?:.*_)?(?:bundle_id|bundle_ids|bundle_identifier|app_name|app_names|application_name|app_identity|"
    r"app_identifier|application_token|application_tokens|app_token|app_tokens|category_token|category_tokens|"
    r"activity_token|activity_tokens|activity_category|web_domain|web_domains|domain_name|domain_names|"
    r"blocked_app|blocked_apps|blocked_site|blocked_sites|blocked_domain|blocked_domains|blocked_url|blocked_urls|"
    r"opened_app|opened_apps|opened_site|opened_sites|visited_url|visited_urls|visited_site|visited_sites|"
    r"browsing|browsing_history|browsing_data|history_url|history_urls|screenshot|screenshots|screen_capture|"
    r"screen_recording|app_usage|usage_by_app|per_app_usage|site_name|hostname|hostnames|family_activity_selection)"
    r"(?:_.*)?$"
)
# Warn: names that often (not always) carry identity. Annotate legit uses with "privacy-ok: <reason>".
WEAK = re.compile(
    r"^(?:.*_)?(?:url|urls|uri|uris|host|hosts|domain|domains|site|sites|website|websites|package_name|"
    r"app_id|app_ids|category|categories|selection|selections)(?:_.*)?$"
)
SKIP_EXT = {".md", ".markdown", ".txt"}
# Infrastructure names that match WEAK but never describe the user's apps or sites.
SAFE = {"supabase_url", "api_url", "db_url", "studio_url", "jwks_url", "apns_host", "server_url", "servers_url"}


def snake(name: str) -> str:
    s = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", name)
    return s.replace("-", "_").lower()


# Client half of the D7 boundary: the outbound payload types and the app's backend services (PR-1, PR-2).
CLIENT_DIRS = (
    "apps/ios/Packages/UngoonCore/Sources/UngoonCore/Privacy",
    "apps/ios/App/Sources/Services",
    "apps/android/core/src/main/kotlin/ch/phish/ungoon/core/privacy",
    "apps/android/data/src/main",
)


def in_scope(path: str) -> bool:
    p = "/" + path.replace(os.sep, "/").lstrip("/")
    if os.path.splitext(p)[1].lower() in SKIP_EXT:
        return False
    if any(f"/{d}/" in p for d in CLIENT_DIRS):
        return True
    return "/backend/" in p or "/api/" in p or p.startswith(("/backend/", "/api/"))


def strip_noise(text: str, path: str) -> list[str]:
    """Drop comments, SQL string literals and YAML prose (description/summary/title) before matching."""
    ext = os.path.splitext(path)[1].lower()
    lines, out = text.splitlines(), []
    prose_indent = None
    for raw in lines:
        if "privacy-ok:" in raw:
            out.append("")
            continue
        line = raw
        if ext in (".yaml", ".yml"):
            indent = len(line) - len(line.lstrip())
            if prose_indent is not None:
                if line.strip() == "" or indent > prose_indent:
                    out.append("")
                    continue
                prose_indent = None
            m = re.match(r"^(\s*)(?:-\s*)?(description|summary|title|example)\s*:\s*(.*)$", line)
            if m:
                if m.group(3).strip()[:1] in ("|", ">"):
                    prose_indent = len(m.group(1))
                out.append("")
                continue
            line = re.sub(r"(^|\s)#.*$", "", line)
        elif ext in (".toml",):
            line = re.sub(r"(^|\s)#.*$", "", line)
        elif ext == ".sql":
            line = re.sub(r"'(?:[^']|'')*'", "''", line)
            line = re.sub(r"--.*$", "", line)
            line = re.sub(r"/\*.*?\*/", "", line)
        elif ext in (".ts", ".tsx", ".js", ".mjs", ".swift", ".kt"):
            line = re.sub(r"(^|[^:])//.*$", r"\1", line)
        out.append(line)
    return out


def findings(text: str, path: str, pattern: re.Pattern) -> list[tuple[int, str]]:
    hits = []
    for i, line in enumerate(strip_noise(text, path), 1):
        for ident in re.findall(r"[A-Za-z_][A-Za-z0-9_\-]*", line):
            if snake(ident) not in SAFE and pattern.match(snake(ident)):
                hits.append((i, ident))
    return hits


def added_text(tool_input: dict) -> str:
    if "content" in tool_input:
        return tool_input.get("content") or ""
    if "new_string" in tool_input:
        return tool_input.get("new_string") or ""
    return "\n".join(e.get("new_string", "") for e in tool_input.get("edits") or [])


def fmt(hits):
    return ", ".join(f"'{h}' (line {n})" for n, h in hits[:12]) + (" …" if len(hits) > 12 else "")


RULE = ("Brief D7: the backend/API may only hold counts, levels, states and timestamps — never which app, site, "
        "domain or category/activity token was blocked or opened, no browsing data, no screenshots.")


def hook(mode: str) -> int:
    try:
        data = json.load(sys.stdin)
    except Exception:
        return 0
    ti = data.get("tool_input") or {}
    path = ti.get("file_path") or ""
    if not path or not in_scope(path):
        return 0
    text = added_text(ti)
    if mode == "pre":
        hits = findings(text, path, STRONG)
        if hits:
            print(f"privacy-guard BLOCKED {path}: {fmt(hits)}. {RULE} Remove the field. If it is a false positive, "
                  "add `privacy-ok: <reason>` on that line and say so in your report.", file=sys.stderr)
            return 2
        return 0
    if os.path.basename(path) in ("config.toml", "config.jsonc"):  # Supabase CLI config (v3 uses .jsonc)
        return 0
    hits = findings(text, path, WEAK)
    if hits:
        print(f"privacy-guard WARNING {path}: {fmt(hits)} may carry app/site identity. {RULE} Check each one; if it "
              "is legitimate (e.g. the user's own avatar URL, a server config host) add `privacy-ok: <reason>` on "
              "that line, otherwise remove it. The edit was applied.", file=sys.stderr)
        return 2
    return 0


def scan(root: str, files: list[str]) -> int:
    if not files:
        for top in ("backend", "api") + CLIENT_DIRS:
            for dp, dns, fns in os.walk(os.path.join(root, top)):
                dns[:] = [d for d in dns if d not in ("node_modules", ".temp", ".branches")]
                files += [os.path.join(dp, f) for f in fns]
    bad = 0
    for f in sorted(files):
        rel = os.path.relpath(f, root)
        if not in_scope(rel) or not os.path.isfile(f):
            continue
        try:
            text = open(f, encoding="utf-8").read()
        except (UnicodeDecodeError, OSError):
            continue
        strong = findings(text, rel, STRONG)
        weak = [] if os.path.basename(f) in ("config.toml", "config.jsonc") else findings(text, rel, WEAK)
        if strong:
            bad += 1
            print(f"BLOCK {rel}: {fmt(strong)}")
        if weak:
            print(f"warn  {rel}: {fmt(weak)}")
    print("privacy scan: " + ("FAIL — " + RULE if bad else
                              "ok (no block-level names in backend/, api/, UngoonCore Privacy/, App Services/)"))
    return 1 if bad else 0


if __name__ == "__main__":
    m = sys.argv[1] if len(sys.argv) > 1 else "pre"
    if m == "scan":
        sys.exit(scan(sys.argv[2], sys.argv[3:]))
    sys.exit(hook(m))
