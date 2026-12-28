#!/usr/bin/env bash
# Creates the two slim test simulators (ADR 0017, docs/testing.md) if they are missing and applies
# Scripts/simslim-profile.json. Safe to run again; no other simulator is touched.
# Needs simslim: brew install mobai-app/tap/simslim
set -euo pipefail
cd "$(dirname "$0")/.."

command -v simslim > /dev/null || { echo "error: simslim is missing (brew install mobai-app/tap/simslim)" >&2; exit 1; }

ensure() { # name, device type
  if ! xcrun simctl list devices available | grep -qF "    $1 ("; then
    xcrun simctl create "$1" "$2" > /dev/null
    echo "Created $1"
  fi
}
ensure "iPhone 17 (slim)" "iPhone 17"
ensure "Apple Watch Series 12 46mm (slim)" "Apple Watch Series 12 (46mm)"

Scripts/test-simulator.sh ios
Scripts/test-simulator.sh watch
