"""Rebuild the checked-in mobile vehicle GLBs with Blender 4.3.

Run from the repository root with: blender -b -t 1 --python-exit-code 1 --python ci/prepare_vehicles.py
"""
from array import array
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import tempfile

import bpy
from mathutils import Vector

PIZZA = "https://static.poly.pizza/"
KAY = ("https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0/"
       "63976910ca04d16f0fc531b9c614244be8128713/addons/kaykit_city_builder_bits/Assets/gltf/")
CARS = {
    # (source, length in meters, height in meters, detail triangle reduction)
    "sedan": ("https://www.innerscene.com/api/library/sedan-car-42109739/download", 4.68, 1.47, 0.39),
    "saloon": (PIZZA + "59a67a6c-490e-472e-bae6-5a4d2541f1c7.glb", 4.51, 1.43, 0.90),
    "coupe": (PIZZA + "34db1344-31cc-49ac-bc46-c055f68e39ca.glb", 4.32, 1.21, 0.89),
    "roadster": (PIZZA + "e6410e19-a88f-4158-bc91-c19fccf85028.glb", 4.04, 1.22, 0.89),
    "suv": (PIZZA + "e5fbf2ee-5c9e-47d5-8ab6-80cacd463baa.glb", 4.67, 1.78, 0.86),
    "compact": (PIZZA + "d35173c8-6078-4367-8f87-b1f2599f0bb7.glb", 3.64, 1.47, 0.86),
    "van": (PIZZA + "f4b28921-b45e-4653-b54c-c3976e4ea0fe.glb", 5.29, 2.46, 0.60),
    "hatchback": (KAY + "car_hatchback.gltf", 3.88, 1.52, 1.00),
}
MATERIALS = {
    # Linear base color, roughness, metallic.
    "Paint": ((0.29, 0.35, 0.38, 1), 0.25, 0.34),
    "PaintAccent": ((0.19, 0.23, 0.25, 1), 0.31, 0.28),
    "Glass": ((0.047, 0.075, 0.094, 1), 0.13, 0.14),
    "Trim": ((0.055, 0.060, 0.064, 1), 0.53, 0.04),
    "Rubber": ((0.033, 0.035, 0.037, 1), 0.76, 0.00),
    "Metal": ((0.32, 0.35, 0.37, 1), 0.30, 0.70),
    "Plate": ((0.61, 0.60, 0.55, 1), 0.53, 0.05),
    "Headlamp": ((0.63, 0.68, 0.72, 1), 0.22, 0.12),
    "Taillamp": ((0.38, 0.036, 0.028, 1), 0.24, 0.07),
}
MATERIAL_INDEX = {name: index for index, name in enumerate(MATERIALS)}


def download(url, path):
    subprocess.run(
        ["curl", "--fail", "--silent", "--show-error", "--location", "--retry", "2",
         "--max-time", "75", url, "--output", str(path)], check=True,
    )


def bounds(points):
    minimum = Vector(map(min, zip(*points)))
    maximum = Vector(map(max, zip(*points)))
    return minimum, maximum


def atlas_sample(image, cache, uv):
    if image.name not in cache:
        pixels = array("f", [0.0]) * len(image.pixels)
        image.pixels.foreach_get(pixels)
        cache[image.name] = pixels
    w, h = image.size
    x = min(w - 1, max(0, int(uv[0] * w)))
    y = min(h - 1, max(0, int(uv[1] * h)))
    offset = (y * w + x) * 4
    return cache[image.name][offset:offset + 3]


def surface(name, obj, triangle, vertices, wheel, pixels, middle, extent):
    material = obj.material_slots[triangle.material_index].material
    part = material.name.lower()
    if "headlight" in part or part == "lamp":
        return "Headlamp"
    if "taillight" in part or "brakelight" in part or part == "tail":
        return "Taillamp"
    if wheel:
        if part in {"black", "rubber"}:
            return "Rubber"
        if part not in {"atlas", "citybits_texture"}:
            return "Metal"
    if part in {"windows", "glass"}:
        return "Glass"
    if part in {"black", "rubber"}:
        return "Trim"
    if part in {"grey", "chrome", "steel", "material.007"}:
        return "Metal"
    if part == "white" and name == "sedan":
        return "Plate"
    if part == "darkorange":
        return "PaintAccent"
    if part not in {"atlas", "citybits_texture"}:
        return "Paint"

    layer = obj.data.uv_layers.active.data
    uv = tuple(sum(layer[l].uv[i] for l in triangle.loops) / 3 for i in range(2))
    texture = next(n.image for n in material.node_tree.nodes if n.type == "TEX_IMAGE")
    r, g, b = atlas_sample(texture, pixels, uv)
    if wheel:
        return "Metal" if max(r, g, b) > (0.28 if name == "hatchback" else 0.36) else "Rubber"
    position = sum(vertices[i].y for i in triangle.vertices) / 3 - middle.y
    elevation = sum(vertices[i].z for i in triangle.vertices) / 3
    if name == "hatchback":
        if uv[0] < 0.18 and uv[1] > 0.74 and position < -extent.y * 0.40 and r > 0.6:
            return "Headlamp"
        if uv[0] > 0.75 and 0.22 < uv[1] < 0.45 and position > extent.y * 0.40 and r > 0.6:
            return "Taillamp"
        if r - g > 0.15:
            return "Paint"
        if elevation > middle.z and uv[0] < 0.30 and 0.1 < uv[1] < 0.23:
            return "Glass"
        return "Metal" if r > 0.42 else "Trim"
    if g - b > 0.11:
        return "Paint" if g > 0.54 else "PaintAccent"
    if elevation > middle.z * 0.77 and max(r, g, b) < 0.43 and position < extent.y * 0.08:
        return "Glass"
    return "Metal" if r > 0.61 else "Trim"


