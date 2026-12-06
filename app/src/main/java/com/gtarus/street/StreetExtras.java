package com.gtarus.street;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.Color;
import com.badlogic.gdx.graphics.g3d.ModelInstance;
import com.badlogic.gdx.math.*;
import com.badlogic.gdx.utils.Array;
import java.util.Random;

/** Offline city activities. All weapons and effects are fictional game mechanics. */
final class StreetExtras {
 final StreetGame g;
 final Random random=new Random(73129);
 final Vector2 bar=new Vector2(),restaurant=new Vector2(),destination=new Vector2();
 final Array<ModelInstance> scenery=new Array<>(), props=new Array<>();
 final Array<StreetAssets.Actor> guests=new Array<>();
 final Array<Vector2> guestPos=new Array<>();
 final Array<Matrix4> propLocal=new Array<>();
 boolean barReady,restaurantReady,menu;
 int weapon,ammo=24,order,completed;
 float attack,flash;
 StreetGame.Vehicle spawned; ModelInstance courierBox,courierStripe;
 static final String[] ITEMS={"SCOOTER","BICYCLE","PIT BIKE","FISTS","PISTOL","KNIFE","COURIER","CLOSE"};
 StreetExtras(StreetGame game){g=game;}
 boolean findPoint(Vector2 out,float x,float z,float min,float max){
  if(g.city==null)return false;
  for(int i=0;i<180;i++){
   StreetMap.Road r=g.city.nearbyWalk(random,x,z,max);
   if(r==null)continue;float t=r.len*random.nextFloat(),a=r.px(t,0),b=r.pz(t,0),d=Vector2.dst2(a,b,x,z);
   if(d<min*min||d>max*max||!g.city.walkable(a,b)||g.blocked(a,b,.8f))continue;
   out.set(a,b);return true;
  }return false;
 }
 void add(Array<ModelInstance> list,String kind,String color,float x,float y,float z,float w,float h,float d){
  ModelInstance p=new ModelInstance(g.model(kind,color));p.transform.setToTranslation(x,y,z).scale(w,h,d);list.add(p);
 }
 void init(){
  barReady=findPoint(bar,g.spawnPos.x,g.spawnPos.z,36,95);
  restaurantReady=findPoint(restaurant,g.spawnPos.x,g.spawnPos.z,18,70);
  if(barReady){
   // Outdoor bar terrace, not an inaccessible interior.
   add(scenery,"box","e1b06d",bar.x,1.04f,bar.y,1.9f,.16f,.72f);
   add(scenery,"box","634735",bar.x,.55f,bar.y,1.7f,.95f,.64f);
   for(int i=0;i<4;i++){float a=i*90,x=bar.x+MathUtils.sinDeg(a)*1.8f,z=bar.y+MathUtils.cosDeg(a)*1.8f;
    if(g.blocked(x,z,.4f)||g.city.onCarriageway(x,z,.3f))continue;
    StreetAssets.Actor actor=g.assets.new Actor(i%2==0?g.assets.human:g.assets.woman);
    actor.tint(.26f+.08f*i,.34f,.48f);actor.skinTone(i%2==0?.53f:.79f);
    guests.add(actor);guestPos.add(new Vector2(x,z));
   }
  }
  if(restaurantReady){
   add(scenery,"box","e8c02b",restaurant.x,.7f,restaurant.y,1.15f,1.4f,.64f);
   add(scenery,"box","faf2dd",restaurant.x,1.44f,restaurant.y,1.28f,.12f,.72f);
  }
  courierBox=new ModelInstance(g.model("box","f2cb22"));courierStripe=new ModelInstance(g.model("box","3a3b37"));completed=g.prefs.getInteger("courier-completed",0);
 }
 String weaponName(){return weapon==0?"FISTS":weapon==1?"PISTOL "+ammo:"KNIFE";}
 String orderText(){return order==0?"":order==1?"COURIER: ride to orange marker":"COURIER: deliver to green marker";}
 void choose(int i){
  menu=false;
  if(i<3){spawn(i);return;}
  if(i<6){weapon=i-3;makeProp();g.say(weaponName());return;}
  if(i==6){if(order==0){if(!restaurantReady){g.say("Courier station unavailable");return;}order=1;g.say("Courier: orange marker");}else{g.say(orderText());}}
 }
 void spawn(int type){
  if(g.fallTime>0||g.mounted!=null){g.say("Dismount before spawning");return;}
  float x=0,z=0;boolean found=false;
  for(int i=0;i<24;i++){float a=g.yaw+i*45,dist=2.2f+(i/8)*.9f;x=g.pos.x+MathUtils.sinDeg(a)*dist;z=g.pos.z+MathUtils.cosDeg(a)*dist;
   if(g.blocked(x,z,.65f))continue;boolean free=true;
   for(StreetGame.Vehicle v:g.vehicles)if(v!=spawned&&Vector2.dst2(x,z,v.x,v.z)<2.2f*2.2f){free=false;break;}
   if(free){found=true;break;}
  }
  if(!found){g.say("No room to spawn");return;}
  if(spawned!=null)g.vehicles.removeValue(spawned,true);
  spawned=g.new Vehicle(x,z,g.yaw,true,false,type==0?"f4c52a":type==1?"42a7ae":"d65b45");
  spawned.type=type;if(type>0){spawned.bike=new Bike(g,type);spawned.maxSpeed=type==1?8.5f:19.5f;}
  g.vehicles.add(spawned);g.say(ITEMS[type]+" spawned");Gdx.app.log("GTArus","VEHICLE_SPAWN "+type);
 }
 void update(float dt){
  attack=Math.max(0,attack-dt);flash=Math.max(0,flash-dt);
  if(order==1&&g.mounted!=null&&g.mounted.scooter&&g.distance(restaurant.x,restaurant.y)<16){
   if(findPoint(destination,restaurant.x,restaurant.y,65,155)){
    order=2;g.say("Order collected / follow green marker");Gdx.app.log("GTArus","COURIER_PICKUP");
   }else{order=0;g.say("No delivery route");}
  }else if(order==2&&g.distance(destination.x,destination.y)<16){
   order=0;completed++;g.money+=180;g.prefs.putInteger("courier-completed",completed);g.save();g.say("Delivered +180");Gdx.app.log("GTArus","COURIER_DELIVERED");
  }
 }
 void useWeapon(){
  if(weapon==0){g.punch();return;}
  if(g.mounted!=null||g.fallTime>0||attack>0)return;
  if(weapon==1&&ammo<=0){ammo=24;g.say("Reloaded");attack=.8f;return;}
  g.smoke=false;g.beerTime=g.effectTime=0;attack=weapon==1?.34f:.48f;
  if(weapon==1){ammo--;flash=.09f;}
  StreetGame.Walker target=null;float best=weapon==1?36*36:2.1f*2.1f;
  for(StreetGame.Walker w:g.walkers){
   if(w.fall>0||w.disabled)continue;
   float dx=w.x-g.pos.x,dz=w.z-g.pos.z,d=dx*dx+dz*dz;
   if(d<=.01f||d>=best)continue;
   if((dx*MathUtils.sinDeg(g.yaw)+dz*MathUtils.cosDeg(g.yaw))/(float)Math.sqrt(d)<(weapon==1?.985f:.60f))continue;
   boolean clear=true;int steps=Math.max(1,(int)Math.ceil(Math.sqrt(d)/.8));for(int i=1;i<steps;i++)if(g.blocked(g.pos.x+dx*i/steps,g.pos.z+dz*i/steps,.08f)){clear=false;break;}
   if(clear){target=w;best=d;}
  }
  if(target!=null){g.knockWalker(target,MathUtils.sinDeg(g.yaw),MathUtils.cosDeg(g.yaw),weapon==1?1.8f:1.2f);target.disabled=true;target.fall=20;Gdx.app.log("GTArus","SANDBOX_WEAPON_HIT");}
 }
 void makeProp(){
  props.clear();propLocal.clear();if(weapon==0)return;
  if(weapon==1){prop("box","454a50",0,.025f,.064f,.035f,.055f,.16f);prop("box","292e35",0,-.035f,.025f,.032f,.09f,.045f);}
  else{prop("box","3a302a",0,0,.035f,.035f,.035f,.09f);prop("box","bfc6ce",0,0,.15f,.019f,.035f,.14f);}
 }
 void prop(String kind,String color,float x,float y,float z,float w,float h,float d){
  ModelInstance p=new ModelInstance(g.model(kind,color));props.add(p);propLocal.add(new Matrix4().setToTranslation(x,y,z).scale(w,h,d));
 }
 void draw(){
  for(ModelInstance p:scenery){Vector3 v=p.transform.getTranslation(new Vector3());if(g.distance(v.x,v.z)<100*100)g.opaque.add(p);}
  for(int i=0;i<guests.size;i++){Vector2 p=guestPos.get(i);if(g.distance(p.x,p.y)>65*65)continue;StreetAssets.Actor a=guests.get(i);a.pose("idle",g.paused?0:g.frameDt,false);a.asset.place(a.model,p.x,0,p.y,MathUtils.atan2(bar.x-p.x,bar.y-p.y)*MathUtils.radiansToDegrees,0,0);g.opaque.add(a.model);g.casters.add(a.model);}
 }
 void drawCourier(){if(order!=2||g.fallTime>0||g.first&&g.mounted==null)return;float h=g.mounted!=null?g.mounted.heading:g.facing;Vector3 p=new Vector3(g.pos.x,g.mounted!=null?g.mounted.type==0?1.15f:.99f:1.28f,g.pos.z).mulAdd(new Vector3(MathUtils.sinDeg(h),0,MathUtils.cosDeg(h)),-.36f);courierBox.transform.setToTranslation(p).rotate(Vector3.Y,h).scale(.43f,.43f,.35f);courierStripe.transform.setToTranslation(p.cpy().mulAdd(new Vector3(MathUtils.sinDeg(h),0,MathUtils.cosDeg(h)),-.18f)).rotate(Vector3.Y,h).scale(.38f,.06f,.018f);g.opaque.add(courierBox);g.opaque.add(courierStripe);}
 void drawHeld(){
  if(weapon==0||g.mounted!=null||g.fallTime>0||g.smoke||g.beerTime>0||g.effectTime>0)return;
  g.avatar.weaponPose(weapon,attack);
  Vector3 p=g.avatar.gripAnchor();
  Matrix4 base=new Matrix4().setToTranslation(p).rotate(Vector3.Y,g.first?g.yaw:g.facing);
  for(int i=0;i<props.size;i++){ModelInstance m=props.get(i);m.transform.set(base).mul(propLocal.get(i));g.opaque.add(m);}
 }
 static final class Bike {
  final Array<ModelInstance> parts=new Array<>();final Array<Matrix4> local=new Array<>();
  final StreetGame g; final int type;
  Bike(StreetGame game,int t){g=game;type=t;boolean moto=t==2;float axle=moto?.68f:.59f,rad=moto?.36f:.33f,seat=moto?.87f:.91f;String paint=moto?"d65b45":"42a7ae";
   for(int side:new int[]{-1,1}){
    float z=side*axle;part("cyl","25282b",0,rad,z,rad*2,moto?.15f:.07f,rad*2,90);part("cyl","a9afb5",0,rad,z,rad*1.52f,moto?.16f:.08f,rad*1.52f,90);
    part("cyl","41464c",0,rad,z,.13f,.19f,.13f,90);
   }
   Vector3 rear=new Vector3(0,rad,-axle),front=new Vector3(0,rad,axle),bottom=new Vector3(0,.35f,-.04f),top=new Vector3(0,seat-.10f,-.16f),steer=new Vector3(0,.84f,.40f);
   rod(rear,bottom,paint,moto?.085f:.045f);rod(rear,top,paint,.045f);rod(top,bottom,paint,.047f);rod(top,steer,paint,.05f);rod(bottom,steer,paint,.055f);
   for(int side:new int[]{-1,1})rod(new Vector3(side*.07f,front.y,front.z),new Vector3(side*.07f,.88f,.40f),"aeb5bc",.037f);
   part("box","25282b",0,seat,-.17f,moto?.23f:.16f,.085f,moto?.47f:.28f,0);
   rod(new Vector3(0,.84f,.40f),new Vector3(0,1.02f,.46f),"555c64",.04f);rod(new Vector3(-.25f,1.02f,.46f),new Vector3(.25f,1.02f,.46f),"292c30",.035f);
   if(moto){part("box","555c62",0,.48f,-.03f,.25f,.28f,.32f,0);part("box",paint,0,.76f,.06f,.23f,.23f,.38f,0);part("box",paint,0,.78f,.66f,.22f,.065f,.45f,0);}
   else{rod(new Vector3(-.18f,.36f,-.04f),new Vector3(.18f,.36f,-.04f),"757c80",.03f);}
  }
  void part(String kind,String color,float x,float y,float z,float w,float h,float d,float rz){
   ModelInstance m=new ModelInstance(g.model(kind,color));parts.add(m);local.add(new Matrix4().setToTranslation(x,y,z).rotate(Vector3.Z,rz).scale(w,h,d));
  }
  void rod(Vector3 a,Vector3 b,String color,float width){Vector3 dir=b.cpy().sub(a);float len=dir.len();ModelInstance m=new ModelInstance(g.model("cyl",color));parts.add(m);local.add(new Matrix4().setToTranslation(a.cpy().lerp(b,.5f)).rotate(new Quaternion().setFromCross(Vector3.Y,dir.nor())).scale(width,len,width));}
  void draw(float x,float y,float z,float heading,float pitch,float roll){
   Matrix4 base=new Matrix4().setToTranslation(x,y,z).rotate(Vector3.Y,heading).rotate(Vector3.X,pitch).rotate(Vector3.Z,roll);
   for(int i=0;i<parts.size;i++){ModelInstance m=parts.get(i);m.transform.set(base).mul(local.get(i));g.opaque.add(m);if(g.distance(x,z)<48*48)g.casters.add(m);}
  }
 }
}
