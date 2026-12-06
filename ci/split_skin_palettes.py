"""Partition skinned triangles into <=24-joint palettes for mobile GL uniform limits."""
import copy,json,pathlib,struct,sys
p=pathlib.Path("app/src/main/assets/street/"+(sys.argv[1] if len(sys.argv)>1 else "human")+".glb")
b=p.read_bytes();size,=struct.unpack_from("<I",b,12)
d=json.loads(b[20:20+size])
if d.get("asset",{}).get("extras",{}).get("gtarusMobileSkinPalettes"):
    print("MOBILE_BONE_PALETTES_ALREADY_SPLIT",sys.argv[1] if len(sys.argv)>1 else "human")
    raise SystemExit(0)
blob=bytearray(b[28+size:])
original_skins=copy.deepcopy(d["skins"]);d["skins"]=[]
formats={5120:"b",5121:"B",5122:"h",5123:"H",5125:"I",5126:"f"}
sizes={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4,"MAT4":16}
def read(i):
    a=d["accessors"][i];v=d["bufferViews"][a["bufferView"]]
    fmt="<"+formats[a["componentType"]]*sizes[a["type"]]
    off=v.get("byteOffset",0)+a.get("byteOffset",0)
    stride=v.get("byteStride",struct.calcsize(fmt))
    return list(struct.iter_unpack(fmt,blob[off:off+a["count"]*stride])) if stride==struct.calcsize(fmt) else [struct.unpack_from(fmt,blob,off+k*stride) for k in range(a["count"])]
def append(values,kind,ctype,target=None):
    while len(blob)%4:blob.append(0)
    start=len(blob);fmt="<"+formats[ctype]*sizes[kind]
    blob.extend(b"".join(struct.pack(fmt,*v) for v in values))
    view={"buffer":0,"byteOffset":start,"byteLength":len(blob)-start}
    if target:view["target"]=target
    vi=len(d["bufferViews"]);d["bufferViews"].append(view)
    ai=len(d["accessors"]);d["accessors"].append({"bufferView":vi,"componentType":ctype,"count":len(values),"type":kind})
    return ai
def compact_accessor(ai,used):
    original=d["accessors"][ai]
    assert "sparse" not in original, "Sparse vertex accessors require expansion"
    rows=read(ai)
    values=[rows[i] for i in used]
    new=append(values,original["type"],original["componentType"],34962)
    dst=d["accessors"][new]
    if original.get("normalized"):dst["normalized"]=True
    if "min" in original:dst["min"]=[min(v[k] for v in values) for k in range(len(values[0]))]
    if "max" in original:dst["max"]=[max(v[k] for v in values) for k in range(len(values[0]))]
    return new
nodes=list(d["nodes"]);parents={c:i for i,n in enumerate(nodes) for c in n.get("children",[])}
for ni,node in enumerate(nodes):
    if "mesh" not in node or "skin" not in node:continue
    skin=original_skins[node["skin"]];bind=read(skin["inverseBindMatrices"]);mesh=d["meshes"][node["mesh"]]
    groups=[]
    for primitive in mesh["primitives"]:
        attrs=primitive["attributes"];js=read(attrs["JOINTS_0"]);ws=read(attrs["WEIGHTS_0"])
        wa=d["accessors"][attrs["WEIGHTS_0"]]
        influence=[{j for j,w in zip(jv,wv) if w>0} for jv,wv in zip(js,ws)]
        idx=[v[0] for v in read(primitive["indices"])]
        chunks=[]
        for i in range(0,len(idx),3):
            tri=idx[i:i+3];jset=set().union(*(influence[v] for v in tri))
            if not jset:jset={0}
            if not chunks or len(chunks[-1][0]|jset)>24:chunks.append((set(),[]))
            chunks[-1][0].update(jset);chunks[-1][1].extend(tri)
        for palette,indices in chunks:
            order=sorted(palette);mapping={j:i for i,j in enumerate(order)}
            q=copy.deepcopy(primitive)
            # Compact each palette's vertex buffer, not only its index buffer.
            # gdx-gltf 2.2.1 allocates tangent arrays using indices.length.
            # Sparse original vertex indices cause it to read beyond that array.
            used=sorted(set(indices));remap={v:i for i,v in enumerate(used)}
            assert len(used)<=len(indices)
            for name,ai in attrs.items():
                if name=="JOINTS_0":
                    q["attributes"][name]=append([tuple(mapping.get(j,0) for j in js[v]) for v in used],"VEC4",5121,34962)
                else:q["attributes"][name]=compact_accessor(ai,used)
            for target in q.get("targets",[]):
                for name,ai in list(target.items()):target[name]=compact_accessor(ai,used)
            dense=[remap[v] for v in indices]
            assert min(dense)==0 and max(dense)==len(used)-1
            q["indices"]=append([(v,) for v in dense],"SCALAR",5123 if len(used)<=65536 else 5125,34963)
            sk={"joints":[skin["joints"][j] for j in order],"inverseBindMatrices":append([bind[j] for j in order],"MAT4",5126)}
            if "skeleton" in skin:sk["skeleton"]=skin["skeleton"]
            si=len(d["skins"]);d["skins"].append(sk)
            mi=len(d["meshes"]);d["meshes"].append({"name":mesh.get("name","skin")+"_palette","primitives":[q]})
            groups.append((mi,si))
    assert groups
    template=copy.deepcopy(node)
    for k,(mi,si) in enumerate(groups):
        if k==0:n=node
        else:
            n=copy.deepcopy(template);n.pop("children",None);n["name"]=template.get("name","skin")+"_palette_"+str(k);idx=len(d["nodes"]);d["nodes"].append(n)
            if ni in parents:d["nodes"][parents[ni]].setdefault("children",[]).append(idx)
            else:
                for scene in d["scenes"]:
                    if ni in scene.get("nodes",[]):scene["nodes"].append(idx)
        n["mesh"]=mi;n["skin"]=si
assert max(len(s["joints"]) for s in d["skins"])<=24
while len(blob)%4:blob.append(0)
d.setdefault("asset",{}).setdefault("extras",{})["gtarusMobileSkinPalettes"]=True
d["buffers"][0]["byteLength"]=len(blob)
j=json.dumps(d,separators=(",",":")).encode();j+=b" "*((-len(j))%4)
p.write_bytes(struct.pack("<4sII",b"glTF",2,28+len(j)+len(blob))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(blob),b"BIN\0")+blob)
print("MOBILE_BONE_PALETTES",len(d["skins"]),"max",max(len(s["joints"]) for s in d["skins"]))
