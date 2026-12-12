package com.gtarus.street;
import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.*;
import com.badlogic.gdx.graphics.g3d.*;
import com.badlogic.gdx.graphics.g3d.attributes.*;
import com.badlogic.gdx.graphics.g3d.utils.*;
import com.badlogic.gdx.math.*;
import com.badlogic.gdx.utils.*;
import java.util.*;

final class StreetMap {
 static final float STEP=48;
 static final class Road {
  float x,z,u,v,w,len,dx,dz; boolean drive,bridge; String kind="",surface="";
  Road forwardCrossing, reverseCrossing;
  boolean forwardSignal, reverseSignal;
  Road(JsonValue a){x=a.getFloat(0);z=a.getFloat(1);u=a.getFloat(2);v=a.getFloat(3);w=a.getFloat(4);drive=a.getInt(5)==1;if(drive)w=Math.max(3.0f,w*.88f);kind=a.size>6?a.getString(6):"";surface=a.size>7?a.getString(7):"";bridge=a.size>8&&a.getInt(8)==1;len=Vector2.dst(x,z,u,v);dx=(u-x)/len;dz=(v-z)/len;}
  Road(float x,float z,float u,float v,float width){this.x=x;this.z=z;this.u=u;this.v=v;this.w=width;drive=false;kind="sidewalk";len=Vector2.dst(x,z,u,v);dx=(u-x)/len;dz=(v-z)/len;}
  float px(float t,float side){return x+dx*t+dz*side;}
  float pz(float t,float side){return z+dz*t-dx*side;}
  float heading(){return MathUtils.atan2(dx,dz)*MathUtils.radiansToDegrees;}
 }
 static final class Building {
  float[] p;float h,minX=Float.MAX_VALUE,minZ=Float.MAX_VALUE,maxX=-Float.MAX_VALUE,maxZ=-Float.MAX_VALUE;String kind,roof,material;
  Building(JsonValue j){h=j.getFloat("h");kind=j.getString("k","");roof=j.getString("roof","flat");material=j.getString("material","");JsonValue ar=j.get("p");p=new float[ar.size*2];int i=0;for(JsonValue v:ar){float x=v.getFloat(0),z=v.getFloat(1);p[i++]=x;p[i++]=z;minX=Math.min(minX,x);maxX=Math.max(maxX,x);minZ=Math.min(minZ,z);maxZ=Math.max(maxZ,z);}}
 }
 final HashMap<Long,Array<Road>> roadTiles=new HashMap<>();
 final HashMap<Long,Array<float[]>> greenTiles=new HashMap<>(),waterTiles=new HashMap<>();
 final HashMap<Long,Array<Road>> walkTiles=new HashMap<>();
 final String name;
 final HashMap<Long,Array<Building>> buildingTiles=new HashMap<>(), collisionTiles=new HashMap<>();
 final HashMap<Long,Array<Road>> collisionRoadTiles=new HashMap<>();
 final Array<Road> roads=new Array<>(),driveRoads=new Array<>();
 final HashMap<Long,Array<Road>> junctions=new HashMap<>(),bridgeTiles=new HashMap<>();
 private final HashMap<Long,Array<Junction>> junctionTiles=new HashMap<>();

