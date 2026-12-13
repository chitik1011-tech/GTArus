# Spectral — Android
Проверенный коммит 2bf7a8d, ветка district/rebuild-300. Результаты и архив в [PROGRESS.md](PROGRESS.md). Для сборки через GitHub Actions выполнить `gh workflow run godot-android.yml --ref district/rebuild-300`.

В ci/smoke_godot_district.sh используется ANGLE только для теста Compatibility. В godot/project.godot отключение Swappy ограничено Android x86_64, включая физические x86_64. ARM64 сохраняет штатную синхронизацию. Локальная правка workflow не опубликована из-за ограничения OAuth. Успешный прогон использовал прежний workflow.

Следующий шаг на ARM64 — проверить сначала Mobile, затем Compatibility на одном маршруте. Сравнить GTARUS_RIDE, память и эффекты после выхода. В эмуляторе проверены непустые кадры, визуальная оценка и длительная поездка на телефоне остаются открытыми.
