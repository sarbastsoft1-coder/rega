from pathlib import Path
import paramiko

HOST = "72.60.38.165"
USER = "root"
KEY = str(Path.home() / ".ssh" / "id_ed25519")

client = paramiko.SSHClient()
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
client.connect(
    HOST,
    username=USER,
    pkey=paramiko.Ed25519Key.from_private_key_file(KEY),
    timeout=45,
    allow_agent=False,
    look_for_keys=False,
)

cmds = [
    "ls -la /root/rega/rega_delivery/build/web/main.dart.js | head -1",
    "grep -oE 'visibility_off|visibility_outlined|Icons\\.visibility' /root/rega/rega_delivery/build/web/main.dart.js | head -10 || echo NO_VISIBILITY",
    "grep -c 'وشەی تێپەڕ' /root/rega/rega_delivery/build/web/main.dart.js || true",
    "stat -c '%y %s' /root/rega/rega_delivery/build/web/main.dart.js",
    "curl -sS -I http://127.0.0.1:8083/ | head -15",
]

for cmd in cmds:
    print("$", cmd)
    _, stdout, stderr = client.exec_command(cmd, timeout=60)
    out = stdout.read().decode("utf-8", "replace")
    err = stderr.read().decode("utf-8", "replace")
    if out.strip():
        print(out[-2000:])
    if err.strip():
        print("ERR", err[-500:])

client.close()
