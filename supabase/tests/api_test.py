"""Signs in, syncs and deletes an account through the real API, the way the app does.

Needs `supabase start`. The rows come from sync.json, which the app's own tests
also check: what the app writes, and what it can read, is what is tested here.
"""

import base64
import json
import os
import pathlib
import re
import subprocess
import time
import urllib.error
import urllib.request

FIXTURE = json.loads((pathlib.Path(__file__).parent / "sync.json").read_text())
TABLES = {"habits": "habits", "completions": "habit_completions", "starts": "habit_starts",
          "start_actions": "habit_start_actions", "checkins": "daily_checkins", "profiles": "profiles"}


def local_stack():
    output = subprocess.run(["supabase", "status", "-o", "json"], check=True, capture_output=True, text=True).stdout
    status = json.loads(output[output.index("{"):])
    return status["API_URL"], status["ANON_KEY"]


API, KEY = (os.environ["API_URL"], os.environ["ANON_KEY"]) if "API_URL" in os.environ else local_stack()
MAIL = os.environ.get("MAIL_URL", "http://127.0.0.1:54324")


def call(method, url, body=None, token=None, prefer=None):
    headers = {"Content-Type": "application/json", "apikey": KEY, "Authorization": f"Bearer {token or KEY}"}
    if prefer:
        headers["Prefer"] = prefer
    data = None if body is None else json.dumps(body).encode()
    try:
        with urllib.request.urlopen(urllib.request.Request(url, data, headers, method=method)) as response:
            return response.status, json.loads(response.read() or "null")
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read() or "null")


def expect(actual, wanted, what):
    assert actual == wanted, f"{what}\n  wanted: {wanted}\n  actual: {actual}"
    print(f"ok - {what}")


def sign_in(email):
    expect(call("POST", f"{API}/auth/v1/otp", {"email": email, "create_user": True})[0], 200, "a code can be asked for")
    for _ in range(40):
        messages = call("GET", f"{MAIL}/api/v1/search?query=to:{email}")[1]["messages"]
        if messages:
            break
        time.sleep(0.5)
    text = call("GET", f"{MAIL}/api/v1/message/{messages[0]['ID']}")[1]["Text"]
    codes = re.findall(r"\b\d{6}\b", text)
    assert len(codes) == 1 and "http" not in text, f"the email should have one code and no link:\n{text}"
    print("ok - the email contains a code")
    wrong = "000000" if codes[0] != "000000" else "111111"
    status, answer = call("POST", f"{API}/auth/v1/verify", {"email": email, "token": wrong, "type": "email"})
    expect((status, answer.get("error_code")), (403, "otp_expired"), "a wrong code is refused")
    status, session = call("POST", f"{API}/auth/v1/verify", {"email": email, "token": codes[0], "type": "email"})
    expect(status, 200, "the right code signs in")
    return session["access_token"], session["refresh_token"]


def save(token, table, rows):
    if table == "profiles":
        me = json.loads(base64.urlsafe_b64decode(token.split(".")[1] + "=="))["sub"]
        return call("PATCH", f"{API}/rest/v1/profiles?id=eq.{me}", rows[0], token, "return=minimal")
    columns = ",".join(f'"{key}"' for key in sorted(rows[0]))
    identity = "user_id,checkin_date" if table == "checkins" else "id"
    url = f"{API}/rest/v1/{TABLES[table]}?on_conflict={identity}&columns={columns}"
    return call("POST", url, rows, token, "resolution=merge-duplicates,return=minimal")


def fetch(token):
    return call("POST", f"{API}/rest/v1/rpc/my_habit_data", {}, token)


def known(data):
    """Only the columns that the app reads."""
    return {name: sorted(({key: row[key] for key in rows_known[0]} for row in data[name]), key=str)
            for name, rows_known in FIXTURE["received"].items()}


def main():
    stamp = int(time.time())
    first, refresh = sign_in(f"first-{stamp}@example.com")
    for attempt in ("once", "twice"):
        for table, rows in FIXTURE["sent"].items():
            expect(save(first, table, rows)[0] in (200, 201, 204), True, f"{table} can be sent {attempt}")
    status, data = fetch(first)
    wanted = {name: sorted(rows, key=str) for name, rows in FIXTURE["received"].items()}
    expect((status, known(data)), (200, wanted), "everything comes back, with what it earned")

    second, _ = sign_in(f"second-{stamp}@example.com")
    empty = {"habits": [], "completions": [], "starts": [], "start_actions": [], "checkins": [], "rewards": []}
    status, data = fetch(second)
    expect([profile["display_name"] for profile in data.pop("profiles")], [""], "somebody else has a profile of their own")
    expect((status, data), (200, empty), "and gets none of the rest")
    status, error = save(second, "habits", FIXTURE["sent"]["habits"])
    expect((status, error["code"]), (403, "42501"), "and cannot take over the rows")
    status, error = save(second, "completions", [
        {**FIXTURE["sent"]["completions"][0], "id": "c9000000-0000-4000-8000-000000000000",
         "scheduled_date": "2026-01-06"}])
    expect((status, error["code"]), (409, "23503"), "or add to a habit they don't have")

    expect(call("POST", f"{API}/rest/v1/rpc/delete_account", {}, KEY)[0] in (401, 403), True,
           "a stranger cannot delete an account")
    expect(call("POST", f"{API}/rest/v1/rpc/delete_account", {}, first)[0], 204, "an account can be deleted")
    expect(fetch(first), (200, {**empty, "profiles": []}), "with everything in it")
    status, _ = call("POST", f"{API}/auth/v1/token?grant_type=refresh_token", {"refresh_token": refresh})
    expect(status, 400, "and its session cannot be renewed")
    usage = {"install": "11111111-0000-4000-8000-000000000000", "version": "1.0",
             "events": [{"name": "habit_completed", "day": time.strftime("%Y-%m-%d")}]}
    expect(call("POST", f"{API}/rest/v1/rpc/log_usage", usage)[0], 204, "usage can be shared without an account")
    expect(call("POST", f"{API}/rest/v1/rpc/forget_usage", {"install": usage["install"]})[0], 204, "and forgotten")
    expect(call("GET", f"{API}/auth/v1/user", None, second)[0], 200, "the other account is still there")


main()
