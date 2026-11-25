#!/bin/bash
# Host check for the Android silence finder (android/app/src/main/cpp/uth_whisper.cpp, speech).
# A finder that fails must return null, not an empty array: an empty array is a silent clip,
# and the app then erases the recording. Compiles the real glue against the stubs in
# whisper_glue_test.cpp. The binary stays in a temp dir; nothing is written into the repo.
#
#   tool/whisper_glue_test.sh
set -euo pipefail
cd "$(dirname "$0")/.."

src=${WHISPER_SRC:-$HOME/Development/scratch-uth-speech/whisper.cpp}
glue=android/app/src/main/cpp/uth_whisper.cpp
test=tool/whisper_glue_test.cpp
[[ -f $src/include/whisper.h && -f $src/ggml/include/ggml.h ]] || { echo "no whisper headers at $src"; exit 1; }
[[ -f $glue && -f $test ]] || { echo "missing $glue or $test"; exit 1; }

# Last match wins, so a newer JDK under /Library/Java beats the Java 8 one.
jdk=""
for c in /Library/Java/JavaVirtualMachines/*/Contents/Home; do
  if [[ -f $c/include/jni.h && -f $c/include/darwin/jni_md.h ]]; then jdk=$c; fi
done
if [[ -z $jdk ]]; then
  for c in \
      "/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
      "$HOME/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
      "${JAVA_HOME:-}"; do
    if [[ -n $c && -f $c/include/jni.h && -f $c/include/darwin/jni_md.h ]]; then jdk=$c; break; fi
  done
fi
[[ -n $jdk ]] || { echo "no JDK with jni.h (looked in /Library/Java/JavaVirtualMachines, Android Studio jbr, JAVA_HOME)"; exit 1; }

tmp=$(mktemp -d "${TMPDIR:-/tmp}/whisper-glue.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/android"
# The glue includes <android/log.h>. The host has none; this stand-in is not the NDK header.
cat > "$tmp/android/log.h" << 'EOF'
#pragma once
#define ANDROID_LOG_UNKNOWN 0
#define ANDROID_LOG_DEFAULT 1
#define ANDROID_LOG_VERBOSE 2
#define ANDROID_LOG_DEBUG 3
#define ANDROID_LOG_INFO 4
#define ANDROID_LOG_WARN 5
#define ANDROID_LOG_ERROR 6
#define ANDROID_LOG_FATAL 7
#define ANDROID_LOG_SILENT 8
#ifdef __cplusplus
extern "C" {
#endif
int __android_log_print(int prio, const char * tag, const char * fmt, ...);
#ifdef __cplusplus
}
#endif
EOF

echo "jdk: $jdk"
echo "whisper: $src"
echo "build: $tmp"
# _DARWIN_C_SOURCE so cmath's M_PI is visible under -std=c++17 (the resampler uses it).
clang++ -std=c++17 -Wall -Wextra -Wno-unused-parameter \
  -D_DARWIN_C_SOURCE \
  -I"$tmp" -I"$jdk/include" -I"$jdk/include/darwin" \
  -I"$src/include" -I"$src/ggml/include" \
  -o "$tmp/whisper_glue_test" \
  "$glue" "$test"
"$tmp/whisper_glue_test"
