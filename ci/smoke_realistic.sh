#!/usr/bin/env bash
set -euo pipefail

# Keep bottom-row touch controls clear of the emulator's launcher gestures.
adb shell cmd overlay enable-exclusive --user 0 --category com.android.internal.systemui.navbar.threebutton
adb shell settings put secure immersive_mode_confirmations confirmed
bash ci/smoke_city.sh
package=com.gtarus.street.city
trap 'adb logcat -d > startup-log.txt || true' EXIT

adb logcat -d -s GTArus:I | grep 'CITY_TILE_READY'
read -r width height < <(python3 -c 'import struct; print(*struct.unpack(">II",open("scooter.png","rb").read(24)[16:24]))')
tap(){ adb shell input tap "$(($1*width/960))" "$(($2*height/440))"; }
game_log(){ adb logcat -d -s GTArus:I; }
wait_for_profile(){
  local profile="$1" match
  for ((attempt=0; attempt<30; attempt++)); do
    if match=$(game_log | grep -F "$profile"); then
      printf '%s\n' "$match"
      return
    fi
    if ! adb shell pidof "$package" >/dev/null; then
      adb logcat -b crash -d
      return 1
    fi
    sleep 1
  done
  echo "Timed out waiting for $profile"
  return 1
}

tap 490 26
tap 460 319
tap 460 216
wait_for_profile 'QUALITY_PROFILE MEDIUM shadow=512'
tap 460 216
wait_for_profile 'QUALITY_PROFILE HIGH shadow=1024'
tap 460 110
sleep 5
adb exec-out screencap -p > graphics-high.png
tap 490 26
tap 460 216
wait_for_profile 'QUALITY_PROFILE ULTRA shadow=2048'
tap 460 216
wait_for_profile 'QUALITY_PROFILE LOW shadow=0'
tap 460 110
sleep 5
adb exec-out screencap -p > graphics-low.png
adb shell dumpsys meminfo -d "$package" > emulator-meminfo.txt

adb shell input keyevent KEYCODE_HOME
sleep 2
adb shell am start -W -n "$package/com.gtarus.street.MainActivity"
sleep 5
adb shell pidof "$package"
if game_log | grep -E 'CITY_TILE_FAILED|CITY_LOAD_FAILED|SHADOW_TARGET_UNAVAILABLE'; then
  exit 1
fi
if adb logcat -b crash -d | grep -q "$package"; then
  adb logcat -b crash -d
  exit 1
fi
