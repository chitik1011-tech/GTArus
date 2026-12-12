"""Original tileable procedural diffuse textures, generated without external dependencies."""
import math, random, struct, zlib, pathlib
out=pathlib.Path("app/src/main/assets/street")
out.mkdir(parents=True,exist_ok=True)
N=512
def png(name,pixels):
    def chunk(t,d):
        return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
    raw=b"".join(b"\0"+pixels[y*N*3:(y+1)*N*3] for y in range(N))
    (out/("city_"+name+".png")).write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",N,N,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(raw,6))+chunk(b"IEND",b""))
def make(name,base,seed):
    r=random.Random(seed)
    grids={n:[r.random() for _ in range(n*n)] for n in (4,16,64)}
    def noise(x,y,n):
        xx=x*n/N;yy=y*n/N;i=int(xx);j=int(yy)
        u=xx-i;v=yy-j;u=u*u*(3-2*u);v=v*v*(3-2*v)
        g=grids[n];a=g[(j%n)*n+i%n];b=g[(j%n)*n+(i+1)%n];c=g[((j+1)%n)*n+i%n];d=g[((j+1)%n)*n+(i+1)%n]
        return (a+(b-a)*u)*(1-v)+(c+(d-c)*u)*v
    pix=bytearray()
    for y in range(N):
        for x in range(N):
            coarse=noise(x,y,4)-.5;medium=noise(x,y,16)-.5;fine=noise(x,y,64)-.5
            grain=r.random()-.5
            val=1+coarse*.20+medium*.24+fine*.22+grain*.14
            tint=(0,0,0)
            if name=="grass":
                val=1+coarse*.38+medium*.36+fine*.27+grain*.24
                tint=(int(13*medium),int(8*fine),int(-10*medium))
                if grain>.46:val*=1.24
            elif name=="asphalt":
                val=1+coarse*.20+medium*.16+fine*.22+grain*.43
                if grain>.47:val*=1.36
                # thin curved, periodically repeating weather cracks
                curve=256+38*math.sin(2*math.pi*y/N)+11*math.sin(6*math.pi*y/N)
                if abs(x-curve)<1.1 and medium<.07:val*=.48
            elif name=="pavement":
                row=y//64;xx=(x+(row%2)*64)%128
                edge=min(xx,128-xx,y%64,64-y%64)
                val*=.73 if edge<2 else 1.05 if edge<4 else 1
                val*=1+.10*math.sin((row*7+(x+(row%2)*64)//128)*2.3)
            elif name=="concrete":
                if x%256<2 or y%256<2:val*=.67
                if fine<-.38:val*=.83
            elif name=="brick":
                row=y//32;xx=(x+(row%2)*32)%64
                if xx<3 or y%32<3:
                    pix.extend([int(118*val),int(113*val),int(105*val)]);continue
                val*=1+.13*math.sin(row*4.4+((x+(row%2)*32)//64)*2.7)
            pix.extend(max(0,min(255,int(c*val+tint[i]))) for i,c in enumerate(base))
    png(name,pix)
for i,(name,base) in enumerate({"asphalt":(91,94,96),"pavement":(153,149,140),"grass":(105,126,69),"concrete":(146,143,134),"brick":(150,101,83)}.items()):
    make(name,base,173+i)
print("CITY_SURFACES_OK")
