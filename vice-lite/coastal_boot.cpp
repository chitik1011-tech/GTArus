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
static float elapsed=0, drinkTime=0, smokeTime=0, itemTime=0, drunk=0, altered=0, hitTime=0, playerSpeed=0;
static int points=0;
static bool hit=false;
static rw::Clump *man[13]={}, *woman[13]={}, *car=nullptr,*beer=nullptr,*cigarette=nullptr,*item=nullptr;
struct Walker{float x,y,yaw,phase,speed,fall;int tile,edge;bool female,old;};
struct Traffic{float x,y,yaw,speed;int tile,edge;};
static std::vector<Walker> walkers;
static std::vector<Traffic> traffic;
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
static float dist2(float x,float y,float a,float b){float dx=x-a,dy=y-b;return dx*dx+dy*dy;}
static rw::Clump* actorModel(const char* name){
 char path[96];snprintf(path,sizeof(path),"coastal/%s.dff",name);auto*c=model(path);if(c)world->addClump(c);return c;
}
static bool initActors(){
 char n[80];
 for(int sex=0;sex<2;sex++){
  auto **a=sex?woman:man;const char*prefix=sex?"woman":"man";
  snprintf(n,sizeof(n),"%s_idle",prefix);if(!(a[0]=actorModel(n)))return false;
  for(int k=0;k<8;k++){snprintf(n,sizeof(n),"%s_walk%d",prefix,k);if(!(a[1+k]=actorModel(n)))return false;}
  for(int k=0;k<4;k++){snprintf(n,sizeof(n),"%s_run%d",prefix,k);if(!(a[9+k]=actorModel(n)))return false;}
 }
 car=actorModel("sedan");beer=actorModel("beer");cigarette=actorModel("cigarette");item=actorModel("fictional_pickup");
 return car&&beer&&cigarette&&item;
}
static uint32_t rngState=0xb99813;
static uint32_t randu(){rngState^=rngState<<13;rngState^=rngState>>17;rngState^=rngState<<5;return rngState;}
static float rnd(){return (randu()%10000)/10000.f;}
static void sidewalk(int tile,int edge,float &x,float &y,bool vehicle){
 float ox=tile%20*100-1000,oy=tile/20*100-1000;
 float a=vehicle?10.3f:18.8f,b=vehicle?103.7f:96.5f;
 switch(edge&3){
 case 0:x=ox+a;y=oy+a;break;case 1:x=ox+a;y=oy+b;break;case 2:x=ox+b;y=oy+b;break;default:x=ox+b;y=oy+a;break;
 }
}
static bool pickTile(int&tile){
 for(int i=0;i<24;i++){
  int x=cell(px)+(int)(randu()%5)-2,y=cell(py)+(int)(randu()%5)-2;
  if(x>=0&&x<17&&y>=0&&y<19){tile=y*20+x;return true;}
 }return false;
}
static void populate(float dt){
 walkers.erase(std::remove_if(walkers.begin(),walkers.end(),[](const Walker&w){return dist2(w.x,w.y,px,py)>210.f*210.f;}),walkers.end());
 traffic.erase(std::remove_if(traffic.begin(),traffic.end(),[](const Traffic&t){return dist2(t.x,t.y,px,py)>230.f*230.f;}),traffic.end());
 if(walkers.size()<32){
  Walker w{};if(pickTile(w.tile)){
   w.edge=randu()%4;float a,b;sidewalk(w.tile,w.edge,w.x,w.y,false);sidewalk(w.tile,w.edge+1,a,b,false);
   float t=rnd();w.x+=(a-w.x)*t;w.y+=(b-w.y)*t;w.phase=rnd()*6;w.female=randu()%2;w.old=randu()%5==0;w.speed=w.old?.75f:1.1f+rnd()*.55f;
   if(!blocked(w.x,w.y,.32f)&&dist2(w.x,w.y,px,py)>18*18&&dist2(w.x,w.y,px,py)<170*170)walkers.push_back(w);
  }
 }
 if(traffic.size()<13){
  Traffic t{};if(pickTile(t.tile)){
   t.edge=randu()%4;float a,b;sidewalk(t.tile,t.edge,t.x,t.y,true);sidewalk(t.tile,t.edge+1,a,b,true);
   float s=rnd();t.x+=(a-t.x)*s;t.y+=(b-t.y)*s;t.speed=6.5f+rnd()*3;
   if(dist2(t.x,t.y,px,py)>25*25&&dist2(t.x,t.y,px,py)<180*180)traffic.push_back(t);
  }
 }
 for(auto&w:walkers){
  if(w.fall>0){w.fall-=dt;continue;}
  float tx,ty;sidewalk(w.tile,w.edge+1,tx,ty,false);float dx=tx-w.x,dy=ty-w.y,d=sqrtf(dx*dx+dy*dy);
  if(d<.7f){w.edge=(w.edge+1)%4;continue;}
  float step=std::min(d,w.speed*dt);float nx=w.x+dx/d*step,ny=w.y+dy/d*step;
  bool clear=!blocked(nx,ny,.25f);
  for(auto&other:walkers)if(&other!=&w&&dist2(nx,ny,other.x,other.y)<.45f*.45f&&dist2(nx,ny,other.x,other.y)<dist2(w.x,w.y,other.x,other.y))clear=false;
  if(clear){w.x=nx;w.y=ny;w.yaw=atan2f(dx,dy);w.phase+=dt*(w.old?4.6f:7.6f);}
  else if(blocked(nx,ny,.25f))w.edge=(w.edge+1)%4;
  if(dist2(w.x,w.y,px,py)<.85f*.85f&&riding&&velocity>2.f){w.fall=3.f;velocity*=.55f;points+=5;}
  if(hit&&dist2(w.x,w.y,px,py)<1.9f*1.9f&&(w.x-px)*sinf(heading)+(w.y-py)*cosf(heading)>0){w.fall=3.5f;points+=5;hit=false;}
 }
 for(auto&t:traffic){
  float tx,ty;sidewalk(t.tile,t.edge+1,tx,ty,true);float dx=tx-t.x,dy=ty-t.y,d=sqrtf(dx*dx+dy*dy);
  if(d<.9f){t.edge=(t.edge+1)%4;continue;}
  float desired=atan2f(dx,dy),delta=atan2f(sinf(desired-t.yaw),cosf(desired-t.yaw));
  t.yaw+=clamp(delta,-2.5f*dt,2.5f*dt);
  float speed=t.speed;
  for(auto&other:traffic)if(&other!=&t&&dist2(t.x,t.y,other.x,other.y)<6.f*6.f&&(other.x-t.x)*sinf(t.yaw)+(other.y-t.y)*cosf(t.yaw)>0)speed=0;
  if(dist2(t.x,t.y,px,py)<4.f*4.f&&(px-t.x)*sinf(t.yaw)+(py-t.y)*cosf(t.yaw)>0)speed=0;
  float step=std::min(d,speed*dt);t.x+=dx/d*step;t.y+=dy/d*step;
  if(riding&&dist2(t.x,t.y,px,py)<1.7f*1.7f&&velocity>2.f){if(velocity>5.f)riding=false;velocity=0;lift=0;}
 }
 hit=false;
}
static void drawActor(rw::Clump*c,float x,float y,float z,float yaw,float tilt=0){
 if(!c)return;place(c,x,y,z,yaw,tilt);rw::Frame::syncDirty();c->render();
}
static void renderActors(){
 for(auto&w:walkers){
  if(dist2(w.x,w.y,px,py)>120*120)continue;
  auto **a=w.female?woman:man;int frame=w.fall>0?0:1+((int)w.phase%8);
  drawActor(a[frame],w.x,w.y,10.12f,w.yaw,w.fall>0?88.f:(w.old?8.f:0.f));
 }
 for(auto&t:traffic)if(dist2(t.x,t.y,px,py)<180*180)drawActor(car,t.x,t.y,10.04f,t.yaw);
 if(!first){int frame=riding?0:playerSpeed>3.5f?9+((int)(elapsed*10)%4):playerSpeed>.1f?1+((int)(elapsed*8)%8):0;
  drawActor(man[frame],px,py,10.0f+lift+(riding?.19f:0),heading,riding?wheelie*.33f:hitTime>0?-12.f:0);
 }
 float yaw=heading+look;float fx=sinf(yaw),fy=cosf(yaw),rx=cosf(yaw),ry=-sinf(yaw);
 if(first){
  const rw::V3d &c=camera->getFrame()->matrix.pos;
  if(drinkTime>0){float a=sinf(clamp(drinkTime/2.5f,0,1)*3.14159265f);drawActor(beer,c.x+fx*.45f+rx*.23f,c.y+fy*.45f+ry*.23f,c.z-.48f+a*.23f,yaw,30.f+a*70.f);}
  else if(itemTime>0){drawActor(item,c.x+fx*.5f+rx*.2f,c.y+fy*.5f+ry*.2f,c.z-.38f,yaw,35);}
  else if(smokeTime>0){drawActor(cigarette,c.x+fx*.50f+rx*.24f,c.y+fy*.50f+ry*.24f,c.z-.35f,yaw,72);}
 }else if(drinkTime>0)drawActor(beer,px+rx*.25f+fx*.24f,py+ry*.25f+fy*.24f,11.38f+lift,heading,60);
 else if(smokeTime>0)drawActor(cigarette,px+rx*.25f+fx*.28f,py+ry*.25f+fy*.28f,11.38f+lift,heading,70);
}
static void press(SDL_FingerID id,float x,float y){
 if(x<.13f&&y<.20f){drinkTime=2.5f;drunk=clamp(drunk+.26f,0,1);return;}
 if(x>=.13f&&x<.26f&&y<.20f){smokeTime=12.f;return;}
 if(x>=.26f&&x<.39f&&y<.20f){itemTime=1.6f;altered=clamp(altered+.45f,0,1);return;}
 if(x>=.39f&&x<.52f&&y<.20f){hit=true;hitTime=.35f;return;}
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
 elapsed+=dt;drinkTime=std::max(0.f,drinkTime-dt);smokeTime=std::max(0.f,smokeTime-dt);itemTime=std::max(0.f,itemTime-dt);hitTime=std::max(0.f,hitTime-dt);drunk=std::max(0.f,drunk-dt*.009f);altered=std::max(0.f,altered-dt*.025f);
 float turn=jx;
 playerSpeed=0;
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
  if(gas)speed=5.f;playerSpeed=fabsf(speed);
  float nx=px+sinf(heading)*speed*dt,ny=py+cosf(heading)*speed*dt;
  if(!blocked(nx,ny,.30f)){px=nx;py=ny;}
 }
 jump=false;
 place(scooter,bx,by,10.f+(riding?lift+sinf(wheelie*.01745329f)*.49f:0),bheading,riding?wheelie:0);
 populate(dt);
 float yaw=heading+look+sinf(elapsed*1.4f)*drunk*.10f;
 float camPitch=pitch-(first?.14f:.29f)+sinf(elapsed*1.8f)*altered*.045f,cp=cosf(camPitch),sp=sinf(camPitch);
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
 if(!initActors()){log("COASTAL_ACTOR_ERROR");return 8;}
 log("COASTAL_ACTORS_OK");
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
  rw::RGBA sky={(uint8_t)(155+altered*24),(uint8_t)(195-altered*18),222,255};camera->clear(&sky,rw::Camera::CLEARIMAGE|rw::Camera::CLEARZ);
  camera->beginUpdate();
  rw::SetRenderState(rw::ZTESTENABLE,1);rw::SetRenderState(rw::ZWRITEENABLE,1);
  for(auto&t:tiles)t.second->render();
  scooter->render();
  renderActors();
  camera->endUpdate();camera->showRaster(rw::Raster::FLIPWAITVSYNCH);
  if(++frames==30)log("COASTAL_FIRST_30_FRAMES_OK");
 }
 return 0;
}
#endif
