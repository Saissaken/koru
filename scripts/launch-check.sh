#!/bin/bash
# Fails if the app does not stay running for a few seconds after launch.
# Catches dyld and code-signing failures that only show up at launch time.
set -uo pipefail

APP="${1:?usage: launch-check.sh path/to/App.app}"
NAME=$(basename "$APP" .app)

"$APP/Contents/MacOS/$NAME" > launch.log 2>&1 &
PID=$!
sleep 10
if kill -0 "$PID" 2>/dev/null; then
  kill "$PID"
  echo "Launch check passed."
else
  wait "$PID"; STATUS=$?
  echo "::error::$NAME exited at launch with status $STATUS"
  cat launch.log
  exit 1
fi
