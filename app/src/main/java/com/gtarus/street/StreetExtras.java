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
 final Vector3 objectPosition=new Vector3(),viewForward=new Vector3(),viewRight=new Vector3();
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
  if(i<6){int next=i-3;if(next==1&&g.assets.optional(StreetAssets.OptionalModel.PISTOL)==null||next==2&&g.assets.optional(StreetAssets.OptionalModel.KNIFE)==null){g.say("Model unavailable");return;}weapon=next;makeProp();g.say(weaponName());return;}
  if(i==6){if(order==0){if(!restaurantReady){g.say("Courier station unavailable");return;}order=1;g.say("Courier: orange marker");}else{g.say(orderText());}}
 }
 void spawn(int type){
  if(g.indoors()){g.say("Exit house first");return;}
  if(type==1&&g.assets.optional(StreetAssets.OptionalModel.BICYCLE)==null||type==2&&g.assets.optional(StreetAssets.OptionalModel.PITBIKE)==null){g.say("Model unavailable");return;}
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
  spawned.type=type;if(type>0){spawned.bike=new Bike(g,type);spawned.maxSpeed=type==1?6.5f:12.0f;}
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
  if(g.indoors())return;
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
 ModelInstance held;
 void makeProp(){held=weapon==0?null:(weapon==1?g.assets.optional(StreetAssets.OptionalModel.PISTOL):g.assets.optional(StreetAssets.OptionalModel.KNIFE)).instance();}
 void draw(){
  for(ModelInstance p:scenery){p.transform.getTranslation(objectPosition);if(g.distance(objectPosition.x,objectPosition.z)<100*100)g.opaque.add(p);}
  for(int i=0;i<guests.size;i++){Vector2 p=guestPos.get(i);if(g.distance(p.x,p.y)>65*65)continue;StreetAssets.Actor a=guests.get(i);a.pose("idle",g.paused?0:g.frameDt,false);a.asset.place(a.model,p.x,0,p.y,MathUtils.atan2(bar.x-p.x,bar.y-p.y)*MathUtils.radiansToDegrees,0,0);g.opaque.add(a.model);g.casters.add(a.model);}
 }
 void drawCourier(){
  if(order!=2||g.fallTime>0||g.first&&g.mounted==null)return;
  float heading=g.mounted!=null?g.mounted.heading:g.facing;
  float height=g.mounted==null?1.28f:g.mounted.type==0?1.15f:.99f;
  viewForward.set(MathUtils.sinDeg(heading),0,MathUtils.cosDeg(heading));
  objectPosition.set(g.pos.x,height,g.pos.z).mulAdd(viewForward,-.36f);
  courierBox.transform.setToTranslation(objectPosition).rotate(Vector3.Y,heading).scale(.43f,.43f,.35f);
  objectPosition.mulAdd(viewForward,-.18f);
  courierStripe.transform.setToTranslation(objectPosition).rotate(Vector3.Y,heading).scale(.38f,.06f,.018f);
  g.opaque.add(courierBox);g.opaque.add(courierStripe);
 }
 void drawHeld(){
  if(weapon==0||g.mounted!=null||g.fallTime>0||g.smoke||g.beerTime>0||g.effectTime>0||g.spitTime>0)return;
  StreetAssets.Asset asset=weapon==1?g.assets.optional(StreetAssets.OptionalModel.PISTOL):g.assets.optional(StreetAssets.OptionalModel.KNIFE);
  if(held!=null){
   // First-person prop is camera-mounted. Do not bend the skinned sleeve toward the camera:
   // that pose was being projected at full-body scale and obscured most of the view.
   Vector3 p;
   float h,tilt;
   if(g.first){
    viewForward.set(g.cam.direction).nor();
    viewRight.set(viewForward).crs(g.cam.up).nor();
    p=objectPosition.set(g.cam.position).mulAdd(viewForward,.56f).mulAdd(viewRight,.20f).mulAdd(g.cam.up,-.18f);
    h=g.yaw;tilt=-MathUtils.clamp(g.pitch,-45,45);
   }else{
    g.avatar.weaponPose(weapon,attack);
    p=g.avatar.gripAnchor();h=g.facing;tilt=0;
   }
   // The asset's measured long axis determines its yaw correction; keep the grip at the hand/view anchor.
   float gripX=weapon==1?.12f:.065f,gripY=weapon==1?.15f:-.009f;
   held.transform.setToTranslation(p).rotate(Vector3.Y,h).rotate(Vector3.X,tilt).rotate(Vector3.Y,asset.rotation).scl(asset.scale*.86f).translate(gripX,gripY,0);
   g.opaque.add(held);
  }
 }
 static final class Bike {
  final StreetGame g;final StreetAssets.Asset asset;final StreetAssets.VehicleMesh mesh;
  Bike(StreetGame game,int t){g=game;asset=t==1?g.assets.optional(StreetAssets.OptionalModel.BICYCLE):g.assets.optional(StreetAssets.OptionalModel.PITBIKE);mesh=new StreetAssets.VehicleMesh(asset,"ffffff");}
  void draw(float x,float y,float z,float heading,float pitch,float roll){asset.matrix(mesh.transform,x,y,z,heading,pitch,roll);g.opaque.add(mesh);if(g.distance(x,z)<48*48)g.casters.add(mesh);}
 }
}
