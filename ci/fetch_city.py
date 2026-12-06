"""Download an actual 2 km x 2 km Arzamas map from OSM, with offline game geometry.
The build fails rather than silently substituting an unrelated city if the map is unavailable.
"""
import json,pathlib,urllib.request,urllib.parse,math,xml.etree.ElementTree as ET,re,time
CACHED_CITY=pathlib.Path("app/src/main/assets/street/city.json")
if CACHED_CITY.is_file():
    try:
        cached=json.loads(CACHED_CITY.read_text(encoding="utf-8"))
        if cached.get("city")=="Arzamas" and len(cached.get("buildings",[]))>350 and len(cached.get("roads",[]))>350:
            print("CITY_DATA_CACHE_HIT","Arzamas",len(cached["buildings"]),len(cached["roads"]),flush=True)
            raise SystemExit(0)
    except (ValueError,OSError):
        pass
LAT,LON=55.391,43.818
M=111320
L=M*math.cos(math.radians(LAT))
R=1050
BBOX=(LON-R/L,LAT-R/M,LON+R/L,LAT+R/M)
def get(url):
    req=urllib.request.Request(url,headers={"User-Agent":"GTArus offline city importer/1.0 (github.com/chitik1011-tech/GTArus)"})
    with urllib.request.urlopen(req,timeout=70) as f:return f.read()
nodes={};ways={}
def xml_part(b):
    w,s,e,n=b
    url=f"https://api.openstreetmap.org/api/0.6/map?bbox={w:.6f},{s:.6f},{e:.6f},{n:.6f}"
    root=ET.fromstring(get(url))
    for el in root.findall('node'):nodes[int(el.attrib['id'])]=(float(el.attrib['lat']),float(el.attrib['lon']))
    for el in root.findall('way'):
        ways[int(el.attrib['id'])]=([int(x.attrib['ref']) for x in el.findall('nd')],{x.attrib['k']:x.attrib['v'] for x in el.findall('tag')})
try:
    w,s,e,n=BBOX
    for j in range(2):
        for i in range(2):
            xml_part((w+(e-w)*i/2,s+(n-s)*j/2,w+(e-w)*(i+1)/2,s+(n-s)*(j+1)/2))
    print("OSM_API_OK",len(nodes),len(ways),flush=True)
except Exception as exc:
    print("OSM API fallback:",exc,flush=True)
    nodes.clear();ways.clear()
    w,s,e,n=BBOX;b=f"{s},{w},{n},{e}"
    q=f'[out:json][timeout:60];(way["highway"]({b});way["building"]({b});way["landuse"]({b});way["leisure"]({b});way["natural"]({b});way["waterway"]({b}););out body geom;'
    for host in ("https://overpass-api.de/api/interpreter","https://overpass.kumi.systems/api/interpreter","https://overpass.private.coffee/api/interpreter"):
        try:
            d=json.loads(get(host+"?"+urllib.parse.urlencode({"data":q})))
            for el in d["elements"]:
                if el["type"]!="way" or "geometry" not in el:continue
                ids=el["nodes"];ways[el["id"]]=(ids,el.get("tags",{}))
                for i,p in zip(ids,el["geometry"]):
                    if p:nodes[i]=(p["lat"],p["lon"])
            if len(ways)>300:break
        except Exception as err:print(host,err,flush=True)
assert len(ways)>300,"Arzamas map download failed"
def coord(i):
    lat,lon=nodes[i];return [round((lon-LON)*L,2),round((lat-LAT)*M,2)]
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
    result=[]
    for p in poly:
        if not result or math.dist(result[-1],p)>.05:result.append(p)
    if len(result)>1 and math.dist(result[0],result[-1])<.05:result.pop()
    return result
def clip_segment(a,b):
    dx=b[0]-a[0];dy=b[1]-a[1];lo=0;hi=1
    for p,q in [(-dx,a[0]+1000),(dx,1000-a[0]),(-dy,a[1]+1000),(dy,1000-a[1])]:
        if abs(p)<1e-8:
            if q<0:return
        elif p<0:lo=max(lo,q/p)
        else:hi=min(hi,q/p)
        if lo>hi:return
    return [[a[0]+dx*t,a[1]+dy*t] for t in (lo,hi)]
def area(p):return abs(sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(p,p[1:]+p[:1])))/2
def number(x,default):
    try:return float(re.search(r"\d+(?:[.,]\d+)?",str(x)).group().replace(",","."))
    except (AttributeError,ValueError):return default
