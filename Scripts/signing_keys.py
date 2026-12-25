#!/usr/bin/env python3
"""Keeps the keys for signing, notarizing and updating Folio in Bitwarden.

python3 Scripts/signing_keys.py save [--api-key AuthKey_ID.p8 --issuer UUID]
python3 Scripts/signing_keys.py restore

`bw` asks for the master password itself. Secrets are never printed. A value that `save` does not
find on this Mac stays as it is in Bitwarden.
"""

import argparse
import base64
import json
import os
import secrets
import subprocess
import sys
import tempfile
from pathlib import Path

ITEM = "Folio signing keys"
PROFILE = "folio"
# Bitwarden limits a note to 10,000 characters after encryption, which adds a third.
NOTE_LIMIT = 7000
ROOT = Path(__file__).resolve().parent.parent
SPARKLE = ROOT / ".build/artifacts/sparkle/Sparkle/bin/generate_keys"
KEYCHAIN = os.environ.get("FOLIO_KEYCHAIN")

# `security export` can only export every identity at once.
EXPORT = r"""
import Foundation
import Security
let settings = ProcessInfo.processInfo.environment
var query: [CFString: Any] = [
  kSecClass: kSecClassIdentity, kSecMatchLimit: kSecMatchLimitAll, kSecReturnRef: true,
]
if let path = settings["FOLIO_KEYCHAIN"] {
  var keychain: SecKeychain?
  SecKeychainOpen(path, &keychain)
  query[kSecMatchSearchList] = [keychain!]
}
var found: CFTypeRef?
SecItemCopyMatching(query as CFDictionary, &found)
let identities = (found as? [SecIdentity] ?? []).filter {
  var certificate: SecCertificate?
  SecIdentityCopyCertificate($0, &certificate)
  let name = certificate.flatMap { SecCertificateCopySubjectSummary($0) as String? } ?? ""
  return name.hasPrefix("Developer ID Application")
}
guard identities.count == 1 else {
  FileHandle.standardError.write(Data("Developer ID Application identities: \(identities.count)\n".utf8))
  exit(3)
}
var parameters = SecItemImportExportKeyParameters()
parameters.version = UInt32(SEC_KEY_IMPORT_EXPORT_PARAMS_VERSION)
parameters.passphrase = Unmanaged.passRetained(settings["P12_PASSWORD"]! as CFString)
var data: CFData?
let status = SecItemExport(identities[0], .formatPKCS12, [], &parameters, &data)
guard status == errSecSuccess, let data = data as Data? else {
  let reason = SecCopyErrorMessageString(status, nil) as String? ?? ""
  FileHandle.standardError.write(Data("\(status) \(reason)\n".utf8))
  exit(4)
}
print(data.base64EncodedString())
"""


def run(command, **options):
    result = subprocess.run(command, text=True, stdout=subprocess.PIPE, **options)
    if result.returncode:
        sys.exit(f"{Path(str(command[0])).name} failed. Nothing more was changed.")
    return result.stdout.strip()


class Bitwarden:
    def __init__(self):
        status = json.loads(run(["bw", "status"]))["status"]
        if status == "unauthenticated":
            sys.exit("Log in first with: bw login")
        self.environment = dict(os.environ)
        self.unlocked = status == "locked"
        if self.unlocked:
            self.environment["BW_SESSION"] = run(["bw", "unlock", "--raw"])
        self.call("sync")

    def call(self, *arguments, text=None):
        return run(["bw", *arguments], env=self.environment, input=text)

    def item(self):
        found = json.loads(self.call("list", "items", "--search", ITEM))
        found = [item for item in found if item["name"] == ITEM]
        if len(found) > 1:
            sys.exit(f"Bitwarden has {len(found)} items named “{ITEM}”. Keep one of them.")
        return found[0] if found else None

    def write(self, item, keys):
        note = json.dumps(keys, indent=1)
        if len(note) > NOTE_LIMIT:
            sys.exit("The keys do not fit in one Bitwarden note.")
        item_id = item and item["id"]
        item = item or {"type": 2, "secureNote": {"type": 0}, "name": ITEM}
        encoded = base64.b64encode(json.dumps({**item, "notes": note}).encode()).decode()
        self.call(*(["edit", "item", item_id] if item_id else ["create", "item"]), text=encoded)
        self.call("sync")
        if json.loads(self.item()["notes"]) != keys:
            sys.exit("Bitwarden returned something else than what was saved.")

    def lock(self):
        if self.unlocked:
            self.call("lock")


