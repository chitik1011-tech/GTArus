"""Deterministic fictional 2 km city, compatible with StreetMap's graph and footprints."""
import json, math, random, pathlib
rng = random.Random(72419)
out = pathlib.Path("app/src/main/assets/street")
out.mkdir(parents=True, exist_ok=True)
axes = [-1000,-870,-735,-590,-460,-320,-185,-60,60,195,330,475,620,755,875,1000]
zs = [-1000,-865,-710,-575,-435,-300,-160,-35,105,235,370,510,660,800,910,1000]
roads, buildings, green = [], [], []
def road(a,b,width,kind="residential",drive=True):
    n=max(1,math.ceil(math.dist(a,b)/22))
    pts=[ [round(a[k]+(b[k]-a[k])*i/n,2) for k in (0,1)] for i in range(n+1)]
    for p,q in zip(pts,pts[1:]):
        roads.append(p+q+[width,int(drive),kind,"asphalt" if drive else "paving_stones",0])
def rect(x,z,w,d):
    return [[round(x-w/2,2),round(z-d/2,2)],[round(x+w/2,2),round(z-d/2,2)],[round(x+w/2,2),round(z+d/2,2)],[round(x-w/2,2),round(z+d/2,2)]]
def building(x,z,w,d,h,kind,material="concrete",roof="flat"):
    buildings.append(dict(p=rect(x,z,w,d),h=h,k=kind,material=material,roof=roof))
# Connected irregular grid: intersection nodes are shared by all adjoining roads.
for i,x in enumerate(axes):
    for a,b in zip(zs,zs[1:]):
        major=i in (3,7,11)
        road((x,a),(x,b),13 if major else 8.5,"secondary" if major else "residential")
for j,z in enumerate(zs):
    for a,b in zip(axes,axes[1:]):
        major=j in (3,7,11)
        road((a,z),(b,z),13 if major else 8.5,"secondary" if major else "residential")
for i,(a,b) in enumerate(zip(axes,axes[1:])):
    for j,(c,d) in enumerate(zip(zs,zs[1:])):
        x,z=(a+b)/2,(c+d)/2
        w,h=b-a,d-c
        downtown=abs(x)<410 and abs(z)<430
        park=(i*7+j*11)%8==0 or (i,j) in ((7,7),(8,6),(6,8))
        if park:
            green.append(dict(p=rect(x,z,w-26,h-26),k="park"))
            road((a+10,z),(b-10,z),2.6,"footway",False)
            road((x,c+10),(x,d-10),2.6,"footway",False)
            continue
        if downtown:
            # perimeter blocks around spacious landscaped courtyards
            for sx in (-1,1):
                for sz in (-1,1):
                    bw=min(27,w*.28);bd=min(26,h*.27)
                    bh=rng.choice([9.5,12.5,15.5,18.5,21.5])
                    building(x+sx*w*.26,z+sz*h*.26,bw,bd,bh,rng.choice(["panel","stalinka","residential"]),rng.choice(["brick","concrete"]))
        else:
            for sx in (-1,1):
                for sz in (-1,1):
                    bw=min(19,w*.25);bd=min(17,h*.24)
                    bh=rng.choice([5.0,7.5,9.5,12.5])
                    building(x+sx*w*.27,z+sz*h*.27,bw,bd,bh,"house" if bh<=5 else "residential","brick","gabled" if bh<=5 else "flat")
        green.append(dict(p=rect(x,z,min(26,w*.22),min(26,h*.22)),k="courtyard"))
        road((a+10,z),(b-10,z),2.2,"footway",False)
        road((x,c+10),(x,d-10),2.2,"footway",False)
# All data is local, independent of OSM availability.
data=dict(city="Novograd",roads=roads,buildings=buildings,green=green,water=[])
assert len(roads)>1000 and len(buildings)>500
assert all(math.dist(r[:2],r[2:4])<=22.1 for r in roads)
assert all(-1000<=v<=1000 for r in roads for v in r[:4])
(out/"city.json").write_text(json.dumps(data,separators=(",",":")),encoding="utf-8")
print("CITY_GENERATED Novograd",len(roads),len(buildings),len(green))
