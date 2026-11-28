#!/bin/bash
# One quick look at search on the sky (integration_test/search_shot_test.dart) on an iPhone simulator
# or an Android emulator: the device's own screenshots into ../design/sim/search/<platform>/.
#
#   tool/search_shot.sh <device id> [ios|android]
set -uo pipefail
cd "$(dirname "$0")/.."
DEVICE="$1"
KIND="${2:-ios}"
OUT_DIR="$(cd .. && pwd)/design/sim/search/$KIND"
mkdir -p "$OUT_DIR"
if [[ "$KIND" == ios ]]; then
  xcrun simctl status_bar "$DEVICE" override --time 9:41 --batteryState discharging --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
  tool/sim_permissions.sh grant "$DEVICE" >/dev/null
fi
snap() {
  if [[ "$KIND" == ios ]]; then
    xcrun simctl io "$DEVICE" screenshot "$OUT_DIR/$1.png" >/dev/null 2>&1
  else
    adb -s "$DEVICE" exec-out screencap -p >"$OUT_DIR/$1.png"
  fi
}
timeout 1200 flutter drive -d "$DEVICE" --driver=test_driver/integration_test.dart --target=integration_test/search_shot_test.dart 2>&1 |
  while IFS= read -r line; do
    echo "$line"
    case "$line" in
      *SIMSHOT*) snap "${line##*SIMSHOT }" ;;
    esac
  done
