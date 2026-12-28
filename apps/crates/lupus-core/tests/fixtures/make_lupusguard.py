"""Write a LupusGuard vault with LupusGuard's own crypto code.

The functions are taken verbatim from legacy-python/LupusG2FA.py (by name,
via ast), so this needs only `cryptography`, not PySide6/pyotp/psutil.
Run from anywhere: python3 make_lupusguard.py
"""
import ast, base64, json, os, pathlib

here = pathlib.Path(__file__).resolve().parent
legacy = here.parents[3] / "legacy-python" / "LupusG2FA.py"
tree = ast.parse(legacy.read_text())
wanted = {"generate_salt", "load_salt", "derive_key", "encrypt_aes", "decrypt_aes",
          "save_double", "save_hw_ref"}
keep = [n for n in tree.body
        if (isinstance(n, ast.FunctionDef) and n.name in wanted)
        or (isinstance(n, ast.Assign) and isinstance(n.value, ast.Constant))]
code = """
import os, json
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.backends import default_backend
""" + ast.unparse(ast.Module(body=keep, type_ignores=[]))
out = here / "lupusguard"
out.mkdir(exist_ok=True)
os.chdir(out)
for f in ("salt.cyx", "hw_ref.cyx", "settings.cyx", "secrets.cyx"):
    if os.path.exists(f):
        os.remove(f)
ns = {}
exec(code, ns)
hw0 = os.urandom(32)  # stands in for get_hardware_token()
settings = {"tray_enabled": True, "close_action": "minimize", "auto_lock": True, "lock_time": 5}
secrets = {"Zeta": {"secret": "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"},
           "GitHub": {"secret": "JBSWY3DPEHPK3PXP"},
           "Mail": {"secret": "KRSXG5CTMVRXEZLUKN2XAZLSKNSWG4TFOQ"}}
ns["save_hw_ref"](hw0, "master-pw")
ns["save_double"]("settings.cyx", settings, "personal-pw", hw0)
ns["save_double"]("secrets.cyx", secrets, "personal-pw", hw0)
# Same shape as OTPManagerApp.backup_default.
merged = {"salt": base64.b64encode(open("salt.cyx", "rb").read()).decode()}
for name, path in [("hw_ref", "hw_ref.cyx"), ("settings", "settings.cyx"), ("secrets", "secrets.cyx")]:
    merged[name] = base64.b64encode(open(path, "rb").read()).decode()
with open("backup_20251101_120000.cyx", "w") as f:
    json.dump(merged, f)
print("wrote", sorted(os.listdir(".")))
