#!/bin/bash
# Builds Koru.dmg (and Koru.dmg.sha256) from an app that build-release.sh already checked, then
# mounts it and checks it: the Applications link, the window layout, the signature and the build.
# The release workflow runs it for nightlies and for stable builds; it never stops a release:
# when it fails, the release ships Koru.zip alone.
#
#   build-dmg.sh APP BUILD      e.g. build-dmg.sh check/Koru.app 61
set -euo pipefail
APP="$1"
BUILD="$2"
DMG="$(cd "$(dirname "$0")" && pwd)"
rm -f Koru.dmg Koru.dmg.sha256

# Koru.dmg is the download for people: the app next to an Applications link on a branded
# window. Sparkle and Homebrew keep using Koru.zip.
python3 -c 'import sys; assert sys.version_info >= (3, 11), sys.version'
rm -rf dmgenv && python3 -m venv dmgenv
dmgenv/bin/pip install --quiet --disable-pip-version-check --no-deps --only-binary :all: --require-hashes -r "$DMG/requirements.txt"
tiffutil -cathidpicheck "$DMG/background.png" "$DMG/background@2x.png" -out dmg-background.tiff
dmgenv/bin/dmgbuild -s "$DMG/settings.py" -D app="$APP" -D background=dmg-background.tiff "Koru" Koru.dmg

MOUNT=$(mktemp -d)
hdiutil attach Koru.dmg -nobrowse -readonly -mountpoint "$MOUNT"
trap 'hdiutil detach "$MOUNT" -force' EXIT
[[ "$(readlink "$MOUNT/Applications")" == /Applications ]] || { echo "::error::No Applications link in Koru.dmg"; exit 1; }
[[ -f "$MOUNT/.DS_Store" ]] || { echo "::error::Koru.dmg has no window layout"; exit 1; }
codesign --verify "$MOUNT/Koru.app"
BUILT=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$MOUNT/Koru.app/Contents/Info.plist")
[[ "$BUILT" == "$BUILD" ]] || { echo "::error::Koru.dmg holds build $BUILT, expected $BUILD"; exit 1; }
ls -la "$MOUNT"
shasum -a 256 Koru.dmg | tee Koru.dmg.sha256
du -h Koru.dmg
