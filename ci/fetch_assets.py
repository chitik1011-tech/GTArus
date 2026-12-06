"""Fetch redistributable CC0 meshes and real surface textures before the offline APK build."""
import json, pathlib, struct, urllib.request, urllib.error, re, time
out=pathlib.Path("app/src/main/assets/street")
out.mkdir(parents=True,exist_ok=True)
def get(url):
    req=urllib.request.Request(url,headers={"User-Agent":"GTArus/0.4 (asset preparation)"})
    last=None
    for attempt in range(6):
        try:
            with urllib.request.urlopen(req,timeout=120) as response:
                return response.read()
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            last=exc
            if attempt==5:break
            delay=min(30,2**attempt*2)
            print("ASSET_RETRY",attempt+1,"in",delay,"seconds:",url,exc,flush=True)
            time.sleep(delay)
    raise RuntimeError("Could not fetch required asset after retries: "+url) from last
for name,slug in {
    "scooter":"electric-stand-up-scooter-f45e8d31",
    "sedan":"sedan-car-42109739",
    "human":"locomotion-collection-sam-3d-person-animated-dc23800f",
    "woman":"locomotion-collection-maya-3d-person-animated-1499b2fd",
}.items():
    target=out/(name+".glb")
    if target.exists():
        existing=target.read_bytes()
        if existing[:4]==b"glTF" and len(existing)==struct.unpack_from("<I",existing,8)[0]:
            print("ASSET_CACHE_HIT",name,len(existing),flush=True)
            continue
    url="https://www.innerscene.com/api/library/"+slug+"/download"
    b=get(url)
    assert b[:4]==b"glTF" and len(b)==struct.unpack_from("<I",b,8)[0], (name,"not GLB")
    target.write_bytes(b)
    print(name,len(b),flush=True)
for name,slug in {"asphalt":"asphalt_01","pavement":"concrete_pavement_02","brick":"brick_wall_02","plaster":"grey_plaster_03","concrete":"concrete_wall_003","grass":"grass_path_3","roof":"roof_tiles_14"}.items():
    try:
        target=out/(name+".jpg")
        if target.exists() and target.read_bytes()[:2]==b"\\xff\\xd8":
            print("TEXTURE_CACHE_HIT",name,target.stat().st_size,flush=True)
            continue
        try:
            j=json.loads(get("https://api.polyhaven.com/files/"+slug))
            b=get(j["diff"]["1k"]["jpg"]["url"])
        except Exception:
            b=get("https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/"+slug+"/"+slug+"_diff_1k.jpg")
        assert b[:2]==b"\xff\xd8"
        (out/(name+".jpg")).write_bytes(b)
        print(name,len(b),flush=True)
    except Exception as e:
        print("Optional texture unavailable:",name,e,flush=True)

# Facade maps are CC0. Extract only colour maps, not multi-megabyte unused channels.
import io, zipfile
for name,asset in {"facade_glass":"Facade020C","facade_stone":"Facade006","facade_residential":"Facade010"}.items():
    try:
        target=out/(name+".jpg")
        if target.exists() and target.read_bytes()[:2]==b"\\xff\\xd8":
            print("TEXTURE_CACHE_HIT",name,target.stat().st_size,flush=True)
            continue
        raw=get("https://ambientcg.com/get?file="+asset+"_1K-JPG.zip")
        with zipfile.ZipFile(io.BytesIO(raw)) as z:
            fn=next(n for n in z.namelist() if n.lower().endswith("_color.jpg"))
            target.write_bytes(z.read(fn))
            print(name,len(z.read(fn)),flush=True)
    except Exception as e:
        print("Facade texture fallback:",name,e,flush=True)
(out/"surface-credits.txt").write_text("CC0 materials: Poly Haven https://polyhaven.com and ambientCG https://ambientcg.com (Facade020C, Facade006, Facade010).")

# Optional downloaded models. Missing files disable their corresponding feature,
# rather than silently substituting procedural geometry.
for name,slug in {
    "bicycle":"city-bicycle-58a2a324",
    "pitbike":"electric-enduro-motorcycle-with-headlight-1e06e209",
    "phone":"open-foldable-phone-c6ae60e7",
    "knife":"paring-knife-67c4a87f",
    "soda":"drink-can-330-ml-c5bff6cd",
    "sofa":"lowline-low-three-seat-sofa-4bb27e8c",
    "table":"cove-122-walnut-coffee-table-54d12f31",
}.items():
    try:
        target=out/(name+".glb")
        if target.exists():
            existing=target.read_bytes()
            if existing[:4]==b"glTF" and len(existing)==struct.unpack_from("<I",existing,8)[0]:
                print("ASSET_CACHE_HIT",name,len(existing),flush=True)
                continue
        b=get("https://www.innerscene.com/api/library/"+slug+"/download")
        assert b[:4]==b"glTF" and len(b)==struct.unpack_from("<I",b,8)[0]
        jlen=struct.unpack_from("<I",b,12)[0]
        doc=json.loads(b[20:20+jlen])
        # Static props use the existing diffuse shader. Avoid gdx-gltf's
        # tangent-space calculation on meshes that have sparse vertex indices.
        for mat in doc.get("materials",[]):mat.pop("normalTexture",None)
        j=json.dumps(doc,separators=(",",":")).encode()
        j+=b" "*((-len(j))%4)
        binary=b[20+jlen:]
        b=struct.pack("<4sII",b"glTF",2,20+len(j)+len(binary))+struct.pack("<I4s",len(j),b"JSON")+j+binary
        target.write_bytes(b)
        print("EXTRA_ASSET_OK",name,len(b),flush=True)
    except Exception as exc:
        print("EXTRA_ASSET_UNAVAILABLE",name,exc,flush=True)
(out/"extra-credits.txt").write_text("CC0: Innerscene City bicycle, Electric enduro motorcycle with headlight, Open foldable phone. https://www.innerscene.com/tools/library")

# CC0 game-only mesh from Quaternius, not a functional weapon design.
try:
    target=out/"pistol.glb"
    if target.exists() and target.read_bytes()[:4]==b"glTF":
        print("ASSET_CACHE_HIT","pistol",target.stat().st_size,flush=True)
    else:
        b=get("https://raw.githubusercontent.com/Touhid-HZ/shooter-asset-library/main/assets/weapons/q-guns50-pistol-1.glb")
        assert b[:4]==b"glTF" and len(b)==struct.unpack_from("<I",b,8)[0]
        target.write_bytes(b)
        print("EXTRA_ASSET_OK pistol",len(b),flush=True)
except Exception as exc:
    print("EXTRA_ASSET_UNAVAILABLE pistol",exc,flush=True)
with (out/"extra-credits.txt").open("a") as f:f.write("\nCC0: Innerscene paring knife, 330ml drink can, Lowline sofa, COVE 122 table; Quaternius 50 lowpoly guns (Touhid-HZ/shooter-asset-library).")