 private static final class Junction {
  final float x,z,width;
  final boolean intersection;
  Junction(float x,float z,float width,boolean intersection){this.x=x;this.z=z;this.width=width;this.intersection=intersection;}
 }
 final Array<Road> walkRoads=new Array<>(); final HashMap<Long,Array<Road>> walkJunctions=new HashMap<>();
 final Road spawn; final float spawnT,spawnSide;
 static long key(int x,int z){return ((long)x<<32)^(z&0xffffffffL);}
 static int cell(float x){return MathUtils.floor(x/STEP);}
 static long point(float x,float z){return key(Math.round(x*2),Math.round(z*2));}
 static <T> void add(HashMap<Long,Array<T>> map,long k,T v){Array<T> a=map.get(k);if(a==null){a=new Array<>();map.put(k,a);}a.add(v);}
 StreetMap(){
  JsonValue root=new JsonReader().parse(Gdx.files.internal("street/city.json"));name=root.getString("city","City");
  Array<Building> pendingBuildings=new Array<>();for(JsonValue j:root.get("buildings"))pendingBuildings.add(new Building(j));
  for(JsonValue j:root.get("roads")){Road r=new Road(j);if(r.len<.4f)continue;roads.add(r);add(roadTiles,key(cell((r.x+r.u)/2),cell((r.z+r.v)/2)),r);if(r.drive){driveRoads.add(r);add(junctions,point(r.x,r.z),r);add(junctions,point(r.u,r.v),r);for(int tx=cell(Math.min(r.x,r.u)-r.w*.5f-5);tx<=cell(Math.max(r.x,r.u)+r.w*.5f+5);tx++)for(int tz=cell(Math.min(r.z,r.v)-r.w*.5f-5);tz<=cell(Math.max(r.z,r.v)+r.w*.5f+5);tz++)add(collisionRoadTiles,key(tx,tz),r);if(r.bridge){for(int tx=cell(Math.min(r.x,r.u)-r.w*.5f);tx<=cell(Math.max(r.x,r.u)+r.w*.5f);tx++)for(int tz=cell(Math.min(r.z,r.v)-r.w*.5f);tz<=cell(Math.max(r.z,r.v)+r.w*.5f);tz++)add(bridgeTiles,key(tx,tz),r);}}else{addWalk(r);}}
  // Reject footprints that overlap a carriageway/sidewalk corridor or another building.
  for(Building b:pendingBuildings){if(intersectsRoad(b)||overlapsBuilding(b))continue;add(buildingTiles,key(cell((b.minX+b.maxX)/2),cell((b.minZ+b.maxZ)/2)),b);for(int x=cell(b.minX-1);x<=cell(b.maxX+1);x++)for(int z=cell(b.minZ-1);z<=cell(b.maxZ+1);z++)add(collisionTiles,key(x,z),b);}
  loadAreas(root.get("green"),greenTiles);loadAreas(root.get("water"),waterTiles);
  for(Road r:driveRoads)for(int side=-1;side<=1;side+=2){
   if(r.len<3.0f)continue;float offset=side*(r.w/2+1.15f),trim=Math.min(1.0f,r.len*.15f);
   float sx=r.px(trim,offset),sz=r.pz(trim,offset),ex=r.px(r.len-trim,offset),ez=r.pz(r.len-trim,offset);
   // Subdivide generated sidewalks wherever a building or another carriageway blocks them.
   float runX=0,runZ=0,lastX=0,lastZ=0;boolean running=false;int count=Math.max(2,(int)Math.ceil(Vector2.dst(sx,sz,ex,ez)/1.2f));
   for(int i=0;i<=count;i++){float x=MathUtils.lerp(sx,ex,(float)i/count),z=MathUtils.lerp(sz,ez,(float)i/count);boolean safe=walkable(x,z);
    if(safe){if(!running){runX=x;runZ=z;running=true;}lastX=x;lastZ=z;}
    if((!safe||i==count)&&running){if(Vector2.dst2(runX,runZ,lastX,lastZ)>4)addWalk(new Road(runX,runZ,lastX,lastZ,1.65f));running=false;}
   }
  }
  createJunctions();
  Road best=null;float bestT=0,bestSide=0,dist=Float.MAX_VALUE;
  for(Road r:driveRoads){if(r.w<8.5f||r.len<14)continue;float t=2.5f;for(int s=-1;s<=1;s+=2){float side=s*(r.w/2-.65f),x=r.px(t,side),z=r.pz(t,side);boolean clear=true;for(float check=t;check<=r.len+4;check+=1.2f)if(blocked(r.px(check,side),r.pz(check,side),.6f)){clear=false;break;}if(!clear)continue;float dd=x*x+z*z;if(dd<dist){dist=dd;best=r;bestT=t;bestSide=side;}}}
  if(best==null){for(Road r:driveRoads){if(r.len>10&&!blocked(r.px(3,0),r.pz(3,0),.5f)){best=r;bestT=3;bestSide=0;break;}}}if(best==null)throw new IllegalStateException("No valid city spawn");spawn=best;spawnT=bestT;spawnSide=bestSide;
  Gdx.app.log("GTArus","CITY_OSM_OK "+name+" "+driveRoads.size+" "+buildingTiles.size()+" walk="+walkRoads.size+" green="+greenTiles.size());
 }
 void addWalk(Road r){walkRoads.add(r);add(walkJunctions,point(r.x,r.z),r);add(walkJunctions,point(r.u,r.v),r);add(walkTiles,key(cell((r.x+r.u)/2),cell((r.z+r.v)/2)),r);}
 void loadAreas(JsonValue list,HashMap<Long,Array<float[]>> dst){if(list==null)return;for(JsonValue g:list){JsonValue ar=g.get("p");if(ar==null||ar.size<3)continue;float[] p=new float[ar.size*2];float minX=1000,minZ=1000,maxX=-1000,maxZ=-1000;int i=0;for(JsonValue v:ar){float x=v.getFloat(0),z=v.getFloat(1);p[i++]=x;p[i++]=z;minX=Math.min(minX,x);maxX=Math.max(maxX,x);minZ=Math.min(minZ,z);maxZ=Math.max(maxZ,z);}for(int x=cell(minX);x<=cell(maxX);x++)for(int z=cell(minZ);z<=cell(maxZ);z++)add(dst,key(x,z),p);}}
 boolean walkable(float x,float z){return Math.abs(x)<998&&Math.abs(z)<998&&!blocked(x,z,.32f)&&!onCarriageway(x,z,.12f)&&!inWater(x,z);}
 boolean safeLink(float x,float z,float u,float v){int count=Math.max(1,(int)Math.ceil(Vector2.dst(x,z,u,v)/.45f));for(int i=1;i<=count;i++)if(!walkable(MathUtils.lerp(x,u,(float)i/count),MathUtils.lerp(z,v,(float)i/count)))return false;return true;}
 Road recoveryRoad(float x,float z){
  Road best=null;float nearest=144;
  for(int tx=cell(x)-1;tx<=cell(x)+1;tx++)for(int tz=cell(z)-1;tz<=cell(z)+1;tz++){Array<Road> a=walkTiles.get(key(tx,tz));if(a==null)continue;for(int i=0;i<a.size;i++){Road r=a.get(i);float t=MathUtils.clamp((x-r.x)*r.dx+(z-r.z)*r.dz,.15f,Math.max(.15f,r.len-.15f));float u=r.px(t,0),v=r.pz(t,0),d=Vector2.dst2(x,z,u,v);if(d>=nearest||!walkable(u,v))continue;boolean clear=true;int count=Math.max(1,(int)Math.ceil(Math.sqrt(d)/.5));for(int j=1;j<=count;j++){float xx=MathUtils.lerp(x,u,(float)j/count),zz=MathUtils.lerp(z,v,(float)j/count);if(blocked(xx,zz,.30f)||inWater(xx,zz)){clear=false;break;}}if(clear){nearest=d;best=r;}}}
  return best;
 }
 Road nextWalk(Road old,boolean forward,Random rng){
  float x=forward?old.u:old.x,z=forward?old.v:old.z,dx=old.dx*(forward?1:-1),dz=old.dz*(forward?1:-1),best=-100;Road chosen=old;
  for(int tx=cell(x)-1;tx<=cell(x)+1;tx++)for(int tz=cell(z)-1;tz<=cell(z)+1;tz++){Array<Road> a=walkTiles.get(key(tx,tz));if(a==null)continue;for(Road r:a){if(r==old)continue;boolean f=Vector2.dst2(x,z,r.x,r.z)<Vector2.dst2(x,z,r.u,r.v);float u=f?r.x:r.u,v=f?r.z:r.v,dist=Vector2.dst(x,z,u,v);if(dist>5.5f||!safeLink(x,z,u,v))continue;float score=(dx*r.dx+dz*r.dz)*(f?1:-1)*1.6f-dist*.25f+rng.nextFloat()*.4f;if(score>best){best=score;chosen=r;}}}
  return chosen;
 }
 boolean blocked(float x,float z,float radius){
  Array<Building> arr=collisionTiles.get(key(cell(x),cell(z)));if(arr==null)return false;
  for(int n=0;n<arr.size;n++){Building b=arr.get(n);if(x<b.minX-radius||x>b.maxX+radius||z<b.minZ-radius||z>b.maxZ+radius)continue;boolean inside=false;float[] p=b.p;
   for(int i=0,j=p.length-2;i<p.length;j=i,i+=2){float ax=p[j],az=p[j+1],bx=p[i],bz=p[i+1];if((az>z)!=(bz>z)&&x<(bx-ax)*(z-az)/(bz-az)+ax)inside=!inside;
    float dx=bx-ax,dz=bz-az,den=dx*dx+dz*dz;if(den>0){float t=MathUtils.clamp(((x-ax)*dx+(z-az)*dz)/den,0,1);float xx=ax+dx*t-x,zz=az+dz*t-z;if(xx*xx+zz*zz<radius*radius)return true;}
   }if(inside)return true;
  }return false;
 }
 static boolean pointInPolygon(float[] p,float x,float z){boolean inside=false;for(int i=0,j=p.length-2;i<p.length;j=i,i+=2){float ax=p[j],az=p[j+1],bx=p[i],bz=p[i+1];if((az>z)!=(bz>z)&&x<(bx-ax)*(z-az)/(bz-az)+ax)inside=!inside;}return inside;}
 static float pointSegmentDistance2(float x,float z,float ax,float az,float bx,float bz){float dx=bx-ax,dz=bz-az,den=dx*dx+dz*dz,t=den>0?MathUtils.clamp(((x-ax)*dx+(z-az)*dz)/den,0,1):0,px=ax+dx*t,pz=az+dz*t;return (x-px)*(x-px)+(z-pz)*(z-pz);}
 static float orient(float ax,float az,float bx,float bz,float cx,float cz){return (bx-ax)*(cz-az)-(bz-az)*(cx-ax);}
 static boolean segmentsCross(float ax,float az,float bx,float bz,float cx,float cz,float dx,float dz){
  if(Math.max(ax,bx)<Math.min(cx,dx)||Math.max(cx,dx)<Math.min(ax,bx)
      ||Math.max(az,bz)<Math.min(cz,dz)||Math.max(cz,dz)<Math.min(az,bz))return false;
  float a=orient(ax,az,bx,bz,cx,cz),b=orient(ax,az,bx,bz,dx,dz),c=orient(cx,cz,dx,dz,ax,az),d=orient(cx,cz,dx,dz,bx,bz);
  return ((a<=0&&b>=0)||(a>=0&&b<=0))&&((c<=0&&d>=0)||(c>=0&&d<=0));
 }
 static float segmentDistance2(float ax,float az,float bx,float bz,float cx,float cz,float dx,float dz){if(segmentsCross(ax,az,bx,bz,cx,cz,dx,dz))return 0;return Math.min(Math.min(pointSegmentDistance2(ax,az,cx,cz,dx,dz),pointSegmentDistance2(bx,bz,cx,cz,dx,dz)),Math.min(pointSegmentDistance2(cx,cz,ax,az,bx,bz),pointSegmentDistance2(dx,dz,ax,az,bx,bz)));}
 boolean intersectsRoad(Building b){int minX=cell(b.minX-4),maxX=cell(b.maxX+4),minZ=cell(b.minZ-4),maxZ=cell(b.maxZ+4);IdentityHashMap<Road,Boolean> seen=new IdentityHashMap<>();for(int tx=minX;tx<=maxX;tx++)for(int tz=minZ;tz<=maxZ;tz++){Array<Road> list=collisionRoadTiles.get(key(tx,tz));if(list==null)continue;for(Road r:list){if(seen.put(r,Boolean.TRUE)!=null)continue;float margin=r.w*.5f+2.15f;if(b.maxX<Math.min(r.x,r.u)-margin||b.minX>Math.max(r.x,r.u)+margin||b.maxZ<Math.min(r.z,r.v)-margin||b.minZ>Math.max(r.z,r.v)+margin)continue;float limit=margin*margin;for(int i=0,j=b.p.length-2;i<b.p.length;j=i,i+=2){if(segmentDistance2(b.p[j],b.p[j+1],b.p[i],b.p[i+1],r.x,r.z,r.u,r.v)<=limit)return true;}if(pointInPolygon(b.p,r.x,r.z)||pointInPolygon(b.p,r.u,r.v))return true;}}return false;}
 boolean overlapsBuilding(Building b){int minX=cell(b.minX),maxX=cell(b.maxX),minZ=cell(b.minZ),maxZ=cell(b.maxZ);IdentityHashMap<Building,Boolean> seen=new IdentityHashMap<>();for(int tx=minX;tx<=maxX;tx++)for(int tz=minZ;tz<=maxZ;tz++){Array<Building> list=collisionTiles.get(key(tx,tz));if(list==null)continue;for(Building other:list){if(seen.put(other,Boolean.TRUE)!=null)continue;if(b.maxX<=other.minX+.08f||b.minX>=other.maxX-.08f||b.maxZ<=other.minZ+.08f||b.minZ>=other.maxZ-.08f)continue;for(int i=0,j=b.p.length-2;i<b.p.length;j=i,i+=2)if(pointInPolygon(other.p,b.p[i],b.p[i+1]))return true;for(int i=0,j=other.p.length-2;i<other.p.length;j=i,i+=2)if(pointInPolygon(b.p,other.p[i],other.p[i+1]))return true;for(int i=0,j=b.p.length-2;i<b.p.length;j=i,i+=2)for(int k=0,l=other.p.length-2;k<other.p.length;l=k,k+=2)if(segmentsCross(b.p[j],b.p[j+1],b.p[i],b.p[i+1],other.p[l],other.p[l+1],other.p[k],other.p[k+1]))return true;}}return false;}
 Road nearby(Random rng,float x,float z,float radius){
  for(int i=0;i<80;i++){Road r=driveRoads.get(rng.nextInt(driveRoads.size));float dx=(r.x+r.u)/2-x,dz=(r.z+r.v)/2-z;if(dx*dx+dz*dz<radius*radius&&r.w>=4)return r;}
  Road best=spawn;float d=Float.MAX_VALUE;for(Road r:driveRoads){float dd=Vector2.dst2(x,z,r.x,r.z);if(dd<d){best=r;d=dd;}}return best;
 }
 boolean onCarriageway(float x,float z,float margin){
  Array<Road> nearby=collisionRoadTiles.get(key(cell(x),cell(z)));
  if(nearby==null)return false;
  for(Road r:nearby){
   float radius=r.w*.5f+margin;
   if(pointSegmentDistance2(x,z,r.x,r.z,r.u,r.v)<radius*radius)return true;
  }
  return false;
 }
 Road nearbyWalk(Random rng,float x,float z,float radius){
  int tx=cell(x),tz=cell(z),range=(int)Math.ceil(radius/STEP);Road best=null;float bestD=Float.MAX_VALUE;
  for(int i=0;i<45;i++){Array<Road> a=walkTiles.get(key(tx+rng.nextInt(range*2+1)-range,tz+rng.nextInt(range*2+1)-range));if(a==null||a.size==0)continue;Road r=a.get(rng.nextInt(a.size));float d=Vector2.dst2(x,z,(r.x+r.u)*.5f,(r.z+r.v)*.5f);if(d<radius*radius&&r.len>2)return r;if(d<bestD){bestD=d;best=r;}}
  if(best!=null)return best;
  return walkRoads.size>0?walkRoads.get(rng.nextInt(walkRoads.size)):null;
 }
 Road next(Road old,boolean forward,Random rng){
  if(!old.drive)return nextWalk(old,forward,rng);
  Array<Road> a=junctions.get(forward?point(old.u,old.v):point(old.x,old.z));if(a==null||a.size<2)return old;
  float x=forward?old.u:old.x,z=forward?old.v:old.z,dx=old.dx*(forward?1:-1),dz=old.dz*(forward?1:-1),best=-2;Road chosen=old;
  for(int i=0;i<a.size;i++){Road r=a.get(i);if(r==old)continue;boolean f=Vector2.dst2(x,z,r.x,r.z)<Vector2.dst2(x,z,r.u,r.v);float dot=(dx*r.dx+dz*r.dz)*(f?1:-1);float score=dot+rng.nextFloat()*.65f;if(score>best){best=score;chosen=r;}}
  return chosen;
 }
 boolean inGreen(float x,float z){return inArea(greenTiles,x,z);}
 boolean inWater(float x,float z){return inWater(x,z,0);}
 boolean inWater(float x,float z,float radius){return areaIntersectsCircle(waterTiles,x,z,radius);}
 boolean onBridge(float x,float z,float radius){int tx=cell(x),tz=cell(z);for(int ix=tx-1;ix<=tx+1;ix++)for(int iz=tz-1;iz<=tz+1;iz++){Array<Road> roads=bridgeTiles.get(key(ix,iz));if(roads==null)continue;for(Road r:roads){float t=MathUtils.clamp((x-r.x)*r.dx+(z-r.z)*r.dz,0,r.len);float dx=x-r.px(t,0),dz=z-r.pz(t,0);if(dx*dx+dz*dz<=(r.w*.5f+radius)*(r.w*.5f+radius))return true;}}return false;}
 boolean areaIntersectsCircle(HashMap<Long,Array<float[]>> map,float x,float z,float radius){int range=Math.max(1,(int)Math.ceil(radius/STEP));for(int tx=cell(x)-range;tx<=cell(x)+range;tx++)for(int tz=cell(z)-range;tz<=cell(z)+range;tz++){Array<float[]> polygons=map.get(key(tx,tz));if(polygons==null)continue;for(float[] polygon:polygons)if(circleIntersectsPolygon(polygon,x,z,radius))return true;}return false;}
 static boolean circleIntersectsPolygon(float[] p,float x,float z,float radius){boolean inside=false;float r2=radius*radius;for(int i=0,j=p.length-2;i<p.length;j=i,i+=2){float ax=p[j],az=p[j+1],bx=p[i],bz=p[i+1];if((az>z)!=(bz>z)&&x<(bx-ax)*(z-az)/(bz-az)+ax)inside=!inside;float dx=bx-ax,dz=bz-az,den=dx*dx+dz*dz;if(den>0){float t=Math.max(0,Math.min(1,((x-ax)*dx+(z-az)*dz)/den));float qx=ax+dx*t-x,qz=az+dz*t-z;if(qx*qx+qz*qz<=r2)return true;}}return inside;}
 boolean inArea(HashMap<Long,Array<float[]>> map,float x,float z){Array<float[]> pp=map.get(key(cell(x),cell(z)));if(pp==null)return false;for(int n=0;n<pp.size;n++)if(circleIntersectsPolygon(pp.get(n),x,z,0))return true;return false;}
 private void createJunctions(){
  for(var entry:junctions.entrySet()){
   Array<Road> links=entry.getValue();
   if(links.size<2)continue;
   Road first=links.first();
   boolean firstForward=point(first.u,first.v)==entry.getKey();
   float x=firstForward?first.u:first.x,z=firstForward?first.v:first.z;
   float width=first.w;
   for(Road link:links)width=Math.max(width,link.w);
   boolean intersection=links.size>=3;
   add(junctionTiles,key(cell(x),cell(z)),new Junction(x,z,width,intersection));
   if(!intersection)continue;
   for(Road r:links){
    if(r.w<6.5f||r.len<14||r.bridge)continue;
    boolean forward=point(r.u,r.v)==entry.getKey();
    float t=approachT(r,forward),offset=r.w*.5f+1.10f;
    float ax=r.px(t,offset),az=r.pz(t,offset),bx=r.px(t,-offset),bz=r.pz(t,-offset);
    Road crossing=null;
    if(walkable(ax,az)&&walkable(bx,bz))crossing=new Road(ax,az,bx,bz,1.8f);
    if(forward){r.forwardCrossing=crossing;r.forwardSignal=width>=8.5f;}
    else{r.reverseCrossing=crossing;r.reverseSignal=width>=8.5f;}
   }
  }
 }