def has_sparkle_key():
    return subprocess.run([SPARKLE, "-p"], capture_output=True).returncode == 0


def sparkle_key(folder):
    if not has_sparkle_key():
        if input("No update signing key on this Mac. Make a new one? [y/N] ").lower() != "y":
            return None
        run([SPARKLE])
    file = folder / "sparkle"
    run([SPARKLE, "-x", file])
    return file.read_text().strip()


def save(options, folder):
    if bool(options.api_key) != bool(options.issuer):
        sys.exit("--api-key and --issuer belong together.")
    bitwarden = Bitwarden()
    try:
        item = bitwarden.item()
        keys = json.loads(item["notes"]) if item else {}
        password = secrets.token_urlsafe(24)
        print("macOS may ask for access to the signing key.")
        keys["developer_id_p12"] = run(
            ["swift", "-suppress-warnings", "-"], input=EXPORT,
            env={**os.environ, "P12_PASSWORD": password})
        keys["developer_id_password"] = password
        if options.api_key:
            keys["api_key"] = options.api_key.read_text()
            keys["api_key_id"] = options.api_key.stem.removeprefix("AuthKey_")
            keys["api_issuer"] = options.issuer
        # A new key would cut off the copies that trust the saved one.
        if "sparkle" not in keys or has_sparkle_key():
            key = sparkle_key(folder)
            if key and keys.get("sparkle", key) != key:
                sys.exit("The update signing key on this Mac differs from the one in Bitwarden.")
            if key:
                keys["sparkle"] = key
        bitwarden.write(item, keys)
    finally:
        bitwarden.lock()
    print(f"Saved in Bitwarden as “{ITEM}” and read back:")
    report(keys)


def restore(options, folder):
    bitwarden = Bitwarden()
    try:
        item = bitwarden.item()
    finally:
        bitwarden.lock()
    if not item:
        sys.exit(f"Bitwarden has no item named “{ITEM}”.")
    keys = json.loads(item["notes"])
    p12 = folder / "identity.p12"
    p12.write_bytes(base64.b64decode(keys["developer_id_p12"]))
    run(["security", "import", p12, "-P", keys["developer_id_password"], "-T", "/usr/bin/codesign",
         *(["-k", KEYCHAIN] if KEYCHAIN else [])])
    if "api_key" in keys:
        api_key = folder / "key.p8"
        api_key.write_text(keys["api_key"])
        run(["xcrun", "notarytool", "store-credentials", PROFILE, "--key", api_key,
             "--key-id", keys["api_key_id"], "--issuer", keys["api_issuer"]])
    if "sparkle" in keys:
        file = folder / "sparkle"
        file.write_text(keys["sparkle"])
        run([SPARKLE, "-f", file])
    print("Restored to this Mac's keychain:")
    report(keys)


def report(keys):
    for key, name in [
        ("developer_id_p12", "Developer ID certificate and private key"),
        ("api_key", "App Store Connect API key for notarization"),
        ("sparkle", "Update signing key"),
    ]:
        print(f"  {'yes' if key in keys else 'MISSING'}  {name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest="command", required=True)
    saving = commands.add_parser("save")
    saving.add_argument("--api-key", type=Path)
    saving.add_argument("--issuer")
    commands.add_parser("restore")
    options = parser.parse_args()
    if not SPARKLE.exists():
        sys.exit("Run `swift package --disable-keychain resolve` first.")
    with tempfile.TemporaryDirectory() as folder:
        {"save": save, "restore": restore}[options.command](options, Path(folder))


if __name__ == "__main__":
    main()
