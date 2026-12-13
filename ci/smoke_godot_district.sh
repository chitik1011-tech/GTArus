#!/usr/bin/env bash
set -euo pipefail
mkdir -p android-captures
trap 'adb logcat -d > android-captures/logcat.txt || true' EXIT
adb shell am force-stop com.gtarus.godot || true
adb install --no-incremental -r "${1:-dist/GTArus-Godot-debug.apk}"
# SwiftShader's legacy GLES translator rejects the scene and sky uniform blocks.
# Select Android ANGLE for this package on the disposable API 35 emulator.
if [[ ${1:-} == *compatibility.apk ]]; then
  adb shell settings put global angle_gl_driver_selection_pkgs com.gtarus.godot
  adb shell settings put global angle_gl_driver_selection_values angle
else
  adb shell settings delete global angle_gl_driver_selection_pkgs
  adb shell settings delete global angle_gl_driver_selection_values
fi
adb shell settings put secure immersive_mode_confirmations confirmed || true
adb shell input keyevent 82 || true
# Settle landscape configuration before Godot initializes the render thread.
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1
adb shell wm size 540x960
adb shell wm density 200
adb shell am wait-for-broadcast-idle >/dev/null
sleep 3
adb logcat -c
adb shell am start -W -n com.gtarus.godot/com.godot.game.GodotApp
for i in $(seq 1 60); do
  adb logcat -d > android-captures/startup.txt
  if grep -q GTARUS_CITY_READY android-captures/startup.txt; then break; fi
  sleep 2
done
grep GTARUS_CITY_READY android-captures/startup.txt
# Preserve a real device frame even if the renderer stalls immediately afterward.
adb exec-out screencap -p > android-captures/launch.png
read -r W H < <(python3 -c 'import struct; print(*struct.unpack(">II",open("android-captures/launch.png","rb").read(24)[16:24]))')
# Wait for a rendered main-loop sample, not just asset initialization.
for i in $(seq 1 60); do
  adb logcat -d -s godot:I > android-captures/gameplay.txt
  if grep -q "QueuePresentKHR failed" android-captures/gameplay.txt; then
    echo "Vulkan presentation failed" >&2
    exit 1
  fi
  if grep -q GTARUS_SAMPLE android-captures/gameplay.txt; then break; fi
  sleep 2
done
grep GTARUS_SAMPLE android-captures/gameplay.txt
adb shell uiautomator dump /sdcard/gtarus-window.xml >/dev/null 2>&1 || true
adb pull /sdcard/gtarus-window.xml android-captures/window.xml >/dev/null 2>&1 || true
python3 - <<'PY'
import pathlib,re,subprocess,xml.etree.ElementTree as ET
p=pathlib.Path("android-captures/window.xml")
if p.exists():
    for node in ET.parse(p).iter("node"):
        if node.attrib.get("text") in ("Got it","OK") and "android" in node.attrib.get("package",""):
            vals=list(map(int,re.findall(r"\d+",node.attrib.get("bounds",""))))
            if len(vals)==4:
                subprocess.run(["adb","shell","input","tap",str((vals[0]+vals[2])//2),str((vals[1]+vals[3])//2)],check=True)
PY
sleep 2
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
python3 - <<'PY'
from PIL import Image

image = Image.open("android-captures/drive.png").convert("RGB").resize((64, 32))
colors = image.getcolors(64 * 32)
unique = 0 if colors is None else len(colors)
print(f"GTARUS_ANDROID_FRAME unique_colors={unique}")
if unique < 24:
    raise SystemExit("Android screenshot is blank or missing the rendered game scene")
PY
adb logcat -d -s godot:I > android-captures/gameplay.txt
grep GTARUS_SAMPLE android-captures/gameplay.txt
adb shell dumpsys meminfo -d com.gtarus.godot > android-captures/meminfo.txt
grep GTARUS_MOUNT android-captures/gameplay.txt
if grep -E 'Program linking failed|QueuePresentKHR failed|SCRIPT ERROR' android-captures/gameplay.txt; then exit 1; fi
if [[ ${1:-} == *compatibility.apk ]]; then
  grep 'OpenGL API.*Compatibility' android-captures/gameplay.txt
else
  grep 'Vulkan .*Forward Mobile' android-captures/gameplay.txt
fi
adb shell input keyevent 33
for i in $(seq 1 20); do
  adb logcat -d -s godot:I > android-captures/ride.txt
  if grep -q 'GTARUS_RIDE .*"final":true' android-captures/ride.txt && grep -q GTARUS_DISMOUNT android-captures/ride.txt; then break; fi
  sleep 1
done
grep 'GTARUS_RIDE .*"final":true' android-captures/ride.txt
grep GTARUS_DISMOUNT android-captures/ride.txt
adb shell pidof com.gtarus.godot
if adb logcat -b crash -d | grep -q com.gtarus.godot; then exit 1; fi
