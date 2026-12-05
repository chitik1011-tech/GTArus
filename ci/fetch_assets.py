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
}.items():
    url="https://www.innerscene.com/api/library/"+slug+"/download"
    b=get(url)
    assert b[:4]==b"glTF" and len(b)==struct.unpack_from("<I",b,8)[0], (name,"not GLB")
    (out/(name+".glb")).write_bytes(b)
    print(name,len(b),flush=True)
for name,slug in {"asphalt":"asphalt_01","pavement":"concrete_floor_02","brick":"brick_wall_001"}.items():
    try:
        j=json.loads(get("https://api.polyhaven.com/files/"+slug))
        url=j["diff"]["1k"]["jpg"]["url"]
        b=get(url)
        assert b[:2]==b"\xff\xd8"
        (out/(name+".jpg")).write_bytes(b)
        print(name,len(b),flush=True)
    except Exception as e:
        print("Optional texture unavailable:",name,e,flush=True)
