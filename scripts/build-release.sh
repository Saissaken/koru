#!/bin/bash
# Builds Koru.app in Release, signs it ad hoc, zips it to Koru.zip and checks the zip launches.
# Run it from the root of the checkout to build. The release workflow uses it for nightlies
# (Apple silicon only) and for stable builds (Apple silicon and Intel).
#
#   build-release.sh BUILD "ARCHS"      e.g. build-release.sh 61 arm64
#                                            build-release.sh 61 "arm64 x86_64"
#
# SWIFT_COMPILATION_MODE=incremental (nightlies) compiles only the files that changed since the
# cached build; the default, wholemodule (stable), optimizes across files and compiles every
# file of a changed module again.
set -euo pipefail
BUILD="$1"
ARCHS="$2"
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
APP=build/Build/Products/Release/Koru.app
# Package versions come from the reviewed Package.resolved (an older checkout without one floats).
"$SCRIPTS/pin-packages.sh"
PINNED=()
[[ -f Koru.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved ]] && PINNED=(-onlyUsePackageVersionsFromResolvedFile)

# No dSYM: it's never published, and dsymutil only adds time to every build.
# DEPLOYMENT_POSTPROCESSING: `xcodebuild build` strips the symbol table only with it, as an
# archive does. Nothing in Koru reads symbols; a crash report's offsets can still be matched by
# building its commit again with DEPLOYMENT_POSTPROCESSING=NO.
set +e
xcodebuild build \
  -project Koru.xcodeproj \
  -scheme Koru \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath build \
  -skipPackagePluginValidation \
  -skipMacroValidation \
  -showBuildTimingSummary \
  ${PINNED[@]+"${PINNED[@]}"} \
  COMPILER_INDEX_STORE_ENABLE=NO \
  SWIFT_EMIT_LOC_STRINGS=YES \
  DEBUG_INFORMATION_FORMAT=dwarf \
  DEPLOYMENT_POSTPROCESSING=YES \
  STRIP_INSTALLED_PRODUCT=YES \
  ARCHS="$ARCHS" \
  SWIFT_COMPILATION_MODE="${SWIFT_COMPILATION_MODE:-wholemodule}" \
  ONLY_ACTIVE_ARCH=NO \
  MARKETING_VERSION="$BUILD" \
  CURRENT_PROJECT_VERSION="$BUILD" \
  KORU_CHANNEL=release \
  > build.log 2>&1
set -e
grep -E "error:|BUILD (SUCCEEDED|FAILED)" build.log || true
# Where the build time goes, for docs/CI_TIMINGS.md.
sed -n '/Build Timing Summary/,/^\*\*/p' build.log | head -40
grep -q "BUILD SUCCEEDED" build.log

BUILT=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$APP/Contents/Info.plist")
if [[ "$BUILT" != "$BUILD" ]]; then
  echo "::error::CFBundleVersion is $BUILT, expected $BUILD. Sparkle would offer the same update forever."
  exit 1
fi
for arch in $ARCHS; do
  lipo "$APP/Contents/MacOS/Koru" -verify_arch "$arch" || { echo "::error::Koru.app has no $arch code."; exit 1; }
done
# What the download weighs, in the log of every release: the app, its executable and the zip below.
du -sh "$APP" "$APP/Contents/MacOS/Koru"
"$SCRIPTS/sign-adhoc.sh" "$APP"
ditto -c -k --keepParent "$APP" Koru.zip
shasum -a 256 Koru.zip | tee Koru.zip.sha256
du -h Koru.zip

# Launch the zip as people get it. Every Mach-O inside must be signed like the app: ad hoc, no Team ID.
rm -rf check && mkdir check
ditto -x -k Koru.zip check
find check/Koru.app -type f -perm -u+x -print0 | while IFS= read -r -d '' f; do
  if file "$f" | grep -q Mach-O; then
    info=$(codesign -dv "$f" 2>&1)
    echo "$info" | grep -q "Signature=adhoc" || { echo "::error::$f is not signed ad hoc"; echo "$info"; exit 1; }
    echo "$info" | grep -q "TeamIdentifier=not set" || { echo "::error::$f has a Team ID"; echo "$info"; exit 1; }
  fi
done
codesign -d --entitlements - check/Koru.app 2>&1 | grep -q disable-library-validation
"$SCRIPTS/launch-check.sh" check/Koru.app
