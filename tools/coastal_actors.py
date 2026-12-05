#!/usr/bin/env python3
"""Convert CC0 GLB character/vehicle models and sampled glTF animations into RenderWare.
All downloads occur at build time; nothing is fetched by the Android game.
"""
import io, json, math, struct, pathlib, urllib.request, numpy as np
from PIL import Image, ImageDraw, ImageFont
import generate_coastal as base
P=struct.pack
chunk,st,ext,zstr=base.chunk,base.st,base.ext,base.zstr
out=base.out
materials={}
def addtex(name,image):
    image=image.convert('RGBA')
    size=256 if max(image.size)>64 else 64
    image=image.resize((size,size),Image.Resampling.LANCZOS)
    materials[name]=image
    return name
def plain(name,rgba):
    return addtex(name,Image.new('RGBA',(4,4),tuple(rgba)))
def get(slug):
    url='https://www.innerscene.com/api/library/'+slug+'/download'
    with urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'GTArus/Coastal CC0 asset builder'}),timeout=120) as f:b=f.read()
    assert b[:4]==b'glTF' and struct.unpack_from('<I',b,8)[0]==len(b)
    return b
class GLB:
    def __init__(self,b,prefix):
        self.prefix=prefix;self.data=None
        i=12
        while i<len(b):
            n,k=struct.unpack_from('<II',b,i);i+=8
            if k==0x4e4f534a:self.j=json.loads(b[i:i+n])
            elif k==0x004e4942:self.data=b[i:i+n]
            i+=n
        self.nodes=self.j['nodes'];self.parents={}
        for i,n in enumerate(self.nodes):
            for c in n.get('children',[]):self.parents[c]=i
        self.cache={};self.tex={};self.lodcache={}
    def acc(self,i):
        if i in self.cache:return self.cache[i]
        a=self.j['accessors'][i];v=self.j['bufferViews'][a['bufferView']]
        d={5120:'i1',5121:'u1',5122:'<i2',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]
        dtype=np.dtype(d);k={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
        assert 'sparse' not in a,'Sparse accessors not supported'
        x=np.ndarray((a['count'],k),dtype=dtype,buffer=self.data,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',k*dtype.itemsize),dtype.itemsize)).copy()
        if a.get('normalized') and dtype.kind in 'ui':
            x=x.astype(np.float32)/np.iinfo(dtype).max;x=np.maximum(x,-1)
        self.cache[i]=x;return x
    def material(self,i):
        if i in self.tex:return self.tex[i]
        p=self.j.get('materials',[])[i].get('pbrMetallicRoughness',{}) if i>=0 else {}
        factor=np.array(p.get('baseColorFactor',[1,1,1,1]),dtype=np.float32)
        name=self.prefix+str(i+1)
        if 'baseColorTexture' in p:
            t=self.j['textures'][p['baseColorTexture']['index']]
            im=self.j['images'][t['source']];v=self.j['bufferViews'][im['bufferView']]
            raw=self.data[v.get('byteOffset',0):v.get('byteOffset',0)+v['byteLength']]
            image=Image.open(io.BytesIO(raw)).convert('RGBA')
            image=Image.fromarray(np.uint8(np.clip(np.asarray(image)*factor,0,255)),'RGBA')
            addtex(name,image)
        else:plain(name,(factor*255).astype(int))
        self.tex[i]=name;return name
    @staticmethod
    def matrix(t,r,s):
        x,y,z,w=r/ max(1e-8,np.linalg.norm(r));m=np.eye(4,dtype=np.float32)
        m[:3,:3]=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]],dtype=np.float32)*s
        m[:3,3]=t;return m
    def matrices(self,anim=None,phase=0):
        local={};trs={}
        for i,n in enumerate(self.nodes):
            trs[i]=[np.array(n.get(k,d),np.float32) for k,d in [('translation',[0,0,0]),('rotation',[0,0,0,1]),('scale',[1,1,1])]]
            if 'matrix' in n:local[i]=np.array(n['matrix'],np.float32).reshape(4,4).T
        if anim is not None:
            duration=max(float(self.acc(x['input'])[-1,0]) for x in anim['samplers'])
            for ch in anim['channels']:
                target=ch['target'];path=target['path']
                if path not in ('translation','rotation','scale'):continue
                samp=anim['samplers'][ch['sampler']];times=self.acc(samp['input'])[:,0];values=self.acc(samp['output']);time=phase*duration
                if samp.get('interpolation')=='CUBICSPLINE':values=values[1::3]
                if len(times)==1 or time<=times[0]:v=values[0]
                elif time>=times[-1]:v=values[-1]
                else:
                    i=int(np.searchsorted(times,time)-1);alpha=(time-times[i])/max(times[i+1]-times[i],1e-8)
                    a,b=values[i],values[i+1]
                    if samp.get('interpolation')=='STEP':alpha=0
                    if path=='rotation' and np.dot(a,b)<0:b=-b
                    v=a+(b-a)*alpha
                trs[target['node']][['translation','rotation','scale'].index(path)]=v
        for i,v in trs.items():
            if i not in local:local[i]=self.matrix(*v)
        world={}
        def evaluate(i):
            if i not in world:world[i]=(evaluate(self.parents[i])@local[i]) if i in self.parents else local[i]
            return world[i]
        for i in local:evaluate(i)
        return world
    def clip(self,words):
        a=self.j.get('animations',[])
        for w in words:
            for c in a:
                if w in c.get('name','').lower():return c
        return None
    def geometry(self,anim=None,phase=0):
        w=self.matrices(anim,phase);res=[]
        scene=self.j['scenes'][self.j.get('scene',0)];active=set()
        def visit(i):
            active.add(i)
            for c in self.nodes[i].get('children',[]):visit(c)
        for i in scene['nodes']:visit(i)
        for i in sorted(active):
            node=self.nodes[i]
            if 'mesh' not in node:continue
            if node.get('name','').lower().startswith(('phone','fp_')):continue
            for pi,pr in enumerate(self.j['meshes'][node['mesh']]['primitives']):
                if pr.get('mode',4)!=4:continue
                a=pr['attributes'];pos=self.acc(a['POSITION']).astype(np.float32)
                norm=self.acc(a['NORMAL']).astype(np.float32) if 'NORMAL' in a else np.tile([0,1,0],(len(pos),1)).astype(np.float32)
                uv=self.acc(a['TEXCOORD_0']).astype(np.float32) if 'TEXCOORD_0' in a else np.zeros((len(pos),2),np.float32)
                faces=self.acc(pr['indices']).reshape(-1,3) if 'indices' in pr else np.arange(len(pos)).reshape(-1,3)
                if 'skin' in node and 'JOINTS_0' in a and 'WEIGHTS_0' in a:
                    skin=self.j['skins'][node['skin']];joints=skin['joints'];ib=self.acc(skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1) if 'inverseBindMatrices' in skin else np.tile(np.eye(4),(len(joints),1,1))
                    mats=np.array([w[j]@ib[k] for k,j in enumerate(joints)],np.float32)
                    ids=self.acc(a['JOINTS_0']).astype(int);weight=self.acc(a['WEIGHTS_0']).astype(np.float32)
                    weight/=np.maximum(weight.sum(axis=1,keepdims=True),1e-8)
                    p4=np.column_stack([pos,np.ones(len(pos),np.float32)])
                    outp=np.zeros_like(pos);outn=np.zeros_like(norm)
                    for k in range(ids.shape[1]):
                        m=mats[ids[:,k]];outp+=np.einsum('nij,nj->ni',m,p4)[:,:3]*weight[:,k,None]
                        outn+=np.einsum('nij,nj->ni',m[:,:3,:3],norm)*weight[:,k,None]
                    pos,norm=outp,outn
                else:
                    m=w[i];pos=pos@m[:3,:3].T+m[:3,3];norm=norm@np.linalg.pinv(m[:3,:3])
                # glTF Y-up -> RenderWare Z-up (preserve handedness).
                pos=pos[:,[0,2,1]]*np.array([1,-1,1]);norm=norm[:,[0,2,1]]*np.array([1,-1,1])
                norm/=np.maximum(np.linalg.norm(norm,axis=1,keepdims=True),1e-8)
                # A stable rest-pose vertex cluster map is reused for every baked animation.
                # This keeps topology and UV seams stable and controls APK and rendering costs.
                if len(pos)>900:
                    key=(i,pi)
                    if key not in self.lodcache:
                        rest=self.acc(a['POSITION']);lo=rest.min(0);span=max(float(np.ptp(rest,axis=0).max()),1e-5)
                        target=max(320,int(len(rest)*(.20 if self.prefix in ('man','woman') else .48)))
                        grid=span/180
                        while True:
                            keys=np.column_stack([np.floor((rest-lo)/grid).astype(np.int32),np.floor(uv*16).astype(np.int32)])
                            _,inv=np.unique(keys,axis=0,return_inverse=True)
                            inv=inv.reshape(-1);count=int(inv.max())+1
                            if count<=target or grid>=span:break
                            grid*=1.28
                        ff=inv[faces]
                        ff=ff[(ff[:,0]!=ff[:,1])&(ff[:,1]!=ff[:,2])&(ff[:,2]!=ff[:,0])]
                        if len(ff):
                            _,keep=np.unique(np.sort(ff,axis=1),axis=0,return_index=True);ff=ff[np.sort(keep)]
                        if len(ff):self.lodcache[key]=(inv,count,ff,np.bincount(inv,minlength=count).astype(np.float32))
                        else:self.lodcache[key]=None
                    lod=self.lodcache[key]
                    if lod is not None:
                        inv,count,faces,counts=lod
                        def avg(v):
                            return np.column_stack([np.bincount(inv,weights=v[:,k],minlength=count)/counts for k in range(v.shape[1])])
                        pos,norm,uv=avg(pos),avg(norm),avg(uv)
                        norm/=np.maximum(np.linalg.norm(norm,axis=1,keepdims=True),1e-8)
                res.append((pos,norm,uv,faces,self.material(pr.get('material',-1))))
        if not res:raise ValueError('no renderable primitives')
        return res
