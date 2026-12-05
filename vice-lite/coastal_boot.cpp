// Standalone coastal resource test, compiled into libreVC.
// Uses librw RenderWare rendering, no original GTA files or scripts.
#ifdef ANDROID
#include "common.h"
#include "rwcore.h"
#include "rpworld.h"
#include "rpmatfx.h"
#include "RwHelper.h"
#include "platform.h"
#include <SDL.h>
#include <android/log.h>
#include <vector>
#include <map>
#include <string>
#include <cmath>
#include <cstring>
#include <cstdio>
#include <algorithm>
namespace {
struct Pt {float x,y,z;};
struct Segment {float ax,ay,bx,by;};
static std::vector<Segment> walls[400];
static rw::World *world=nullptr;
static rw::Camera *camera=nullptr;
static rw::TexDictionary *dict=nullptr;
static std::map<int,rw::Clump*> tiles;
static rw::Clump *scooter=nullptr;
static float px=-993,py=-940,heading=0,look=0,pitch=0,velocity=0,lift=0,vertical=0,wheelie=0;
static float bx=-993,by=-940,bheading=0;
static bool riding=true,first=true,gas=false,brake=false,jump=false;
static SDL_FingerID stick=-1,view=-1,gasId=-1,brakeId=-1;
static float jx=0,jy=0,viewX=0,viewY=0;
static int frames=0;
static void log(const char *s){__android_log_print(ANDROID_LOG_INFO,"ViceCoastal","%s",s);}
static float clamp(float x,float a,float b){return std::max(a,std::min(b,x));}
static bool asset(const char* name,std::vector<unsigned char>& b){
 SDL_RWops *f=SDL_RWFromFile(name,"rb");
 if(!f){__android_log_print(ANDROID_LOG_ERROR,"ViceCoastal","Asset %s: %s",name,SDL_GetError());return false;}
 Sint64 size=SDL_RWsize(f);
 if(size<=0||size>32*1024*1024){SDL_RWclose(f);return false;}
 b.resize((size_t)size);bool ok=SDL_RWread(f,b.data(),1,b.size())==b.size();SDL_RWclose(f);return ok;
}
static uint32_t u32(const unsigned char *p){uint32_t x;memcpy(&x,p,4);return x;}
static float f32(const unsigned char *p){float x;memcpy(&x,p,4);return x;}
static bool collision(){
 std::vector<unsigned char>b;if(!asset("coastal/coastal.col",b))return false;
 size_t pos=0;int loaded=0;
 while(pos+32<=b.size()){
  const unsigned char*p=b.data()+pos;if(memcmp(p,"COLL",4))return false;
  size_t end=pos+8+u32(p+4);if(end>b.size()||end<pos+92)return false;
  char name[25]={};memcpy(name,p+8,24);int ix,iy;
  if(sscanf(name,"gtc_%d_%d",&ix,&iy)!=2||ix<0||ix>=20||iy<0||iy>=20)return false;
  p+=32;unsigned spheres=u32(p+40),lines=u32(p+44),boxes=u32(p+48);
  if(spheres||lines||boxes)return false;unsigned nv=u32(p+52);p+=56;
  if(nv>32767||p+12ull*nv+4>b.data()+end)return false;
  std::vector<Pt>v(nv);
  for(unsigned i=0;i<nv;i++,p+=12)v[i]={f32(p)+ix*100-1000,f32(p+4)+iy*100-1000,f32(p+8)};
  unsigned nf=u32(p);p+=4;
  if(nf>32767||p+16ull*nf>b.data()+end)return false;
  for(unsigned i=0;i<nf;i++,p+=16){
   unsigned a=u32(p),c=u32(p+4),d=u32(p+8);if(a>=nv||c>=nv||d>=nv)return false;
   Pt t[3]={v[a],v[c],v[d]};
   float lo=std::min(t[0].z,std::min(t[1].z,t[2].z)),hi=std::max(t[0].z,std::max(t[1].z,t[2].z));
   if(hi-lo<.5f||lo>1.f)continue;
   float best=0;Segment seg{};
   for(int k=0;k<3;k++){Pt A=t[k],B=t[(k+1)%3];float dx=A.x-B.x,dy=A.y-B.y,dist=dx*dx+dy*dy;if(dist>best){best=dist;seg={A.x,A.y,B.x,B.y};}}
   if(best>.01f)walls[iy*20+ix].push_back(seg);
  }
  pos=end;loaded++;
 }
 return pos==b.size()&&loaded==400;
}
static int cell(float x){return (int)floor((x+1000)/100);}
static bool blocked(float x,float y,float r){
 if(x<-998||x>943||y<-998||y>998)return true;
 int ix=cell(x),iy=cell(y);
 for(int j=std::max(0,iy-1);j<=std::min(19,iy+1);j++)for(int i=std::max(0,ix-1);i<=std::min(19,ix+1);i++){
  for(const Segment&s:walls[j*20+i]){
   float dx=s.bx-s.ax,dy=s.by-s.ay,l=dx*dx+dy*dy;
   float t=clamp(((x-s.ax)*dx+(y-s.ay)*dy)/l,0,1),ax=x-s.ax-t*dx,ay=y-s.ay-t*dy;
   if(ax*ax+ay*ay<r*r)return true;
  }
 }
 return false;
}
static rw::Clump* model(const char *name){
 std::vector<unsigned char>b;if(!asset(name,b))return nullptr;
 RwMemory mem;mem.start=b.data();mem.length=(RwUInt32)b.size();
 RwStream *s=RwStreamOpen(rwSTREAMMEMORY,rwSTREAMREAD,&mem);if(!s)return nullptr;
 rw::Clump*c=nullptr;if(RwStreamFindChunk(s,rwID_CLUMP,nullptr,nullptr))c=RpClumpStreamRead(s);
 RwStreamClose(s,nullptr);return c;
}
static bool textures(){
 std::vector<unsigned char>b;if(!asset("coastal/coastal.txd",b))return false;
 RwMemory mem;mem.start=b.data();mem.length=(RwUInt32)b.size();
 RwStream*s=RwStreamOpen(rwSTREAMMEMORY,rwSTREAMREAD,&mem);if(!s)return false;
 if(RwStreamFindChunk(s,rwID_TEXDICTIONARY,nullptr,nullptr))dict=rw::TexDictionary::streamRead(s);
 RwStreamClose(s,nullptr);
 if(!dict)return false;
 rw::TexDictionary::setCurrent(dict);return dict->count()>=10;
}
static void place(rw::Clump*c,float x,float y,float z,float yaw,float tilt=0){
 if(!c)return;
 rw::Frame*f=c->getFrame();
 f->matrix.setIdentity();
 rw::V3d X={1,0,0},Z={0,0,1};
 if(tilt!=0)f->matrix.rotate(&X,tilt,rw::COMBINEPOSTCONCAT);
 f->matrix.rotate(&Z,-yaw*57.2957795f,rw::COMBINEPOSTCONCAT);
 f->matrix.pos={x,y,z};f->matrix.update();f->updateObjects();
}
static bool loadTile(int ix,int iy){
 int key=iy*20+ix;if(tiles.count(key))return true;
 char p[80];snprintf(p,sizeof(p),"coastal/gtc_%02d_%02d.dff",ix,iy);
 rw::Clump*c=model(p);if(!c)return false;
 place(c,ix*100-1000,iy*100-1000,10,0);world->addClump(c);tiles[key]=c;return true;
}
static void stream(int budget){
 int ix=cell(px),iy=cell(py);
 for(auto i=tiles.begin();i!=tiles.end();){
  int x=i->first%20,y=i->first/20;
  if(abs(x-ix)>3||abs(y-iy)>3){world->removeClump(i->second);i->second->destroy();i=tiles.erase(i);}else ++i;
 }
 for(int r=0;r<=2&&budget>0;r++)for(int y=std::max(0,iy-r);y<=std::min(19,iy+r)&&budget>0;y++)for(int x=std::max(0,ix-r);x<=std::min(19,ix+r)&&budget>0;x++){
  if(tiles.count(y*20+x))continue;if(loadTile(x,y))budget--;else return;
 }
}
static void press(SDL_FingerID id,float x,float y){
 if(x<.31f&&y>.48f){stick=id;jx=clamp((x-.13f)/.10f,-1,1);jy=clamp((y-.76f)/.18f,-1,1);}
 else if(x>.86f&&y>.70f){gas=true;gasId=id;}
 else if(x>.70f&&x<=.86f&&y>.70f){brake=true;brakeId=id;}
 else if(x>.86f&&y>.45f&&y<=.70f)jump=true;
 else if(x>.86f&&y>.23f&&y<=.45f){
  if(riding){bx=px;by=py;bheading=heading;riding=false;velocity=0;wheelie=0;lift=0;}
  else if((px-bx)*(px-bx)+(py-by)*(py-by)<9){px=bx;py=by;heading=bheading;riding=true;}
 }
 else if(x>.86f&&y<=.23f)first=!first;
 else{view=id;viewX=x;viewY=y;}
}
static void move(SDL_FingerID id,float x,float y){
 if(id==stick){jx=clamp((x-.13f)/.10f,-1,1);jy=clamp((y-.76f)/.18f,-1,1);}
 if(id==view){look=clamp(look+(x-viewX)*3,-1.7f,1.7f);pitch=clamp(pitch-(y-viewY)*2,-.7f,.45f);viewX=x;viewY=y;}
}
static void release(SDL_FingerID id){if(id==stick){stick=-1;jx=jy=0;}if(id==view)view=-1;if(id==gasId){gasId=-1;gas=false;}if(id==brakeId){brakeId=-1;brake=false;}}
static void step(float dt){
 float turn=jx;
 if(riding){
  velocity=clamp(velocity+((gas?5.5f:0.f)-(brake?10.f:0.f)-.5f-velocity*.075f)*dt,0,13.5f);
  heading+=turn*(.7f+1.5f/(1+velocity*.2f))*dt*(velocity>.3f?1:0);
  float want=jy>.22f&&velocity>1.4f?clamp((jy-.22f)*48,0,38):0;
  wheelie+=(want-wheelie)*std::min(1.f,dt*4.4f);
  if(jump&&lift<.01f&&velocity>1)vertical=3.1f;
  vertical-=9.81f*dt;lift+=vertical*dt;if(lift<0){lift=0;vertical=0;}
  float nx=px+sinf(heading)*velocity*dt,ny=py+cosf(heading)*velocity*dt;
  if(!blocked(nx,ny,.38f)){px=nx;py=ny;}
  else{if(velocity>6.2f){riding=false;bx=px;by=py;bheading=heading;}velocity=0;wheelie=0;lift=0;}
  if(riding){bx=px;by=py;bheading=heading;}
 }else{
  heading+=turn*2.7f*dt;
  float speed=-jy*3.2f;
  if(gas)speed=5.f;
  float nx=px+sinf(heading)*speed*dt,ny=py+cosf(heading)*speed*dt;
  if(!blocked(nx,ny,.30f)){px=nx;py=ny;}
 }
 jump=false;
 place(scooter,bx,by,10.f+(riding?lift+sinf(wheelie*.01745329f)*.49f:0),bheading,riding?wheelie:0);
 float yaw=heading+look,cp=cosf(pitch),sp=sinf(pitch);
 rw::V3d dir={sinf(yaw)*cp,cosf(yaw)*cp,sp};
 rw::V3d up={0,0,1};
 rw::Frame*f=camera->getFrame();f->matrix.setIdentity();f->matrix.at=dir;f->matrix.right={-cosf(yaw),sinf(yaw),0};f->matrix.up={-sinf(yaw)*sp,-cosf(yaw)*sp,cp};
 float retreat=first?(riding?.12f+wheelie/38.f*.53f:0):3.8f;
 f->matrix.pos={px-sinf(yaw)*retreat,py-cosf(yaw)*retreat,10.f+lift+(first?(riding?1.55f:1.62f):2.7f)};
 f->matrix.update();f->updateObjects();
}
}
int ViceCoastalMain(){
 SDL_SetHint(SDL_HINT_TOUCH_MOUSE_EVENTS,"0");SDL_SetHint(SDL_HINT_ORIENTATIONS,"LandscapeLeft LandscapeRight");
 if(SDL_Init(SDL_INIT_VIDEO|SDL_INIT_EVENTS)!=0){log(SDL_GetError());return 2;}
 SDL_DisplayMode dm{};SDL_GetCurrentDisplayMode(0,&dm);
 int w=std::max(dm.w,dm.h),h=std::min(dm.w,dm.h);if(w<640||h<300){w=1280;h=720;}
 SDL_Window *window=nullptr;
 rw::EngineOpenParams params{};params.width=w;params.height=h;params.windowtitle="GTArus Coastal";params.window=&window;
 if(!RwEngineInit(nullptr,0,0)||!RpWorldPluginAttach()||!RpMatFXPluginAttach()){log("RW plugin init failed");return 3;}
 RwEngineOpenParams op{};op.displayID=&params;
 if(!RwEngineOpen(&op)||!RwEngineStart()){log("RW engine start failed");return 4;}
 camera=CameraCreate(w,h,true);world=rw::World::create();
 if(!camera||!world||!textures()||!collision()){log("COASTAL_RESOURCE_ERROR");return 5;}
 world->addCamera(camera);camera->setNearPlane(.07f);camera->setFarPlane(320);camera->setFOV(72.f,(float)w/h);
 rw::Light*amb=rw::Light::create(rw::Light::AMBIENT);amb->setColor(.72f,.73f,.78f);world->addLight(amb);
 rw::Light*sun=rw::Light::create(rw::Light::DIRECTIONAL);sun->setColor(.64f,.60f,.53f);rw::Frame*sf=rw::Frame::create();rw::V3d axis={1,0,0};sf->rotate(&axis,38);sun->setFrame(sf);world->addLight(sun);
 scooter=model("coastal/scooter.dff");if(!scooter){log("COASTAL_SCOOTER_ERROR");return 6;}world->addClump(scooter);
 stream(9);if(tiles.empty()){log("COASTAL_MAP_ERROR");return 7;}
 log("COASTAL_WORLD_OK");
 bool running=true;Uint64 last=SDL_GetPerformanceCounter();double freq=(double)SDL_GetPerformanceFrequency();
 while(running){
  SDL_Event e;while(SDL_PollEvent(&e)){
   if(e.type==SDL_QUIT)running=false;
   else if(e.type==SDL_FINGERDOWN)press(e.tfinger.fingerId,e.tfinger.x,e.tfinger.y);
   else if(e.type==SDL_FINGERMOTION)move(e.tfinger.fingerId,e.tfinger.x,e.tfinger.y);
   else if(e.type==SDL_FINGERUP)release(e.tfinger.fingerId);
   else if(e.type==SDL_APP_WILLENTERBACKGROUND){gas=brake=false;jx=jy=0;stick=view=gasId=brakeId=-1;}
  }
  Uint64 now=SDL_GetPerformanceCounter();float dt=clamp((now-last)/freq,.001f,.05f);last=now;
  step(dt);stream(1);
  rw::RGBA sky={155,195,222,255};camera->clear(&sky,rw::Camera::CLEARIMAGE|rw::Camera::CLEARZ);
  camera->beginUpdate();
  rw::SetRenderState(rw::ZTESTENABLE,1);rw::SetRenderState(rw::ZWRITEENABLE,1);
  world->render();camera->endUpdate();camera->showRaster(rw::Raster::FLIPWAITVSYNCH);
  if(++frames==30)log("COASTAL_FIRST_30_FRAMES_OK");
 }
 return 0;
}
#endif
