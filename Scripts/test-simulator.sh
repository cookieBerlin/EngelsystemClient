#!/usr/bin/env bash
# Prints the xcodebuild destination for test runs (ADR 0017, docs/testing.md): the slim simulator made by
# Scripts/setup-slim-simulators.sh, or the stock one when simslim or that simulator is missing.
# Usage: Scripts/test-simulator.sh ios|watch
# Env:   STOCK_SIMULATORS=1 always uses the stock simulator (release checks).
set -euo pipefail
cd "$(dirname "$0")/.."

case "${1:-}" in
  ios) platform="iOS Simulator" stock="iPhone 17" slim="iPhone 17 (slim)" ;;
  watch) platform="watchOS Simulator" stock="Apple Watch Series 12 (46mm)" slim="Apple Watch Series 12 46mm (slim)" ;;
  *) echo "usage: $0 ios|watch" >&2; exit 2 ;;
esac

use_stock() {
  echo "Test simulator: $stock (stock, $1)" >&2
  echo "platform=$platform,name=$stock"
  exit 0
}

[[ "${STOCK_SIMULATORS:-0}" == 1 ]] && use_stock "STOCK_SIMULATORS=1"
command -v simslim > /dev/null || use_stock "simslim is not installed"
udid="$(xcrun simctl list devices available | awk -v name="    $slim (" 'index($0, name) == 1 { print substr($0, length(name) + 1, 36); exit }')"
[[ -n "$udid" ]] || use_stock "run Scripts/setup-slim-simulators.sh for the slim one"

# Reapplies the profile when it was lost (e.g. after an erase); does nothing when it still matches.
mode=()
xcrun simctl list devices booted | grep -qF "$udid" || mode=(--no-boot)
simslim on "$udid" ${mode[@]+"${mode[@]}"} --profile Scripts/simslim-profile.json >&2 || use_stock "simslim failed"
echo "Test simulator: $slim" >&2
echo "platform=$platform,id=$udid"