def center_transform(g,height,angle=0):
    p=np.concatenate([x[0] for x in g]);lo=p.min(0);hi=p.max(0)
    return np.array([(lo[0]+hi[0])/2,(lo[1]+hi[1])/2,lo[2]],np.float32),height/max(.001,hi[2]-lo[2]),angle
def transform(g,t):
    c,s,a=t;R=np.array([[math.cos(a),-math.sin(a),0],[math.sin(a),math.cos(a),0],[0,0,1]],np.float32)
    return [(((p-c)*s)@R.T,n@R.T,u,f,m) for p,n,u,f,m in g]
def geom(p,n,u,f,m):
    p=np.asarray(p,dtype='<f4');n=np.asarray(n,dtype='<f4');u=np.asarray(u,dtype='<f4');f=np.asarray(f)
    lo=p.min(0);hi=p.max(0);c=(lo+hi)*.5;r=float(np.linalg.norm(p-c,axis=1).max())
    tri=np.column_stack([f[:,1],f[:,0],np.zeros(len(f),dtype=int),f[:,2]]).astype('<u2')
    data=P('<IIII',0x1007e,len(f),len(p),1)+b'\xff'*4*len(p)+u.tobytes()+tri.tobytes()+P('<4fII',*c,r,1,1)+p.tobytes()+n.tobytes()
    ml=chunk(8,st(P('<Ii',1,-1))+base.mat(m))
    ix=f.astype('<u4').reshape(-1)
    bm=chunk(1294,P('<IIIII',0,1,len(ix),len(ix),0)+ix.tobytes())
    return chunk(15,st(data)+ml+ext(bm))