widths={"primary":10,"secondary":8,"tertiary":7,"residential":5.5,"unclassified":5,"living_street":4.5,"service":3.5,"trunk":12,"primary_link":5.5,"secondary_link":5,"tertiary_link":4.5,"trunk_link":6}
walk={"footway":1.8,"pedestrian":3.5,"path":1.3,"cycleway":2.2}
buildings=[];roads=[];green=[];water=[]
for wid,(ids,t) in sorted(ways.items()):
    if len(ids)<2 or any(i not in nodes for i in ids):continue
    pts=[coord(i) for i in ids]
    kind=t.get("highway","")
    if kind in widths or kind in walk:
        if t.get("area")!="yes" and t.get("access")!="private":
            drive=kind in widths
            width=number(t.get("width"),widths.get(kind,walk.get(kind,2)))
            if drive and "lanes" in t and "width" not in t:width=number(t["lanes"],2)*3.1
            width=max(3.0 if drive else 1.0,min(18 if drive else 5,width))
            for a,b in zip(pts,pts[1:]):
                c=clip_segment(a,b)
                if not c:continue
                a,b=c;length=math.dist(a,b)
                if length<.45:continue
                steps=math.ceil(length/24)
                for k in range(steps):
                    p=[round(a[j]+(b[j]-a[j])*k/steps,2) for j in (0,1)]
                    q=[round(a[j]+(b[j]-a[j])*(k+1)/steps,2) for j in (0,1)]
                    roads.append(p+q+[width,int(drive),kind,t.get("surface",""),int(t.get("bridge","") in ("yes","viaduct","movable"))])
    # Turn mapped river/canal centerlines into real water polygons and add drivable embankment roads.
    if t.get("waterway") in ("river","canal"):
        half=max(7.0,min(22.0,number(t.get("width"),14.0))*.5)
        for a,b in zip(pts,pts[1:]):
            seg=clip_segment(a,b)
            if not seg:continue
            a,b=seg;dx=b[0]-a[0];dz=b[1]-a[1];length=math.hypot(dx,dz)
            if length<3:continue
            nx=-dz/length*half;nz=dx/length*half
            poly=clip_polygon([[a[0]+nx,a[1]+nz],[b[0]+nx,b[1]+nz],[b[0]-nx,b[1]-nz],[a[0]-nx,a[1]-nz]])
            if len(poly)>=3:water.append({"p":poly,"k":"river"})
            # Promenade/embankment lanes, one on each bank; existing bridges remain from OSM.
            for side in (-1,1):
                off=side*(half+7.5);ax=a[0]-dz/length*off;az=a[1]+dx/length*off;bx=b[0]-dz/length*off;bz=b[1]+dx/length*off
                for q in range(max(1,math.ceil(length/24))):
                    f0=q/max(1,math.ceil(length/24));f1=(q+1)/max(1,math.ceil(length/24))
                    x0=ax+(bx-ax)*f0;z0=az+(bz-az)*f0;x1=ax+(bx-ax)*f1;z1=az+(bz-az)*f1
                    roads.append([round(x0,2),round(z0,2),round(x1,2),round(z1,2),5.5,1,"embankment","asphalt"])
    if ids[0]!=ids[-1]:continue
    p=clip_polygon(pts[:-1])
    if len(p)<3:continue
    a=area(p)
    if "building" in t and t["building"] not in ("no","construction","ruins"):
        if a<7:continue
        typ=t["building"];levels=number(t.get("building:levels"),0)
        if levels<=0:
            levels=1 if typ in ("house","detached","garage","garages","shed","cabin","outbuilding") or a<95 else 2 if a<350 else 3 if a<850 else 4
        if typ in ("church","cathedral","chapel"):levels=max(levels,3)
        h=max(2.6,min(55,number(t.get("height"),levels*3.1)))
        k="house" if levels<=2 and a<350 else "panel" if typ=="apartments" else "stalinka" if typ in ("church","cathedral","civic","public","government") else typ
        buildings.append({"p":p,"h":h,"k":k,"roof":t.get("roof:shape","gabled" if k=="house" else "flat"),"name":t.get("name",""),"material":t.get("building:material","")})
    elif a>35 and (t.get("leisure") in ("park","garden","pitch","playground","recreation_ground") or t.get("landuse") in ("grass","forest","meadow","recreation_ground","village_green","orchard") or t.get("natural") in ("wood","grassland","scrub")):
        green.append({"p":p,"k":t.get("leisure",t.get("landuse",t.get("natural","park")))})
    elif a>35 and (t.get("natural")=="water" or t.get("waterway")=="riverbank"):water.append({"p":p,"k":"water"})
# Build a denser high-rise waterfront district on both banks using real OSM building footprints.
# Heights are raised only for existing mapped multi-unit/commercial buildings near the river.
if water:
    water_centers=[]
    for item in water:
        poly=item["p"]
        water_centers.append((sum(p[0] for p in poly)/len(poly),sum(p[1] for p in poly)/len(poly)))
    for b in buildings:
        if b["k"] not in ("panel","apartments","commercial","office","retail","industrial"):continue
        cx=sum(p[0] for p in b["p"])/len(b["p"]);cz=sum(p[1] for p in b["p"])/len(b["p"])
        if min(math.hypot(cx-x,cz-z) for x,z in water_centers)<210:
            seed=abs(int(cx*17+cz*31))
            b["h"]=max(b["h"],26+(seed%7)*4)
            if b["k"]=="apartments":b["k"]="panel"
assert len(buildings)>350 and len(roads)>350,(len(buildings),len(roads))
out=pathlib.Path("app/src/main/assets/street");out.mkdir(parents=True,exist_ok=True)
url="https://www.openstreetmap.org/#map=15/55.391/43.818"
(out/"city.json").write_text(json.dumps({"source":"© OpenStreetMap contributors (ODbL)","source_url":url,"city":"Arzamas","buildings":buildings,"roads":roads,"green":green,"water":water},separators=(",",":"),ensure_ascii=False))
(out/"city-credits.txt").write_text("© OpenStreetMap contributors, ODbL 1.0\nhttps://www.openstreetmap.org/copyright\n"+url+"\nArzamas geometry clipped to 2 km square. Heights/materials are estimated where OSM has no tags.")
print("CITY_DATA Arzamas",len(buildings),len(roads),len(green),len(water),flush=True)
