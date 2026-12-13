# Spectral — Android
Проверенный коммит 2bf7a8d, ветка district/rebuild-300. Результаты и архив в [PROGRESS.md](PROGRESS.md). Для сборки через GitHub Actions выполнить `gh workflow run godot-android.yml --ref district/rebuild-300`.

В ci/smoke_godot_district.sh используется ANGLE только для теста Compatibility. В godot/project.godot отключение Swappy ограничено Android x86_64, включая физические x86_64. ARM64 сохраняет штатную синхронизацию. Локальная правка workflow не опубликована из-за ограничения OAuth. Успешный прогон использовал прежний workflow.

Следующий шаг на ARM64 — проверить сначала Mobile, затем Compatibility на одном маршруте. Сравнить GTARUS_RIDE, память и эффекты после выхода. В эмуляторе проверены непустые кадры, визуальная оценка и длительная поездка на телефоне остаются открытыми.

## R3 — Godot 4.4.1, local ebca890 + working tree
Request: 2 km square city, touch settings, dynamics, camera, licensed art, streaming, Android APK/frames and Medium benchmark.
Build: replace assets/*.gd from godot/ in /tmp/citybuild/qa.apk via Python zipfile, zipalign -p 4 /tmp/gt3/base.apk /tmp/gt3/aligned.apk, sign with local debug key using apksigner, verify --verbose and zipalign -c -p 4 (exit 0). No fresh Android export. Output /sdcard/Download/DSH-Go/GTArus-r3/GTArus.apk SHA256 1b478afa7b913600993095a73edf40dbefe424f60cccebb60d32828f101baa2e
/tmp/gt-tools/godot --headless --path /tmp/gt3/game --fixed-fps 60 -s tests/NAME.gd (exit 0 for touch_settings, fleet, dynamics, vehicle_physics_test, camera_directions, outer_city, traffic_regression, weather_pbr_test, preset_stress). touch.log before fix, touch_settings.log after. Mesa snap.gd exited 0. Frames not visually reviewed. No new third party assets. Next: install on authorized Android target, test slider, presets, exit, drive to perimeter and record native frame times and RSS. No adb available here. Review remaining traffic and distant geometry, asset LOD and memory on target.

## Recovery R6
Base ebca890 confirmed upstream. Local street_life has newer delivery checks than /tmp/gt5/game. Preserve local game scripts. Run tests against staged assets and verify Android via Actions. Workflow edits remain local (see OAuth note above).

R6.1: street_life.gd distinguishes stunt rides from active delivery vehicles and repopulates mission scooters at setup. CI 49159554862 covers 8359d84 only.

R6.2 uses godot/nature6 for CC0 HDRI and far tree meshes. Temporary test project /tmp/r6/game uses copied assets from /tmp/gt5/game.

R6.3: Blender ARM64 4.0.2 via source /tmp/r6/blenv. Processed jeremy CC BY 3.0 GLBs in godot/micromobility. See README and license there.

R6.4: camera extension now calculated in _update_camera only. Latest physics is newer than CI 49160516021.
