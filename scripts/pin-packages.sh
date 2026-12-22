#!/bin/bash
# Xcode takes Swift package versions from the project's own Package.resolved, not from the
# package's, and XcodeGen makes a new project every time. This copies the reviewed pins
# (Packages/BrowserKit/Package.resolved) into the project. Run it after `xcodegen generate`, from
# the root of the checkout; build with -onlyUsePackageVersionsFromResolvedFile so a version can
# only change in a pull request (docs/SECURITY_CHECKS.md).
set -euo pipefail
PINS=Packages/BrowserKit/Package.resolved
if [[ ! -f "$PINS" ]]; then
  echo "::warning::No $PINS: package versions float."
  exit 0
fi
mkdir -p Koru.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
cp "$PINS" Koru.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
