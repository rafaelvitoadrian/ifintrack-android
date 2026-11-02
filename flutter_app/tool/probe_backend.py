"""Read-only smoke probe. Credentials come from IFINTRACK_TEST_USER/PASSWORD."""
import json
import os
import urllib.error
import urllib.parse
import urllib.request

host = os.environ.get("IFINTRACK_TEST_HOST", "http://127.0.0.1:9090").rstrip("/")
credentials = {"email": os.environ["IFINTRACK_TEST_USER"], "password": os.environ["IFINTRACK_TEST_PASSWORD"]}


def fetch(path, token=None, form=None):
    headers = {"Authorization": "Bearer " + token} if token else {}
    if form:
        headers["Content-Type"] = "application/x-www-form-urlencoded"
    request = urllib.request.Request(host + path, headers=headers,
        data=urllib.parse.urlencode(form).encode() if form else None)
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            value = json.load(response)
            return response.status, value
    except urllib.error.HTTPError as error:
        return error.code, None


status, login = fetch("/api/v1/user/loginv2", form=credentials)
print("loginv2:", status)
if status != 200 or not login.get("token"):
    raise SystemExit(1)
token = login["token"]
status, profiles = fetch("/api/v2/user/fetchAuthorizedPermissionProfiles", token)
print("permission profiles:", status)
if isinstance(profiles, dict):
    profiles = profiles.get("data", [])
allowed = {}
for profile in profiles or []:
    for role in profile.get("userRoles") or []:
        if role.get("activationStatus", "Active").lower() != "active":
            continue
        for entry in role.get("userRoleFunctions") or []:
            function = entry.get("function") or {}
            level = entry.get("accessLevel") or {}
            name = function.get("functionName")
            if name in {"AkunKeuangan", "Category", "Transaction", "UserAccount", "SystemProperties", "AI Chatbot", "API Logging"}:
                allowed[name] = level.get("accessLevelName")
print("mobile permissions:", json.dumps(allowed, sort_keys=True))


def rows(value):
    return value if isinstance(value, list) else (value or {}).get("data", [])


status, accounts = fetch("/api/v1/akunkeuangan", token)
print("account response shape:", type(accounts).__name__, sorted(accounts.keys()) if isinstance(accounts, dict) else "array")
accounts = rows(accounts)
print("accounts:", status, "rows:", len(accounts))
if status != 200:
    raise SystemExit(2)
if accounts:
    account = accounts[0]
    ident = account.get("id") or account.get("ident") or account.get("lifecycleEntity", {}).get("identEntity")
    for path in ["/api/v1/category/lists?idAkun=", "/api/v1/transaksikeuangan/lists?idAkun="]:
        status, data = fetch(path + str(ident), token)
        print(path.split("?")[0] + ":", status, "rows:", len(rows(data)))
        if status != 200:
            raise SystemExit(3)
print("Probe finished; no business records were written.")
