package com.gtarus.street;

import com.badlogic.gdx.*;
import com.badlogic.gdx.graphics.*;
import com.badlogic.gdx.graphics.g2d.*;
import com.badlogic.gdx.graphics.g3d.*;
import com.badlogic.gdx.graphics.g3d.attributes.ColorAttribute;
import com.badlogic.gdx.graphics.g3d.environment.DirectionalLight;
import com.badlogic.gdx.graphics.g3d.utils.ModelBuilder;
import com.badlogic.gdx.graphics.glutils.ShapeRenderer;
import com.badlogic.gdx.math.*;
import com.badlogic.gdx.utils.Array;
import java.util.*;

public final class StreetGame extends ApplicationAdapter {
 static final float STEP=48, LIMIT=167, W=960,H=440;
 static final long ATTR=VertexAttributes.Usage.Position|VertexAttributes.Usage.Normal;
 final Random rng=new Random(104);
 final Array<Model> models=new Array<>();
 final Array<ModelInstance> pieces=new Array<>();
 final Array<ModelCache> chunks=new Array<>();
 final Array<float[]> solid=new Array<>();
 final Array<Vehicle> vehicles=new Array<>();
 final Array<Walker> walkers=new Array<>();
 final Array<Puff> puffs=new Array<>();
 final HashMap<String,Model> palette=new HashMap<>();
 PerspectiveCamera cam; Environment env; ModelBatch renderer; ShapeRenderer ui; SpriteBatch sprites; BitmapFont font;
 final Matrix4 hud=new Matrix4().setToOrtho2D(0,0,W,H);
 final Vector3 pos=new Vector3(3,0,9), cameraTarget=new Vector3();
 float yaw=0,pitch=0, facing=0, elapsed=0, joyX,joyY,jumpTime=0,fx=0,smokeClock=0,score=0,noticeTime=0;
 int joy=-1,look=-1; float lastX,lastY; boolean first=false,smoke=false; Vehicle mounted;
 String notice="Explore the city";
 Preferences prefs;
 int money=500, cigarettes=12, mission=0, tricks=0, deliveries=0;
 boolean paused=false, night=false, highQuality=true;
 float saveClock=0, smokeLeft=0, missionX=24, missionZ=24, missionCooldown=0, comboTimer=0;
 int combo=0, trickKind=0;
 ModelInstance marker, shadow, moon;
 DirectionalLight sunlight;
 final Color sky=new Color();
 final String[] objectives={"Visit the skate park","Perform 3 scooter tricks","Drive to the gas station","Deliver to the warehouse"};
 float distance(float x,float z){return Vector2.dst2(pos.x,pos.z,x,z);}
 void save(){
  prefs.putInteger("money",money).putInteger("cigarettes",cigarettes).putInteger("mission",mission).putInteger("tricks",tricks).putInteger("deliveries",deliveries).putFloat("score",score).putBoolean("night",night).putBoolean("quality",highQuality).flush();
 }
 void restore(){
  prefs=Gdx.app.getPreferences("street-sandbox-v2");money=prefs.getInteger("money",500);cigarettes=prefs.getInteger("cigarettes",12);mission=prefs.getInteger("mission",0)%4;tricks=prefs.getInteger("tricks",0);deliveries=prefs.getInteger("deliveries",0);score=prefs.getFloat("score",0);night=prefs.getBoolean("night",false);highQuality=prefs.getBoolean("quality",true);missionTarget();
 }
 void missionTarget(){
  switch(mission){case 0:case 1:missionX=24;missionZ=24;break;case 2:missionX=-24;missionZ=17;break;default:missionX=109;missionZ=35;}
 }
 void completeMission(){
  money+=250;mission=(mission+1)%4;tricks=0;deliveries++;missionTarget();missionCooldown=2;say("Mission complete! +250");save();
 }
 void interact(){
  if(distance(-24,17)<100){if(money>=50){money-=50;cigarettes+=10;say("Shop: +10 cigarettes / -50");save();}else say("Not enough cash");}
  else if(distance(24,24)<225){fx=9;say("Cartoon party effect");}
  else if(distance(missionX,missionZ)<100 && mission==3)completeMission();
  else say("Visit the gas station shop or skate park");
 }
 void toggleSmoke(){
  if(smoke){smoke=false;return;}
  if(cigarettes<=0){say("No cigarettes. Visit the shop.");return;}
  cigarettes--;smoke=true;smokeLeft=18;save();say("Smoke animation ON");
 }
 class Vehicle {
  float x,z,heading,speed,lane; int type=0; float maxSpeed=24; boolean scooter,traffic; Array<ModelInstance> body=new Array<>();
  Vehicle(float x,float z,float heading,boolean scooter,boolean traffic,String paint){
   this.x=x;this.z=z;this.heading=heading;this.scooter=scooter;this.traffic=traffic;lane=x;
   if(scooter){
    part(body,"box","344047",0,.23f,0,.32f,.14f,1.15f);
    part(body,"box",paint,0,.74f,.43f,.09f,.95f,.09f);
    part(body,"box","20252b",0,1.2f,.43f,.52f,.075f,.075f);
    part(body,"sphere","1a2026",0,.18f,.49f,.12f,.33f,.33f);
    part(body,"sphere","1a2026",0,.18f,-.49f,.12f,.33f,.33f);
    part(body,"box","ecf9e4",0,.88f,.49f,.11f,.11f,.08f);
   }else{
    part(body,"box",paint,0,.62f,0,1.85f,.65f,3.8f);
    part(body,"box","263e50",0,1.14f,-.15f,1.58f,.65f,2.1f);
    part(body,"box",paint,0,1.48f,-.15f,1.55f,.13f,1.9f);
    for(int a:new int[]{-1,1})for(int b:new int[]{-1,1})
     part(body,"sphere","20262b",a*.91f,.38f,b*1.25f,.35f,.7f,.7f);
    for(int a:new int[]{-1,1}){
     part(body,"box","fff6d9",a*.61f,.69f,1.92f,.38f,.19f,.07f);
     part(body,"box","dd3c36",a*.61f,.65f,-1.92f,.4f,.19f,.07f);
    }
    part(body,"box","202a31",0,.36f,1.94f,1.7f,.16f,.12f);
    type=Math.floorMod(paint.hashCode(),3);maxSpeed=type==1?29:type==2?19:24;
    if(type==1){part(body,"box",paint,0,1.12f,-1.7f,1.75f,.1f,.35f);part(body,"box","202a31",0,.28f,1.96f,1.8f,.14f,.17f);}
    if(type==2){part(body,"box",paint,0,1.22f,-.85f,1.85f,1.15f,1.9f);part(body,"box","303d47",0,1.35f,-1.82f,1.45f,.68f,.08f);}
    for(int a:new int[]{-1,1})for(int b:new int[]{-1,1})part(body,"sphere","9ca7a9",a*1.10f,.38f,b*1.25f,.07f,.38f,.38f);
    part(body,"box","eee6d0",0,.58f,-1.955f,.48f,.16f,.04f);
   }
  }
  void draw(float lift,float tilt){
   drawParts(body,x,lift,z,heading,tilt,0);
  }
 }
 class Walker {
  float x,z,heading,phase; Array<ModelInstance> body=new Array<>();
  Walker(float x,float z,String shirt){this.x=x;this.z=z;heading=rng.nextInt(4)*90;phase=rng.nextFloat()*6;person(body,shirt);}
 }
 class Puff { float x,y,z,t; ModelInstance inst; Puff(float x,float y,float z){this.x=x;this.y=y;this.z=z;inst=new ModelInstance(model("sphere","d1d9d9"));} }

