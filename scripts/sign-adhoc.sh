#!/bin/bash
# Re-signs an app and everything inside it with an ad-hoc signature, inside out.
#
# Without a Developer ID the app has no Team ID, while embedded frameworks
# such as Sparkle keep their vendor's signature. With the hardened runtime,
# dyld then refuses to load them ("different Team IDs"). Signing every
# nested component ad-hoc makes them match. Entitlements are preserved.
set -euo pipefail

APP="${1:?usage: sign-adhoc.sh path/to/App.app}"

sign() {
  codesign --force --sign - --options runtime --timestamp=none \
    --preserve-metadata=entitlements "$1"
}

# Deepest first: XPC services, helper apps and tools, then frameworks, then the app.
while IFS= read -r -d '' item; do
  sign "$item"
done < <(find "$APP/Contents/Frameworks" -depth \
  \( -name '*.xpc' -o -name '*.app' -o -name 'Autoupdate' \) -print0 2>/dev/null)

while IFS= read -r -d '' item; do
  sign "$item"
done < <(find "$APP/Contents/Frameworks" -depth -maxdepth 1 \
  \( -name '*.framework' -o -name '*.dylib' \) -print0 2>/dev/null)

# The app's own XPC services, such as the site icon decoder.
while IFS= read -r -d '' item; do
  sign "$item"
done < <(find "$APP/Contents/XPCServices" -depth -maxdepth 1 -name '*.xpc' -print0 2>/dev/null)

# Command line helpers, such as the koru MCP bridge.
while IFS= read -r -d '' item; do
  sign "$item"
done < <(find "$APP/Contents/Helpers" -type f -perm -u+x -print0 2>/dev/null)

sign "$APP"
codesign --verify --deep --strict "$APP"