def wheel_part(name, obj, points):
    label = obj.name.lower()
    center = (points[0] + points[1] + points[2]) / 3
    if name == "sedan":
        if "_" not in label or not label.startswith(("front_", "rear_")) or "brake" in label:
            return "Body"
    elif "wheel" not in label:
        return "Body"
    return ("Front" if center.y < 0 else "Rear") + ("Left" if center.x > 0 else "Right")


def new_mesh(name, triangles, materials, origin, ratio):
    # Reuse vertices between materials while preserving imported split normals on body creases.
    verts, indices, lookup, faces, loop_normals = [], [], {}, [], []
    for points, material, normals in triangles:
        face = []
        for point in points:
            key = tuple(round(v, 5) for v in point)
            index = lookup.get(key)
            if index is None:
                index = len(verts)
                lookup[key] = index
                verts.append(point - origin)
            face.append(index)
        if len(set(face)) == 3:
            faces.append(face)
            indices.append(material)
            loop_normals.extend(normals)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    for material in materials:
        mesh.materials.append(material)
    for polygon, material in zip(mesh.polygons, indices):
        polygon.material_index = MATERIAL_INDEX[material]
        polygon.use_smooth = bool(loop_normals)
    mesh.update()
    if loop_normals:
        mesh.normals_split_custom_set(loop_normals)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = origin
    if ratio < 1:
        bpy.context.view_layer.objects.active = obj
        modifier = obj.modifiers.new("Mobile triangle budget", "DECIMATE")
        modifier.ratio = ratio
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    return obj


def export_car(name, source, output, length, height, detail_ratio):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    source_objects = list(bpy.data.objects)
    meshes = {
        obj: [obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
        for obj in source_objects if obj.type == "MESH"
    }
    source_bounds = bounds([point for verts in meshes.values() for point in verts])
    lower, upper = source_bounds
    middle, extent = (upper + lower) * 0.5, upper - lower
    width = min(2.23, extent.x / extent.y * length)
    scale = Vector((width / extent.x, length / extent.y, height / extent.z))
    origin = Vector((middle.x, middle.y, lower.z))

    # GLTF uses +Y up, +Z forward. All selected sources face -Y in Blender.
    sections = {section: [] for section in ("Body", "FrontLeft", "FrontRight", "RearLeft", "RearRight")}
    pixels = {}
    inverse_scale = Vector((1 / scale.x, 1 / scale.y, 1 / scale.z))
    for obj, points in meshes.items():
        obj.data.calc_loop_triangles()
        normals = obj.data.corner_normals
        transform = obj.matrix_world.to_3x3().inverted_safe().transposed()
        for triangle in obj.data.loop_triangles:
            corners = [points[index] for index in triangle.vertices]
            section = wheel_part(name, obj, corners)
            material = surface(name, obj, triangle, points, section != "Body", pixels, middle, extent)
            corner_normals = [((transform @ normals[i].vector) * inverse_scale).normalized() for i in triangle.loops]
            sections[section].append(([(point - origin) * scale for point in corners], material, corner_normals))

    for obj in source_objects:
        bpy.data.objects.remove(obj, do_unlink=True)
    for material in list(bpy.data.materials):
        bpy.data.materials.remove(material)
    materials = []
    for label, (color, roughness, metallic) in MATERIALS.items():
        material = bpy.data.materials.new(label)
        material.use_nodes = True
        shader = material.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = color
        shader.inputs["Roughness"].default_value = roughness
        shader.inputs["Metallic"].default_value = metallic
        materials.append(material)

    for section, triangles in sections.items():
        if not triangles:
            raise RuntimeError(f"No {section}: {name}")
        lower, upper = bounds([point for points, _, _ in triangles for point in points])
        pivot = (lower + upper) * 0.5 if section != "Body" else Vector((0, 0, 0))
        ratio = detail_ratio
        if section != "Body" and name == "sedan":
            ratio = 0.21
        new_mesh(section, triangles, materials, pivot, ratio)

    far = [
        (points, "Rubber" if label != "Body" else
         (material if material in {"Paint", "Glass", "Taillamp"} else "Paint"),
         ())
        for label, triangles in sections.items() for points, material, _ in triangles
    ]
    new_mesh("Distant", far, materials, Vector((0, 0, 0)), min(0.55, 525 / len(far)))
    object_triangles = [(obj.name, len(obj.data.polygons)) for obj in bpy.data.objects if obj.type == "MESH"]
    print(f"VEHICLE_PREPARED {name} {object_triangles}", flush=True)
    bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB",
                              export_texcoords=False, export_normals=True,
                              export_tangents=False, export_animations=False)


def main():
    output = Path("app/src/main/assets/street/vehicles").resolve()
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as temporary:
        root = Path(temporary)
        sources = {name: root / (name + ".glb") for name in CARS}
        sources["hatchback"] = root / "car_hatchback.gltf"
        inputs = [(data[0], sources[name]) for name, data in CARS.items()]
        inputs.extend((KAY + file, root / file) for file in ("car_hatchback.bin", "citybits_texture.png"))
        with ThreadPoolExecutor(max_workers=4) as executor:
            list(executor.map(lambda pair: download(*pair), inputs))
        for name, (_, length, height, detail_ratio) in CARS.items():
            export_car(name, sources[name], output / (name + ".glb"), length, height, detail_ratio)


if __name__ == "__main__":
    main()
