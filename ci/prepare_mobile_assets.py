"""Optimize the existing CC0 actor and vehicle models before Android packaging."""

import argparse
import io
import json
from pathlib import Path
import struct
import subprocess
from tempfile import TemporaryDirectory

from PIL import Image

ROOT = Path("app/src/main/assets/street")
MODELS = {
    "human": (0.32, 512),
    "woman": (0.32, 512),
    "scooter": (0.22, 256),
}
KEEP_ATTRIBUTES = ("KHR_texture_transform",)


def read_glb(path):
    raw = path.read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    return json.loads(raw[20:20 + size]), raw[28 + size:]


def write_glb(path, document, binary):
    document["buffers"][0]["byteLength"] = len(binary)
    header = json.dumps(document, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    path.write_bytes(
        struct.pack("<4sII", b"glTF", 2, 28 + len(header) + len(binary))
        + struct.pack("<I4s", len(header), b"JSON")
        + header
        + struct.pack("<I4s", len(binary), b"BIN\0")
        + binary
    )


def material_textures(document, binary, limit):
    kept = set()
    for material in document["materials"]:
        for key in ("normalTexture", "occlusionTexture", "emissiveTexture", "extensions"):
            material.pop(key, None)
        pbr = material.get("pbrMetallicRoughness", {})
        pbr.pop("metallicRoughnessTexture", None)
        base = pbr.get("baseColorTexture")
        if base:
            kept.add(base["index"])
    texture_map = {old: new for new, old in enumerate(sorted(kept))}
    textures = [document["textures"][old] for old in texture_map]
    image_indices = sorted({texture["source"] for texture in textures})
    image_map = {old: new for new, old in enumerate(image_indices)}
    images = [document["images"][old] for old in image_indices]
    unused = {image["bufferView"] for image in document.get("images", [])}
    replacements = {}
    for image in images:
        view = document["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset", 0)
        with Image.open(io.BytesIO(binary[start:start + view["byteLength"]])) as source:
            pixels = source.convert("RGBA" if source.mode in ("RGBA", "LA") or "transparency" in source.info else "RGB")
            pixels.thumbnail((limit, limit), Image.Resampling.LANCZOS)
            data = io.BytesIO()
            if pixels.mode == "RGBA":
                pixels.save(data, format="PNG", optimize=True)
                image["mimeType"] = "image/png"
            else:
                pixels.save(data, format="JPEG", quality=86, optimize=True)
                image["mimeType"] = "image/jpeg"
        replacements[image["bufferView"]] = data.getvalue()
    for texture in textures:
        texture["source"] = image_map[texture["source"]]
    for material in document["materials"]:
        base = material.get("pbrMetallicRoughness", {}).get("baseColorTexture")
        if base:
            base["index"] = texture_map[base["index"]]
    document["images"] = images
    document["textures"] = textures
    for key in ("extensionsUsed", "extensionsRequired"):
        if key in document:
            document[key] = [entry for entry in document[key] if entry in KEEP_ATTRIBUTES]
            if not document[key]:
                del document[key]
    updated = bytearray()
    for index, view in enumerate(document["bufferViews"]):
        start = view.get("byteOffset", 0)
        if index in unused:
            data = replacements.get(index, b"\0\0\0\0")
        else:
            data = binary[start:start + view["byteLength"]]
        view.update(byteOffset=len(updated), byteLength=len(data))
        updated.extend(data)
        updated.extend(b"\0" * (-len(updated) % 4))
    return updated


def make_animation_loader_compatible(document, binary):
    # gltfpack writes normalized shorts for rotations even with -noq.
    # gdx-gltf 2.2.1 reads all animation data as 32-bit floats.
    result = bytearray(binary)
    for index in {
        sampler["output"]
        for animation in document.get("animations", [])
        for sampler in animation["samplers"]
    }:
        accessor = document["accessors"][index]
        if accessor["componentType"] == 5126:
            continue
        if accessor["componentType"] != 5122 or not accessor.get("normalized") or accessor["type"] != "VEC4":
            raise ValueError(f"Unexpected animation output format: {accessor}")
        view = document["bufferViews"][accessor["bufferView"]]
        start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        stride = view.get("byteStride", 8)
        offset = len(result)
        for key in range(accessor["count"]):
            quaternion = struct.unpack_from("<4h", binary, start + key * stride)
            result.extend(struct.pack("<4f", *(max(-1.0, value / 32767.0) for value in quaternion)))
        accessor.update(bufferView=len(document["bufferViews"]), componentType=5126)
        for field in ("byteOffset", "normalized", "min", "max"):
            accessor.pop(field, None)
        document["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": len(result) - offset})
    return result


def triangle_count(document):
    return sum(
        document["accessors"][primitive["indices"]]["count"] // 3
        for mesh in document["meshes"]
        for primitive in mesh["primitives"]
    )


def optimize(tool, name, ratio, limit, temp):
    source = ROOT / f"{name}.glb"
    document, binary = read_glb(source)
    original_nodes = {node["name"] for node in document["nodes"] if "name" in node}
    reduced = temp / "material.glb"
    packed = temp / "optimized.glb"
    binary = material_textures(document, binary, limit)
    write_glb(reduced, document, binary)
    # Keep named actor joints, first-person meshes and materials used by gameplay.
    args = ["-kn", "-km", "-af", "24"] if name != "scooter" else ["-km"]
    subprocess.run(
        [tool, "-i", str(reduced), "-o", str(packed), "-noq", "-si", str(ratio), "-se", "0.025", *args],
        check=True,
    )
    optimized, optimized_binary = read_glb(packed)
    if name != "scooter":
        final_nodes = {node["name"] for node in optimized["nodes"] if "name" in node}
        if original_nodes - final_nodes or len(document["animations"]) != len(optimized["animations"]):
            raise RuntimeError(f"{name}: optimizer changed actor rig or animation clips")
        optimized_binary = make_animation_loader_compatible(optimized, optimized_binary)
        write_glb(packed, optimized, optimized_binary)
    before, after = triangle_count(document), triangle_count(optimized)
    if not 0 < after < before:
        raise RuntimeError(f"{name}: mesh simplification had no effect")
    print(f"MOBILE_ASSET {name}: {before:,} -> {after:,} triangles, "
          f"{source.stat().st_size:,} -> {packed.stat().st_size:,} bytes", flush=True)
    source.write_bytes(packed.read_bytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gltfpack", required=True, help="path to gltfpack 0.25")
    args = parser.parse_args()
    with TemporaryDirectory() as directory:
        for name, (ratio, limit) in MODELS.items():
            optimize(args.gltfpack, name, ratio, limit, Path(directory))
    for source in ROOT.glob("*.jpg"):
        with Image.open(source) as image:
            if max(image.size) <= 512:
                continue
            image.thumbnail((512, 512), Image.Resampling.LANCZOS)
            image.convert("RGB").save(source, format="JPEG", quality=88, optimize=True)


if __name__ == "__main__":
    main()
