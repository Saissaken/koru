#!/bin/bash
# Rebuilds the bundled DuckDuckGo Autoconsent (MPL-2.0) for the CookieBanners feature.
# Usage: scripts/update-autoconsent.sh [version]   (default: the version below)
# Needs Node and npm. Writes autoconsent.js, its rules (autoconsent-rules.json) and the license next to the feature,
# and their SHA-256 in security/bundled-code.sha256. The build is reproducible: the security workflow runs this
# script again and fails when the committed files differ from what the npm package builds.
set -euo pipefail

VERSION="${1:-19.1.0}"
# npm's integrity hash of the default version's package, so a changed upload can't slip in.
INTEGRITY_19_1_0="sha512-FhKRNPYtXuYX4SjkPX/sRbfVloFZdykdZjCWIQdcc/+dDp+zXjZqCyIVtnMgDi57dz/Ns5mj7qE64vEbcHs9wg=="
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/Packages/BrowserKit/Sources/CookieBanners/Resources"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cd "$WORK"
npm pack --silent --json "@duckduckgo/autoconsent@$VERSION" > pack.json
if [[ "$VERSION" == "19.1.0" ]]; then
  grep -q "\"integrity\": \"$INTEGRITY_19_1_0\"" pack.json || { echo "The autoconsent $VERSION package isn't the one Koru was built with." >&2; exit 1; }
fi
mkdir package-src && tar xzf duckduckgo-autoconsent-*.tgz -C package-src
SRC="$WORK/package-src/package"
mkdir -p "$SRC/koru" && cp "$ROOT/scripts/autoconsent/koru-content.ts" "$SRC/koru/content.ts"

# esbuild from the lockfile in scripts/autoconsent/tools (npm ci checks every package's hash).
mkdir tools && cp "$ROOT/scripts/autoconsent/tools/package.json" "$ROOT/scripts/autoconsent/tools/package-lock.json" tools/
(cd tools && npm ci --silent --no-audit --no-fund > /dev/null)
"$WORK/tools/node_modules/.bin/esbuild" "$SRC/koru/content.ts" --bundle --format=iife --target=es2021 --minify \
    --legal-comments=none --banner:js="/* DuckDuckGo Autoconsent $VERSION, MPL-2.0: https://github.com/duckduckgo/autoconsent. Bundled for Koru by scripts/update-autoconsent.sh. */" \
    --footer:js="/* koru */" --outfile="$WORK/bundle.js"
# Any exception is kept for cookieBanners.status instead of being lost in the page's console.
{ echo "try {"; cat "$WORK/bundle.js"; echo "} catch (error) { globalThis.koruCookieBannersError = String(error) + ' ' + (error && error.stack || ''); }"; } > "$OUT/autoconsent.js"
cp "$SRC/rules/compact-rules.json" "$OUT/autoconsent-rules.json"
cp "$SRC/LICENSE" "$OUT/LICENSE-autoconsent.txt"
{
  echo "# SHA-256 of bundled third-party code, written by scripts/update-autoconsent.sh."
  echo "# scripts/privacy-check.py fails when a file no longer matches. Never edit by hand."
  (cd "$ROOT" && shasum -a 256 Packages/BrowserKit/Sources/CookieBanners/Resources/autoconsent.js \
    Packages/BrowserKit/Sources/CookieBanners/Resources/autoconsent-rules.json)
} > "$ROOT/security/bundled-code.sha256"
echo "Autoconsent $VERSION → $OUT/autoconsent.js ($(wc -c < "$OUT/autoconsent.js") bytes)"
