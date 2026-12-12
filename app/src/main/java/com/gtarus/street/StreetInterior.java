package com.gtarus.street;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.g3d.ModelInstance;
import com.badlogic.gdx.math.*;
import com.badlogic.gdx.utils.Array;
import java.util.Random;

/** One reusable room; inhabitants seeded by the selected building footprint. */
final class StreetInterior {
 final StreetGame g;
 final Array<ModelInstance> room=new Array<>();
 final Array<StreetAssets.Actor> residents=new Array<>();
 final Vector3 outside=new Vector3();
 float outsideYaw,outsidePitch;
 boolean inside,furnished,hasSofa,hasTable;
 StreetMap.Building building;
 StreetInterior(StreetGame game){g=game;
  box("b7a486",0,-.09f,0,8.2f,.18f,7.2f);
  box("e1d8c6",0,1.4f,3.55f,8.2f,2.8f,.14f);
  box("e1d8c6",-4.05f,1.4f,0,.14f,2.8f,7.1f);
  box("e1d8c6",4.05f,1.4f,0,.14f,2.8f,7.1f);
  box("d8cbb5",-2.45f,1.4f,-3.55f,3.2f,2.8f,.14f);
  box("d8cbb5",2.45f,1.4f,-3.55f,3.2f,2.8f,.14f);
  box("806d57",0,1.15f,-3.54f,1.6f,2.3f,.11f);
  box("887d6e",0,2.69f,-3.55f,1.6f,.22f,.14f);
  box("cec7ae",0,2.86f,0,8.2f,.12f,7.2f);
  box("8b6a48",0,.08f,3.42f,7.95f,.16f,.12f);
  box("8b6a48",-3.92f,.08f,0,.12f,.16f,7);
  box("8b6a48",3.92f,.08f,0,.12f,.16f,7);
  box("9faeb4",-2.1f,1.75f,3.45f,1.65f,.92f,.03f);
  box("f6f1dc",0,.009f,1.0f,2.3f,.018f,2.6f);

 }
 void box(String color,float x,float y,float z,float w,float h,float d){g.part(room,"box",color,x,y,z,w,h,d);}
 boolean furnish(StreetAssets.OptionalModel key,float x,float y,float z,float heading){
  StreetAssets.Asset asset=g.assets.optional(key);if(asset==null)return false;
  ModelInstance model=asset.instance();asset.place(model,x,y,z,heading,0,0);room.add(model);return true;
 }
 StreetMap.Building nearby(){
  if(g.city==null)return null;
  float best=2.2f*2.2f;StreetMap.Building hit=null;int cx=StreetMap.cell(g.pos.x),cz=StreetMap.cell(g.pos.z);
  for(int x=cx-1;x<=cx+1;x++)for(int z=cz-1;z<=cz+1;z++){
   Array<StreetMap.Building> bs=g.city.collisionTiles.get(StreetMap.key(x,z));if(bs==null)continue;
   for(int n=0;n<bs.size;n++){StreetMap.Building b=bs.get(n);float[] p=b.p;for(int i=0,j=p.length-2;i<p.length;j=i,i+=2){float dx=p[i]-p[j],dz=p[i+1]-p[j+1],den=dx*dx+dz*dz;if(den<.0001f)continue;float t=MathUtils.clamp(((g.pos.x-p[j])*dx+(g.pos.z-p[j+1])*dz)/den,0,1);float d=Vector2.dst2(g.pos.x,g.pos.z,p[j]+dx*t,p[j+1]+dz*t);if(d<best){best=d;hit=b;}}}
  }return hit;
 }
 void toggle(){
  if(inside){leave();return;}
  if(g.mounted!=null||g.fallTime>0||!g.grounded){g.say("Enter on foot");return;}
  StreetMap.Building b=nearby();if(b==null){g.say("Stand near a house wall");return;}
  if(!furnished){
   hasSofa=furnish(StreetAssets.OptionalModel.SOFA,-2.35f,0,1.95f,90);
   hasTable=furnish(StreetAssets.OptionalModel.TABLE,-.9f,0,1.2f,0);
   furnished=true;
  }
  building=b;g.puffs.clear();outside.set(g.pos);outsideYaw=g.yaw;outsidePitch=g.pitch;inside=true;
  residents.clear();Random r=new Random(Float.floatToIntBits(b.minX)*31L+Float.floatToIntBits(b.minZ));
  int count=1+r.nextInt(3);for(int i=0;i<count;i++){StreetAssets.Actor a=g.assets.new Actor(r.nextBoolean()?g.assets.human:g.assets.woman);a.tint(.22f+r.nextFloat()*.62f,.22f+r.nextFloat()*.52f,.25f+r.nextFloat()*.48f);if(r.nextBoolean())a.skinTone(.60f+r.nextFloat()*.4f);if(r.nextInt(5)==0)a.older();residents.add(a);}
  g.pos.set(0,0,-2.5f);g.yaw=g.facing=0;g.pitch=0;g.moveX=g.moveZ=0;g.cameraSnap=true;g.clearInput();g.say("House / HOME to exit");Gdx.app.log("GTArus","HOUSE_ENTER "+count);
 }
 void leave(){if(!inside)return;inside=false;g.puffs.clear();g.pos.set(outside);g.yaw=g.facing=outsideYaw;g.pitch=outsidePitch;g.moveX=g.moveZ=0;g.playerRag=null;g.fallTime=0;g.grounded=true;g.airY=g.airV=0;g.avatar.resetAfterRagdoll();g.cameraSnap=true;g.clearInput();residents.clear();g.say("Outside");Gdx.app.log("GTArus","HOUSE_EXIT");}
 boolean blocked(float x,float z,float radius){if(Math.abs(x)>3.96f-radius||Math.abs(z)>3.45f-radius)return true;
  if(hasSofa&&Math.abs(x+2.35f)<.60f+radius&&Math.abs(z-1.95f)<1.17f+radius)return true;
  if(hasTable&&Math.abs(x+.9f)<.64f+radius&&Math.abs(z-1.2f)<.38f+radius)return true;
  return false;
 }
 void draw(){
  g.opaque.addAll(room);
  for(int i=0;i<residents.size;i++){StreetAssets.Actor a=residents.get(i);float x=1.65f+(i%2)*.75f,z=1.7f-i*1.35f;a.pose("idle",g.paused?0:g.frameDt,false);a.asset.place(a.model,x,0,z,MathUtils.atan2(g.pos.x-x,g.pos.z-z)*MathUtils.radiansToDegrees,0,0);g.opaque.add(a.model);}
 }
}
