# Spectral / GTArus — 2026-12-13
## Анализ
district/rebuild-300, 99663c0. Сохранены изменения city.gd, drive_effects.gd, tests/fleet.gd. CI 49147214420 прошёл экспорт, подпись и ПК. В /tmp/gt-pass1 Compatibility дошёл до GTARUS_MOUNT, Mobile трижды сообщил QueuePresentKHR failed (5), нет GTARUS_SAMPLE. Запущена попытка 2 на исходном SHA. ARM64, Godot 4.4.1, нет KVM.

## Реализация
city.gd, ride_stats.gd, drive_effects.gd. GTARUS_RIDE за поездку, интервалы _process, гистограмма 0.1 мс (выше секунды -1), пороги >33.333 и >=50 мс. Отключение дыма и фар, пропуск обновлений вне заноса. Следы ограничены 256 сегментами.

## Тесты
Godot 4.4.1 --headless --path /tmp/spectral-test --script res://tests/<имя>.gd. Коды 0 у fleet, ride, camera_directions, vehicle_physics_test, traffic_regression, weather_pbr_test. В tests/ride.gd исправлена типизация WeakRef. 50 переключений sedan/coupe, после выхода 16 узлов, WeakRef пуст. Синтетика 108000 кадров, среднее 11.7 мс, P95 10, P99 40, 5400 ниже 30 FPS. Реальная производительность и память GPU не измерялись.

## Экспорт и Android
Попытка 2, 99663c0, /tmp/spectral-ci2.log: compatibility=1 (одноцветный кадр), mobile=1 (нет GTARUS_SAMPLE). В .github/workflows/godot-android.yml добавлены fleet и ride, для диагностики выбран -gpu swiftshader. ci/smoke_godot_district.sh проверяет ошибки презентации, итог поездки и выход. bash -n, YAML и git diff --check прошли. Изменения в CI не запускались.
/tmp/gt-tools/godot --headless --path /tmp/spectral-test --export-debug Android /tmp/spectral-test.apk — код 1, нужны шаблоны, Java и Android SDK. Локально только модели машин. Новая подпись не проверена.

## Публикация cd6ea9f
CI 49150441509 прошёл экспорт и проверку подписей. Compatibility потерял ADB, Vulkan повторил ошибку презентации. Правка workflow остаётся локальной из-за отсутствия workflow scope. Для следующего прогона выбраны ANGLE для GLES на эмуляторе, полная установка APK и отключение Swappy на Android x86_64.

## Проверенная сборка 2bf7a8d
[CI 49151557314](https://github.com/chitik1011-tech/GTArus/actions/runs/49151557314) завершён с кодом 0. Оба debug APK прошли apksigner verify --verbose (v2) и sha256sum -c SHA256SUMS.txt. [Архив](https://github.com/chitik1011-tech/GTArus/actions/runs/49151557314/artifacts/16691833037). ПК прошёл захват, Android API 35 вернул compatibility=0 mobile=0. Оба режима зарегистрировали посадку, итог поездки и выход. На GLES ANGLE 1792 цвета в тестовой выборке, Vulkan Forward Mobile 1637. Ошибок шейдеров и QueuePresentKHR в проверке нет.
SwiftShader дал 12 и 5 интервалов соответственно. Значение -1 для P95/P99 означает превышение секунды. Производительность ARM64 и визуальное качество на устройстве требуют отдельного теста. Качество графики не снижалось.

## R6 recovery
Recovered unstaged city, HUD, vehicle dynamics, street life, stunt ride, encounters, outer city and tests from local checkout. Runtime validation pending.

R6.1: reproduced assertion at tests/street_life.gd:88. After fix /tmp/gt-tools/godot --headless --path /tmp/r6/game --fixed-fps 60 -s tests/street_life.gd exited 0 with STREET_LIFE_OK.

R6.2: 12 tests passed on first run plus street_life after fix. Geometry 1603 lots, 11596 props, 25 skate parks. 20 ragdoll joints. After HDRI/fir change, weather_pbr_test, outer_city, preset_stress exited 0. Mesa Compatibility captured 3 frames, 960x540. Only pixel statistics reviewed.

R6.3: tests/stunt_ride.gd on new meshes passed score=692 tricks=3. Local staged copy reports fallback texture paths for old imported models.

R6.4: Progressive bump stop and slip curve, consolidated camera distance. dynamics, vehicle_physics_test, camera_directions, traffic_regression all exited 0.
