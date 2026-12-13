# Poly Haven street props

The models and their original textures are distributed by [Poly Haven](https://polyhaven.com/license) under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). The same dedication applies to these optimized versions.

| GLB | Source | Artist | X × Y × Z (m) | Triangles |
|---|---|---|---|---:|
| barrier | [Concrete road barrier](https://polyhaven.com/a/concrete_road_barrier) | Amal Kumar | 1.544 × 0.834 × 0.636 | 1400 |
| bin | [Metal trash can](https://polyhaven.com/a/metal_trash_can) | GurJas Studios | 0.778 × 0.906 × 0.556 | 1500 |
| planter | [Planter box 01](https://polyhaven.com/a/planter_box_01) | James Ray Cock | 0.911 × 0.424 × 0.412 | 1076 |
| picnic | [Wooden picnic table](https://polyhaven.com/a/wooden_picnic_table) | Ulan Cabanilla | 3.022 × 0.746 × 2.238 | 2450 |
| tyre | [Old tyre](https://polyhaven.com/a/old_tyre) | MP | 0.600 × 0.165 × 0.600 | 1100 |
| crate | [Wooden crate 01](https://polyhaven.com/a/wooden_crate_01) | James Ray Cock | 0.821 × 0.346 × 0.407 | 1200 |

Source glTF 1K files and dependencies were checked against the Poly Haven API MD5 values. Blender 4.0.2 was used to merge component meshes, select the clean bin variant, lay the tyre flat, orient the longer ground dimension along X, simplify and validate the geometry, and export it with the origin at the bottom center. Each GLB embeds 512 px JPEG color, OpenGL normal and packed ambient occlusion / roughness / metalness maps from the source. Godot 4.4.1 imported each model as a single mesh, with two material surfaces for the picnic table and one for each other prop. Dimensions and triangle counts above were measured after import.
