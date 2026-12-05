#!/usr/bin/env python3
"""Generate original RenderWare 3.4 coastal assets. No original VC files."""
import pathlib,struct,math,random,json,urllib.request,io,zipfile
from collections import defaultdict
from PIL import Image,ImageEnhance
P=struct.pack
V=0x1003ffff
NAMES=['asphalt','pavement','grass','sand','plaster','brick','glass','roof','white','dark','water','facade','stone','trim','palm']
def chunk(t,b=b''):return P('<III',t,len(b),V)+b
def st(b):return chunk(1,b)
def ext(b=b''):return chunk(3,b)
def zstr(s):
 b=s.encode()+b'\0';return b+b'\0'*(-len(b)%4)
def mat(n):
 return chunk(7,st(P('<I4BIIfff',0,255,255,255,255,0,1,1.,0.,1.))+chunk(6,st(P('<BBH',6,0x11,0))+chunk(2,zstr(n))+chunk(2,zstr(''))+ext())+ext())
def bounds(v):
 lo=tuple(min(p[i] for p in v) for i in range(3));hi=tuple(max(p[i] for p in v) for i in range(3));c=tuple((a+b)/2 for a,b in zip(lo,hi));return lo,hi,c,max(math.dist(c,p) for p in v)
class Mesh:
 def __init__(self):self.v=[];self.n=[];self.uv=[];self.f=[];self.col=[]
 def quad(self,a,b,c,d,mat,u=1,v=1,solid=False):
  x=[b[i]-a[i] for i in range(3)];y=[c[i]-a[i] for i in range(3)];n=(x[1]*y[2]-x[2]*y[1],x[2]*y[0]-x[0]*y[2],x[0]*y[1]-x[1]*y[0]);l=math.sqrt(sum(t*t for t in n))
  if l<1e-8:return
  i=len(self.v);self.v.extend([a,b,c,d]);self.n.extend([tuple(t/l for t in n)]*4);self.uv.extend([(0,v),(u,v),(u,0),(0,0)]);m=NAMES.index(mat);self.f.extend([(i,i+1,i+2,m),(i,i+2,i+3,m)])
  if solid:self.col.extend([(a,b,c),(a,c,d)])
 def ground(self,x,y,w,h,z,mat,repeat=4,solid=False):self.quad((x,y,z),(x+w,y,z),(x+w,y+h,z),(x,y+h,z),mat,w/repeat,h/repeat,solid)
 def box(self,x,y,w,d,z,h,mat,top=None,solid=False,repeat=3):
  a,b,c,e=(x,y,z),(x+w,y,z),(x+w,y+d,z),(x,y+d,z);A,B,C,E=[(p[0],p[1],z+h) for p in (a,b,c,e)]
  for p,q,r,s,L in [(a,b,B,A,w),(b,c,C,B,d),(c,e,E,C,w),(e,a,A,E,d)]:self.quad(p,q,r,s,mat,max(1,L/repeat),max(1,h/repeat),solid)
  self.quad(A,B,C,E,top or mat,max(1,w/repeat),max(1,d/repeat),solid)
 def wheel(self,y,r=.13):
  for i in range(20):
   a=i*math.tau/20;b=(i+1)*math.tau/20
   self.quad((-.045,y+r*math.cos(a),r+r*math.sin(a)),(.045,y+r*math.cos(a),r+r*math.sin(a)),(.045,y+r*math.cos(b),r+r*math.sin(b)),(-.045,y+r*math.cos(b),r+r*math.sin(b)),'dark')
  for x in (-.046,.046):
   for i in range(20):
    a=i*math.tau/20;b=(i+1)*math.tau/20
    self.quad((x,y,r),(x,y+r*math.cos(a),r+r*math.sin(a)),(x,y+r*math.cos(b),r+r*math.sin(b)),(x,y,r),'trim')
 def dff(self,name):
  assert len(self.v)<65536
  _,_,c,r=bounds(self.v);used=sorted({f[3] for f in self.f});mp={m:i for i,m in enumerate(used)}
  data=P('<IIII',0x1007e,len(self.f),len(self.v),1)+b'\xff'*4*len(self.v)+b''.join(P('<ff',*uv) for uv in self.uv)+b''.join(P('<4H',b,a,mp[m],c) for a,b,c,m in self.f)
  data+=P('<4fII',*c,r,1,1)+b''.join(P('<3f',*p) for p in self.v+self.n)
  mats=chunk(8,st(P('<I',len(used))+P('<i',-1)*len(used))+b''.join(mat(NAMES[m]) for m in used))
  groups=defaultdict(list)
  for a,b,c,m in self.f:groups[mp[m]].extend((a,b,c))
  bins=P('<III',0,len(groups),len(self.f)*3)+b''.join(P('<II',len(ix),m)+P('<'+'I'*len(ix),*ix) for m,ix in groups.items())
  geom=chunk(15,st(data)+mats+ext(chunk(1294,bins)))
  frames=chunk(14,st(P('<I12fiI',1,1,0,0,0,1,0,0,0,1,0,0,0,-1,0))+ext(chunk(39056126,zstr(name))))
  return chunk(16,st(P('<III',1,0,0))+frames+chunk(26,st(P('<I',1))+geom)+chunk(20,st(P('<IIII',0,0,5,0))+ext())+ext())
 def collision(self,name):
  v=[];idx={};faces=[]
  for t in self.col:
   ids=[]
   for p in t:
    p=tuple(round(x,4) for x in p)
    if p not in idx:idx[p]=len(v);v.append(p)
    ids.append(idx[p])
   faces.append(ids)
  lo,hi,c,r=bounds(v or self.v)
  b=P('<10f',r,*c,*lo,*hi)+P('<IIII',0,0,0,len(v))+b''.join(P('<3f',*p) for p in v)+P('<I',len(faces))+b''.join(P('<IIIBBBB',*f,0,0,0,0) for f in faces)
  return P('<4sI24s',b'COLL',len(b)+24,name.encode())+b
