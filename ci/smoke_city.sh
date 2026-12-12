#!/usr/bin/env bash
set -euo pipefail
APK=app/build/outputs/apk/debug/app-debug.apk
adb install -r "$APK"
adb shell pm clear com.gtarus.street.city
adb logcat -c
trap 'adb logcat -d > startup-log.txt || true' EXIT
adb shell am start -W -n com.gtarus.street.city/com.gtarus.street.MainActivity
for i in $(seq 1 90); do
  if adb logcat -d -s GTArus:I | grep -q FIRST_30_FRAMES_OK; then
    break
  fi
  if adb logcat -b crash -d | grep -q 'com.gtarus.street'; then
    adb logcat -b crash -d
    exit 1
  fi
  sleep 2
done
adb logcat -d -s GTArus:I | grep FIRST_30_FRAMES_OK
adb logcat -d -s GTArus:I | grep 'ASSET_OK scooter'
adb logcat -d -s GTArus:I | grep 'ASSET_OK sedan'
adb logcat -d -s GTArus:I | grep 'ASSET_OK human'
adb logcat -d -s GTArus:I | grep 'ASSET_OK woman'
adb logcat -d -s GTArus:I | grep 'CITY_OSM_OK Novograd'
# Get actual app surface size via screenshot rather than assuming a device resolution.
adb exec-out screencap -p > first-person.png
read W H < <(python3 -c 'import struct; b=open("first-person.png","rb").read(24); print(*struct.unpack(">II",b[16:24]))')
tap(){ adb shell input tap "$(($1*W/960))" "$(($2*H/440))"; }
# Dismiss Android's one-time immersive-mode confirmation if it appears.
tap 770 230
sleep 1
adb exec-out screencap -p > first-person.png
tap 40 25
sleep 1
adb logcat -d -s GTArus:I | grep HUD_MODE
tap 900 25
sleep 1
adb logcat -d -s GTArus:I | grep 'CAMERA_MODE false'
adb exec-out screencap -p > third-person.png
tap 425 399
sleep 2
adb logcat -d -s GTArus:I | grep SPIT_START
# Check the independently animated held objects before movement tests.
tap 900 95
sleep 3
adb logcat -d -s GTArus:I | grep 'SMOKE_MODE true'
adb exec-out screencap -p > smoking.png
tap 900 150
sleep 3
adb logcat -d -s GTArus:I | grep DRINK_START
adb exec-out screencap -p > drinking.png
tap 630 25
sleep 1
adb exec-out screencap -p > menu.png
tap 370 245
sleep 1
# This point selects the pistol from the transport menu; capture the corrected view model.
adb exec-out screencap -p > first-person.png
adb shell pidof com.gtarus.street.city
tap 900 400
sleep 1
adb logcat -d -s GTArus:I | grep 'RIDE_OK true'
tap 773 266
sleep 1
adb logcat -d -s GTArus:I | grep KICK_START
adb shell input swipe "$((773*W/960))" "$((400*H/440))" "$((773*W/960))" "$((400*H/440))" 4500
adb logcat -d -s GTArus:I | grep FORWARD_SPEED_OK
adb shell input swipe "$((105*W/960))" "$((342*H/440))" "$((105*W/960))" "$((422*H/440))" 1000
adb shell input swipe "$((105*W/960))" "$((422*H/440))" "$((105*W/960))" "$((422*H/440))" 1600
adb logcat -d -s GTArus:I | grep WHEELIE_ACTIVE
adb exec-out screencap -p > wheelie.png
tap 900 331
sleep 5
adb logcat -d -s GTArus:I | grep 'TRICK_STARTED'
adb logcat -d -s GTArus:I | grep 'TRICK_LANDED'
tap 900 95
sleep 1
adb logcat -d -s GTArus:I | grep 'SMOKE_MODE true'
tap 900 25
sleep 1
adb logcat -d -s GTArus:I | grep 'CAMERA_MODE true'
tap 900 150
sleep 1
adb logcat -d -s GTArus:I | grep DRINK_START
tap 635 400
sleep 2
adb logcat -d -s GTArus:I | grep FICTIONAL_EFFECT_START
adb shell pidof com.gtarus.street.city
adb exec-out screencap -p > scooter.png
echo "Asset, startup, camera, mount, forward throttle, wheelie, jump, landing and smoke inputs passed"
