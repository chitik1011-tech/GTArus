#!/usr/bin/env python3
"""Stage a user's classic PC Vice City resources locally for the Android reVC port.
No download, no executable copying, no deletion or mutation of the source.
This is a compatibility baseline, not the 100 MB island reduction.
"""
import argparse, pathlib, shutil, struct, os
p=argparse.ArgumentParser(description=__doc__)
p.add_argument("source",type=pathlib.Path)
p.add_argument("--dest",type=pathlib.Path,default=pathlib.Path("/sdcard/reVC"))
a=p.parse_args()
src=a.source.resolve(); dst=a.dest.resolve()
if src==dst or src in dst.parents or dst in src.parents:
    p.error("Source and destination must be separate directories")
required=("data/gta_vc.dat","data/default.dat","models/gta3.img","models/gta3.dir","anim/ped.ifp","data/handling.cfg")
files={f.relative_to(src).as_posix().lower():f for f in src.rglob("*") if f.is_file()}
missing=[n for n in required if n not in files]
if missing: p.error("Classic PC files missing: "+", ".join(missing))
raw=files["models/gta3.dir"].read_bytes()
if not raw or len(raw)%32: p.error("Expected classic IMG v1 index")
size=files["models/gta3.img"].stat().st_size
for sector,count,name in struct.iter_unpack("<II24s",raw):
    if (sector+count)*2048>size: p.error("Invalid IMG archive index")
folders={"anim","audio","data","models","text","txd","movies","mss"}
selected=[(n,f) for n,f in files.items() if n.split("/")[0] in folders and f.suffix.lower() not in {".exe",".dll",".bat",".cmd",".msi",".scr"}]
total=sum(f.stat().st_size for _,f in selected)
dst.mkdir(parents=True,exist_ok=True)
need=sum(f.stat().st_size for n,f in selected if not (dst/f.relative_to(src)).is_file() or (dst/f.relative_to(src)).stat().st_size!=f.stat().st_size)
if shutil.disk_usage(dst).free<need+16*1024*1024: p.error("Not enough free space to copy the resource set")
for _,f in selected:
    out=dst/f.relative_to(src)
    if out.exists():
        if out.stat().st_size!=f.stat().st_size: p.error("Conflicting existing file: "+str(out))
        continue
    out.parent.mkdir(parents=True,exist_ok=True)
    tmp=out.with_name(out.name+".partial")
    shutil.copyfile(f,tmp)
    os.replace(tmp,out)
print("Local resources staged:",dst)
print("Resource payload MiB:",round(total/1048576,2))
print("Full-map compatibility baseline; no island, sound or texture reduction performed.")
