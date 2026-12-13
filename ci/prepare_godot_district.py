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
import zipfile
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
        source=json.loads(src.read_text())
        source_tris=sum(source["accessors"][part.get("indices",part["attributes"]["POSITION"])]["count"]//3 for mesh in source["meshes"] for part in mesh["primitives"])
        is_plant=target in ("hero_tree","boulevard_tree","shrub")
        budget=44000 if target in ("hero_tree","boulevard_tree") else 3200 if target=="shrub" else 180000
        if is_plant:
            ratio=min(ratio,budget*.80/max(1,source_tris))
        args=[tool,"-i",str(src),"-o",str(out),"-noq","-si",str(ratio),"-se","0.20" if is_plant else "0.05","-km"]
        if is_plant:
            args.append("-sa")
        subprocess.run(args,check=True)
        optimize(out, max_size)
        raw = out.read_bytes()
        doc = json.loads(raw[20:20+struct.unpack_from("<I",raw,12)[0]])
        count = sum(doc["accessors"][p["indices"]]["count"]//3 for m in doc["meshes"] for p in m["primitives"])
        print("GODOT_MODEL_OK", target, count, len(raw), flush=True)
        if count > budget or len(raw)>35*1024*1024:
            out.unlink()
            raise ValueError("Mobile asset exceeds safety budget")

# Source URLs are published in each model page's public model-viewer embed.
# Mint-created meshes are CC0; they are textured generated models, not photogrammetry.
MINT_MODELS = {
    "panel_building": ("soviet-panel-apartment-block","7192c96255d7a95feab2973f259a05be3d76d726f2df40e2fa0286d9210ebfa6"),
    "brick_building": ("brick-apartment-building","35536cb38fec89f572411ad234812675a5af7ce3b8b6b0b5d7a3993dc7bb48bd"),
    "private_house": ("red-suburban-house","3dcfa4b3409e16b6b5d31062e8feb80ea704a13c2ab8335e1f1174ec06e6d187"),
    "garage_building": ("three-car-garage","b4f5ddc5c8a9b69a6c654bc4570b647d3a0faae1871f8fedd502a461cd58cd8e"),
    "sedan": ("silver-sedan-car","f25096fa940b1ece067017b70fff6d9dff65aa610aabb08c3015b545d4a9c379"),
    "saloon": ("1980s-boxy-sedan","6dded84be505dbbd23abc4903f2f29f208f91e6af8d09ddb533382c1d571e8fb"),
    "coupe": ("realistic-modern-car","a60a5a2cef62fb81063937cdadca51d8dce06bd6f2336c466f22bbfd9282a922"),
    "compact": ("green-sedan-car","fa519bd9fe16b01ab7bbd101a9561add7c38d23a94d429273cb8511b4e7689a0"),
}

def mint_model(tool,target,slug,digest):
    url="https://cdn.mint.gg/owned-artifacts/"+digest
    data=get(url)
    if len(data)<1000 or len(data)>16*1024*1024 or data[:4]!=b"glTF" or struct.unpack_from("<I",data,8)[0]!=len(data):
        raise ValueError("Invalid source GLB "+slug)
    building=target.endswith("_building") or target=="private_house"
    levels=[(target,.50,1024,12000)]
    if building:
        levels.append((target+"_far",.14,512,4500))
    with tempfile.TemporaryDirectory() as work:
        work=Path(work)
        source=work/"source.glb"
        source.write_bytes(data)
        products=[]
        for name,ratio,limit,budget in levels:
            output=work/(name+".glb")
            subprocess.run([tool,"-i",str(source),"-o",str(output),"-noq","-si",str(ratio),"-se","0.1","-sa","-km"],check=True)
            optimize(output,limit)
            raw=output.read_bytes()
            doc=json.loads(raw[20:20+struct.unpack_from("<I",raw,12)[0]])
            triangles=sum(doc["accessors"][p["indices"]]["count"]//3 for m in doc["meshes"] for p in m["primitives"])
            if not 0<triangles<=budget or len(raw)>8*1024*1024:
                raise ValueError(f"{name} exceeds budget: {triangles}")
            products.append(output)
            print("GODOT_MINT_MODEL_OK",name,triangles,len(raw),hashlib.sha256(data).hexdigest(),flush=True)
        for output in products:
            shutil.copyfile(output,PROPS/output.name)
    return "Mint CC0: https://mint.gg/free-3d-models/"+slug+"; GLB "+url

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
        photo(slug,"ao",MAPS/(name+"_ao.jpg"))
    for channel,suffix in [("diff",""),("nor_gl","_normal"),("rough","_rough"),("ao","_ao")]:
        photo("aerial_asphalt_01",channel,MAPS/("asphalt_alt"+suffix+".jpg"))
    if all((MAPS/("asphalt_alt"+suffix+".jpg")).is_file() for suffix in ("","_normal","_rough")):
        for suffix in ("","_normal","_rough","_ao"):
            alt=MAPS/("asphalt_alt"+suffix+".jpg")
            if alt.is_file():
                shutil.copyfile(alt,MAPS/("asphalt"+suffix+".jpg"))
    for alt in MAPS.glob("asphalt_alt*.jpg"):
        alt.unlink()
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
        ("tree_small_02","hero_tree",.04),
        ("shrub_03","shrub",.08),
        ("jacaranda_tree","boulevard_tree",.04),
        ("modular_chainlink_fence","chain_fence",.35),
    ]:
        try:
            model(args.gltfpack,name,target,ratio)
            imported.append(name)
        except Exception as exc:
            (PROPS/(target+".glb")).unlink(missing_ok=True)
            print("GODOT_OPTIONAL_MODEL_UNAVAILABLE",name,str(exc),flush=True)
    mint_credits=[]
    for target,(slug,digest) in MINT_MODELS.items():
        try:
            mint_credits.append(mint_model(args.gltfpack,target,slug,digest))
        except Exception as exc:
            print("GODOT_MINT_MODEL_UNAVAILABLE",target,str(exc),flush=True)
    for required in ("human","scooter","sedan","district_tree_near","district_tree_far","street_lamp_02"):
        if not (PROPS/(required+".glb")).is_file():
            raise ValueError("Missing essential model: "+required)
    shutil.copyfile("ci/godot_boulevard.json",OUT/"district.json")
    credits = ["Poly Haven CC0: https://polyhaven.com/license", "Asphalt Track, Tree Small 02, Street Lamp 02, Concrete Road Barrier 02, photographs"]+imported
    for path in (SRC/"vehicles"/"credits.txt",SRC/"dressing"/"credits.txt",SRC/"surface-credits.txt"):
        if path.exists():
            credits.append(path.read_text())
    credits.append("Original actor/scooter imports: Innerscene CC0 library; see ci/fetch_assets.py. House: kayquer CC0 kit.")
    credits.extend(mint_credits)

    # Separate licensed hero cars (full interiors, independent wheel nodes).
    for target,slug,title in [
        ("sedan","executive-sedan","Executive Sedan"),
        ("saloon","sport-sedan","Sport Sedan"),
        ("coupe","rear-engine-sports-coupe","Rear-Engine Sports Coupe"),
        ("compact","hot-hatchback","Hot Hatchback"),
    ]:
        try:
            raw=get("https://models.vinish.dev/realistic-cars/"+slug+".glb")
            if raw[:4]!=b"glTF" or len(raw)>20*1024*1024:
                raise ValueError("Invalid vehicle GLB")
            with tempfile.TemporaryDirectory() as work:
                work=Path(work)
                source=work/"source.glb"
                source.write_bytes(raw)
                normalized=work/"normalized.glb"
                subprocess.run(["blender","-b","--factory-startup","--python-exit-code","1","--python","ci/blender_vehicle_import.py","--",str(source),str(normalized)],check=True,timeout=150)
                if not normalized.is_file():
                    raise ValueError("Blender output missing")
                products=[]
                for suffix,ratio,limit in [("_hero",.48,1024),("",.095,512)]:
                    result=work/(target+suffix+".glb")
                    # Preserve separate wheel nodes only on the driven car. Allow traffic nodes to merge.
                    flags=["-kn"] if suffix else []
                    subprocess.run([args.gltfpack,"-i",str(normalized),"-o",str(result),"-noq","-si",str(ratio),"-se","0.1","-sa","-km"]+flags,check=True)
                    optimize(result,limit)
                    glb=result.read_bytes()
                    doc=json.loads(glb[20:20+struct.unpack_from("<I",glb,12)[0]])
                    tris=sum(doc["accessors"][p["indices"]]["count"]//3 for m in doc["meshes"] for p in m["primitives"])
                    wheels={str(node.get("name","")) for node in doc.get("nodes",[]) if str(node.get("name","")).startswith("Wheel_")}
                    if suffix and len(wheels)<4:
                        raise ValueError("Hero wheel nodes lost")
                    if tris>(85000 if suffix else 24000):
                        raise ValueError("Vehicle LOD over budget")
                    products.append(result)
                    print("BOULEVARD_CAR_OK",result.name,tris,len(glb),flush=True)
                for result in products:
                    shutil.copyfile(result,PROPS/result.name)
            credits.append(title+" by vinish.dev https://vinish.dev/free-3d-models/realistic-cars CC BY 4.0; Blender normalized, simplified LODs.")
        except Exception as exc:
            print("BOULEVARD_CAR_UNAVAILABLE",target,str(exc),flush=True)
    if not (PROPS/"sedan_hero.glb").is_file():
        raise RuntimeError("New detailed sedan unavailable; refusing old-vehicle-only build")
    try:
        bundle=get("https://models.vinish.dev/street/street.zip")
        wanted={"bus-stop":"bus_stop","speed-limit-sign":"speed_sign","stop-sign":"stop_sign","vending-machine":"vending","dumpster":"dumpster","bike-rack":"bike_rack","manhole-cover":"manhole","utility-pole":"utility_pole","wheelie-bin":"wheelie_bin","litter-bin":"litter_bin","parking-meter":"parking_meter","bollard":"bollard","street-name-sign":"street_name_sign"}
        with zipfile.ZipFile(io.BytesIO(bundle)) as archive:
            for filename in archive.namelist():
                path=Path(filename)
                if path.suffix==".glb" and path.stem in wanted:
                    data=archive.read(filename)
                    if data[:4]!=b"glTF" or len(data)>4*1024*1024:
                        raise ValueError("Invalid prop")
                    (PROPS/(wanted[path.stem]+".glb")).write_bytes(data)
                    print("BOULEVARD_PROP_OK",path.stem,flush=True)
        credits.append("Street Props by vinish.dev https://vinish.dev/free-3d-models/street-props CC BY 4.0.")
    except Exception as exc:
        print("BOULEVARD_PROPS_UNAVAILABLE",str(exc),flush=True)

    # A few authored architectural variants; strip embedded terrain and vehicles
    # before placing the building in our existing block footprints.
    for target,slug,title in [
        ("walkup_building","walk-up-apartments","Walk-Up Apartments"),
        ("corner_building","corner-apartments-with-shops","Corner Apartments with Shops"),
    ]:
        try:
            raw=get("https://vinish-models.pages.dev/apartment-buildings/"+slug+".glb")
            if raw[:4]!=b"glTF" or len(raw)>6*1024*1024:
                raise ValueError("Invalid architecture model")
            with tempfile.TemporaryDirectory() as work:
                work=Path(work)
                source=work/"source.glb"
                source.write_bytes(raw)
                normalized=work/"normalized.glb"
                subprocess.run(["blender","-b","--factory-startup","--python-exit-code","1","--python","ci/blender_building_import.py","--",str(source),str(normalized)],check=True,timeout=90)
                products=[]
                for name,ratio in [(target,.85),(target+"_far",.25)]:
                    result=work/(name+".glb")
                    subprocess.run([args.gltfpack,"-i",str(normalized),"-o",str(result),"-noq","-si",str(ratio),"-se","0.1","-sa","-km"],check=True)
                    optimize(result,1024 if name==target else 512)
                    products.append(result)
                for result in products:
                    shutil.copyfile(result,PROPS/result.name)
            credits.append(title+" by vinish.dev https://vinish.dev/free-3d-models/apartment-buildings CC BY 4.0; plot dressing removed, LODs generated.")
            print("ARCH_VARIANT_OK",target,flush=True)
        except Exception as exc:
            print("ARCH_VARIANT_UNAVAILABLE",target,str(exc),flush=True)
    from PIL import ImageDraw, ImageFilter
    mask=Image.new("L",(128,128))
    draw=ImageDraw.Draw(mask)
    import math,random
    rng=random.Random(243)
    points=[]
    for i in range(48):
        angle=i*math.tau/48
        rad=45+7*math.sin(3*angle)+rng.uniform(-4,4)
        points.append((64+math.cos(angle)*rad,64+math.sin(angle)*rad))
    draw.polygon(points,fill=235)
    rgba=Image.new("RGBA",mask.size,(255,255,255,0))
    rgba.putalpha(mask.filter(ImageFilter.GaussianBlur(2.2)))
    rgba.save(MAPS/"puddle.png")
    try:
        raw=get("https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/hilly_terrain_01_puresky_1k.hdr")
        if not raw.startswith(b"#?"):
            raise ValueError("Invalid HDRI")
        (MAPS/"sky.hdr").write_bytes(raw)
        credits.append("Hilly Terrain 01 Pure Sky HDRI, Poly Haven CC0 https://polyhaven.com/a/hilly_terrain_01_puresky")
    except Exception as exc:
        print("HDRI_UNAVAILABLE",str(exc),flush=True)
    (OUT/"credits.txt").write_text("\n".join(credits))
    print("GODOT_ASSETS_READY", len(list(PROPS.glob("*.glb"))), len(list(MAPS.glob("*.jpg"))), flush=True)

if __name__ == "__main__":
    main()
