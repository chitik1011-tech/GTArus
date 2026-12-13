#!/usr/bin/env bash
set -euo pipefail
mkdir -p android-captures
trap 'adb logcat -d > android-captures/logcat.txt || true' EXIT
adb install -r dist/GTArus-Godot-debug.apk
adb logcat -c
adb shell am start -W -n com.gtarus.godot/com.godot.game.GodotApp
for i in $(seq 1 60); do
  if adb logcat -d | grep -q GTARUS_CITY_READY; then break; fi
  sleep 2
done
adb logcat -d | grep GTARUS_CITY_READY
sleep 5
adb exec-out screencap -p > android-captures/launch.png
adb shell dumpsys meminfo -d com.gtarus.godot > android-captures/meminfo.txt
adb shell pidof com.gtarus.godot
if adb logcat -b crash -d | grep -q com.gtarus.godot; then exit 1; fi
