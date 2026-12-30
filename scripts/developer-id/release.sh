#!/bin/bash
# Turns the ad-hoc Koru.zip (and Koru.dmg, if there is one) in the current folder into the same
# build signed with the Developer ID and notarized by Apple. Uses only Apple's own tools: this
# runs in the job that holds the certificate (developer-id.yml).
#
# Reads DEVELOPER_ID_KEYS, the one secret setup.sh makes: base64 of a JSON object with
#   certificate  the certificate and its key (.p12), base64      password  the .p12's password
#   notary_key   the App Store Connect API key (.p8), base64     key_id, issuer
#   profile      optional: the provisioning profile that grants passkeys, base64
#
# REHEARSAL=1: a throwaway certificate, no notarization (developer-id-rehearsal.yml).
set -euo pipefail
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
[[ -n "${DEVELOPER_ID_KEYS:-}" ]] || {
  echo "::error::DEVELOPER_ID_KEYS is missing from the release environment (docs/features/signing.md)."; exit 1; }

umask 077
SECRETS=$(mktemp -d)
KEYCHAIN="$SECRETS/signing.keychain-db"
MOUNT=
# Paths as they are; a search list entry never holds a quote.
PREVIOUS_KEYCHAINS=()
while IFS= read -r line; do PREVIOUS_KEYCHAINS+=("$line"); done \
  < <(security list-keychains -d user | sed -e 's/^[[:space:]]*"//' -e 's/"$//')
cleanup() {
  if [[ -n "$MOUNT" ]]; then hdiutil detach "$MOUNT" -force >/dev/null 2>&1 || true; fi
  security list-keychains -d user -s ${PREVIOUS_KEYCHAINS[@]+"${PREVIOUS_KEYCHAINS[@]}"} || true
  security delete-keychain "$KEYCHAIN" 2>/dev/null || true
  rm -rf "$SECRETS"
}
trap cleanup EXIT

# Never prints a value: only what is missing.
python3 -I - "$SECRETS" <<'PY'
import base64, json, os, pathlib, sys
folder = pathlib.Path(sys.argv[1])
try:
    keys = json.loads(base64.b64decode("".join(os.environ["DEVELOPER_ID_KEYS"].split())))
except ValueError:
    sys.exit("::error::DEVELOPER_ID_KEYS isn't what setup.sh makes. Run it again and paste the whole value.")
missing = [name for name in ("certificate", "password", "notary_key", "key_id", "issuer") if not keys.get(name)]
if missing:
    sys.exit(f"::error::DEVELOPER_ID_KEYS has no {', '.join(missing)}.")
for name, file in (("certificate", "certificate.p12"), ("notary_key", "notary.p8"), ("profile", "profile")):
    if keys.get(name):
        (folder / file).write_bytes(base64.b64decode(keys[name]))
for name in ("password", "key_id", "issuer"):
    (folder / name).write_text(keys[name])
PY
unset DEVELOPER_ID_KEYS
for name in password key_id issuer; do echo "::add-mask::$(cat "$SECRETS/$name")"; done

KEYCHAIN_PASSWORD=$(/usr/bin/openssl rand -hex 24)
echo "::add-mask::$KEYCHAIN_PASSWORD"
security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security set-keychain-settings -lut 7200 "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security import "$SECRETS/certificate.p12" -k "$KEYCHAIN" -P "$(cat "$SECRETS/password")" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null
security list-keychains -d user -s "$KEYCHAIN" ${PREVIOUS_KEYCHAINS[@]+"${PREVIOUS_KEYCHAINS[@]}"}
IDENTITY=$(security find-identity -v -p codesigning "$KEYCHAIN" | awk '/Developer ID Application/ && !found { print $2; found = 1 }')
[[ -n "$IDENTITY" ]] || { echo "::error::The secret holds no valid Developer ID Application certificate (expired, or its key is missing)."; exit 1; }

