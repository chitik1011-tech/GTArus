"""Fetch redistributable CC0 meshes and real surface textures before the offline APK build."""
import json, pathlib, struct, urllib.request, re
out=pathlib.Path("app/src/main/assets/street")
out.mkdir(parents=True,exist_ok=True)
def get(url):
    req=urllib.request.Request(url,headers={"User-Agent":"GTArus/0.4 (asset preparation)"})
    with urllib.request.urlopen(req,timeout=120) as f:return f.read()
for name,slug in {
    "scooter":"electric-stand-up-scooter-f45e8d31",
    "sedan":"sedan-car-42109739",
    "human":"locomotion-collection-sam-3d-person-animated-dc23800f",
    "woman":"locomotion-collection-maya-3d-person-animated-1499b2fd",
}.items():
    url="https://www.innerscene.com/api/library/"+slug+"/download"
    b=get(url)
    assert b[:4]==b"glTF" and len(b)==struct.unpack_from("<I",b,8)[0], (name,"not GLB")
    (out/(name+".glb")).write_bytes(b)
    print(name,len(b),flush=True)
for name,slug in {"asphalt":"asphalt_01","pavement":"concrete_pavement_02","brick":"brick_wall_02","plaster":"grey_plaster_03","concrete":"concrete_wall_003","grass":"grass_path_3","roof":"roof_tiles_14"}.items():
    try:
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
        raw=get("https://ambientcg.com/get?file="+asset+"_1K-JPG.zip")
        with zipfile.ZipFile(io.BytesIO(raw)) as z:
            fn=next(n for n in z.namelist() if n.lower().endswith("_color.jpg"))
            (out/(name+".jpg")).write_bytes(z.read(fn))
            print(name,len(z.read(fn)),flush=True)
    except Exception as e:
        print("Facade texture fallback:",name,e,flush=True)
(out/"surface-credits.txt").write_text("CC0 materials: Poly Haven https://polyhaven.com and ambientCG https://ambientcg.com (Facade020C, Facade006, Facade010).")
