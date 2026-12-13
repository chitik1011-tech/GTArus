#!/usr/bin/env bash
# Run GLES first: a failing Vulkan/SwiftShader presentation can disconnect adb.
# Preserve Compatibility evidence even if the later Vulkan smoke test fails.
set +e
rm -rf android-captures android-captures-mobile android-captures-compatibility

bash ci/smoke_godot_district.sh dist/GTArus-Godot-compatibility.apk
compatibility_status=$?
if [ -d android-captures ]; then
  mv android-captures android-captures-compatibility
fi

bash ci/smoke_godot_district.sh dist/GTArus-Godot-debug.apk
mobile_status=$?
if [ -d android-captures ]; then
  mv android-captures android-captures-mobile
fi

if [ -d android-captures-compatibility ]; then
  mv android-captures-compatibility android-captures
fi

printf 'GTARUS_ANDROID_SMOKE compatibility=%s mobile=%s\n' "$compatibility_status" "$mobile_status"
if [ "$compatibility_status" -ne 0 ] || [ "$mobile_status" -ne 0 ]; then
  exit 1
fi
