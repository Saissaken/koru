#!/bin/bash
# Signs an app and everything inside it with one identity, inside out, for the Developer ID
# release (docs/features/signing.md). It replaces the ad-hoc signature sign-adhoc.sh left.
#
#   sign.sh APP IDENTITY [PROVISIONING_PROFILE]
#
# With every binary signed by the same team, library validation goes back on. A provisioning
# profile is embedded, and the passkeys entitlement is asked for only if the profile grants it:
# macOS refuses to open an app that claims an entitlement of Apple's its profile doesn't have.
#
# REHEARSAL=1 (developer-id-rehearsal.yml) signs with a throwaway certificate that has no team:
# library validation stays off and Apple's timestamp is skipped.
set -euo pipefail
APP="${1:?usage: sign.sh APP IDENTITY [PROVISIONING_PROFILE]}"
IDENTITY="${2:?usage: sign.sh APP IDENTITY [PROVISIONING_PROFILE]}"
PROFILE="${3:-}"
PASSKEYS=com.apple.developer.web-browser.public-key-credential
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

TIMESTAMP=--timestamp
if [[ -n "${REHEARSAL:-}" ]]; then TIMESTAMP=--timestamp=none; fi

sign() {
  codesign --force --sign "$IDENTITY" --options runtime "$TIMESTAMP" \
    --preserve-metadata=identifier,entitlements "$1"
}

# Deepest first, as in sign-adhoc.sh: helpers inside frameworks, frameworks, the app's own XPC
# services and command line helpers, then the app.
while IFS= read -r -d '' item; do sign "$item"; done < <(
  find "$APP/Contents/Frameworks" -depth \( -name '*.xpc' -o -name '*.app' -o -name 'Autoupdate' \) -print0 2>/dev/null
  find "$APP/Contents/Frameworks" -depth -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) -print0 2>/dev/null
  find "$APP/Contents/XPCServices" -depth -maxdepth 1 -name '*.xpc' -print0 2>/dev/null
  find "$APP/Contents/Helpers" -type f -perm -u+x -print0 2>/dev/null
)

ENTITLEMENTS="$WORK/app.plist"
buddy() { /usr/libexec/PlistBuddy -c "$1" "$2"; }
codesign -d --entitlements "$ENTITLEMENTS" --xml "$APP"
buddy 'Delete :com.apple.security.get-task-allow' "$ENTITLEMENTS" 2>/dev/null || true
if [[ -z "${REHEARSAL:-}" ]]; then
  buddy 'Delete :com.apple.security.cs.disable-library-validation' "$ENTITLEMENTS" 2>/dev/null || true
fi

rm -f "$APP/Contents/embedded.provisionprofile"
if [[ -n "$PROFILE" ]]; then
  security cms -D -i "$PROFILE" > "$WORK/profile.plist"
  granted() { buddy "Print :Entitlements:$1" "$WORK/profile.plist" 2>/dev/null; }
  if [[ "$(granted "$PASSKEYS" || true)" == true ]]; then
    cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
    buddy "Add :$PASSKEYS bool true" "$ENTITLEMENTS"
    for name in com.apple.application-identifier com.apple.developer.team-identifier; do
      buddy "Add :$name string $(granted "$name")" "$ENTITLEMENTS"
    done
    echo "The profile grants passkeys: the app asks for them."
  else
    echo "::warning::The provisioning profile doesn't grant passkeys; signing without it."
  fi
fi

codesign --force --sign "$IDENTITY" --options runtime "$TIMESTAMP" \
  --preserve-metadata=identifier --entitlements "$ENTITLEMENTS" "$APP"
codesign --verify --deep --strict "$APP"
