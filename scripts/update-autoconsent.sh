#!/bin/bash
# Rebuilds the bundled DuckDuckGo Autoconsent (MPL-2.0) for the CookieBanners feature.
# Usage: scripts/update-autoconsent.sh [version]   (default: the version below)
# Needs Node and npm. Writes autoconsent.js, its rules (autoconsent-rules.json) and the license next to the feature.
set -euo pipefail

VERSION="${1:-19.1.0}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/Packages/BrowserKit/Sources/CookieBanners/Resources"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cd "$WORK"
npm pack --silent "@duckduckgo/autoconsent@$VERSION" > /dev/null
mkdir package-src && tar xzf duckduckgo-autoconsent-*.tgz -C package-src
SRC="$WORK/package-src/package"
mkdir -p "$SRC/koru" && cp "$ROOT/scripts/autoconsent/koru-content.ts" "$SRC/koru/content.ts"

mkdir tools && (cd tools && npm init -y > /dev/null && npm install --silent --no-audit --no-fund esbuild@0.28 > /dev/null)
"$WORK/tools/node_modules/.bin/esbuild" "$SRC/koru/content.ts" --bundle --format=iife --target=es2021 --minify \
    --legal-comments=none --banner:js="/* DuckDuckGo Autoconsent $VERSION, MPL-2.0: https://github.com/duckduckgo/autoconsent. Bundled for Koru by scripts/update-autoconsent.sh. */" \
    --footer:js="/* koru */" --outfile="$WORK/bundle.js"
# Any exception is kept for cookieBanners.status instead of being lost in the page's console.
{ echo "try {"; cat "$WORK/bundle.js"; echo "} catch (error) { globalThis.koruCookieBannersError = String(error) + ' ' + (error && error.stack || ''); }"; } > "$OUT/autoconsent.js"
cp "$SRC/rules/compact-rules.json" "$OUT/autoconsent-rules.json"
cp "$SRC/LICENSE" "$OUT/LICENSE-autoconsent.txt"
echo "Autoconsent $VERSION → $OUT/autoconsent.js ($(wc -c < "$OUT/autoconsent.js") bytes)"
