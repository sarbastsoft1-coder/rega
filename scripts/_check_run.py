import json
import urllib.request

HEADERS = {"User-Agent": "rega", "Accept": "application/vnd.github+json"}

def get(url):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req) as resp:
        return json.load(resp)

run = get("https://api.github.com/repos/sarbastsoft1-coder/rega/actions/runs/46877580658")
for k in (
    "status",
    "conclusion",
    "event",
    "run_attempt",
    "created_at",
    "updated_at",
    "run_started_at",
    "display_title",
    "head_sha",
):
    print(k, run.get(k))

jobs = get("https://api.github.com/repos/sarbastsoft1-coder/rega/actions/runs/46877580658/jobs?per_page=20")
for j in jobs.get("jobs", []):
    print("---")
    print("JOB", j["name"], j["status"], j["conclusion"], "started", j.get("started_at"), "completed", j.get("completed_at"))
    for s in j.get("steps", []):
        print(" ", s["number"], s["name"], s["status"], s["conclusion"])
    anns = get(
        "https://api.github.com/repos/sarbastsoft1-coder/rega/check-runs/%s/annotations" % j["id"]
    )
    print(" annotations", len(anns) if isinstance(anns, list) else anns)
    if isinstance(anns, list):
        for a in anns[:20]:
            msg = (a.get("message") or "").replace("\n", " | ")[:800]
            print("  ANN", a.get("annotation_level"), a.get("title"), msg)