def dff(name,g):
    # Merge same-material parts; vehicles otherwise have over 100 draw calls.
    groups={}
    for p,n,u,f,m in g:
        group=groups.setdefault(m,[[],[],[],[],0])
        group[0].append(p);group[1].append(n);group[2].append(u);group[3].append(f+group[4]);group[4]+=len(p)
    g=[(np.concatenate(p),np.concatenate(n),np.concatenate(u),np.concatenate(f),m) for m,(p,n,u,f,_) in groups.items()]
    geoms=[]
    for p,n,u,f,m in g:
        # Split indices to guarantee 16 bit geometry indices, without discarding faces.
        for start in range(0,len(f),20000):
            part=f[start:start+20000];ids,inv=np.unique(part,return_inverse=True)
            geoms.append(geom(p[ids],n[ids],u[ids],inv.reshape(-1,3),m))
    frames=chunk(14,st(P('<I12fiI',1,1,0,0,0,1,0,0,0,1,0,0,0,-1,0))+ext(chunk(39056126,zstr(name))))
    return chunk(16,st(P('<III',len(geoms),0,0))+frames+chunk(26,st(P('<I',len(geoms)))+b''.join(geoms))+b''.join(chunk(20,st(P('<IIII',0,i,5,0))+ext()) for i in range(len(geoms)))+ext())
def write(name,g,t): (out/(name+'.dff')).write_bytes(dff(name,transform(g,t)))
for name,slug,h,angle in [('scooter','electric-stand-up-scooter-f45e8d31',1.22,math.pi/2),('sedan','sedan-car-42109739',1.48,0)]:
    g=GLB(get(slug),name);m=g.geometry();write(name,m,center_transform(m,h,angle));print('MODEL_OK',name,flush=True)
