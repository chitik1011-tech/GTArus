"""Rebuild the bundled mobile street props with Blender 4.3.

Run from the repository root:
  blender -b --python ci/prepare_street_dressing.py
"""
import hashlib
import json
from pathlib import Path
import tempfile
from urllib.request import Request, urlopen

import bpy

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


OUT.mkdir(parents=True, exist_ok=True)
for name, (budget, digest) in ASSETS.items():
    with tempfile.TemporaryDirectory() as name_directory:
        model = source(name, digest, Path(name_directory))
        bake_asset(model, budget, OUT / f"{name}.glb")
