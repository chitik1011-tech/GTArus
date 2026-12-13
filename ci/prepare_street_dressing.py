"""Rebuild the bundled mobile street props with Blender 4.3.

Run from the repository root:
  blender -b --python ci/prepare_street_dressing.py
"""
import hashlib
import json
from pathlib import Path
import tempfile
from urllib.request import Request, urlopen

import math
import random


def courtyard_layout(district):
    """Reserve metre-sized plots before scattering plants around the amenities."""
    obstacles = []
    for building in district['buildings']:
        (x, z), _, (u, v), _ = building['p']
        obstacles.append((x-1, z-1, u+1, v+1))
    for lot in district['parking']:
        x, z = lot['x'], lot['z']
        w, d = lot['w']/2+.5, lot['d']/2+.5
        obstacles.append((x-w, z-d, x+w, z+d))
    for x, z, u, v, width, drive, *_ in district['roads']:
        r = width/2 + (2.4 if drive else .15)
        obstacles.append((min(x,u)-r, min(z,v)-r, max(x,u)+r, max(z,v)+r))
    for prop in district['props']:
        x, z = prop['x'], prop['z']
        obstacles.append((x-1.5, z-1.5, x+1.5, z+1.5))

    result = []
    for index, plot in enumerate(district['green']):
        (left, top), _, (right, bottom), _ = plot['p']
        rng = random.Random(5071 + index)
        busy = [b for b in obstacles if b[0]<right and b[2]>left and b[1]<bottom and b[3]>top]
        items = []

        def place(kind, w, d, h, angle=0, attempts=40):
            if w > right-left or d > bottom-top:
                return False
            for _ in range(attempts):
                x = round(rng.uniform(left+w/2, right-w/2), 2)
                z = round(rng.uniform(top+d/2, bottom-d/2), 2)
                rect = (x-w/2, z-d/2, x+w/2, z+d/2)
                if any(a<rect[2] and c>rect[0] and b<rect[3] and e>rect[1] for a,b,c,e in busy):
                    continue
                items.append([kind, x, z, round(h, 2), round(angle, 4)])
                busy.append(rect)
                obstacles.append(rect)
                return True
            return False

        # Keep a walk through plots without an authored footway.
        mid = (left+right)/2
        if not any(a<mid+1 and c>mid-1 for a,b,c,e in busy):
            busy.append((mid-1, top, mid+1, bottom))
            items.append(['path', mid, (top+bottom)/2, bottom-top, 0])
        theme = ('sandbox', 'pergola', 'bars', 'garden')[index % 4]
        if not place(theme, 4.6, 4, 1, attempts=100):
            place('garden', 2.6, 1.6, 1)
        place('seat', 3.6, 1.8, .85, math.pi if index%2 else 0)
        if index%3 == 0:
            place('bike_rack', 3.2, 2, .9)
        if index%2:
            place('street_lamp_02', 1.6, 1.6, 4.2)
        area = (right-left)*(bottom-top)
        for _ in range(min(10, 2+int(area/90))):
            place('tree', 4, 4, rng.uniform(4.8, 7.6), rng.uniform(0, math.tau))
        for kind, n, span, low, high in [('shrub', 7, 1.35, .45, .9), ('grass_clump', 13, .6, .16, .35)]:
            for _ in range(n):
                place(kind, span, span, rng.uniform(low, high), rng.uniform(0, math.tau), 8)
        result.append(items)
    return result

ASSETS = {
    "street_lamp_02": (1200, "94023fbd7e6392d9276d91ca36c00144"),
    "concrete_road_barrier_02": (440, "4e6ba4903224a56a2dc3ce4126529c1e"),
}
OUT = Path("app/src/main/assets/street/dressing").resolve()


def download(url):
    request = Request(url, headers={"User-Agent": "GTArus mobile asset import"})
    with urlopen(request, timeout=60) as response:
        return response.read()


def source(asset, digest, directory):
    manifest = json.loads(download(f"https://api.polyhaven.com/files/{asset}"))["gltf"]["1k"]["gltf"]
    if manifest["md5"] != digest:
        raise ValueError(f"{asset} manifest changed: {manifest['md5']} (expected {digest})")
    model = f"{asset}.gltf"
    for filename, record in {model: manifest, **manifest["include"]}.items():
        target = directory / filename
        target.parent.mkdir(parents=True, exist_ok=True)
        data = download(record["url"])
        if hashlib.md5(data).hexdigest() != record["md5"]:
            raise ValueError(f"Checksum mismatch: {filename}")
        target.write_bytes(data)
    return directory / model


def bake_asset(model, triangle_budget, output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(model))
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    for obj in meshes:
        obj.data.calc_loop_triangles()
    initial = sum(len(obj.data.loop_triangles) for obj in meshes)
    ratio = min(1.0, triangle_budget / initial)

    for obj in meshes:
        bpy.context.view_layer.objects.active = obj
        decimate = obj.modifiers.new("Mobile triangle budget", "DECIMATE")
        decimate.ratio = ratio
        decimate.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=decimate.name)
        obj.data.calc_loop_triangles()
    final = sum(len(obj.data.loop_triangles) for obj in meshes)

    # Keep one small albedo map. The scene uses the shared forward renderer for props.
    for material in bpy.data.materials:
        if not material.use_nodes:
            continue
        tree = material.node_tree
        for node in tree.nodes:
            if node.type != "BSDF_PRINCIPLED":
                continue
            for name in ("Roughness", "Metallic", "Normal"):
                for link in list(node.inputs[name].links):
                    tree.links.remove(link)
            node.inputs["Roughness"].default_value = .73
            node.inputs["Metallic"].default_value = .12
        for node in list(tree.nodes):
            if node.type == "TEX_IMAGE" and node.image and node.outputs["Color"].is_linked:
                if any(link.to_socket.name == "Base Color" for link in node.outputs["Color"].links):
                    node.image.scale(256, 256)
                    node.image.pack()
                else:
                    tree.nodes.remove(node)
    bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB",
                              export_image_format="JPEG", export_jpeg_quality=78,
                              export_texcoords=True, export_normals=True)
    print(f"{model.stem}: {initial} -> {final} triangles, {output.stat().st_size} bytes")


if __name__ == '__main__':
    import bpy
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (budget, digest) in ASSETS.items():
        with tempfile.TemporaryDirectory() as name_directory:
            model = source(name, digest, Path(name_directory))
            bake_asset(model, budget, OUT / f"{name}.glb")
