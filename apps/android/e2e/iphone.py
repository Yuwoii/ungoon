"""A simulated iPhone client: the same calls the iPhone app makes (apps/ios/App/Sources/Services/Live, api/openapi.yaml),
against the LOCAL stack only. Platform ios = what the iPhone sends: heartbeats without `platform`, an APNs device row.
Sign-in by email code (the iPhone's Apple sheet cannot run here), the code read from the local Mailpit.
Never prints keys, tokens or codes.

    python3 iphone.py smoke        # one user: sign in, profile, heartbeat, invite (needs E2E_API, E2E_KEY, E2E_MAIL)
"""
import calendar, json, os, re, sys, time, urllib.error, urllib.parse, urllib.request, uuid

API = os.environ.get("E2E_API", "http://127.0.0.1:55321").rstrip("/")
KEY = os.environ.get("E2E_KEY", "")
MAIL = os.environ.get("E2E_MAIL", "http://127.0.0.1:55324").rstrip("/")
if not re.match(r"^http://(127\.0\.0\.1|localhost)(:\d+)?$", API):
    sys.exit("iphone.py talks to a local stack only")


class Answer:
    def __init__(self, status, body): self.status, self.body = status, body
    def __repr__(self): return f"{self.status} {json.dumps(self.body)[:300]}"
    def get(self, k, d=None): return self.body.get(k, d) if isinstance(self.body, dict) else d


def http(method, url, body=None, headers=None, timeout=30):
    data = None if body is None else json.dumps(body, sort_keys=True).encode()
    req = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json", **(headers or {})})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r: raw, status = r.read(), r.status
    except urllib.error.HTTPError as e: raw, status = e.read(), e.code
    try: parsed = json.loads(raw) if raw else None
    except ValueError: parsed = raw.decode(errors="replace")
    return Answer(status, parsed)


# ---------------------------------------------------------------- Mailpit (local email)
def mail_code(email, after=0.0, timeout=30):
    """The 6-digit code of the newest sign-in email to [email] that arrived after [after] (epoch s)."""
    end = time.time() + timeout
    while time.time() < end:
        found = http("GET", f"{MAIL}/api/v1/search?query={urllib.parse.quote('to:' + email)}&limit=5").body or {}
        for m in found.get("messages", []):
            stamp = calendar.timegm(time.strptime(m["Created"][:19], "%Y-%m-%dT%H:%M:%S"))
            if stamp + 2 < after: continue
            text = http("GET", f"{MAIL}/api/v1/message/{m['ID']}").body or {}
            code = re.search(r"\b(\d{6})\b", (text.get("Text") or "") + (text.get("HTML") or ""))
            if code: return code[1]
        time.sleep(1)
    raise AssertionError(f"no sign-in email for {email} in {timeout} s")


def mail_count(email):
    return (http("GET", f"{MAIL}/api/v1/search?query={urllib.parse.quote('to:' + email)}&limit=50").body or {}).get("messages_count", 0)