 final Array<ModelInstance> player=new Array<>();
 ModelInstance cigarette;
 @Override public void create(){
  renderer=new ModelBatch();ui=new ShapeRenderer();sprites=new SpriteBatch();font=new BitmapFont();font.getData().setScale(1.05f);
  cam=new PerspectiveCamera(72,Gdx.graphics.getWidth(),Gdx.graphics.getHeight());cam.near=.12f;cam.far=190;
  env=new Environment();env.set(new ColorAttribute(ColorAttribute.AmbientLight,.66f,.69f,.75f,1));env.add(sunlight=new DirectionalLight().set(.9f,.85f,.72f,-.45f,-1,-.35f));
  env.set(new ColorAttribute(ColorAttribute.Fog,.63f,.78f,.88f,1));
  Gdx.app.log("GTArus","Creating city");world();Gdx.app.log("GTArus","City created");person(player,"f0ad43");cigarette=new ModelInstance(model("box","f5e9d2"));marker=new ModelInstance(model("cyl","f5c64c"));shadow=new ModelInstance(model("sphere","384a3e"));restore();
  Gdx.input.setInputProcessor(new InputAdapter(){
   @Override public boolean touchDown(int sx,int sy,int pointer,int button){
    float x=ux(sx),y=uy(sy);
    if(paused){if(x>W/2-150&&x<W/2+150){if(y>235){paused=false;}else if(y>170){night=!night;save();}else if(y>105){highQuality=!highQuality;save();}else if(y>40){pos.set(3,0,9);mounted=null;paused=false;save();}}return true;}
    if(x>450&&x<550&&y>H-55){paused=true;joy=look=-1;joyX=joyY=0;save();return true;}
    if(x>W-370&&x<W-190&&y<75){interact();return true;}
    if(x>W-180 && y<210){
     if(y<78){ride();return true;} if(y<145){trick();return true;} toggleSmoke();return true;
    }
    if(x>W-180 && y>H-76){first=!first;return true;}
    if(x>W-180 && y>H-140){fx=9;say("Cartoon effect!");return true;}
    if(x<250 && y<230 && joy<0){joy=pointer;joystick(x,y);return true;}
    if(look<0){look=pointer;lastX=x;lastY=y;}return true;
   }
   @Override public boolean touchDragged(int sx,int sy,int p){
    float x=ux(sx),y=uy(sy);
    if(paused)return true;
    if(p==joy)joystick(x,y);
    else if(p==look){yaw-= (x-lastX)*.27f;pitch=Arcade.clamp(pitch+(y-lastY)*.18f,-32,45);lastX=x;lastY=y;}
    return true;
   }
   @Override public boolean touchUp(int x,int y,int p,int b){release(p);return true;}
   @Override public boolean touchCancelled(int x,int y,int p,int b){release(p);return true;}
  });
  say("STREET SANDBOX / Find a scooter");
 }
 float ux(float x){return x*W/Gdx.graphics.getWidth();} float uy(float y){return H-y*H/Gdx.graphics.getHeight();}
 void joystick(float x,float y){joyX=(x-105)/64;joyY=(y-98)/64;float m=(float)Math.sqrt(joyX*joyX+joyY*joyY);if(m>1){joyX/=m;joyY/=m;}}
 void release(int p){if(p==joy){joy=-1;joyX=joyY=0;}if(p==look)look=-1;}
 void say(String s){notice=s;noticeTime=3.5f;}
 Model model(String kind,String hex){
  String key=kind+hex;Model m=palette.get(key);if(m!=null)return m;
  Material mat=new Material(ColorAttribute.createDiffuse(Color.valueOf(hex)));ModelBuilder mb=new ModelBuilder();
  if(kind.equals("sphere"))m=mb.createSphere(1,1,1,10,8,mat,ATTR);
  else if(kind.equals("cone"))m=mb.createCone(1,1,1,8,mat,ATTR);
  else if(kind.equals("cyl"))m=mb.createCylinder(1,1,1,10,mat,ATTR);
  else m=mb.createBox(1,1,1,mat,ATTR);
  models.add(m);palette.put(key,m);return m;
 }
 void part(Array<ModelInstance> arr,String kind,String color,float x,float y,float z,float w,float h,float d){
  ModelInstance a=new ModelInstance(model(kind,color));a.transform.setToTranslation(x,y,z).scale(w,h,d);arr.add(a);
 }
 void box(String c,float x,float y,float z,float w,float h,float d){part(pieces,"box",c,x,y,z,w,h,d);}
 void tree(float x,float z,boolean pine){
  part(pieces,"cyl","77553b",x,1.45f,z,.38f,2.9f,.38f);
  if(pine){part(pieces,"cone","235f43",x,3.7f,z,3.4f,5.4f,3.4f);part(pieces,"cone","36784c",x,5.5f,z,2.4f,3.8f,2.4f);}
  else part(pieces,"sphere","579047",x,3.25f,z,3.6f,3.7f,3.6f);
 }
 void cache(){if(pieces.size==0)return;ModelCache c=new ModelCache();c.begin();for(ModelInstance a:pieces)c.add(a);c.end();chunks.add(c);pieces.clear();}
 void building(float x,float z,float w,float d,int floors,String color){
  float h=floors*3.1f;box(color,x,h/2,z,w,h,d);box("414c55",x,h+.15f,z,w+.45f,.3f,d+.45f);
  for(int f=0;f<floors;f++)for(float a=-w/2+1.4f;a<w/2-0.8f;a+=2.6f){
   box("30495a",x+a,f*3.1f+1.8f,z+d/2+.03f,1.4f,1.5f,.07f);
   box("91b7c5",x+a,f*3.1f+2.35f,z+d/2+.08f,1.4f,.2f,.04f);
   box("354c59",x+a,f*3.1f+1.8f,z-d/2-.03f,1.4f,1.5f,.07f);
  }
  for(int f=0;f<floors;f++)for(float a=-d/2+1.4f;a<d/2-0.8f;a+=2.8f){
   box("354c59",x+w/2+.03f,f*3.1f+1.8f,z+a,.07f,1.5f,1.4f);
   box("354c59",x-w/2-.03f,f*3.1f+1.8f,z+a,.07f,1.5f,1.4f);
  }
  box("26343d",x,1.15f,z+d/2+.06f,1.15f,2.3f,.1f);
  solid.add(new float[]{x,z,w,d});
 }
 void house(float x,float z,String c){
  building(x,z,10,9,1,c);
  part(pieces,"cone","586270",x,4.0f,z,13,2,12);
  box("c7c3af",x,.08f,z+7,2.3f,.15f,5);
 }
 void world(){
  box("77a05a",0,-.24f,0,360,.4f,360);
  for(int i=-3;i<=3;i++){
   float p=i*STEP;
   box("4b535d",p,-.02f,0,9,.15f,336);box("4b535d",0,-.015f,p,336,.15f,9);
   for(int side:new int[]{-1,1}){
    box("c6c8c0",p+side*5.7f,.06f,0,2.3f,.14f,336);
    box("c6c8c0",0,.06f,p+side*5.7f,336,.14f,2.3f);
   }
   for(int j=-3;j<3;j++){
    float center=(j+.5f)*STEP;
    for(int n=-3;n<=3;n++){
     float q=center+n*4.5f;box("e4c35d",p,.075f,q,.13f,.018f,2.1f);box("e4c35d",q,.08f,p,2.1f,.018f,.13f);
    }
    box("a2aab0",p+6.6f,2.6f,center,.15f,5.2f,.15f);
    box("bfc9c9",p+5.9f,5.15f,center,1.5f,.13f,.32f);
   }
   cache();
  }
  for(int i=-3;i<3;i++)for(int j=-3;j<3;j++){
   float x=(i+.5f)*STEP,z=(j+.5f)*STEP;
   if(i==0 && j==0){ // central plaza and skate park
    box("aeb8b7",x,.08f,z,30,.16f,30);
    for(int a=-1;a<=1;a++){
     ModelInstance ramp=new ModelInstance(model("box","76888e"));ramp.transform.setToTranslation(x+a*8,.6f,z-8).rotate(Vector3.X,16).scale(4,.25f,5);pieces.add(ramp);
     box("7a8790",x+a*8,.18f,z+7,4,.36f,3);
    }
    box("5a646e",x,1,z,7,.12f,.2f);
    for(int a:new int[]{-1,1})box("5a646e",x+a*3,0.5f,z,.16f,1,.16f);
   } else if(i==-1 && j==0){ // gas station
    building(x,z+9,21,10,1,"f1e8c5");
    box("e2e8e4",x,4.3f,z-7,25,.5f,12);
    box("198e7d",x,4.58f,z-1,25,.4f,.35f);
    for(int a:new int[]{-1,1}){box("e5e9e9",x+a*10,2,z-7,.6f,4,.6f);box("dd493e",x+a*4,1,z-7,.8f,2,.8f);}
    box("b7beb8",x,.04f,z-7,29,.12f,19);
   } else if(Math.abs(i)<2 && Math.abs(j)<2){
    building(x-8,z-8,12,12,3+rng.nextInt(4),"b78373");
    building(x+9,z+8,15,12,2+rng.nextInt(4),"c9c4ad");
    box("90989a",x,.035f,z,30,.08f,30);
   }else if(i==2 && j>=0){
    building(x,z,28,21,1,"82929e");box("55656d",x,1.5f,z+10.55f,8,3,.1f);
   }else{
    house(x-9,z-9,"d7c8ac");house(x+9,z+9,"a9c8c8");
    box("e3e1cf",x,.65f,z,27,1.3f,.15f);solid.add(new float[]{x,z,27,.15f});
   }
   for(int k=0;k<4;k++)tree(x+(k%2==0?-17:17),z+(k<2?-17:17),rng.nextBoolean());
   cache();
  }
  vehicles.add(new Vehicle(5,8,0,true,false,"3ddfc2"));
  vehicles.add(new Vehicle(7,13,0,true,false,"edb43d"));
  vehicles.add(new Vehicle(-3,12,180,false,false,"c8433d"));
  vehicles.add(new Vehicle(-3,-8,180,false,false,"487caf"));
  vehicles.add(new Vehicle(5,44,0,true,false,"c057ef"));vehicles.add(new Vehicle(-5,47,0,true,false,"e4dcdd"));vehicles.add(new Vehicle(51,5,90,false,false,"6c675d"));vehicles.add(new Vehicle(-45,-5,90,false,false,"e4ac38"));
  for(int i=0;i<16;i++){
   float lane=(i%7-3)*STEP+(i%2==0?2.3f:-2.3f);
   vehicles.add(new Vehicle(lane,-145+i*17,i%2==0?0:180,false,true,new String[]{"c65e4c","e4e6df","4381b2","d6b15c"}[i%4]));
  }
  for(int i=0;i<24;i++)walkers.add(new Walker((i%7-3)*STEP+6.3f,-140+i*11.4f,new String[]{"5290bc","d09b57","6b8c5b","ad6680"}[i%4]));
 }
 void person(Array<ModelInstance> b,String shirt){
  part(b,"box","2e405b",-.15f,.47f,0,.23f,.84f,.25f);part(b,"box","2e405b",.15f,.47f,0,.23f,.84f,.25f);
  part(b,"box","eeeeea",-.15f,.08f,.1f,.25f,.16f,.38f);part(b,"box","eeeeea",.15f,.08f,.1f,.25f,.16f,.38f);
  part(b,"box",shirt,0,1.08f,0,.62f,.72f,.33f);
  part(b,"sphere","c99b79",0,1.65f,0,.43f,.49f,.44f);
  part(b,"sphere","47362e",0,1.79f,-.025f,.44f,.24f,.43f);
  part(b,"box",shirt,-.42f,1.14f,0,.19f,.48f,.23f);part(b,"box",shirt,.42f,1.14f,0,.19f,.48f,.23f);
  part(b,"sphere","c99b79",-.42f,.83f,0,.19f,.22f,.2f);part(b,"sphere","c99b79",.42f,.83f,0,.19f,.22f,.2f);
 }
 final Vector3 local=new Vector3(), scale=new Vector3();
 final Matrix4 root=new Matrix4(), temporary=new Matrix4();
 void drawParts(Array<ModelInstance> b,float x,float y,float z,float h,float tilt,float stride){
  root.setToTranslation(x,y,z).rotate(Vector3.Y,h).rotate(Vector3.X,tilt);
  for(int i=0;i<b.size;i++){
   ModelInstance a=b.get(i);temporary.set(a.transform);a.transform.getTranslation(local);a.transform.getScale(scale);
   if(b.size==11 && (i<4||i>=7))local.z+=(i%2==0?1:-1)*stride;
   a.transform.set(root).translate(local).scale(scale.x,scale.y,scale.z);
   renderer.render(a,env);a.transform.set(temporary);
  }
 }
 boolean blocked(float x,float z,float radius){
  if(Math.abs(x)>LIMIT||Math.abs(z)>LIMIT)return true;
  for(float[] b:solid)if(Arcade.intersects(x,z,radius,b[0],b[1],b[2],b[3]))return true;
  return false;
 }
 boolean vehicleBlocked(Vehicle self,float x,float z){
  for(int i=0;i<vehicles.size;i++){
   Vehicle v=vehicles.get(i);
   if(v!=self&&Vector2.dst2(x,z,v.x,v.z)<(self.scooter?1.1f:3.1f))return true;
  }
  return false;
 }
 void ride(){
  if(mounted!=null){float ex=mounted.x+2.2f,ez=mounted.z;if(blocked(ex,ez,.35f)){ex=mounted.x-2.2f;if(blocked(ex,ez,.35f))return;}pos.set(ex,0,ez);mounted.speed=0;mounted=null;say("On foot");return;}
  Vehicle nearest=null;float best=16;
  for(Vehicle v:vehicles){float d=Vector2.dst2(pos.x,pos.z,v.x,v.z);if(d<best){best=d;nearest=v;}}
  if(nearest==null){say("Move closer to a vehicle");return;}
  mounted=nearest;mounted.traffic=false;pos.set(mounted.x,0,mounted.z);yaw=mounted.heading;say(mounted.scooter?"Electric scooter":"Car");
 }
 void trick(){if(jumpTime>0)return;if(mounted!=null&&!mounted.scooter){say("Scooters only");return;}jumpTime=.8f;if(mounted!=null){combo=comboTimer>0?Math.min(combo+1,5):1;comboTimer=4;trickKind=(trickKind+1)%3;int points=100*combo;score+=points;money+=points/10;tricks++;say(new String[]{"BUNNY HOP","TAILWHIP","180 SPIN"}[trickKind]+" +"+points);save();}}
 void update(float dt){
  if(paused)return;
  elapsed+=dt;comboTimer=Math.max(0,comboTimer-dt);missionCooldown=Math.max(0,missionCooldown-dt);
  if(smoke){smokeLeft-=dt;if(smokeLeft<=0)smoke=false;}
  if(missionCooldown==0){
   if(mission==0&&distance(missionX,missionZ)<100)completeMission();
   else if(mission==1&&tricks>=3)completeMission();
   else if(mission==2&&mounted!=null&&!mounted.scooter&&distance(missionX,missionZ)<144)completeMission();
   else if(mission==3&&distance(missionX,missionZ)<100)completeMission();
  }
  saveClock+=dt;if(saveClock>20){saveClock=0;save();}
  noticeTime=Math.max(0,noticeTime-dt);fx=Math.max(0,fx-dt);jumpTime=Math.max(0,jumpTime-dt);
  if(mounted==null){
   float dx=MathUtils.sinDeg(yaw)*joyY+MathUtils.cosDeg(yaw)*joyX;
   float dz=MathUtils.cosDeg(yaw)*joyY-MathUtils.sinDeg(yaw)*joyX;
   if(Math.abs(dx)+Math.abs(dz)>.02f)facing=MathUtils.atan2(dx,dz)*MathUtils.radiansToDegrees;
   if(!blocked(pos.x+dx*5*dt,pos.z,.35f))pos.x+=dx*5*dt;
   if(!blocked(pos.x,pos.z+dz*5*dt,.35f))pos.z+=dz*5*dt;
  }else{
   Vehicle v=mounted;float max=v.scooter?12:v.maxSpeed;
   v.speed=Arcade.approach(v.speed,joyY>=0?joyY*max:joyY*max*.35f,dt*(v.scooter?13:9));
   v.heading+=joyX*dt*(v.scooter?95:58)*Arcade.clamp(Math.abs(v.speed)/2,.18f,1)*(v.speed<0?-1:1);
   float nx=v.x+MathUtils.sinDeg(v.heading)*v.speed*dt,nz=v.z+MathUtils.cosDeg(v.heading)*v.speed*dt;
   if(!blocked(nx,nz,v.scooter?.35f:1.35f)&&!vehicleBlocked(v,nx,nz)){v.x=nx;v.z=nz;}else{v.speed*=-.2f;}
   pos.set(v.x,0,v.z);facing=v.heading;
   if(look<0)yaw+=MathUtils.sinDeg(v.heading-yaw)*dt*100;
  }
  for(int i=0;i<vehicles.size;i++){
   Vehicle v=vehicles.get(i);if(!v.traffic)continue;
   float next=v.z+MathUtils.cosDeg(v.heading)*7*dt;
   if(!vehicleBlocked(v,v.x,next))v.z=next;
   if(v.z>LIMIT)v.z=-LIMIT;if(v.z<-LIMIT)v.z=LIMIT;
  }
  for(Walker w:walkers){w.phase+=dt*6;w.z+=MathUtils.cosDeg(w.heading)*dt*1.35f;if(w.z>160||w.z<-160){w.z=Arcade.clamp(w.z,-159,159);w.heading+=180;}if(Math.abs(MathUtils.cosDeg(w.heading))<.5f)w.heading=0;}
  if(smoke && (mounted==null||mounted.scooter)){smokeClock+=dt;if(smokeClock>.11f){smokeClock=0;if(puffs.size<35)puffs.add(new Puff(pos.x+MathUtils.sinDeg(facing)*.3f,1.75f,pos.z+MathUtils.cosDeg(facing)*.3f));}}
  for(int i=puffs.size-1;i>=0;i--){Puff p=puffs.get(i);p.t+=dt;p.y+=dt*.8f;p.x+=dt*.25f;if(p.t>1.3f)puffs.removeIndex(i);}
 }
 float lift(){return jumpTime>0?MathUtils.sin(MathUtils.PI*jumpTime/.8f)*1.0f:0;}
 void camera(float dt){
  float a=yaw+(fx>0?MathUtils.sin(elapsed*3)*6:0);
  float distance=first?.08f:(mounted!=null&&!mounted.scooter?8:5.5f);
  float y=first?(mounted!=null&&!mounted.scooter?1.45f:1.8f):3.1f+pitch*.035f;
  float cx=pos.x-MathUtils.sinDeg(a)*distance,cz=pos.z-MathUtils.cosDeg(a)*distance;
  if(!first){for(int i=0;i<8&&blocked(cx,cz,.2f);i++){distance*=.75f;cx=pos.x-MathUtils.sinDeg(a)*distance;cz=pos.z-MathUtils.cosDeg(a)*distance;}}
  cameraTarget.set(cx,y+lift(),cz);cam.position.lerp(cameraTarget,Math.min(1,dt*15));
  cam.up.set(Vector3.Y);cam.lookAt(pos.x+MathUtils.sinDeg(a)*5,first?y+pitch*.08f+lift():1.25f+pitch*.05f,pos.z+MathUtils.cosDeg(a)*5);
  cam.fieldOfView=fx>0?72+MathUtils.sin(elapsed*5)*11:72;cam.update();
 }
 int renderedFrames=0;
 @Override public void render(){
  float dt=Math.min(.05f,Gdx.graphics.getDeltaTime());update(dt);camera(dt);
  Gdx.gl.glViewport(0,0,Gdx.graphics.getBackBufferWidth(),Gdx.graphics.getBackBufferHeight());
  float light=night?.28f:.93f;
  sky.set(night?.08f:.63f,night?.13f:.78f,night?.24f:.88f,1);
  sunlight.color.set(light,light*.95f,night?.42f:light*.85f,1);
  ((ColorAttribute)env.get(ColorAttribute.AmbientLight)).color.set(night?.24f:.66f,night?.28f:.69f,night?.42f:.75f,1);
  ((ColorAttribute)env.get(ColorAttribute.Fog)).color.set(sky);
  cam.far=highQuality?190:110;cam.update();
  Gdx.gl.glClearColor(sky.r,sky.g,sky.b,1);Gdx.gl.glClear(GL20.GL_COLOR_BUFFER_BIT|GL20.GL_DEPTH_BUFFER_BIT);
  renderer.begin(cam);
  for(ModelCache c:chunks)renderer.render(c,env);
  marker.transform.setToTranslation(missionX,.16f,missionZ).scale(3,.14f,3);renderer.render(marker,env);
  for(Vehicle v:vehicles)if(Vector2.dst2(pos.x,pos.z,v.x,v.z)<130*130 && !(first&&v==mounted&&!v.scooter))
   v.draw(v==mounted?lift():0,v==mounted&&v.scooter?Arcade.trickAngle(jumpTime/.8f):0);
  for(Walker w:walkers)if(Vector2.dst2(pos.x,pos.z,w.x,w.z)<80*80)drawParts(w.body,w.x,0,w.z,w.heading,0,MathUtils.sin(w.phase)*.15f);
  if(!first&&(mounted==null||mounted.scooter))drawParts(player,pos.x,lift()+(mounted==null?0:.18f),pos.z,facing,0,mounted==null?MathUtils.sin(elapsed*10)*.13f*Math.min(1,Math.abs(joyX)+Math.abs(joyY)):0);
  if(smoke&&!first&&(mounted==null||mounted.scooter)){
   cigarette.transform.setToTranslation(pos.x+MathUtils.sinDeg(facing)*.26f,1.61f+lift(),pos.z+MathUtils.cosDeg(facing)*.26f).rotate(Vector3.Y,facing).scale(.035f,.035f,.22f);
   renderer.render(cigarette,env);
  }
  for(Puff p:puffs){float s=.09f+p.t*.21f;p.inst.transform.setToTranslation(p.x,p.y,p.z).scale(s,s,s);renderer.render(p.inst,env);}
  renderer.end();drawHud();if(++renderedFrames==30)Gdx.app.log("GTArus","FIRST_30_FRAMES_OK");
 }
 void panel(float x,float y,float w,float h){ui.setColor(.055f,.08f,.11f,.76f);ui.rect(x,y,w,h);}
 void button(float y){panel(W-164,y,148,55);ui.setColor(.2f,.8f,.7f,.85f);ui.rect(W-164,y,3,55);}
 void drawHud(){
  Gdx.gl.glDisable(GL20.GL_DEPTH_TEST);Gdx.gl.glEnable(GL20.GL_BLEND);Gdx.gl.glBlendFunc(GL20.GL_SRC_ALPHA,GL20.GL_ONE_MINUS_SRC_ALPHA);
  ui.setProjectionMatrix(hud);ui.begin(ShapeRenderer.ShapeType.Filled);
  if(fx>0){ui.setColor(.65f,.2f,.9f,.12f+(MathUtils.sin(elapsed*8)+1)*.025f);ui.rect(0,0,W,H);}
  panel(15,H-112,170,96);panel(198,H-73,245,57);panel(450,H-54,100,38);panel(W-366,16,176,55);
  ui.setColor(.22f,.35f,.39f,.9f);ui.circle(105,98,66,40);ui.setColor(.63f,.82f,.81f,.86f);ui.circle(105+joyX*46,98+joyY*46,23,24);
  for(float y:new float[]{16,83,150,H-72,H-139})button(y);
  panel(W-350,H-128,118,112);
  ui.setColor(.48f,.57f,.56f,1);for(int i=-3;i<=3;i++){float u=i*48/336*100;ui.rect(W-291+u,H-122,2,100);ui.rect(W-342,H-72+u,100,2);}
  ui.setColor(.35f,1,.77f,1);ui.circle(W-291+pos.x/336*100,H-72+pos.z/336*100,3.5f,12);
  ui.setColor(1,.75f,.2f,1);ui.circle(W-291+missionX/336*100,H-72+missionZ/336*100,3.8f,12);
  if(paused){ui.setColor(.025f,.045f,.06f,.96f);ui.rect(W/2-170,35,340,330);for(int i=0;i<4;i++){panel(W/2-150,48+i*65,300,55);}}
  ui.end();sprites.setProjectionMatrix(hud);sprites.begin();
  font.setColor(Color.WHITE);font.draw(sprites,"GTARUS / STREET",26,H-29);
  font.draw(sprites,mounted==null?"ON FOOT":mounted.scooter?"E-SCOOTER":"CAR",26,H-53);
  font.draw(sprites,(mounted==null?0:Math.round(Math.abs(mounted.speed)*3.6f))+" km/h  |  "+Gdx.graphics.getFramesPerSecond()+" FPS",26,H-76);
  font.draw(sprites,"$"+money+" | STUNT "+(int)score,26,H-97);
  font.draw(sprites,noticeTime>0?notice:objectives[mission],208,H-29);
  font.draw(sprites,objectives[mission]+" | "+Math.round((float)Math.sqrt(distance(missionX,missionZ)))+"m",208,H-51);
  font.draw(sprites,"PAUSE",470,H-29);font.draw(sprites,"INTERACT",W-352,50);
  font.draw(sprites,mounted==null?"RIDE":"EXIT",W-145,49);
  font.draw(sprites,"TRICK / JUMP",W-145,116);
  font.draw(sprites,smoke?"SMOKE: ON":"SMOKE x"+cigarettes,W-145,183);
  font.draw(sprites,first?"CAM: FPS":"CAM: TPS",W-145,H-39);
  font.draw(sprites,fx>0?"WACKY: ON":"WACKY FX",W-145,H-106);
  if(paused){font.draw(sprites,"STREET SANDBOX / PAUSED",W/2-140,345);font.draw(sprites,"RESUME",W/2-135,275);font.draw(sprites,night?"TIME: NIGHT":"TIME: DAY",W/2-135,210);font.draw(sprites,highQuality?"GRAPHICS: HIGH":"GRAPHICS: LOW",W/2-135,145);font.draw(sprites,"RETURN TO SPAWN",W/2-135,80);}
  sprites.end();Gdx.gl.glDisable(GL20.GL_BLEND);
 }
 @Override public void resize(int w,int h){if(cam!=null){cam.viewportWidth=w;cam.viewportHeight=h;cam.update();}}
 @Override public void pause(){joy=look=-1;joyX=joyY=0;if(prefs!=null)save();}
 @Override public void dispose(){for(ModelCache c:chunks)c.dispose();for(Model m:models)m.dispose();renderer.dispose();ui.dispose();sprites.dispose();font.dispose();}
}
