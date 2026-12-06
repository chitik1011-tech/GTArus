"""Fetch selected low-poly city GLBs from the CC0 Low Poly City Kit.
Source: https://github.com/kayquer/kit-cidade-lowpoly (CC0 1.0).
"""
import pathlib, urllib.request, urllib.error, hashlib, time

ROOT=pathlib.Path("app/src/main/assets/street")
ROOT.mkdir(parents=True,exist_ok=True)
BASE="https://raw.githubusercontent.com/kayquer/kit-cidade-lowpoly/main/models/"
MODELS={
    "tower_a.glb":"residencial/predio_alto.glb",
    "tower_b.glb":"residencial/predio_apartamentos.glb",
    "house_suburban.glb":"residencial/casa_sobrado.glb",
    "river_bridge.glb":"ruas/ponte.glb",
}
for target,source in MODELS.items():
    path=ROOT/target
    if not path.exists():
        req=urllib.request.Request(BASE+source,headers={"User-Agent":"GTArus asset importer"})
        data=None
        last=None
        for attempt in range(6):
            try:
                with urllib.request.urlopen(req,timeout=60) as response:
                    data=response.read()
                break
            except (urllib.error.URLError, TimeoutError, OSError) as exc:
                last=exc
                if attempt==5:break
                delay=min(30,2**attempt*2)
                print("CITY_MODEL_RETRY",target,attempt+1,"in",delay,"seconds:",exc,flush=True)
                time.sleep(delay)
        if data is None:
            print("CITY_MODEL_OPTIONAL_UNAVAILABLE",target,last,flush=True)
            continue
        if len(data)<1000 or data[:4]!=b"glTF":
            raise RuntimeError("Invalid GLB: "+source)
        path.write_bytes(data)
    print("CITY_MODEL_OK",target,path.stat().st_size,hashlib.sha256(path.read_bytes()).hexdigest(),flush=True)
(ROOT/"city-models-credits.txt").write_text(
    "Low Poly City Kit by kayquer, CC0 1.0 (public domain).\n"
    "https://github.com/kayquer/kit-cidade-lowpoly\n"
    "Models: predio_alto, predio_apartamentos, casa_sobrado, ponte.\n"
)
