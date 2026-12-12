"""CC0 district assets: fetch checksummed Poly Haven glTF files, simplify and package."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
from urllib.request import Request, urlopen
from PIL import Image
import io
from optimize_mobile_textures import optimize

ROOT = Path("app/src/main/assets/street")
PROPS = ROOT / "dressing"

def get(url):
    with urlopen(Request(url, headers={"User-Agent": "GTArus district asset importer"}), timeout=120) as f:
        return f.read()

def manifest(name):
    return json.loads(get("https://api.polyhaven.com/files/" + name))

def checked(record):
    data = get(record["url"])
    if hashlib.md5(data).hexdigest() != record["md5"]:
        raise ValueError("Asset checksum mismatch: " + record["url"])
    return data

def photo(target, name):
    destination = ROOT / (target + ".jpg")
    try:
        record = manifest(name)["diff"]["1k"]["jpg"]
        data = checked(record)
    except (KeyError, OSError) as exc:
        # fetch_assets.py already fetched a photographic CC0 map for this surface.
        # Do not silently substitute synthetic city_*.png files.
        if not destination.is_file():
            raise
        data = destination.read_bytes()
        print("DISTRICT_PHOTO_EXISTING", target, type(exc).__name__, flush=True)
    with Image.open(io.BytesIO(data)) as image:
        image = image.convert("RGB")
        image.thumbnail((1024, 1024), Image.Resampling.LANCZOS)
        image.save(destination, quality=88)
    print("DISTRICT_PHOTO_OK", target, flush=True)

def tree(tool):
    entry = manifest("tree_small_02")["gltf"]["1k"]["gltf"]
    with tempfile.TemporaryDirectory() as work:
        work = Path(work)
        source = work / "tree_small_02.gltf"
        for name, record in {source.name: entry, **entry["include"]}.items():
            dest = (work / name).resolve()
            if not dest.is_relative_to(work):
                raise ValueError("Invalid asset path")
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(checked(record))
        doc = json.loads(source.read_text())
        for material in doc.get("materials", []):
            for key in ("normalTexture", "occlusionTexture", "emissiveTexture", "extensions"):
                material.pop(key, None)
            material.get("pbrMetallicRoughness", {}).pop("metallicRoughnessTexture", None)
        source.write_text(json.dumps(doc))
        source_triangles = sum(doc["accessors"][p.get("indices", p["attributes"]["POSITION"])]["count"] // 3
                               for m in doc["meshes"] for p in m["primitives"])
        for target, max_triangles in (
            ("district_tree_near", 12000), ("district_tree_far", 3500)
        ):
            ratio = min(1.0, max_triangles * .70 / max(1, source_triangles))
            output = PROPS / (target + ".glb")
            subprocess.run([tool, "-i", str(source), "-o", str(output), "-noq",
                            "-si", str(ratio), "-se", "0.25", "-sa", "-km"], check=True)
            optimize(output, 512 if target.endswith("near") else 256)
            raw = output.read_bytes()
            import struct
            length = struct.unpack_from("<I", raw, 12)[0]
            packed = json.loads(raw[20:20+length])
            triangles = sum(packed["accessors"][p["indices"]]["count"] // 3
                            for m in packed["meshes"] for p in m["primitives"])
            if triangles > max_triangles:
                raise ValueError(f"{target}: {triangles} exceeds {max_triangles}")
            print("DISTRICT_MODEL_OK", target, triangles, len(raw), flush=True)

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--gltfpack", required=True)
    args = parser.parse_args()
    PROPS.mkdir(parents=True, exist_ok=True)
    for target, source in {"brick": "brick_wall_005", "concrete": "concrete",
                           "pavement": "concrete_pavement", "asphalt": "asphalt_01"}.items():
        photo(target, source)
    tree(args.gltfpack)
    (PROPS / "district-credits.txt").write_text(
        "CC0: Poly Haven https://polyhaven.com/license\\n"
        "Tree Small 02 by Rico Cilliers; brick_wall_005; concrete; concrete_pavement; asphalt_01.\\n"
    )