def fetch(url):
 with urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'GTArus coastal map'}),timeout=45) as f:return f.read()
def textures():
 rng=random.Random(813)
 slugs={'asphalt':'asphalt_01','pavement':'concrete_pavement_02','grass':'grass_path_3','plaster':'grey_plaster_03','brick':'brick_wall_02','roof':'roof_tiles_14','trim':'concrete_wall_003'}
 ambient={'facade':'Facade010','stone':'Facade006','glass':'Facade020C'}
 colors={'sand':(213,190,143),'white':(230,225,209),'dark':(39,53,60),'water':(53,128,154),'palm':(76,110,52),'glass':(89,125,151),'brick':(145,91,67),'asphalt':(70,74,78),'grass':(85,123,71)}
 result=[]
 for n in NAMES:
  try:
   if n in slugs:
    slug=slugs[n];b=fetch('https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/'+slug+'/'+slug+'_diff_1k.jpg')
   elif n in ambient:
    with zipfile.ZipFile(io.BytesIO(fetch('https://ambientcg.com/get?file='+ambient[n]+'_1K-JPG.zip'))) as z:b=z.read(next(x for x in z.namelist() if x.lower().endswith('_color.jpg')))
   else:raise ValueError()
   im=Image.open(io.BytesIO(b)).convert('RGB').resize((256,256))
  except Exception:
   rgb=colors.get(n,(180,180,180));im=Image.new('RGB',(256,256));im.putdata([tuple(max(0,min(255,c+rng.randint(-8,8))) for c in rgb) for _ in range(256*256)])
  levels=[]
  for i in range(9):
   raw=im.resize((max(1,256>>i),max(1,256>>i))).convert('RGBA').tobytes('raw','BGRA');levels.append(P('<I',len(raw))+raw)
  hdr=P('<IBB2x32s32sIIHHBBBB',8,6,0x11,n.encode(),b'',0x8500,0,256,256,32,9,4,0)
  result.append(chunk(21,st(hdr+b''.join(levels))+ext()))
 return chunk(22,st(P('<HH',len(result),1))+b''.join(result)+ext())
def palm(m,x,y,h):
 m.box(x-.18,y-.18,.36,.36,.05,h,'trim')
 for k in range(7):
  a=k*math.tau/7;dx,dy=math.cos(a),math.sin(a);p=(-dy*.52,dx*.52);z=h+.05
  q=[(x,y,z),(x+dx*2.7+p[0],y+dy*2.7+p[1],z+.28),(x+dx*3.1,y+dy*3.1,z-1.1),(x+dx*2.7-p[0],y+dy*2.7-p[1],z+.28)]
  m.quad(*q,'palm');m.quad(*reversed(q),'palm')
def building(m,x,y,w,d,h,k):
 m.box(x,y,w,d,0,h,['plaster','brick','stone'][k%3],'roof',True,6)
 m.box(x-.2,y-.2,w+.4,d+.4,h-.2,.5,'white','roof')
 for j in range(max(1,int(h/3.2))):
  z=j*3.2+1
  if z+1.5>h:break
  for a in range(max(1,int(w/3.8))):
   xx=x+(a+.5)*w/max(1,int(w/3.8));m.box(xx-1,y-.075,2,.07,z,1.5,'glass')
  for a in range(max(1,int(d/4.5))):
   yy=y+(a+.5)*d/max(1,int(d/4.5));m.box(x+w+.02,yy-1,.05,2,z,1.5,'glass')
 if k%3==0:m.box(x+w*.12,y-.8,w*.76,.85,3,.22,'trim','white')