 boolean approach(Road r,boolean forward){return crossing(r,forward)!=null;}
 boolean signal(Road r,boolean forward){return forward?r.forwardSignal:r.reverseSignal;}
 Road crossing(Road r,boolean forward){return forward?r.forwardCrossing:r.reverseCrossing;}
 float approachT(Road r,boolean forward){
  float offset=Math.min(r.len*.43f,r.w*.5f+1.15f);
  return forward?r.len-offset:offset;
 }
 private boolean junction(Road r,boolean forward){
  Array<Road> links=junctions.get(forward?point(r.u,r.v):point(r.x,r.z));
  return links!=null&&links.size>=3;
 }

 void tile(StreetGame g,int ix,int iz,boolean detail){
  StreetScenery scenery=g.scenery;
  float x=ix*STEP,z=iz*STEP;
  scenery.surface("687b58",x+24,-.04f,z+24,48,48,0);
  for(int a=0;a<6;a++)for(int b=0;b<6;b++){
   float tx=x+4+a*8,tz=z+4+b*8;
   byte ground=g.tilePlan.ground[(a*6)+b];
   if(ground==2)scenery.surface("476d82",tx,-.002f,tz,8,8,0);
   else if(ground==1)scenery.surface("90989a",tx,-.014f,tz,8,8,0);
  }

  long tile=key(ix,iz);
  Array<Junction> hubs=junctionTiles.get(tile);
  if(hubs!=null)for(Junction hub:hubs){
   if(hub.intersection)scenery.roundSurface("a4a4a0",hub.x,.048f,hub.z,hub.width*.5f+1.0f,16);
   scenery.roundSurface("373d43",hub.x,.070f,hub.z,hub.width*.5f,hub.intersection?14:10);
  }
  Array<Road> local=roadTiles.get(tile);
  if(local!=null)for(Road r:local)tileRoad(g,r,detail);
  Array<Building> buildings=buildingTiles.get(tile);
  if(buildings!=null)for(Building building:buildings){
   boolean procedural=g.mapBuilding(building,detail);
   if(procedural&&detail)scenery.architecture(g,this,building);
  }
 }

