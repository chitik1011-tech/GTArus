#!/usr/bin/env bash
# Keep both renderer smoke tests running so one failure cannot hide the other.
set +e
rm -rf android-captures android-captures-mobile

bash ci/smoke_godot_district.sh dist/GTArus-Godot-debug.apk
mobile_status=$?
if [ -d android-captures ]; then
  mv android-captures android-captures-mobile
fi

bash ci/smoke_godot_district.sh dist/GTArus-Godot-compatibility.apk
compatibility_status=$?

printf 'GTARUS_ANDROID_SMOKE mobile=%s compatibility=%s\n' "$mobile_status" "$compatibility_status"
if [ "$mobile_status" -ne 0 ] || [ "$compatibility_status" -ne 0 ]; then
  exit 1
fi