# ---------------------------------------------------------------- the phone
class IPhone:
    def __init__(self, name, email=None):
        self.name = name
        self.email = email or f"{name.lower()}-{uuid.uuid4().hex[:8]}@e2e.test"
        self.device_id = str(uuid.uuid4())
        self.token = None; self.user_id = None

    # transport like SupabasePartnerTransport: apikey + bearer, JSON, no retries
    def _h(self, extra=None):
        h = {"apikey": KEY}
        if self.token: h["Authorization"] = f"Bearer {self.token}"
        return {**h, **(extra or {})}

    def fn(self, name, body): return http("POST", f"{API}/functions/v1/{name}", body, self._h())
    def rpc(self, name, body=None): return http("POST", f"{API}/rest/v1/rpc/{name}", body or {}, self._h())
    def rest(self, method, path, body=None, prefer=None):
        return http(method, f"{API}/rest/v1/{path}", body, self._h({"Prefer": prefer} if prefer else None))

    # P2 sign-in, ON-5 profile, after every sign-in claim_device, then the APNs row (ON-7)
    def sign_in(self):
        t0 = time.time()
        a = http("POST", f"{API}/auth/v1/otp", {"email": self.email, "create_user": True}, {"apikey": KEY})
        assert a.status == 200, f"otp: {a}"
        code = mail_code(self.email, t0)
        a = http("POST", f"{API}/auth/v1/verify", {"type": "email", "email": self.email, "token": code}, {"apikey": KEY})
        assert a.status == 200 and a.get("access_token"), f"verify: {a.status}"
        self.token, self.user_id = a.get("access_token"), a.body["user"]["id"]
        a = self.rest("POST", "profiles", {"id": self.user_id, "display_name": self.name})
        if a.status == 409: a = self.rest("PATCH", f"profiles?id=eq.{self.user_id}", {"display_name": self.name})
        assert a.status in (201, 204), f"profile: {a}"
        assert self.rpc("claim_device", {"p_device_id": self.device_id}).status in (200, 204)
        r = self.rpc("register_device_token", {"p_device_id": self.device_id, "p_apns_token": "ab" * 32, "p_apns_env": "sandbox"})
        assert r.status in (200, 204), f"register_device_token: {r}"
        return self

    # TA-2: the iPhone leaves `platform` out
    def heartbeat(self, auth_status="approved", nudge=0, commit=0, lockdown=1):
        n = nudge + commit + lockdown
        return self.fn("heartbeat", {
            "device_id": self.device_id, "sent_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "auth_status": auth_status,
            "shields_expected_count": n, "shields_applied_count": n, "enabled_nudge_count": nudge,
            "enabled_commit_count": commit, "enabled_lockdown_count": lockdown, "app_version": "1.0 (8)"})

    def publish_modules(self, modules):
        return self.rpc("publish_module_states", {"p_modules": modules})

    # pairing (P3, P4, P8)
    def create_invite(self): return self.fn("pairing", {"action": "create_invite"})
    def lookup(self, code): return self.fn("pairing", {"action": "lookup", "code": code})
    def accept(self, code): return self.fn("pairing", {"action": "accept", "code": code})
    def end(self, partnership_id): return self.fn("pairing", {"action": "end", "partnership_id": partnership_id})
    def partnerships(self): return self.rest("GET", f"partnerships?requester_id=eq.{self.user_id}&select=*")
    def overview(self): return self.rpc("partner_overview")
    def partner_tamper_events(self, user): return self.rpc("partner_tamper_events", {"p_user": user, "p_limit": 50})
    def partner_modules(self, user): return self.rpc("partner_modules", {"p_user": user})

    # unlock (S8, P6)
    def ask(self, kind="social", slot=0, level="lockdown", minutes=15, reason="talking"):
        return self.fn("unlock-request", {"module_kind": kind, "module_slot": slot, "level": level, "requested_minutes": minutes, "reason_code": reason})
    def partner_requests(self): return self.rpc("partner_requests")
    def respond(self, request_id, decision, minutes=None):
        b = {"request_id": request_id, "decision": decision}
        if minutes: b["granted_minutes"] = minutes
        return self.fn("unlock-respond", b)
    def request(self, request_id): return self.rest("GET", f"unlock_requests?id=eq.{request_id}&select=*")

    # squads (K)
    def squad(self, action, **extra): return self.fn("squad", {"action": action, **extra})
    def squad_overview(self): return self.rpc("squad_overview")

    # T2 delete: revoke-apple first (409 not_apple_user for an email account: go on), end pairings, delete
    def delete_account(self):
        revoke = self.fn("revoke-apple", {"authorization_code": "e2e-no-apple-code"})
        for p in (self.partnerships().body or []):
            if p.get("status") in ("active", "pending"): self.end(p["id"])
        gone = self.rpc("delete_my_account")
        return revoke, gone


if __name__ == "__main__":
    if sys.argv[1:] == ["smoke"]:
        a = IPhone("Alex").sign_in(); print("signed in, profile, device:", a.user_id is not None)
        print("heartbeat:", a.heartbeat())
        inv = a.create_invite(); print("invite:", inv.status, sorted(inv.body))
        b = IPhone("Blake").sign_in(); print("lookup:", b.lookup(inv.body["invite_code"]))
        print("accept:", b.accept(inv.body["invite_code"]))
        r = a.ask(); print("ask:", r.status, r.body["request"]["status"] if r.status == 201 else r)
        print("partner_requests:", b.partner_requests())
        print("respond:", b.respond(r.body["request"]["id"], "approve").status)
        print("delete a:", a.delete_account()); print("delete b:", b.delete_account())
