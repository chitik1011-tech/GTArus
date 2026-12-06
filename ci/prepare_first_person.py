"""Add first-person arm and leg skinned mesh nodes without duplicating textures."""
import pathlib, struct, json, copy
p=pathlib.Path("app/src/main/assets/street/human.glb")
b=p.read_bytes()
size,=struct.unpack_from("<I",b,12)
d=json.loads(b[20:20+size])
if d.get("asset",{}).get("extras",{}).get("gtarusFirstPersonPrepared"):
    print("FIRST_PERSON_ALREADY_PREPARED")
    raise SystemExit(0)
blob=bytearray(b[28+size:])
assert len(d["skins"])==1
joints=d["skins"][0]["joints"]
arm={i for i,n in enumerate(joints) if any(s in d["nodes"][n].get("name","").lower() for s in ("upperarm","lowerarm","hand_","index_","middle_","ring_","pinky_","thumb_"))}
leg={i for i,n in enumerate(joints) if any(s in d["nodes"][n].get("name","").lower() for s in ("thigh_","calf_","foot_","ball_","toe_"))}
formats={5121:"B",5123:"H",5125:"I",5126:"f"}
def read(i):
    a=d["accessors"][i]; v=d["bufferViews"][a["bufferView"]]
    n={"SCALAR":1,"VEC4":4}[a["type"]]
    fmt="<"+formats[a["componentType"]]*n
    off=v.get("byteOffset",0)+a.get("byteOffset",0)
    stride=v.get("byteStride",struct.calcsize(fmt))
    return [struct.unpack_from(fmt,blob,off+k*stride) for k in range(a["count"])]
def append_indices(indices):
    while len(blob)%4:blob.append(0)
    start=len(blob);blob.extend(struct.pack("<"+"H"*len(indices),*indices))
    v=len(d["bufferViews"]);d["bufferViews"].append({"buffer":0,"byteOffset":start,"byteLength":len(blob)-start,"target":34963})
    a=len(d["accessors"]);d["accessors"].append({"bufferView":v,"componentType":5123,"count":len(indices),"type":"SCALAR","min":[min(indices)],"max":[max(indices)]})
    return a
nodes=list(d["nodes"]); totals={"FP_":0,"FP_LEG_":0}
for ni,node in enumerate(nodes):
    if node.get("name") not in ("male_casualsuit02","Sam | anatomical body"):continue
    mesh=d["meshes"][node["mesh"]]
    for prefix,bones in (("FP_",arm),("FP_LEG_",leg)):
        primitives=[]
        for primitive in mesh["primitives"]:
            attrs=primitive["attributes"]
            joint=read(attrs["JOINTS_0"]);weight=read(attrs["WEIGHTS_0"])
            maxweight=1
            wa=d["accessors"][attrs["WEIGHTS_0"]]
            if wa["componentType"]==5121:maxweight=255
            elif wa["componentType"]==5123:maxweight=65535
            influence=[sum(w for j,w in zip(js,ws) if j in bones)/maxweight for js,ws in zip(joint,weight)]
            idx=[v[0] for v in read(primitive["indices"])]
            keep=[]
            for i in range(0,len(idx),3):
                tri=idx[i:i+3]
                if len(tri)==3 and min(influence[v] for v in tri)>.46:keep.extend(tri)
            if keep:
                q=copy.deepcopy(primitive);q["indices"]=append_indices(keep);primitives.append(q);totals[prefix]+=len(keep)//3
        if not primitives:continue
        mi=len(d["meshes"]);d["meshes"].append({"name":prefix+mesh.get("name","body"),"primitives":primitives})
        new=copy.deepcopy(node);new["name"]=prefix+node["name"];new["mesh"]=mi;new.pop("children",None)
        idx=len(d["nodes"]);d["nodes"].append(new)
        parents=[n for n in nodes if ni in n.get("children",[])]
        if parents:parents[0]["children"].append(idx)
        else:
            for scene in d["scenes"]:
                if ni in scene.get("nodes",[]):scene["nodes"].append(idx)
assert totals["FP_"]>500 and totals["FP_LEG_"]>100,totals
while len(blob)%4:blob.append(0)
d.setdefault("asset",{}).setdefault("extras",{})["gtarusFirstPersonPrepared"]=True
d["buffers"][0]["byteLength"]=len(blob)
j=json.dumps(d,separators=(",",":")).encode()
j+=b" "*((-len(j))%4)
p.write_bytes(struct.pack("<4sII",b"glTF",2,28+len(j)+len(blob))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(blob),b"BIN\0")+blob)
print("FIRST_PERSON_TRIANGLES",totals)
