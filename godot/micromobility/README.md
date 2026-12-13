# GTArus — велосипед и самокат

## Для титров и документации сборки

- [Bicycle](https://poly.pizza/m/axc03j3xKfz) by jeremy, via Poly Pizza, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). [Исходный GLB](https://static.poly.pizza/a561821d-efb9-4a36-ae99-61eff0772cf7.glb).
- [Scooter](https://poly.pizza/m/aQ_Us04oiz1) by jeremy, via Poly Pizza, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). [Исходный GLB](https://static.poly.pizza/6591ba78-bf7c-4ba0-87e2-ff283e466dc3.glb).

Для GTArus изменены масштаб, ориентация и центрирование. Сохраните сведения об авторе, изменениях и ссылки при распространении. [Полный текст лицензии](CC-BY-3.0.txt).

## Godot 4

| Сцена | Ширина X × высота Y × длина Z, м | Треугольники | Байт |
|---|---|---:|---:|
| [bicycle.glb](bicycle.glb) | 0,502 × 0,916 × 1,800 | 2466 | 122636 |
| [scooter.glb](scooter.glb) | 0,373 × 1,117 × 1,080 | 728 | 35020 |

Длины выбраны для игры. Габариты измерены по вершинам после масштабирования. +Y вверх, −Z вперёд, +X вправо. Начало координат в центре основания габаритного параллелепипеда на земле. Масштаб 1. Добавьте сцену дочерним узлом транспорта на уровне земли.

```gdscript
const BICYCLE := preload("res://micromobility/bicycle.glb")
const SCOOTER := preload("res://micromobility/scooter.glb")

func add_visual(vehicle: Node3D, scene: PackedScene) -> void:
    vehicle.add_child(scene.instantiate())
```

Blender 4.0.2 — сварка вершин, разделение деталей, центровка осей колёс. Вращение колёс и анимацию педалей выполняет stunt_ride.gd. Размер файлов в таблице относится к промежуточному экспорту.