 private void tileRoad(StreetGame g,Road r,boolean detail){
  StreetScenery scenery=g.scenery;
  float center=r.len*.5f,heading=r.heading();
  float x=r.px(center,0),z=r.pz(center,0);
  if(!r.drive){
   scenery.surface("a4a4a0",x,.055f,z,r.w,r.len+.18f,heading);
   return;
  }
  String asphalt=r.surface.equals("unpaved")||r.surface.equals("dirt")||r.surface.equals("ground")?"897961":"373d43";
  scenery.surface(asphalt,x,.070f,z,r.w,r.len+.12f,heading);
  if(r.bridge&&inWater(x,z))g.mapBridge(r);
  float near=junction(r,false)?Math.min(r.len*.34f,r.w*.51f):0;
  float far=junction(r,true)?Math.min(r.len*.34f,r.w*.51f):0;
  float length=r.len-near-far;
  float t=near+length*.5f;
  for(int side=-1;side<=1;side+=2){
   float curb=side*(r.w*.5f+.09f),path=side*(r.w*.5f+1.0f);
   float pathX=r.px(t,path),pathZ=r.pz(t,path);
   scenery.surface("a4a4a0",pathX,.109f,pathZ,1.84f,length+.10f,heading);
   scenery.streetBox(g,"8d8a7f",r.px(t,curb),.085f,r.pz(t,curb),.18f,.12f,length+.12f,heading);
   if(r.w>=8.5f){
    float edge=side*(r.w*.5f-.23f);
    scenery.paint(g,"bfc1b6",r.px(t,edge),r.pz(t,edge),.075f,length,heading);
   }
  }

  float start=junction(r,false)?Math.min(r.len*.46f,approachT(r,false)+1.4f):.45f;
  float end=junction(r,true)?Math.max(r.len*.54f,approachT(r,true)-1.4f):r.len-.45f;
  if(r.w>=8.5f)for(float dash=start+1.25f;dash+1.1f<end;dash+=5.5f){
   scenery.paint(g,"cfc8ad",r.px(dash,0),r.pz(dash,0),.095f,2.25f,heading);
  }
  for(int direction=0;direction<2;direction++){
   boolean forward=direction==1;
   if(approach(r,forward))zebra(g,r,forward);
   if(signal(r,forward))scenery.trafficLight(g,this,r,forward,detail);
  }
 }

 private void zebra(StreetGame g,Road r,boolean forward){
  float t=approachT(r,forward),half=r.w*.5f,heading=r.heading();
  for(float side=-half+.62f;side<half-.56f;side+=.90f){
   g.scenery.paint(g,"d1d1c6",r.px(t,side),r.pz(t,side),.43f,1.48f,heading);
  }
  if(!signal(r,forward))return;
  float stop=t+(forward?-1.40f:1.40f),side=(forward?1:-1)*half*.5f;
  g.scenery.paint(g,"d7d4ca",r.px(stop,side),r.pz(stop,side),half-.22f,.13f,heading);
 }

}
