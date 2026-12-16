#!/bin/bash
# Changes the Sparkle appcast and publishes it on the `appcast` branch, which Koru reads from
# raw.githubusercontent.com. Kept off the releases page on purpose.
#
#   publish-appcast.sh add BUILD URL LENGTH SIGNATURE
#   publish-appcast.sh promote BUILD
#
# Needs GH_TOKEN and a checkout with push rights (GitHub Actions).
set -euo pipefail
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
FEED="$(mktemp -d)"
trap 'rm -rf "$FEED"' EXIT

for attempt in 1 2 3 4; do
  rm -rf "$FEED/repo"
  if git fetch -q origin appcast 2>/dev/null; then
    git worktree add -q -f -B appcast "$FEED/repo" FETCH_HEAD
  else
    git worktree add -q -f --detach "$FEED/repo"
    git -C "$FEED/repo" checkout -q --orphan appcast
    git -C "$FEED/repo" rm -rfq . >/dev/null
    # First run: start from the feed builds up to now were published with.
    gh release download updates --pattern appcast.xml --dir "$FEED/repo" 2>/dev/null || true
  fi
  python3 -I "$SCRIPTS/appcast.py" "$1" "$FEED/repo/appcast.xml" "${@:2}"
  git -C "$FEED/repo" add appcast.xml
  git -C "$FEED/repo" -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
    commit -qm "Appcast: $* [skip ci]" || true
  if git -C "$FEED/repo" push -q origin appcast; then
    # Builds made before the feed moved still read it from the `updates` release.
    if gh release view updates >/dev/null 2>&1; then
      gh release upload updates "$FEED/repo/appcast.xml" --clobber
    fi
    git worktree remove -f "$FEED/repo"
    exit 0
  fi
  git worktree remove -f "$FEED/repo"
  sleep $((attempt * 5))
done
echo "::error::Couldn't publish the appcast."
exit 1
