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
  float x,z,u,v,w,len,dx,dz; boolean drive;
  Road(JsonValue a){x=a.getFloat(0);z=a.getFloat(1);u=a.getFloat(2);v=a.getFloat(3);w=a.getFloat(4);drive=a.getInt(5)==1;len=Vector2.dst(x,z,u,v);dx=(u-x)/len;dz=(v-z)/len;}
  float px(float t,float side){return x+dx*t+dz*side;}
  float pz(float t,float side){return z+dz*t-dx*side;}
  float heading(){return MathUtils.atan2(dx,dz)*MathUtils.radiansToDegrees;}
 }
 static final class Building {
  float[] p;float h,minX=Float.MAX_VALUE,minZ=Float.MAX_VALUE,maxX=-Float.MAX_VALUE,maxZ=-Float.MAX_VALUE;String kind;
  Building(JsonValue j){h=j.getFloat("h");kind=j.getString("k","");JsonValue ar=j.get("p");p=new float[ar.size*2];int i=0;for(JsonValue v:ar){float x=v.getFloat(0),z=v.getFloat(1);p[i++]=x;p[i++]=z;minX=Math.min(minX,x);maxX=Math.max(maxX,x);minZ=Math.min(minZ,z);maxZ=Math.max(maxZ,z);}}
 }
 final HashMap<Long,Array<Road>> roadTiles=new HashMap<>();
 final HashMap<Long,Array<float[]>> greenTiles=new HashMap<>();
 final HashMap<Long,Array<Building>> buildingTiles=new HashMap<>(), collisionTiles=new HashMap<>();
 final Array<Road> roads=new Array<>(),driveRoads=new Array<>();
 final HashMap<Long,Array<Road>> junctions=new HashMap<>();
 final Array<Road> walkRoads=new Array<>(); final HashMap<Long,Array<Road>> walkJunctions=new HashMap<>();
 final Road spawn; final float spawnT,spawnSide;
 static long key(int x,int z){return ((long)x<<32)^(z&0xffffffffL);}
 static int cell(float x){return MathUtils.floor(x/STEP);}
 static long point(float x,float z){return key(Math.round(x*2),Math.round(z*2));}
 static <T> void add(HashMap<Long,Array<T>> map,long k,T v){Array<T> a=map.get(k);if(a==null){a=new Array<>();map.put(k,a);}a.add(v);}
 StreetMap(){
  JsonValue root=new JsonReader().parse(Gdx.files.internal("street/city.json"));
  for(JsonValue j:root.get("buildings")){Building b=new Building(j);add(buildingTiles,key(cell((b.minX+b.maxX)/2),cell((b.minZ+b.maxZ)/2)),b);for(int x=cell(b.minX-1);x<=cell(b.maxX+1);x++)for(int z=cell(b.minZ-1);z<=cell(b.maxZ+1);z++)add(collisionTiles,key(x,z),b);}
  for(JsonValue j:root.get("roads")){Road r=new Road(j);if(r.len<.4f)continue;roads.add(r);add(roadTiles,key(cell((r.x+r.u)/2),cell((r.z+r.v)/2)),r);if(r.drive){driveRoads.add(r);add(junctions,point(r.x,r.z),r);add(junctions,point(r.u,r.v),r);}else{walkRoads.add(r);add(walkJunctions,point(r.x,r.z),r);add(walkJunctions,point(r.u,r.v),r);}}
  JsonValue greens=root.get("green");if(greens!=null)for(JsonValue g:greens){JsonValue ar=g.get("p");float[] poly=new float[ar.size*2];float minX=1000,minZ=1000,maxX=-1000,maxZ=-1000;int i=0;for(JsonValue v:ar){float x=v.getFloat(0),z=v.getFloat(1);poly[i++]=x;poly[i++]=z;minX=Math.min(minX,x);maxX=Math.max(maxX,x);minZ=Math.min(minZ,z);maxZ=Math.max(maxZ,z);}for(int x=cell(minX);x<=cell(maxX);x++)for(int z=cell(minZ);z<=cell(maxZ);z++)add(greenTiles,key(x,z),poly);}
  Road best=null;float bestT=0,bestSide=0,dist=Float.MAX_VALUE;
  for(Road r:driveRoads){if(r.w<6||r.len<22)continue;float t=2.5f;for(int s=-1;s<=1;s+=2){float side=s*(r.w/2-.65f),x=r.px(t,side),z=r.pz(t,side);boolean clear=true;for(float check=t;check<=r.len+4;check+=1.2f)if(blocked(r.px(check,side),r.pz(check,side),.6f)){clear=false;break;}if(!clear)continue;float dd=x*x+z*z;if(dd<dist){dist=dd;best=r;bestT=t;bestSide=side;}}}
  if(best==null){for(Road r:driveRoads){if(r.len>10&&!blocked(r.px(3,0),r.pz(3,0),.5f)){best=r;bestT=3;bestSide=0;break;}}}if(best==null)throw new IllegalStateException("No valid city spawn");spawn=best;spawnT=bestT;spawnSide=bestSide;
  Gdx.app.log("GTArus","CITY_OSM_OK "+driveRoads.size+" "+buildingTiles.size());
 }
 boolean blocked(float x,float z,float radius){
  Array<Building> arr=collisionTiles.get(key(cell(x),cell(z)));if(arr==null)return false;
  for(int n=0;n<arr.size;n++){Building b=arr.get(n);if(x<b.minX-radius||x>b.maxX+radius||z<b.minZ-radius||z>b.maxZ+radius)continue;boolean inside=false;float[] p=b.p;
   for(int i=0,j=p.length-2;i<p.length;j=i,i+=2){float ax=p[j],az=p[j+1],bx=p[i],bz=p[i+1];if((az>z)!=(bz>z)&&x<(bx-ax)*(z-az)/(bz-az)+ax)inside=!inside;
    float dx=bx-ax,dz=bz-az,den=dx*dx+dz*dz;if(den>0){float t=MathUtils.clamp(((x-ax)*dx+(z-az)*dz)/den,0,1);float xx=ax+dx*t-x,zz=az+dz*t-z;if(xx*xx+zz*zz<radius*radius)return true;}
   }if(inside)return true;
  }return false;
 }
 Road nearby(Random rng,float x,float z,float radius){
  for(int i=0;i<80;i++){Road r=driveRoads.get(rng.nextInt(driveRoads.size));float dx=(r.x+r.u)/2-x,dz=(r.z+r.v)/2-z;if(dx*dx+dz*dz<radius*radius&&r.w>=4)return r;}
  Road best=spawn;float d=Float.MAX_VALUE;for(Road r:driveRoads){float dd=Vector2.dst2(x,z,r.x,r.z);if(dd<d){best=r;d=dd;}}return best;
 }
 boolean onCarriageway(float x,float z,float margin){
  for(int tx=cell(x)-1;tx<=cell(x)+1;tx++)for(int tz=cell(z)-1;tz<=cell(z)+1;tz++){Array<Road> rr=roadTiles.get(key(tx,tz));if(rr==null)continue;for(int i=0;i<rr.size;i++){Road r=rr.get(i);if(!r.drive)continue;float t=MathUtils.clamp((x-r.x)*r.dx+(z-r.z)*r.dz,0,r.len);if(Vector2.dst2(x,z,r.px(t,0),r.pz(t,0))<(r.w*.5f+margin)*(r.w*.5f+margin))return true;}}
  return false;
 }
 Road nearbyWalk(Random rng,float x,float z,float radius){
  if(walkRoads.size>0)for(int i=0;i<100;i++){Road r=walkRoads.get(rng.nextInt(walkRoads.size));if(Vector2.dst2(x,z,(r.x+r.u)*.5f,(r.z+r.v)*.5f)<radius*radius&&r.len>3)return r;}
  return nearby(rng,x,z,radius);
 }
 Road next(Road old,boolean forward,Random rng){
  Array<Road> a=(old.drive?junctions:walkJunctions).get(forward?point(old.u,old.v):point(old.x,old.z));if(a==null||a.size<2)return old;
  float x=forward?old.u:old.x,z=forward?old.v:old.z,dx=old.dx*(forward?1:-1),dz=old.dz*(forward?1:-1),best=-2;Road chosen=old;
  for(int i=0;i<a.size;i++){Road r=a.get(i);if(r==old)continue;boolean f=Vector2.dst2(x,z,r.x,r.z)<Vector2.dst2(x,z,r.u,r.v);float dot=(dx*r.dx+dz*r.dz)*(f?1:-1);float score=dot+rng.nextFloat()*.65f;if(score>best){best=score;chosen=r;}}
  return chosen;
 }
 boolean inGreen(float x,float z){Array<float[]> pp=greenTiles.get(key(cell(x),cell(z)));if(pp==null)return false;for(int n=0;n<pp.size;n++){float[] p=pp.get(n);boolean inside=false;for(int i=0,j=p.length-2;i<p.length;j=i,i+=2){if((p[i+1]>z)!=(p[j+1]>z)&&x<(p[j]-p[i])*(z-p[i+1])/(p[j+1]-p[i+1])+p[i])inside=!inside;}if(inside)return true;}return false;}
 void tile(StreetGame g,int ix,int iz){
  float x=ix*STEP,z=iz*STEP;g.box(inGreen(x+24,z+24)?"687b58":"90989a",x+24,-.24f,z+24,48,.4f,48);for(int a=0;a<4;a++)for(int b=0;b<4;b++){float tx=x+6+a*12,tz=z+6+b*12;if(inGreen(tx,tz)&&!blocked(tx,tz,1.8f)&&!onCarriageway(tx,tz,2)&&g.rng.nextFloat()<.56f)g.tree(tx,tz,false);}
  Array<Road> rr=roadTiles.get(key(ix,iz));if(rr!=null)for(int i=0;i<rr.size;i++){Road r=rr.get(i);float cx=(r.x+r.u)/2,cz=(r.z+r.v)/2,h=r.heading();
   g.roadStrip(r.drive?"373d43":"a4a4a0",cx,.025f,cz,r.w,r.len+.18f,h);
   if(r.drive){
    g.roadStrip("a4a4a0",cx,.007f,cz,r.w+2.6f,r.len+.3f,h);
    if(r.w>=5){for(int side=-1;side<=1;side+=2){float t=r.len*.5f,offset=side*(r.w/2+.18f);g.roadStrip("d2cfc3",r.px(t,offset),.075f,r.pz(t,offset),.16f,r.len+.12f,h);}}
    if(r.w>=8)for(float t=2;t<r.len-1;t+=6)g.roadStrip("e9dbc1",r.px(t,0),.095f,r.pz(t,0),.10f,Math.min(2.6f,r.len-t),h);
    if(r.w>=7&&r.len>12&&junctions.get(point(r.u,r.v))!=null&&junctions.get(point(r.u,r.v)).size>=3){
     for(float side=-r.w/2+.6f;side<r.w/2-.4f;side+=.9f)g.roadStrip("e1e0d9",r.px(r.len-2.1f,side),.093f,r.pz(r.len-2.1f,side),.45f,2.1f,h);
    }
   }
  }
  Array<Building> bb=buildingTiles.get(key(ix,iz));if(bb!=null)for(int i=0;i<bb.size;i++)g.mapBuilding(bb.get(i));
  if(rr!=null)for(int i=0;i<rr.size;i++){Road r=rr.get(i);if(!r.drive||r.len<15||r.w<6)continue;float t=r.len*.5f,side=r.w/2+1.9f;float tx=r.px(t,side),tz=r.pz(t,side);if(!blocked(tx,tz,.9f)&&Math.abs(tx)<997&&Math.abs(tz)<997){
    if(g.rng.nextFloat()<.40f)g.tree(tx,tz,false);
    else {g.box("4b5559",tx,2.35f,tz,.13f,4.7f,.13f);g.box("72797b",tx,4.72f,tz,.60f,.10f,.25f);g.box("d7d4be",tx,4.64f,tz,.36f,.07f,.15f);}
    if(g.rng.nextFloat()<.26f){float bx=r.px(t+2,side),bz=r.pz(t+2,side);if(!blocked(bx,bz,.35f)){g.box("494e4f",bx,.34f,bz,.30f,.68f,.30f);g.box("263032",bx,.70f,bz,.34f,.07f,.34f);}}
   }}
 }

}