for name,slug,h in [('man','locomotion-collection-sam-3d-person-animated-dc23800f',1.78),('woman','locomotion-collection-maya-3d-person-animated-1499b2fd',1.66)]:
    g=GLB(get(slug),name);idle=g.clip(['idle','stand']);walk=g.clip(['walk']);run=g.clip(['run','jog']) or walk
    if walk is None:raise ValueError('Walking animation not found: '+name)
    m=g.geometry(idle or walk,0);t=center_transform(m,h,math.pi)
    write(name+'_idle',m,t)
    for k in range(8):write(name+'_walk'+str(k),g.geometry(walk,k/8),t)
    for k in range(4):write(name+'_run'+str(k),g.geometry(run,k/4),t)
    print('CHARACTER_OK',name,'walk',walk.get('name'),'run',run.get('name'),flush=True)
# Original bottle and fictional-game pickup textures. No real-world brands.
label=Image.new('RGBA',(256,256),(236,224,184,255));d=ImageDraw.Draw(label)
d.rectangle((0,0,255,36),fill=(34,83,60,255));d.rectangle((0,211,255,255),fill=(34,83,60,255))
d.ellipse((64,45,192,185),fill=(37,94,58,255),outline=(195,154,71,255),width=8)
d.text((128,100),'COAST',anchor='mm',fill='white',font=ImageFont.load_default(size=24))
d.text((128,130),'LAGER',anchor='mm',fill='white',font=ImageFont.load_default(size=18))
plain('bottleglass',(78,49,22,255));plain('bottlecap',(189,171,103,255));addtex('beerlabel',label)
plain('paperwhite',(227,223,213,255));plain('filtertan',(180,137,80,255));plain('itempurple',(128,91,173,255))
def lathe(name,rings,materials_for_ring):
    pos=[];norm=[];uv=[];faces_by={}
    steps=32
    for k in range(len(rings)-1):
        z,r=rings[k];Z,R=rings[k+1];m=materials_for_ring[k];faces_by.setdefault(m,[])
        for j in range(steps):
            a=math.tau*j/steps;b=math.tau*(j+1)/steps
            ps=[(r*math.cos(a),r*math.sin(a),z),(r*math.cos(b),r*math.sin(b),z),(R*math.cos(b),R*math.sin(b),Z),(R*math.cos(a),R*math.sin(a),Z)]
            i=len(pos);pos+=ps
            cross=np.cross(np.subtract(ps[1],ps[0]),np.subtract(ps[2],ps[0]));cross=cross/max(np.linalg.norm(cross),1e-8)
            norm += [cross]*4;uv += [(j/steps,1),((j+1)/steps,1),((j+1)/steps,0),(j/steps,0)]
            faces_by[m]+=[(i,i+1,i+2),(i,i+2,i+3)]
    g=[(np.array(pos),np.array(norm),np.array(uv),np.array(f),m) for m,f in faces_by.items()]
    (out/(name+'.dff')).write_bytes(dff(name,g))
lathe('beer',[(0,0),(0,.031),(.016,.033),(.065,.033),(.178,.033),(.195,.033),(.218,.014),(.271,.013),(.274,.016),(.284,.016),(.284,0)],['bottleglass']*3+['beerlabel']+['bottleglass']*3+['bottlecap']*3)
lathe('cigarette',[(0,0),(0,.004),(.025,.004),(.083,.004),(.083,0)],['filtertan','filtertan','paperwhite','paperwhite'])
lathe('fictional_pickup',[(0,0),(0,.02),(.045,.02),(.045,0)],['itempurple']*3)
# Shared dictionary: merge texture chunks with existing map TXD instead of multiple active dictionaries.
p=out/'coastal.txd';old=p.read_bytes()
count,device=struct.unpack_from('<HH',old,24);end=len(old)-12
assert struct.unpack_from('<II',old,end)==(3,0)
chunks=[]
for name,im in materials.items():
    size=im.width;levels=[]
    for k in range(int(math.log2(size))+1):
        raw=im.resize((max(1,size>>k),max(1,size>>k))).tobytes('raw','BGRA');levels.append(P('<I',len(raw))+raw)
    hdr=P('<IBB2x32s32sIIHHBBBB',8,6,0x11,name.encode(),b'',0x8500,1,size,size,32,len(levels),4,0)
    chunks.append(chunk(21,st(hdr+b''.join(levels))+ext()))
p.write_bytes(chunk(22,st(P('<HH',count+len(chunks),device))+old[28:end]+b''.join(chunks)+ext()))
with (out/'credits.txt').open('a') as f:f.write('\nCC0 models from Innerscene: https://www.innerscene.com/library/ (Sam, Maya, sedan, electric stand-up scooter). Original beer label and fictional item models.')
print('ACTOR_RESOURCES_OK',len(materials),flush=True)
