"""Prepare a 2 km square from a pinned, ODbL OpenStreetMap extract."""
import json, pathlib, urllib.request, math
url="https://raw.githubusercontent.com/hitechinvest/gta/a7e662ebd01766096ee943f2ac2cf8942310dda1/shared/city-osm.json"
req=urllib.request.Request(url,headers={"User-Agent":"GTArus-offline-city/0.7"})
with urllib.request.urlopen(req,timeout=120) as f:d=json.load(f)
assert "OpenStreetMap" in d["source"]
def clip_polygon(poly):
    for axis,edge,sign in [(0,-1000,1),(0,1000,-1),(1,-1000,1),(1,1000,-1)]:
        out=[]
        if not poly:break
        a=poly[-1]
        for b in poly:
            ai=(a[axis]-edge)*sign>=0;bi=(b[axis]-edge)*sign>=0
            if ai!=bi:
                t=(edge-a[axis])/(b[axis]-a[axis]);out.append([round(a[k]+t*(b[k]-a[k]),2) for k in (0,1)])
            if bi:out.append(b)
            a=b
        poly=out
    return poly
def clip_segment(a,b):
    dx=b[0]-a[0];dy=b[1]-a[1];lo=0;hi=1
    for p,q in [(-dx,a[0]+1000),(dx,1000-a[0]),(-dy,a[1]+1000),(dy,1000-a[1])]:
        if abs(p)<1e-8:
            if q<0:return
        elif p<0:lo=max(lo,q/p)
        else:hi=min(hi,q/p)
        if lo>hi:return
    return [[a[0]+dx*t,a[1]+dy*t] for t in (lo,hi)]
buildings=[]
for b in d["buildings"]:
    p=clip_polygon(b["p"])
    if len(p)<3:continue
    area=abs(sum(a[0]*c[1]-a[1]*c[0] for a,c in zip(p,p[1:]+p[:1])))/2
    if area<8:continue
    buildings.append({"p":p,"h":max(3,min(55,float(b.get("h") or 9))),"k":b.get("k","")})
roads=[]
for r in d["roads"]:
    if r.get("k") not in {"primary","secondary","tertiary","residential","unclassified","living_street","service","primary_link","secondary_link","tertiary_link","trunk","trunk_link","footway","pedestrian","path","cycleway"}:continue
    for a,b in zip(r["p"],r["p"][1:]):
        c=clip_segment(a,b)
        if not c:continue
        a,b=c; length=math.dist(a,b)
        if length<.45:continue
        n=math.ceil(length/32)
        for i in range(n):
            x,z=[a[j]+(b[j]-a[j])*i/n for j in (0,1)]
            u,v=[a[j]+(b[j]-a[j])*(i+1)/n for j in (0,1)]
            roads.append([round(x,2),round(z,2),round(u,2),round(v,2),max(1.5,min(20,float(r.get("w") or 5))),0 if r["k"] in {"footway","pedestrian","path","cycleway"} else 1])
green=[]
for item in d.get("green",[]):
    p=clip_polygon(item["p"])
    if len(p)<3:continue
    area=abs(sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(p,p[1:]+p[:1])))/2
    if area>100:green.append({"p":p,"k":item.get("k","park")})
assert len(buildings)>500 and len(roads)>500
out=pathlib.Path("app/src/main/assets/street");out.mkdir(parents=True,exist_ok=True)
(out/"city.json").write_text(json.dumps({"source":"© OpenStreetMap contributors (ODbL)","source_url":url,"city":"Yoshkar-Ola","buildings":buildings,"roads":roads,"green":green},separators=(",",":"),ensure_ascii=False))
(out/"city-credits.txt").write_text("© OpenStreetMap contributors, ODbL 1.0\nhttps://www.openstreetmap.org/copyright\nDerived city extract, "+url+"\nClipped to 2 km square; building heights are estimates when absent.")
print("CITY_DATA",len(buildings),len(roads))