# Sends a file to Apple and waits. Apple's log says why when it refuses.
notarize() {
  if [[ -n "${REHEARSAL:-}" ]]; then echo "Rehearsal: $1 isn't sent to Apple."; return; fi
  local auth=(--key "$SECRETS/notary.p8" --key-id "$(cat "$SECRETS/key_id")" --issuer "$(cat "$SECRETS/issuer")")
  local status id
  xcrun notarytool submit "$1" "${auth[@]}" --wait --timeout 25m --output-format json > notary.json || true
  status=$(plutil -extract status raw -o - notary.json 2>/dev/null || true)
  id=$(plutil -extract id raw -o - notary.json 2>/dev/null || true)
  echo "Apple's answer for $1: ${status:-none}"
  if [[ "$status" != Accepted ]]; then
    if [[ -n "$id" ]]; then xcrun notarytool log "$id" "${auth[@]}" || true; fi
    echo "::error::Apple didn't notarize $1."
    return 1
  fi
}

rm -rf signed && mkdir signed
ditto -x -k Koru.zip signed
APP=signed/Koru.app
PROFILE=
if [[ -f "$SECRETS/profile" ]]; then PROFILE="$SECRETS/profile"; fi
"$SCRIPTS/sign.sh" "$APP" "$IDENTITY" "$PROFILE"

if [[ -z "${REHEARSAL:-}" ]]; then
  # Every binary inside carries the app's team.
  TEAM=$(codesign -dv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')
  [[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]] || { echo "::error::Koru.app has no Team ID."; exit 1; }
  while IFS= read -r -d '' f; do
    if [[ "$(file "$f")" == *Mach-O* ]]; then
      [[ "$(codesign -dv "$f" 2>&1)" == *"TeamIdentifier=$TEAM"* ]] || { echo "::error::$f isn't signed by the app's team."; exit 1; }
    fi
  done < <(find "$APP" -type f -perm -u+x -print0)
  ditto -c -k --keepParent "$APP" notarize.zip
  notarize notarize.zip
  rm -f notarize.zip
  xcrun stapler staple "$APP"
  # Read the reason, not only the exit code: a CI Mac may have Gatekeeper off, which accepts all.
  VERDICT=$(spctl --assess --type execute -vv "$APP" 2>&1 || true)
  echo "$VERDICT"
  [[ "$VERDICT" == *"Notarized Developer ID"* ]] || { echo "::error::Gatekeeper doesn't see a notarized app."; exit 1; }
fi
rm -f Koru.zip Koru.zip.sha256
ditto -c -k --keepParent "$APP" Koru.zip
shasum -a 256 Koru.zip | tee Koru.zip.sha256

# The disk image keeps its window layout: only the app inside changes. Like the build's, it never
# stops a release; without it people get the zip. An ad-hoc one must not ship, so it goes first.
if [[ -f Koru.dmg ]]; then
  mv Koru.dmg adhoc.dmg
  rm -f Koru.dmg.sha256
  # `set -e` is off inside a function called from `if`, hence the &&.
  swap_app() {
    MOUNT="$SECRETS/mount"
    mkdir -p "$MOUNT" \
      && hdiutil convert adhoc.dmg -format UDRW -o writable.dmg -quiet \
      && hdiutil resize -size "$(($(du -sm "$APP" | cut -f1) * 2 + 60))m" writable.dmg \
      && hdiutil attach writable.dmg -nobrowse -noautoopen -mountpoint "$MOUNT" -quiet \
      && rm -rf "$MOUNT/Koru.app" \
      && ditto "$APP" "$MOUNT/Koru.app" \
      && codesign --verify --deep --strict "$MOUNT/Koru.app" \
      && rm -rf "$MOUNT/.fseventsd" "$MOUNT/.Trashes" \
      && [[ -f "$MOUNT/.DS_Store" && "$(readlink "$MOUNT/Applications")" == /Applications ]] \
      && hdiutil detach "$MOUNT" -quiet \
      && MOUNT= \
      && hdiutil resize -size min writable.dmg \
      && hdiutil convert writable.dmg -format ULFO -o Koru.dmg -quiet \
      && codesign --force --sign "$IDENTITY" "$([[ -n "${REHEARSAL:-}" ]] && echo --timestamp=none || echo --timestamp)" Koru.dmg \
      && notarize Koru.dmg \
      && { [[ -n "${REHEARSAL:-}" ]] || xcrun stapler staple Koru.dmg; } \
      && shasum -a 256 Koru.dmg > Koru.dmg.sha256
  }
  if ! swap_app; then
    rm -f Koru.dmg Koru.dmg.sha256
    echo "::warning::Couldn't sign the disk image; this build ships Koru.zip only."
    if [[ -n "${REHEARSAL:-}" ]]; then exit 1; fi
  fi
  rm -f adhoc.dmg writable.dmg
fi
