#!/usr/bin/env python3
"""Reduce embedded textures in optional GLBs while preserving the original geometry and rig."""

import io
import json
from pathlib import Path
import struct

from PIL import Image


TEXTURE_LIMIT = {
    "bicycle": 512,
    "pitbike": 512,
    "phone": 512,
    "pistol": 512,
    "knife": 512,
    "soda": 512,
    "sofa": 512,
    "table": 512,
    "tower_a": 768,
    "tower_b": 768,
    "house_suburban": 768,
    "river_bridge": 768,
}
ASSETS = Path(__file__).resolve().parents[1] / "app/src/main/assets/street"


def resize(blob, image_format, limit):
    with Image.open(io.BytesIO(blob)) as image:
        if max(image.size) <= limit:
            return None
        has_alpha = "A" in image.getbands() or "transparency" in image.info
        # Normalize palette/transparent PNGs before filtering their edges.
        if image_format == "PNG" and has_alpha:
            image = image.convert("RGBA")
        elif image.mode not in ("RGB", "L"):
            image = image.convert("RGB")
        image.thumbnail((limit, limit), Image.Resampling.LANCZOS)
        output = io.BytesIO()
        options = {"quality": 88, "optimize": True} if image_format == "JPEG" else {}
        image.save(output, format=image_format, **options)
        return output.getvalue()


def optimize(path, limit):
    original = path.read_bytes()
    magic, version, original_length = struct.unpack_from("<4sII", original)
    json_size, json_type = struct.unpack_from("<I4s", original, 12)
    json_end = 20 + json_size
    bin_size, bin_type = struct.unpack_from("<I4s", original, json_end)
    if (magic, version, original_length, json_type, bin_type) != (
        b"glTF", 2, len(original), b"JSON", b"BIN\0"
    ) or json_end + 8 + bin_size != len(original):
        raise ValueError(f"Unsupported GLB layout in {path.name}")
    document = json.loads(original[20:json_end])
    if len(document["buffers"]) != 1 or "EXT_meshopt_compression" in document.get("extensionsUsed", ()):
        raise ValueError(f"Unsupported GLB buffer references in {path.name}")
    buffer = memoryview(original)[json_end + 8:]
    views = document["bufferViews"]
    replacements = {}
    for image in document.get("images", ()):
        index = image.get("bufferView")
        image_format = {"image/jpeg": "JPEG", "image/png": "PNG"}.get(image.get("mimeType"))
        if index is None or image_format is None or index in replacements:
            continue
        view = views[index]
        start = view.get("byteOffset", 0)
        resized = resize(buffer[start:start + view["byteLength"]], image_format, limit)
        if resized is not None:
            replacements[index] = resized
    if not replacements:
        return

    rebuilt = bytearray()
    for index, view in enumerate(views):
        start = view.get("byteOffset", 0)
        contents = replacements.get(index)
        if contents is None:
            contents = buffer[start:start + view["byteLength"]]
        rebuilt.extend(b"\0" * (-len(rebuilt) % 4))
        view["byteOffset"] = len(rebuilt)
        view["byteLength"] = len(contents)
        rebuilt.extend(contents)
    document["buffers"][0]["byteLength"] = len(rebuilt)
    rebuilt.extend(b"\0" * (-len(rebuilt) % 4))
    json_bytes = json.dumps(document, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * (-len(json_bytes) % 4)
    length = 28 + len(json_bytes) + len(rebuilt)
    temporary = path.with_suffix(".glb.tmp")
    with temporary.open("wb") as output:
        output.write(struct.pack("<4sIII4s", magic, version, length, len(json_bytes), b"JSON"))
        output.write(json_bytes)
        output.write(struct.pack("<I4s", len(rebuilt), b"BIN\0"))
        output.write(rebuilt)
    temporary.replace(path)
    print(f"{path.name}: {len(replacements)} images capped at {limit}px, "
          f"{len(original) / 1048576:.1f} -> {length / 1048576:.1f} MiB")


if __name__ == "__main__":
    for name, limit in TEXTURE_LIMIT.items():
        path = ASSETS / f"{name}.glb"
        if path.is_file():
            optimize(path, limit)
