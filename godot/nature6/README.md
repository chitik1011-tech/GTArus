# Nature6 для Godot 4

`fir.obj` — пихта для дальнего плана, 4 треугольника, 7 × 14 × 7 м, основание на Y=0. Два ракурса запечены в `fir.png` (1024², RGBA). Назначьте `fir.obj` в `MeshInstance3D.mesh` или `MultiMesh.mesh`, а `fir_material.tres` в `material_override` узла. Материал подключает соседний PNG по относительному пути и включает двустороннюю отрисовку с отсечением альфа-канала. Для массовой посадки разбейте экземпляры по секторам, задайте случайный поворот вокруг Y и равномерный масштаб. Вблизи или сверху будут заметны плоскости.

В `WorldEnvironment` задайте `Environment.background_mode = Environment.BG_SKY`. Создайте `Sky` и назначьте ему `PanoramaSkyMaterial`, а в свойство `panorama` загрузите `sky.hdr`. Для экспорта документации добавьте `*.txt, *.md` в фильтры нересурсных файлов, если они нужны внутри сборки.

## Лицензии и источники

[Poly Haven](https://polyhaven.com/license) распространяет исходные материалы по [CC0 1.0 Universal](CC0-1.0.txt). Текст лицензии взят из [SPDX](https://raw.githubusercontent.com/spdx/license-list-data/main/text/CC0-1.0.txt).

- [Fir Tree 01](https://polyhaven.com/a/fir_tree_01) — Rob Tuytel (фотография), Rico Cilliers (модель). Использованы геометрия варианта C, текстура ветвей и маска `twig_alpha` 1k. Исходный буфер `fir_tree_01.bin` MD5 `26d2bf6d4d2e32d3524e8fa3760f643f`.
- [Kloofendal 48d Partly Cloudy (Pure Sky)](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) — Greg Zaal и Jarod Guest. `sky.hdr` — оригинальная панорама Radiance RGBE 1024 × 512, MD5 `c69498687e876bf68d2a8b8a62234eb9`.
