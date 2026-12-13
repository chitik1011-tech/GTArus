"""Build the Godot asset library from redistributable, checksummed sources."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
from urllib.request import Request, urlopen
from PIL import Image
from optimize_mobile_textures import optimize

SRC = Path("app/src/main/assets/street")
OUT = Path("godot/assets")
PROPS = OUT / "models"
MAPS = OUT / "materials"

def get(url):
    with urlopen(Request(url, headers={"User-Agent": "GTArus asset importer"}), timeout=90) as f:
        return f.read()

def photo(slug, channel, dest, required=False, limit=1024):
    url = f"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/{slug}/{slug}_{channel}_1k.jpg"
    try:
        data = get(url)
        with Image.open(io.BytesIO(data)) as img:
            img = img.convert("RGB")
            img.thumbnail((limit, limit), Image.Resampling.LANCZOS)
            img.save(dest, quality=91)
        print("PBR_MAP_OK", slug, channel, hashlib.sha256(data).hexdigest(), flush=True)
    except Exception as exc:
        if required:
            raise
        print("PBR_MAP_UNAVAILABLE", slug, channel, str(exc), flush=True)

def model(tool, name, target, ratio, max_size=512):
    with tempfile.TemporaryDirectory() as work:
        work = Path(work)
        manifest = json.loads(get("https://api.polyhaven.com/files/" + name))["gltf"]["1k"]["gltf"]
        src = work / (name + ".gltf")
        for filename, record in {src.name: manifest, **manifest["include"]}.items():
            path = (work / filename).resolve()
            if not path.is_relative_to(work):
                raise ValueError("Invalid asset path")
            path.parent.mkdir(parents=True, exist_ok=True)
            data = get(record["url"])
            if hashlib.md5(data).hexdigest() != record["md5"]:
                raise ValueError("Checksum mismatch: " + filename)
            path.write_bytes(data)
        out = PROPS / (target + ".glb")
        subprocess.run([tool, "-i", str(src), "-o", str(out), "-noq", "-si", str(ratio),
                        "-se", "0.05", "-kn", "-km"], check=True)
        optimize(out, max_size)
        raw = out.read_bytes()
        doc = json.loads(raw[20:20+struct.unpack_from("<I",raw,12)[0]])
        count = sum(doc["accessors"][p["indices"]]["count"]//3 for m in doc["meshes"] for p in m["primitives"])
        print("GODOT_MODEL_OK", target, count, len(raw), flush=True)
        if count > 180000 or len(raw)>35*1024*1024:
            out.unlink()
            raise ValueError("Mobile asset exceeds safety budget")

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--gltfpack", required=True)
    args = parser.parse_args()
    PROPS.mkdir(parents=True, exist_ok=True)
    MAPS.mkdir(parents=True, exist_ok=True)
    for name in ("asphalt","pavement","brick","concrete","grass","facade_stone","facade_residential","facade_glass","roof"):
        path = SRC / (name+".jpg")
        if path.exists():
            shutil.copyfile(path,MAPS / (name+".jpg"))
    # Known verified road source; retain genuine normal/roughness maps.
    for name,slug in {"asphalt":"asphalt_track","pavement":"concrete_pavement_02",
                      "brick":"brick_wall_02","concrete":"concrete_wall_003","grass":"grass_path_3"}.items():
        for channel in ("diff","nor_gl","rough"):
            destination = MAPS / (name+("_normal" if channel=="nor_gl" else "_rough" if channel=="rough" else "")+".jpg")
            photo(slug,channel,destination,required=(name=="asphalt"))
    for name in ("human","woman","scooter","house_suburban"):
        if (SRC/(name+".glb")).exists():
            shutil.copyfile(SRC/(name+".glb"),PROPS/(name+".glb"))
    for path in (SRC/"vehicles").glob("*.glb"):
        shutil.copyfile(path,PROPS/path.name)
    for name in ("district_tree_near","district_tree_far","street_lamp_02","concrete_road_barrier_02"):
        shutil.copyfile(SRC/"dressing"/(name+".glb"),PROPS/(name+".glb"))
    # All optional imports are real CC0 meshes. Keep failures visible in CI.
    imported=[]
    for name,target,ratio in [
        ("modular_urban_apartments_facade","apartment_modules",.55),
        ("exterior_aircon_unit","aircon",.30),
        ("metal_trash_can","trash_can",.45),
        ("painted_wooden_bench","bench",.45),
        ("rollershutter_window_01","shutter",.85),
        ("grass_medium_01","grass_clump",.05),
        ("fire_hydrant","hydrant",.50),
    ]:
        try:
            model(args.gltfpack,name,target,ratio)
            imported.append(name)
        except Exception as exc:
            (PROPS/(target+".glb")).unlink(missing_ok=True)
            print("GODOT_OPTIONAL_MODEL_UNAVAILABLE",name,str(exc),flush=True)
    for required in ("human","scooter","sedan","district_tree_near","district_tree_far","street_lamp_02"):
        if not (PROPS/(required+".glb")).is_file():
            raise ValueError("Missing essential model: "+required)
    shutil.copyfile("ci/district_city.json",OUT/"district.json")
    credits = ["Poly Haven CC0: https://polyhaven.com/license", "Asphalt Track, Tree Small 02, Street Lamp 02, Concrete Road Barrier 02, photographs"]+imported
    for path in (SRC/"vehicles"/"credits.txt",SRC/"dressing"/"credits.txt",SRC/"surface-credits.txt"):
        if path.exists():
            credits.append(path.read_text())
    credits.append("Original actor/scooter imports: Innerscene CC0 library; see ci/fetch_assets.py. House: kayquer CC0 kit.")
    (OUT/"credits.txt").write_text("\n".join(credits))
    print("GODOT_ASSETS_READY", len(list(PROPS.glob("*.glb"))), len(list(MAPS.glob("*.jpg"))), flush=True)

if __name__ == "__main__":
    main()
