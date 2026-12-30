#!/bin/bash
# What someone who already has Koru goes through when releases change signature: the ad-hoc build
# they have, with a tab open, becomes the newly signed one. Checks that it opens without asking
# anything, in the same storage, with the tab still there, and that going back works too.
#
#   upgrade-test.sh swap OLD_APP NEW_APP               replaces the app by hand (drag, Homebrew)
#   upgrade-test.sh sparkle OLD_APP NEW_APP            waits for Koru to update itself from the
#                                                      feed OLD_APP was pointed at
# Only for a CI Mac: it replaces /Applications/Koru.app and the app's storage.
set -euo pipefail
MODE="$1" OLD="$2" NEW="$3"
[[ -n "${GITHUB_ACTIONS:-}" ]] || { echo "Only for CI: this would replace your Koru."; exit 1; }
APP=/Applications/Koru.app
DATA="$HOME/Library/Containers/com.saissaken.koru/Data/Library/Application Support/com.saissaken.koru"
MARKER="https://example.com/?koru-upgrade-$MODE"
mkdir -p upgrade-shots

build() { /usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$APP/Contents/Info.plist" 2>/dev/null; }
running() { pgrep -f "^$APP/Contents/MacOS/Koru" >/dev/null; }
fail() {
  screencapture -x "upgrade-shots/$MODE-failed.png" || true
  ls -laR "$DATA" 2>/dev/null | head -60 || true
  log show --last 3m --style compact --predicate \
    'process == "Koru" OR process == "Autoupdate" OR process == "secinitd" OR process == "containermanagerd" OR process == "syspolicyd" OR process == "tccd"' \
    2>/dev/null | grep -iE "koru|sparkle" | tail -80 || true
  echo "::error::$MODE: $1"
  exit 1
}
wait_for() { # seconds, what, command...
  local seconds="$1" what="$2"; shift 2
  for _ in $(seq 1 "$seconds"); do if "$@"; then return 0; fi; sleep 1; done
  fail "$what"
}
# Through Launch Services, as a person opens it: started from this script, Koru would borrow the
# script's own privacy permissions and hide a prompt.
start() {
  open -a "$APP" "$@"
  wait_for 30 "Koru $(build) didn't open" running
  sleep 12
  running || fail "Koru $(build) closed by itself"
  screencapture -x "upgrade-shots/$MODE-$(build).png" || true
}
quit() {
  osascript -e 'tell application id "com.saissaken.koru" to quit' || fail "Koru didn't take the quit"
  wait_for 40 "Koru $(build) didn't quit" not_running
}
not_running() { ! running; }
has_tab() { grep -rqF "koru-upgrade-$MODE" "$DATA" --include=Session.json; }
# Koru saves on quit, so a session file newer than the start proves this build wrote there.
check_data() {
  has_tab || fail "Koru $1 lost the open tab"
  [[ -n "$(find "$DATA" -name Session.json -newer started)" ]] || fail "Koru $1 can't write in its storage"
  echo "Koru $1 opened, kept the tab and saved."
}
install() { rm -rf "$APP"; ditto "$1" "$APP"; }

rm -rf "$HOME/Library/Containers/com.saissaken.koru" 2>/dev/null || true
install "$OLD"
OLD_BUILD=$(build)
start "$MARKER"
if [[ "$MODE" == sparkle ]]; then
  # Written once the update is downloaded, checked and waiting for Koru to quit.
  wait_for 180 "the update never got ready" test -f "$DATA/Previous Version.json"
fi
quit
has_tab || fail "the old build saved no tab, so this test proves nothing"

NEW_BUILD=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$NEW/Contents/Info.plist")
if [[ "$MODE" == sparkle ]]; then
  updated() { [[ "$(build)" == "$NEW_BUILD" ]]; }
  wait_for 120 "Sparkle didn't install the new build" updated
  sleep 5
else
  install "$NEW"
fi
codesign --verify --deep --strict "$APP" || fail "the installed app's signature is broken"
[[ "$(codesign -dvv "$APP" 2>&1)" != *Signature=adhoc* ]] || fail "the installed app is still ad hoc"

touch started; sleep 1
start; quit; check_data "$NEW_BUILD (new signature)"

# Go Back to Previous Version puts the ad-hoc build back.
install "$OLD"
touch started; sleep 1
start; quit; check_data "$OLD_BUILD (put back)"
echo "$MODE: OK"
