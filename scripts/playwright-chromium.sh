#!/usr/bin/env bash
# Installs Playwright's Chromium and the system packages it needs, on a Linux runner.
#
# The runner's apt mirror sometimes trickles a font package for 10 minutes where it normally
# takes 20 seconds (2026-12-30, PRs 444 and 446). Each try gets 2 minutes. `timeout` only stops
# npx: the apt-get it starts through sudo runs in its own session, keeps the dpkg lock, and the
# next try failed at once on "Could not get lock". So after a stalled try, stop apt as root,
# wait for the lock and let dpkg finish anything it had half done.
#
# Run it from the folder whose node_modules has Playwright.
set -euo pipefail

for try in 1 2 3; do
  if timeout --kill-after=10 120 npx playwright install --with-deps chromium; then
    exit 0
  fi
  if [[ "$try" == 3 ]]; then
    echo "::error::Installing Chromium for Playwright stalled three times."
    exit 1
  fi
  echo "::warning::Installing Chromium for Playwright took over 2 minutes; stopping apt and trying again."
  sudo pkill -KILL -x apt-get || true
  sudo pkill -KILL -f '^/usr/lib/apt/methods/' || true
  for _ in $(seq 30); do
    sudo fuser /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock > /dev/null 2>&1 || break
    sleep 1
  done
  sudo dpkg --configure -a
done