def tile(ix,iy):
 r=random.Random(19091+ix*2123+iy*7919);m=Mesh();beach=ix>=18;park=(ix,iy) in {(5,4),(12,9),(16,14),(6,15),(9,2)}
 m.ground(0,0,100,100,0,'sand' if beach else 'grass' if park else 'pavement',5,True)
 if beach:
  if ix==18:
   m.ground(0,0,10,100,.045,'pavement',3)
   for k in (12,36,60,84):palm(m,14,k,r.uniform(5.5,8));palm(m,44,k+6,r.uniform(5,7.5))
  else:m.ground(45,0,55,100,.015,'water',12)
  return m
 m.ground(0,0,14,100,.025,'asphalt',6);m.ground(14,0,86,14,.026,'asphalt',6);m.ground(14,14,3,86,.12,'pavement');m.ground(17,14,83,3,.12,'pavement')
 for p in range(20,96,10):m.ground(6.91,p,.18,4,.037,'white');m.ground(p,6.91,4,.18,.038,'white')
 for p in range(1,14,2):m.ground(p,14.4,.8,2.4,.04,'white')
 for p in (24,56,86):
  palm(m,16,p,r.uniform(5.2,7.3));m.box(16.6,p+.7,.15,.15,0,5.2,'dark');m.box(16.6,p+.7,.72,.25,5.2,.12,'white')
 if park:
  m.ground(22,22,72,72,.025,'grass');m.ground(54,22,4,72,.06,'pavement');m.ground(22,54,72,4,.06,'pavement')
  for _ in range(10):palm(m,r.uniform(24,92),r.uniform(24,92),r.uniform(4.5,7))
 elif ix>=15:
  building(m,25,24,55,32,r.choice([9,12,16,19]),0);building(m,24,69,28,21,9,1);building(m,65,68,24,23,9,2)
 elif 7<=ix<=12 and 6<=iy<=13 and r.random()<.57:
  building(m,26,26,41,46,r.choice([20,28,36,44,55]),r.randrange(3));building(m,75,27,17,28,9,1)
 else:
  for a in range(2):
   for b in range(2):
    if r.random()<.13:continue
    building(m,23+a*37+r.uniform(0,3),23+b*37+r.uniform(0,3),r.uniform(23,31),r.uniform(22,32),r.choice([5.8,8.9,12,15.2,18.3]),r.randrange(3))
 return m
out=pathlib.Path('revc-upstream/android/launcher/app/src/main/assets/coastal');out.mkdir(parents=True,exist_ok=True)
entries=[];ide=['objs'];ipl=['inst'];total=0
with (out/'coastal.col').open('wb') as col:
 for iy in range(20):
  for ix in range(20):
   name=f'gtc_{ix:02d}_{iy:02d}';id=4000+iy*20+ix;m=tile(ix,iy)
   entries.append((name+'.dff',m.dff(name)));col.write(m.collision(name));ide.append(f'{id}, {name}, coastal, 1, 260.0, 0');ipl.append(f'{id}, {name}, 0, {ix*100-1000}, {iy*100-1000}, 10, 1, 1, 1, 0, 0, 1, 1');total+=len(m.f)
s=Mesh();s.box(-.11,-.47,.22,.85,.14,.08,'trim');s.box(-.08,.32,.16,.15,.15,.95,'dark');s.box(-.29,.34,.58,.09,1.08,.09,'dark');s.box(-.07,-.52,.14,.21,.23,.05,'white');s.wheel(-.49);s.wheel(.48)
entries.append(('scooter.dff',s.dff('scooter')))
entries.append(('coastal.txd',textures()))
with (out/'coastal.img').open('wb') as f,(out/'coastal.dir').open('wb') as d:
 for n,b in entries:
  k=(len(b)+2047)//2048;d.write(P('<II24s',f.tell()//2048,k,n.encode()));f.write(b);f.write(b'\0'*(k*2048-len(b)))
(out/'coastal.ide').write_text('\n'.join(ide+['end','']))
(out/'coastal.ipl').write_text('\n'.join(ipl+['end','']))
(out/'credits.txt').write_text('Original generated geometry; CC0 Poly Haven and ambientCG surfaces. No Rockstar game data.')
print('COASTAL_ASSETS',len(entries),total)
