#!/bin/bash
# Run once on the Mac of the Apple Developer account's holder. Makes the Developer ID
# certificate's key on this Mac, walks through the two Apple pages, and packs everything into the
# one GitHub secret the release needs (docs/features/signing.md). Nothing is printed or sent
# anywhere: the value goes to the clipboard, for GitHub's own page.
#
#   setup.sh             the certificate and the notarization key
#   setup.sh PROFILE     the same secret again, now with a provisioning profile (passkeys)
#
# What it makes stays in ~/.koru-signing: running it again picks up where it stopped.
set -euo pipefail
umask 077
FOLDER="$HOME/.koru-signing"
DOWNLOADS="$HOME/Downloads"
SECRET_PAGE=https://github.com/Saissaken/koru/settings/environments
mkdir -p "$FOLDER"
cd "$FOLDER"
# The system's OpenSSL: the Keychain can't read what newer ones write.
ssl() { /usr/bin/openssl "$@"; }
pause() { read -r -p "$1 Then press Return here. " _; }
newest() { find "$DOWNLOADS" -maxdepth 1 -name "$1" -print0 2>/dev/null | xargs -0 ls -t 2>/dev/null | head -1; }

if [[ -n "${1:-}" ]]; then cp "$1" profile; fi

echo "Step 1 of 3: the certificate"
[[ -s key.pem ]] || ssl genrsa -out key.pem 2048 2>/dev/null
until [[ -s certificate.pem ]]; do
  REQUEST="$HOME/Desktop/Koru.certSigningRequest"
  ssl req -new -key key.pem -subj "/CN=Koru Developer ID" -out "$REQUEST"
  open "https://developer.apple.com/account/resources/certificates/add"
  echo "On the page that opened: choose Developer ID Application, then G2 Sub-CA, upload"
  echo "Koru.certSigningRequest from your Desktop, and Download."
  pause "Do that."
  FOUND=$(newest 'developerID_application*.cer')
  if [[ -z "$FOUND" ]]; then echo "No developerID_application.cer in Downloads yet."; continue; fi
  ssl x509 -inform DER -in "$FOUND" -out candidate.pem
  if [[ "$(ssl x509 -in candidate.pem -noout -pubkey)" != "$(ssl rsa -in key.pem -pubout 2>/dev/null)" ]]; then
    echo "$FOUND is for another request. Make it again with the file on your Desktop."; continue
  fi
  if [[ "$(ssl x509 -in candidate.pem -noout -issuer)" != *G2* ]]; then
    echo "That certificate is from the older Sub-CA, which expires soon. Choose G2 Sub-CA."; continue
  fi
  mv candidate.pem certificate.pem
  rm -f "$REQUEST"
done
curl -fsSL https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer | ssl x509 -inform DER -out authority.pem
[[ -s password ]] || ssl rand -hex 24 > password
ssl pkcs12 -export -inkey key.pem -in certificate.pem -certfile authority.pem \
  -name "Koru Developer ID" -passout file:password -out certificate.p12

echo "Step 2 of 3: the key for Apple's malware check (notarization)"
until ls AuthKey_*.p8 >/dev/null 2>&1; do
  open "https://appstoreconnect.apple.com/access/integrations/api"
  echo "On the page that opened: Team Keys, +, name it Koru, access Developer, Generate, Download."
  pause "Do that."
  FOUND=$(newest 'AuthKey_*.p8')
  if [[ -z "$FOUND" ]]; then echo "No AuthKey file in Downloads yet."; continue; fi
  mv "$FOUND" .
done
until [[ -s issuer ]]; do
  read -r -p "Copy the Issuer ID from that same page and paste it here: " ISSUER
  if [[ "$ISSUER" =~ ^[0-9a-fA-F-]{36}$ ]]; then echo "$ISSUER" > issuer; else echo "That isn't an Issuer ID."; fi
done

echo "Step 3 of 3: hand it to GitHub"
/usr/bin/python3 -I - <<'PY' | pbcopy
import base64, glob, json, os
def text(path): return open(path).read().strip()
def packed(path): return base64.b64encode(open(path, "rb").read()).decode()
key = sorted(glob.glob("AuthKey_*.p8"))[-1]
keys = {"certificate": packed("certificate.p12"), "password": text("password"), "notary_key": packed(key),
        "key_id": key[len("AuthKey_"):-len(".p8")], "issuer": text("issuer")}
if os.path.exists("profile"):
    keys["profile"] = packed("profile")
print(base64.b64encode(json.dumps(keys).encode()).decode(), end="")
PY
open "$SECRET_PAGE"
echo "On the page that opened: release, Add environment secret, name DEVELOPER_ID_KEYS,"
echo "paste into Value (it's in your clipboard) and save."
pause "Do that."
printf '' | pbcopy
echo "Done. Keep the folder ~/.koru-signing: it's the only copy of the certificate's key."
