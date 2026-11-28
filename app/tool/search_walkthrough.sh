#!/bin/bash
# A film of search to watch (integration_test/search_walkthrough_test.dart) on an iPhone simulator
# or an Android emulator, into ../design/sim/search/<platform>/search-walkthrough.mp4. The device
# must have a passcode, so the app lock is on for the last step.
#
#   tool/search_walkthrough.sh <device id> [ios|android]
set -uo pipefail
cd "$(dirname "$0")/.."
DEVICE="$1"
KIND="${2:-ios}"
OUT_DIR="$(cd .. && pwd)/design/sim/search/$KIND"
FILM="$OUT_DIR/search-walkthrough.mp4"
mkdir -p "$OUT_DIR"
if [[ "$KIND" == ios ]]; then
  xcrun simctl status_bar "$DEVICE" override --time 9:41 --batteryState discharging --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
  tool/sim_permissions.sh grant "$DEVICE" >/dev/null
fi
timeout 1200 flutter drive -d "$DEVICE" --driver=test_driver/integration_test.dart --target=integration_test/search_walkthrough_test.dart 2>&1 |
  while IFS= read -r line; do
    echo "$line"
    case "$line" in
      *"REC start"*)
        if [[ "$KIND" == ios ]]; then
          xcrun simctl io "$DEVICE" recordVideo --codec h264 --force "$FILM" >/dev/null 2>&1 &
        else
          adb -s "$DEVICE" shell screenrecord --bit-rate 6000000 /sdcard/search-walkthrough.mp4 >/dev/null 2>&1 &
        fi
        REC=$! ;;
      *"REC stop"*)
        if [[ "$KIND" == ios ]]; then
          kill -INT "$REC"; wait "$REC"
        else
          adb -s "$DEVICE" shell pkill -INT screenrecord; wait "$REC"; sleep 2
          adb -s "$DEVICE" pull /sdcard/search-walkthrough.mp4 "$FILM" >/dev/null
          adb -s "$DEVICE" shell rm /sdcard/search-walkthrough.mp4
        fi
        echo "film: $FILM" ;;
    esac
  done
