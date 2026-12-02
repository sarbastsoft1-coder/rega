"""Download the 1.0.10 IPAs with the local git credential and verify them."""
import io
import plistlib
import subprocess
import urllib.error
import urllib.request
import zipfile
from pathlib import Path
from urllib.request import Request, urlopen

OUT = Path(r"C:\Users\sarba\OneDrive\Desktop\REGA-iPhone-1.0.10")
OUT.mkdir(parents=True, exist_ok=True)

ARTIFACTS = [
    (15606295532, "REGA-Customer-1.0.10-unsigned"),
    (15606065221, "REGA-Vendor-1.0.10-unsigned"),
    (15603932786, "REGA-Delivery-1.0.10-unsigned"),
]
EXPECTED = {
    "REGA-Customer-1.0.10-unsigned": "iq.rega.customer",
    "REGA-Vendor-1.0.10-unsigned": "iq.rega.vendor",
    "REGA-Delivery-1.0.10-unsigned": "iq.rega.delivery",
}


def token():
    proc = subprocess.run(
        ["git", "credential", "fill"],
        input="protocol=https\nhost=github.com\n\n",
        text=True,
        capture_output=True,
        check=True,
    )
    for line in proc.stdout.splitlines():
        if line.startswith("password="):
            return line.split("=", 1)[1]
    raise SystemExit("no github credential")


auth = token()


def load_plist(raw):
    return plistlib.loads(raw)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


opener = urllib.request.build_opener(NoRedirect)


def download(art_id):
    url = f"https://api.github.com/repos/sarbastsoft1-coder/rega/actions/artifacts/{art_id}/zip"
    req = Request(
        url,
        headers={
            "User-Agent": "rega",
            "Authorization": f"Bearer {auth}",
            "Accept": "application/vnd.github+json",
        },
    )
    try:
        with opener.open(req) as resp:
            return resp.read()
    except urllib.error.HTTPError as err:
        if err.code not in (301, 302, 303, 307, 308):
            raise
        loc = err.headers.get("Location")
        if not loc:
            raise
        with urlopen(Request(loc, headers={"User-Agent": "rega"})) as resp:
            return resp.read()


for art_id, name in ARTIFACTS:
    blob = download(art_id)
    zip_path = OUT / f"{name}.zip"
    zip_path.write_bytes(blob)
    outer = zipfile.ZipFile(io.BytesIO(blob))
    ipa_names = [n for n in outer.namelist() if n.endswith(".ipa")]
    if len(ipa_names) != 1:
        raise SystemExit(f"{name}: expected 1 ipa, got {ipa_names}")
    ipa_bytes = outer.read(ipa_names[0])
    ipa_path = OUT / Path(ipa_names[0]).name
    ipa_path.write_bytes(ipa_bytes)
    ipa = zipfile.ZipFile(io.BytesIO(ipa_bytes))
    infos = ipa.infolist()
    bad = []
    for info in infos:
        mode = (info.external_attr >> 16) & 0o7777
        if mode and not (mode & 0o200):
            bad.append((oct(mode), info.filename))
    payload = [n for n in ipa.namelist() if n.startswith("Payload/Runner.app")]
    info = None
    for n in ipa.namelist():
        if n.endswith("Payload/Runner.app/Info.plist"):
            info = load_plist(ipa.read(n))
            break
    gsp = any(n.endswith("GoogleService-Info.plist") for n in ipa.namelist())
    bundle = None if info is None else info.get("CFBundleIdentifier")
    version = None if info is None else info.get("CFBundleShortVersionString")
    build = None if info is None else info.get("CFBundleVersion")
    minimum = None if info is None else info.get("MinimumOSVersion")
    print(
        f"{ipa_path.name} bytes={ipa_path.stat().st_size} entries={len(infos)} "
        f"readonly={len(bad)} payload={len(payload)} bundle={bundle} "
        f"version={version} build={build} min={minimum} firebase_plist={gsp}"
    )
    if bad[:5]:
        print("  bad", bad[:5])
    if bundle != EXPECTED[name]:
        raise SystemExit(f"bundle mismatch {bundle}")
    if version != "1.0.10":
        raise SystemExit(f"version mismatch {version}")
    if not payload:
        raise SystemExit("missing Payload/Runner.app")
    if bad:
        raise SystemExit("read-only entries")
    if gsp:
        raise SystemExit("placeholder GoogleService-Info.plist was bundled")
    if ipa_path.stat().st_size < 1_000_000:
        raise SystemExit("ipa too small")

print("OUT", OUT)
print("OK")
