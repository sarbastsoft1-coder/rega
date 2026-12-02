import json
import time
import urllib.request

RUN = "46881628880"
HEADERS = {"User-Agent": "rega", "Accept": "application/vnd.github+json"}


def get(url):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req) as resp:
        return json.load(resp)


deadline = time.time() + 45 * 60
while time.time() < deadline:
    run = get(f"https://api.github.com/repos/sarbastsoft1-coder/rega/actions/runs/{RUN}")
    jobs = get(
        f"https://api.github.com/repos/sarbastsoft1-coder/rega/actions/runs/{RUN}/jobs?per_page=20"
    )
    parts = []
    for j in jobs.get("jobs", []):
        parts.append(f"{j['name']}={j['status']}/{j['conclusion']}")
    print(time.strftime("%H:%M:%S"), run["status"], run["conclusion"], " | ".join(parts), flush=True)
    if run["status"] == "completed":
        break
    time.sleep(45)
else:
    print("TIMEOUT", flush=True)
