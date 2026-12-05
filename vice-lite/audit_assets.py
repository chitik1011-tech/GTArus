#!/usr/bin/env python3
"""Read-only inventory of a locally owned classic PC Vice City installation."""
import argparse, pathlib, json, struct, collections
p=argparse.ArgumentParser()
p.add_argument("game",type=pathlib.Path)
p.add_argument("--out",type=pathlib.Path,default=pathlib.Path("vice-audit.json"))
a=p.parse_args()
root=a.game.resolve()
files={str(f.relative_to(root)).replace("\\","/").lower():f for f in root.rglob("*") if f.is_file()}
required=["data/gta_vc.dat","data/default.dat","models/gta3.img","models/gta3.dir","anim/ped.ifp","data/handling.cfg"]
missing=[n for n in required if n not in files]
if missing:raise SystemExit("Classic PC assets not found: "+", ".join(missing))
totals=collections.Counter()
for name,f in files.items():totals[name.split("/")[0]]+=f.stat().st_size
def txt(name):
    return files[name].read_text(encoding="latin-1").splitlines()
def resource_list(name):
    result=[]
    for line in txt(name):
        line=line.strip()
        if not line or line.startswith("#"):continue
        command,_,arg=line.partition(" ")
        result.append([command.upper(),arg.strip().replace("\\","/").lower()])
    return result
entries={}
index=files["models/gta3.dir"].read_bytes()
if len(index)%32:raise SystemExit("Invalid classic IMG v1 directory")
image_size=files["models/gta3.img"].stat().st_size
for off in range(0,len(index),32):
    sector,count,raw=struct.unpack_from("<II24s",index,off)
    name=raw.split(b"\0",1)[0].decode("latin-1").lower()
    if (sector+count)*2048>image_size:raise SystemExit("IMG entry outside archive: "+name)
    entries[name]=count*2048
model_sizes=collections.Counter()
for name,size in entries.items():model_sizes[pathlib.PurePosixPath(name).suffix]+=size
# Read all map placement/model definition files. Do not remove any dependencies yet.
maps=[]
for path in sorted(files):
    if not path.startswith("data/maps/") or not path.endswith((".ipl",".ide")):continue
    maps.append({"path":path,"bytes":files[path].stat().st_size})
report={"root":str(root),"total_bytes":sum(totals.values()),"directories":dict(totals),"img_entries":len(entries),"img_bytes_by_extension":dict(model_sizes),"largest_img_entries":sorted(entries.items(),key=lambda x:-x[1])[:40],"map_files":maps,"level_directives":resource_list("data/gta_vc.dat"),"default_directives":resource_list("data/default.dat")}
a.out.write_text(json.dumps(report,indent=2,ensure_ascii=False))
print("Total MiB:",round(report["total_bytes"]/1048576,2))
for k,v in totals.most_common():print(k,round(v/1048576,2),"MiB")
print("IMG entries:",len(entries),"map files:",len(maps))
print("Report:",a.out)
