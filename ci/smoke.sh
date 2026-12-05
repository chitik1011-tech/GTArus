#!/usr/bin/env bash
set -euo pipefail
APK=app/build/outputs/apk/debug/app-debug.apk
adb install -r "$APK"
adb logcat -c
trap 'adb logcat -d > startup-log.txt || true' EXIT
adb shell am start -W -n com.gtarus.street/.MainActivity
for i in $(seq 1 45); do
  if adb logcat -d -s GTArus:I | grep -q FIRST_30_FRAMES_OK; then
    sleep 3
    adb shell pidof com.gtarus.street
    echo "Game rendered 30 frames"
    exit 0
  fi
  if adb logcat -b crash -d | grep -q 'com.gtarus.street'; then
    adb logcat -b crash -d
    exit 1
  fi
  sleep 2
done
echo "Game did not finish drawing 30 frames"
exit 1
