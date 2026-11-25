#!/bin/bash
# The one-time speech-model download, two defects (SPEECH-7, SPEECH-8), on a 64-byte fixture.
# Never the real model: the app still checks the size and SHA-256 in lib/record/words_model.dart,
# so this file is refused once it arrives. What is checked is the requests, not a finished install.
#
#   tool/android_model_fetch.sh [avd]          default Pixel_10_Pro
#   SHORT=1 tool/android_model_fetch.sh [avd]  the app expects a 128-byte model: a host whose file
#                                              is shorter than the model
#
# Starts tool/model_server.py with --drop-after 32 --refuse-range --log-headers, builds a debug
# APK pointed at it, boots the emulator with its audio off, taps Download the way
# tool/android_words.py does, waits 40 seconds, shuts the emulator and the server down, then:
#   1. no request's User-Agent contains Android, Build/ or Dalvik
#   2. after a 416 to Range: bytes=32-, the next request has no Range header
#   3. (SHORT=1 instead of 2) the short file is not downloaded over and over: the first answer
#      already says it is 64 bytes, not 128, and that is the only request
# Exits non-zero if either fails. The log and the screen, if the tap fails, land in
# build/android_model_fetch/<avd>/.
set -uo pipefail
cd "$(dirname "$0")/.."
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export ANDROID_HOME="$SDK"
export PATH="$SDK/platform-tools:$SDK/emulator:$PATH"
AVD=Pixel_10_Pro
[[ $# -gt 0 && "$1" != --* ]] && { AVD=$1; shift; }
OUT=build/android_model_fetch/$AVD
PORT=4341
mkdir -p "$OUT"
FIXTURE=$OUT/fixture.bin
LOG=$OUT/requests.log

limit() { # limit SECONDS command...: stopped if it runs longer
  local s=$1; shift
  perl -e 'alarm shift; exec @ARGV or die "cannot run $ARGV[0]"' "$s" "$@"
  local code=$?
  [[ $code == 142 ]] && echo "TIMED OUT after ${s}s: $*"
  return $code
}

started=0 server= DEV=
cleanup() {
  if [[ -n "$server" ]]; then
    kill "$server" 2>/dev/null || true
    wait "$server" 2>/dev/null || true
    echo "== model server stopped"
    server=
  fi
  if [[ $started == 1 ]]; then
    if [[ -n "$DEV" ]]; then
      adb -s "$DEV" shell settings delete global sys_storage_threshold_max_bytes >/dev/null 2>&1 || true
      adb -s "$DEV" emu kill >/dev/null 2>&1 || true
      for _ in $(seq 60); do adb devices | grep -q "^$DEV" || break; sleep 1; done
    fi
    echo "== emulator shut down"
    started=0
  fi
}
trap cleanup EXIT

# 64 random bytes. The name in the URL is what the server matches; the app still stores it
# under the model's own name.
python3 -I -c 'import os,sys; open(sys.argv[1],"wb").write(os.urandom(64))' "$FIXTURE"
[[ $(stat -f %z "$FIXTURE") == 64 ]] || { echo "the fixture is not 64 bytes"; exit 1; }

: >"$LOG"
python3 -I tool/model_server.py "$FIXTURE" --port $PORT --log "$LOG" \
  --drop-after 32 --refuse-range --log-headers >"$OUT/server.log" 2>&1 &
server=$!
for _ in $(seq 50); do
  grep -q '^serving ' "$OUT/server.log" && break
  sleep 0.1
done
grep -q '^serving ' "$OUT/server.log" || { echo "the model server did not start"; cat "$OUT/server.log"; exit 1; }
echo "== serving a 64-byte fixture on 127.0.0.1:$PORT"

NAME=$(basename "$FIXTURE")
limit 900 flutter build apk --debug --target-platform android-arm64 \
  --dart-define=WORDS_MODEL_URL=http://10.0.2.2:$PORT/$NAME \
  --dart-define=WORDS_MODEL_BYTES=$([[ ${SHORT:-0} == 1 ]] && echo 128 || echo 64) \
  >"$OUT/build.log" 2>&1 || { echo "the build failed"; tail -40 "$OUT/build.log"; exit 1; }
echo "== debug apk built"

DEV=$(adb devices | awk '/^emulator-/{print $1; exit}')
if [[ -n "$DEV" ]]; then
  echo "an emulator is already running ($DEV); shut it down first, so this run starts it with -no-audio"
  exit 1
fi
echo "== booting $AVD"
emulator -avd "$AVD" -no-snapshot-load -no-boot-anim -no-audio -crash-report-mode never >"$OUT/emulator.log" 2>&1 &
started=1
for _ in $(seq 120); do
  DEV=$(adb devices | awk '/^emulator-/{print $1; exit}')
  [[ -n "$DEV" && "$(adb -s "$DEV" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]] && break
  sleep 2
done
[[ -n "$DEV" && "$(adb -s "$DEV" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]] \
  || { echo "the emulator did not boot"; exit 1; }
echo "== on $DEV, Android $(adb -s "$DEV" shell getprop ro.build.version.release | tr -d '\r')"
# small emulator disks: Android's low-storage line lowered for this run only (put back at the end)
adb -s "$DEV" shell settings put global sys_storage_threshold_max_bytes 31457280
adb -s "$DEV" shell 'cmd connectivity airplane-mode disable; svc wifi enable; svc data enable' >/dev/null 2>&1
adb -s "$DEV" uninstall dev.summitstudio.uponthyhead >/dev/null 2>&1 || true
adb -s "$DEV" shell pm trim-caches 4G >/dev/null 2>&1 || true
limit 180 adb -s "$DEV" install build/app/outputs/flutter-apk/app-debug.apk >"$OUT/install.log" 2>&1 \
  || { echo "the install failed"; cat "$OUT/install.log"; exit 1; }
echo "== installed"

# The same taps as tool/android_words.py first_run_to_model, then Download. The 40 s is for the
# resume to be tried again; the log is what the checks read.
limit 420 python3 -I - "$DEV" "$OUT" <<'PY'
import sys, time
sys.path.insert(0, 'tool')
from android_ui import Device

d = Device(sys.argv[1])
out = sys.argv[2]

def screen():
    try:
        return [n[0][:80] for n in d.nodes()]
    except Exception as e:
        return [f'(no screen: {e!r})']

try:
    d.launch()
    # A fresh install starts at the welcome (the same taps as android_words.py
    # first_run_to_model). A reinstall can come back already on the model step.
    end = time.monotonic() + 45
    where = None
    while time.monotonic() < end:
        if d.has('Writing the words down') and d.has('^Download$'):
            where = 'model'
            break
        if d.has('^Continue') or d.has('^Allow microphone') or d.has('^A few things first'):
            where = 'welcome'
            break
        time.sleep(0.7)
    if where == 'welcome':
        # the welcome's Continue is shown while the page is still opening, when a tap does nothing
        for _ in range(5):
            d.tap('^Continue', 40)
            try:
                d.wait('^A few things first|^Allow microphone', 10)
                break
            except TimeoutError:
                pass
        d.tap('^Allow microphone')
        d.tap('^While using the app')
        d.tap('^Allow notifications')
        d.tap('^Allow$')
        d.wait('Notifications\\. Optional.*Allowed')
        d.tap('^Continue')
        d.wait('^Writing the words down', 30)
    elif where != 'model':
        raise TimeoutError(f'neither the welcome nor Download; showing: {screen()}')
    d.tap('^Download$', 30)
    print('== tapped Download', flush=True)
except Exception as e:
    print(f'== could not reach Download: {e!r}', flush=True)
    print('screen:', screen(), flush=True)
    try:
        d.shot(f'{out}/could-not-download.png')
    except Exception:
        pass
    sys.exit(2)
PY
tap=$?
if [[ $tap == 0 ]]; then
  echo "== waiting 40s"
  sleep 40
else
  echo "== Download was not tapped; checking the log anyway"
fi

if [[ -n "$DEV" ]]; then
  adb -s "$DEV" logcat -d -s model:I >"$OUT/model.logcat" 2>/dev/null || true
fi

echo "== requests"
cat "$LOG" 2>/dev/null || true

python3 -I - "$LOG" "${SHORT:-0}" <<'PY'
import re, sys
path = sys.argv[1]
short = sys.argv[2] == '1'
try:
    raw = open(path).read().splitlines()
except OSError as e:
    print(f'CHECK 1 FAIL (User-Agent)\n  no log: {e}')
    print('CHECK 2 FAIL (416 resume)\n  no log')
    sys.exit(1)

rows = [re.sub(r'^\d\d:\d\d:\d\d ', '', line) for line in raw]
requests = []
headers = []
for line in rows:
    if line.startswith('header '):
        key, _, value = line[len('header '):].partition(': ')
        headers.append((key, value))
    elif line.startswith('GET ') and 'range=' in line:
        requests.append((headers, line))
        headers = []

bad = re.compile(r'Android|Build/|Dalvik')
ua_fail = []
if not requests:
    ua_fail.append('no request was logged, so no User-Agent was seen')
for i, (hdrs, line) in enumerate(requests, 1):
    uas = [v for k, v in hdrs if k.lower() == 'user-agent']
    if not uas:
        ua_fail.append(f'request {i} has no User-Agent ({line})')
    elif bad.search(uas[0]):
        ua_fail.append(f'request {i} User-Agent: {uas[0]}')

range_fail = []
seen = False
for i, (_, line) in enumerate(requests):
    if "range='bytes=32-'" in line and re.search(r'\b416\b', line):
        seen = True
        if i + 1 >= len(requests):
            range_fail.append('416 to bytes=32- was the last request; nothing followed it')
        else:
            nxt = requests[i + 1][1]
            m = re.search(r"range=('(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\")", nxt)
            rng = m.group(1) if m else '?'
            if rng != "''":
                range_fail.append(f'the next request still has range={rng}: {nxt}')
        break
if not seen:
    range_fail.append('no 416 to Range: bytes=32-')

print('== per request')
for hdrs, line in requests:
    ua = next((v for k, v in hdrs if k.lower() == 'user-agent'), '(none)')
    print(f'  {line}')
    print(f'    User-Agent: {ua}')
if ua_fail:
    print('CHECK 1 FAIL (User-Agent)')
    for item in ua_fail:
        print(f'  {item}')
else:
    print('CHECK 1 PASS (User-Agent)')
if short:
    range_fail = [f'{len(requests)} requests in 40 s: the short file was asked for again'] if len(requests) != 1 else []
    name = 'CHECK 3 (short file)'
else:
    name = 'CHECK 2 (416 resume)'
if range_fail:
    print(f'{name} FAIL')
    for item in range_fail:
        print(f'  {item}')
else:
    print(f'{name} PASS')
sys.exit(1 if ua_fail or range_fail else 0)
PY
code=$?
# A missed tap is a failed run even if the log happened to look fine.
[[ $tap != 0 && $code == 0 ]] && code=$tap
exit $code
