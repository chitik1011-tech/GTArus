#!/usr/bin/env bash
set -euo pipefail
mkdir -p android-captures
trap 'adb logcat -d > android-captures/logcat.txt || true' EXIT
adb install -r "${1:-dist/GTArus-Godot-debug.apk}"
adb logcat -c
adb shell am start -W -n com.gtarus.godot/com.godot.game.GodotApp
for i in $(seq 1 60); do
  adb logcat -d > android-captures/startup.txt
  if grep -q GTARUS_CITY_READY android-captures/startup.txt; then break; fi
  sleep 2
done
adb logcat -d | grep GTARUS_CITY_READY
# Wait for a rendered main-loop sample, not just asset initialization.
for i in $(seq 1 60); do
  adb logcat -d > android-captures/gameplay.txt
  if grep -q GTARUS_SAMPLE android-captures/gameplay.txt; then break; fi
  sleep 2
done
grep GTARUS_SAMPLE android-captures/gameplay.txt
adb exec-out screencap -p > android-captures/launch.png
read -r W H < <(python3 -c 'import struct; print(*struct.unpack(">II",open("android-captures/launch.png","rb").read(24)[16:24]))')
adb shell input keyevent 33
sleep 5
adb logcat -d > android-captures/input.txt
if ! grep -q GTARUS_MOUNT android-captures/input.txt; then
  adb shell input tap "$((W*904/960))" "$((H*475/540))"
  sleep 5
fi
adb shell input swipe "$((W*94/960))" "$((H*446/540))" "$((W*94/960))" "$((H*385/540))" 2000
sleep 10
adb exec-out screencap -p > android-captures/drive.png
adb logcat -d > android-captures/gameplay.txt
grep GTARUS_SAMPLE android-captures/gameplay.txt
adb shell dumpsys meminfo -d com.gtarus.godot > android-captures/meminfo.txt
grep GTARUS_MOUNT android-captures/gameplay.txt
adb shell pidof com.gtarus.godot
if adb logcat -b crash -d | grep -q com.gtarus.godot; then exit 1; fi
