package com.gtarus.street;

import com.badlogic.gdx.*;
import com.badlogic.gdx.graphics.*;
import com.badlogic.gdx.graphics.g2d.*;
import com.badlogic.gdx.graphics.g3d.*;
import com.badlogic.gdx.graphics.g3d.attributes.ColorAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.TextureAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.BlendingAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.DepthTestAttribute;
import com.badlogic.gdx.graphics.g3d.environment.DirectionalLight;
import com.badlogic.gdx.graphics.g3d.utils.ModelBuilder;
import com.badlogic.gdx.graphics.glutils.ShapeRenderer;
import com.badlogic.gdx.math.*;
import com.badlogic.gdx.utils.Array;
import java.util.*;

public final class StreetGame extends ApplicationAdapter {
 static final float STEP=48, LIMIT=1000, W=960,H=440;
 static final long ATTR=VertexAttributes.Usage.Position|VertexAttributes.Usage.Normal|VertexAttributes.Usage.TextureCoordinates;
 final Random rng=new Random(104);
 final Array<Model> models=new Array<>();
 final Array<Texture> textures=new Array<>(); final HashMap<String,Texture> groundTextures=new HashMap<>();
 final Array<ModelInstance> pieces=new Array<>();
 final Array<ModelCache> chunks=new Array<>();
 final Array<float[]> solid=new Array<>();
 final LinkedHashMap<Long,CityTile> tiles=new LinkedHashMap<>();
 int tileX=Integer.MIN_VALUE,tileZ=Integer.MIN_VALUE;
 static final class CityTile { ModelCache mesh; Array<float[]> collision=new Array<>(); }
 float airY,airV,airAge,airDuration=.8f,rideLean,moveX,moveZ; boolean grounded=true; int impacts=0;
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
 int combo=0, trickKind=-1;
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
    part(body,"box","293137",0,.19f,-.04f,.25f,.095f,.98f);
    part(body,"box",paint,0,.145f,-.04f,.27f,.045f,.91f);
    part(body,"box","161b20",0,.245f,-.04f,.235f,.025f,.85f);
    angled(body,"cyl",paint,0,.72f,.42f,.058f,1.03f,.058f,-12,0);
    angled(body,"cyl","30373e",0,.36f,.51f,.065f,.39f,.065f,-12,0);
    angled(body,"cyl","272d32",0,1.22f,.34f,.045f,.53f,.045f,0,90);
    for(int a:new int[]{-1,1})angled(body,"cyl","171d21",a*.23f,1.22f,.34f,.064f,.14f,.064f,0,90);
    part(body,"box","121a20",0,1.245f,.34f,.12f,.055f,.16f);
    part(body,"box","a3def2",0,1.276f,.34f,.072f,.008f,.075f);
    for(int a:new int[]{-1,1}){
     float zz=a*.51f;
     angled(body,"cyl","171b20",0,.153f,zz,.306f,.082f,.306f,0,90);
     angled(body,"cyl","8c989f",0,.153f,zz,.20f,.086f,.20f,0,90);
     angled(body,"cyl","303b42",0,.153f,zz,.12f,.09f,.12f,0,90);
     part(body,"box","37434a",0,.29f,zz,.11f,.045f,.25f);
    }
    part(body,"box","f1f8ff",0,1.11f,.45f,.095f,.065f,.047f);
    part(body,"box","f04037",0,.28f,-.61f,.10f,.034f,.028f);
    part(body,"box","151b20",-.145f,.12f,-.21f,.028f,.16f,.028f);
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
   drawParts(body,x,lift,z,heading,tilt,0, this==mounted?rideLean:0);
  }
 }
 class Walker {
  float x,z,heading,phase,fall,vx,vz,fallAngle; Array<ModelInstance> body=new Array<>();
  Walker(float x,float z,String shirt){this.x=x;this.z=z;heading=rng.nextInt(4)*90;phase=rng.nextFloat()*6;person(body,shirt);}
 }
 class Puff { float x,y,z,t; ModelInstance inst; Puff(float x,float y,float z){this.x=x;this.y=y;this.z=z;inst=new ModelInstance(model("sphere","d1d9d9"));} }

 final Array<ModelInstance> player=new Array<>(),rider=new Array<>();
 ModelInstance cigarette;
 @Override public void create(){
  renderer=new ModelBatch();ui=new ShapeRenderer();sprites=new SpriteBatch();font=new BitmapFont();font.getData().setScale(1.05f);
  cam=new PerspectiveCamera(72,Gdx.graphics.getWidth(),Gdx.graphics.getHeight());cam.near=.12f;cam.far=230;
  env=new Environment();env.set(new ColorAttribute(ColorAttribute.AmbientLight,.42f,.46f,.53f,1));env.add(sunlight=new DirectionalLight().set(.9f,.85f,.72f,-.45f,-1,-.35f));
  env.set(new ColorAttribute(ColorAttribute.Fog,.63f,.78f,.88f,1));
  Gdx.app.log("GTArus","Creating city");world();Gdx.app.log("GTArus","City created");person(player,"4b565e");person(rider,"4b565e");
  rider.get(7).transform.setToTranslation(-.27f,1.20f,.12f).rotate(Vector3.X,-57).scale(.20f,.52f,.21f);
  rider.get(8).transform.setToTranslation(.27f,1.20f,.12f).rotate(Vector3.X,-57).scale(.20f,.52f,.21f);
  rider.get(9).transform.setToTranslation(-.23f,1.12f,.34f).scale(.15f,.15f,.16f);
  rider.get(10).transform.setToTranslation(.23f,1.12f,.34f).scale(.15f,.15f,.16f);
  cigarette=new ModelInstance(model("box","f5e9d2"));marker=new ModelInstance(model("cyl","f5c64c"));shadow=makeShadow();restore();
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
    else if(p==look){yaw+= (x-lastX)*.23f;pitch=Arcade.clamp(pitch+(y-lastY)*.18f,-55,55);lastX=x;lastY=y;}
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
  Material mat=new Material(ColorAttribute.createDiffuse(Color.valueOf(hex)),ColorAttribute.createSpecular(.12f,.12f,.12f,1));ModelBuilder mb=new ModelBuilder();
  if(kind.equals("box")&&(hex.equals("373d43")||hex.equals("a4a4a0")||hex.equals("687b58")||hex.equals("90989a"))){mat.set(ColorAttribute.createDiffuse(Color.WHITE));TextureAttribute a=TextureAttribute.createDiffuse(surface(hex));a.scaleU=8;a.scaleV=8;mat.set(a);}
  if(kind.equals("sphere"))m=mb.createSphere(1,1,1,16,12,mat,ATTR);
  else if(kind.equals("cone"))m=mb.createCone(1,1,1,8,mat,ATTR);
  else if(kind.equals("cyl"))m=mb.createCylinder(1,1,1,20,mat,ATTR);
  else m=mb.createBox(1,1,1,mat,ATTR);
  models.add(m);palette.put(key,m);return m;
 }
 Texture surface(String hex){
  Texture t=groundTextures.get(hex);if(t!=null)return t;
  Pixmap p=new Pixmap(128,128,Pixmap.Format.RGBA8888);
  Random noise=new Random(hex.hashCode());
  Color base=Color.valueOf(hex);
  for(int y=0;y<128;y++)for(int x=0;x<128;x++){
   float grain=.78f+noise.nextFloat()*.30f;
   if(hex.equals("a4a4a0")&&(x%32==0||y%32==0))grain*=.65f;
   if(hex.equals("687b58"))grain*=.86f+.24f*noise.nextFloat();
   p.drawPixel(x,y,Color.rgba8888(Math.min(1,base.r*grain),Math.min(1,base.g*grain),Math.min(1,base.b*grain),1));
  }
  t=new Texture(p,true);p.dispose();t.setFilter(Texture.TextureFilter.MipMapLinearLinear,Texture.TextureFilter.Linear);t.setWrap(Texture.TextureWrap.Repeat,Texture.TextureWrap.Repeat);
  textures.add(t);groundTextures.put(hex,t);return t;
 }
 ModelInstance makeShadow(){
  Pixmap p=new Pixmap(64,64,Pixmap.Format.RGBA8888);
  for(int y=0;y<64;y++)for(int x=0;x<64;x++){
   float d=(float)Math.sqrt((x-31.5f)*(x-31.5f)+(y-31.5f)*(y-31.5f))/31.5f;
   float a=Math.max(0,1-d);p.drawPixel(x,y,Color.rgba8888(.05f,.06f,.075f,a*a*.65f));
  }
  Texture t=new Texture(p);p.dispose();t.setFilter(Texture.TextureFilter.Linear,Texture.TextureFilter.Linear);textures.add(t);
  Material m=new Material(TextureAttribute.createDiffuse(t),new BlendingAttribute(GL20.GL_SRC_ALPHA,GL20.GL_ONE_MINUS_SRC_ALPHA),new DepthTestAttribute(GL20.GL_LEQUAL,false));
  Model model=new ModelBuilder().createRect(-.5f,0,.5f,.5f,0,.5f,.5f,0,-.5f,-.5f,0,-.5f,0,1,0,m,ATTR);models.add(model);return new ModelInstance(model);
 }
 void drawShadow(float x,float z,float heading,float w,float d){
  shadow.transform.setToTranslation(x,.19f,z).rotate(Vector3.Y,heading).scale(w,1,d);renderer.render(shadow,env);
 }
 void part(Array<ModelInstance> arr,String kind,String color,float x,float y,float z,float w,float h,float d){
  ModelInstance a=new ModelInstance(model(kind,color));a.transform.setToTranslation(x,y,z).scale(w,h,d);arr.add(a);
 }
 void angled(Array<ModelInstance> arr,String kind,String color,float x,float y,float z,float w,float h,float d,float rx,float rz){ ModelInstance a=new ModelInstance(model(kind,color));a.transform.setToTranslation(x,y,z).rotate(Vector3.X,rx).rotate(Vector3.Z,rz).scale(w,h,d);arr.add(a); }
 void box(String c,float x,float y,float z,float w,float h,float d){part(pieces,"box",c,x,y,z,w,h,d);}
 void tree(float x,float z,boolean pine){
  part(pieces,"cyl","77553b",x,1.45f,z,.38f,2.9f,.38f);
  if(pine){part(pieces,"cone","235f43",x,3.7f,z,3.4f,5.4f,3.4f);part(pieces,"cone","36784c",x,5.5f,z,2.4f,3.8f,2.4f);}
  else part(pieces,"sphere","579047",x,3.25f,z,3.6f,3.7f,3.6f);
 }
 void cache(){if(pieces.size==0)return;ModelCache c=new ModelCache();c.begin();for(ModelInstance a:pieces)c.add(a);c.end();chunks.add(c);pieces.clear();}
 void building(float x,float z,float w,float d,int floors,String color){
  float h=floors*3.1f;box(color,x,h/2,z,w,h,d);box("777d7c",x,.48f,z,w+.1f,.96f,d+.1f);box("414c55",x,h+.15f,z,w+.45f,.3f,d+.45f);
  for(int f=0;f<floors;f++)for(float a=-w/2+1.4f;a<w/2-0.8f;a+=2.6f){
   box("30495a",x+a,f*3.1f+1.8f,z+d/2+.03f,1.4f,1.5f,.07f);
   box("91b7c5",x+a,f*3.1f+2.35f,z+d/2+.08f,1.4f,.2f,.04f);
   box("354c59",x+a,f*3.1f+1.8f,z-d/2-.03f,1.4f,1.5f,.07f);
  }
  for(int f=0;f<floors;f++)for(float a=-d/2+1.4f;a<d/2-0.8f;a+=2.8f){
   box("354c59",x+w/2+.03f,f*3.1f+1.8f,z+a,.07f,1.5f,1.4f);
   box("354c59",x-w/2-.03f,f*3.1f+1.8f,z+a,.07f,1.5f,1.4f);
  }
  box("26343d",x,1.15f,z+d/2+.06f,1.15f,2.3f,.1f);box("7b8488",x,2.65f,z+d/2+.45f,2.7f,.16f,.9f);
  solid.add(new float[]{x,z,w,d});
 }
 void house(float x,float z,String c){
  building(x,z,10,9,1,c);
  part(pieces,"cone","586270",x,4.0f,z,13,2,12);
  box("c7c3af",x,.08f,z+7,2.3f,.15f,5);
 }
 long tileKey(int x,int z){return ((long)x<<32)^(z&0xffffffffL);}
 void streamCity(){
  int ix=MathUtils.floor(pos.x/STEP),iz=MathUtils.floor(pos.z/STEP);
  if(ix==tileX&&iz==tileZ)return;tileX=ix;tileZ=iz;
  int radius=3;
  Iterator<Map.Entry<Long,CityTile>> it=tiles.entrySet().iterator();
  while(it.hasNext()){Map.Entry<Long,CityTile> e=it.next();int x=(int)(e.getKey()>>32),z=(int)(long)e.getKey();
   if(Math.abs(x-ix)>radius||Math.abs(z-iz)>radius){e.getValue().mesh.dispose();for(float[] b:e.getValue().collision)solid.removeValue(b,true);it.remove();}
  }
  for(int x=ix-radius;x<=ix+radius;x++)for(int z=iz-radius;z<=iz+radius;z++){
   if(x<-21||x>20||z<-21||z>20||tiles.containsKey(tileKey(x,z)))continue;generateTile(x,z);
  }
 }
 void generateTile(int i,int j){
  rng.setSeed(104L+i*73856093L+j*19349663L);
  int firstSolid=solid.size;float x=i*STEP,z=j*STEP,cx=x+24,cz=z+24;
  box("687b58",cx,-.24f,cz,48,.4f,48);
  box("373d43",x,-.015f,cz,10,.12f,48);box("373d43",cx,-.01f,z,48,.12f,10);
  // Four sidewalks, with a continuous road intersection.
  for(int a:new int[]{-1,1}){
   box("a4a4a0",x+a*6.4f,.07f,cz+3,2.8f,.17f,42);
   box("a4a4a0",cx+3,.075f,z+a*6.4f,42,.17f,2.8f);
   box("d2cfc3",x+a*5.05f,.09f,cz+3,.14f,.19f,42);
   box("d2cfc3",cx+3,.09f,z+a*5.05f,42,.19f,.14f);
  }
  for(int n=0;n<6;n++){float d=9+n*6;box("e9dbc1",x,.055f,z+d,.11f,.018f,2.8f);box("e9dbc1",x+d,.06f,z,2.8f,.018f,.11f);}
  for(int n=-3;n<=3;n++){box("e1e0d9",x+n*1.25f,.058f,z+5.9f,.65f,.018f,2.2f);box("e1e0d9",x+5.9f,.058f,z+n*1.25f,2.2f,.018f,.65f);}
  box("90989a",cx,.015f,cz,32,.08f,32);
  if(i==0&&j==0){
   box("a6adae",cx,.08f,cz,31,.16f,31);
   for(int a=-1;a<=1;a++){angled(pieces,"box","68747a",cx+a*8,.55f,cz-8,4,.28f,5,-15,0);box("828a8d",cx+a*8,.18f,cz+7,4,.36f,3);}
   box("3e474e",cx,1,cz,7,.10f,.11f);for(int a:new int[]{-1,1})box("3e474e",cx+a*3,.5f,cz,.12f,1,.12f);
  }else if(i==-1&&j==0){
   building(cx,cz+9,21,10,1,"e0d3bd");box("d9e3df",cx,4.3f,cz-7,25,.5f,12);box("198e7d",cx,4.58f,cz-1,25,.4f,.35f);
   for(int a:new int[]{-1,1}){box("dadbd6",cx+a*10,2,cz-7,.6f,4,.6f);box("c7493c",cx+a*4,1,cz-7,.8f,2,.8f);}
  }else if(i==2&&j==0){building(cx,cz,28,21,1,"82929e");}
  else if(Math.floorMod(i*11+j*7,9)==0){
   box("688b55",cx,.08f,cz,30,.12f,30);
   box("b5b4aa",cx,.15f,cz,3,.15f,30);box("b5b4aa",cx,.16f,cz,30,.15f,3);
   for(int a:new int[]{-1,1}){tree(cx+a*10,cz-10,false);tree(cx+a*10,cz+10,false);}
  }else{
   int floors=Math.abs(i)+Math.abs(j)<9?3+rng.nextInt(5):2+rng.nextInt(4);
   String[] walls={"b7aa94","b6b9b8","a58f81","c5bfac","9faab0","b39585"};
   building(cx-8,cz-8,13,13,floors,walls[rng.nextInt(walls.length)]);
   building(cx+8,cz+8,14,13,Math.max(1,floors-1),walls[rng.nextInt(walls.length)]);
  }
  for(int a:new int[]{-1,1}){
   tree(cx+a*16,cz+15,false);
   box("505b60",x+7,2.7f,cz+a*12,.13f,5.4f,.13f);box("707c83",x+6.3f,5.4f,cz+a*12,1.5f,.13f,.26f);
   box("e5dfc2",x+5.75f,5.32f,cz+a*12,.35f,.04f,.20f);
  }
  CityTile tile=new CityTile();tile.mesh=new ModelCache();tile.mesh.begin();for(ModelInstance a:pieces)tile.mesh.add(a);tile.mesh.end();pieces.clear();
  for(int n=firstSolid;n<solid.size;n++)tile.collision.add(solid.get(n));tiles.put(tileKey(i,j),tile);
 }
 void world(){
  streamCity();
  vehicles.add(new Vehicle(5,8,0,true,false,"f4c52a"));
  vehicles.add(new Vehicle(7,13,0,true,false,"e9b72a"));
  vehicles.add(new Vehicle(-3,12,180,false,false,"c8433d"));
  vehicles.add(new Vehicle(-3,-8,180,false,false,"487caf"));
  for(int i=0;i<36;i++){float lane=(i%7-3)*STEP+(i%2==0?2.3f:-2.3f);vehicles.add(new Vehicle(lane,-145+i*8,i%2==0?0:180,false,true,new String[]{"c65e4c","e4e6df","4381b2","d6b15c"}[i%4]));}
  for(int i=0;i<48;i++){Walker w=new Walker((i%7-3)*STEP+6.3f,-140+i*6,new String[]{"5290bc","d09b57","6b8c5b","ad6680"}[i%4]);w.heading=i%2==0?0:180;walkers.add(w);}
  for(int i=-3;i<=3;i++)for(int j=-3;j<=3;j++)if(i!=0||j!=0)vehicles.add(new Vehicle(i*STEP+6.3f,j*STEP+11,0,true,false,"f4c52a"));
 }
 void person(Array<ModelInstance> b,String shirt){
  part(b,"sphere","354456",-.13f,.51f,0,.24f,.83f,.25f);part(b,"sphere","354456",.13f,.51f,0,.24f,.83f,.25f);
  part(b,"sphere","d9d9d5",-.13f,.10f,.10f,.25f,.18f,.39f);part(b,"sphere","d9d9d5",.13f,.10f,.10f,.25f,.18f,.39f);
  part(b,"sphere",shirt,0,1.14f,0,.53f,.70f,.32f);
  part(b,"sphere","c99b79",0,1.65f,0,.34f,.43f,.34f);
  part(b,"sphere","47362e",0,1.79f,-.025f,.35f,.21f,.34f);
  part(b,"sphere",shirt,-.32f,1.15f,0,.20f,.52f,.21f);part(b,"sphere",shirt,.32f,1.15f,0,.20f,.52f,.21f);
  part(b,"sphere","c99b79",-.32f,.86f,0,.15f,.24f,.16f);part(b,"sphere","c99b79",.32f,.86f,0,.15f,.24f,.16f);
 }
 final Vector3 local=new Vector3(), scale=new Vector3();
 final Matrix4 root=new Matrix4(), temporary=new Matrix4();
 void drawParts(Array<ModelInstance> b,float x,float y,float z,float h,float tilt,float stride){drawParts(b,x,y,z,h,tilt,stride,0);}
 void drawParts(Array<ModelInstance> b,float x,float y,float z,float h,float tilt,float stride,float roll){
  root.setToTranslation(x,y,z).rotate(Vector3.Y,h).rotate(Vector3.X,tilt).rotate(Vector3.Z,roll);
  for(int i=0;i<b.size;i++){
   ModelInstance a=b.get(i);temporary.set(a.transform);a.transform.set(root);
   if(b.size==11&&(i<4||i>=7))a.transform.translate(0,0,(i%2==0?1:-1)*stride);
   a.transform.mul(temporary);renderer.render(a,env);a.transform.set(temporary);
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
  if(!grounded)return;
  if(mounted!=null){float ex=mounted.x+2.2f,ez=mounted.z;if(blocked(ex,ez,.35f)){ex=mounted.x-2.2f;if(blocked(ex,ez,.35f))return;}pos.set(ex,0,ez);mounted.speed=0;mounted=null;say("On foot");return;}
  Vehicle nearest=null;float best=16;
  for(Vehicle v:vehicles){float d=Vector2.dst2(pos.x,pos.z,v.x,v.z);if(d<best){best=d;nearest=v;}}
  if(nearest==null){say("Move closer to a vehicle");return;}
  mounted=nearest;mounted.traffic=false;pos.set(mounted.x,0,mounted.z);yaw=mounted.heading;say(mounted.scooter?"Electric scooter":"Car");
 }
 void trick(){if(!grounded)return;if(mounted!=null&&!mounted.scooter){say("Scooters only");return;}
  grounded=false;airY=.01f;airV=mounted==null?4.3f:5.5f;airAge=0;airDuration=2*airV/12f;jumpTime=airDuration;
  if(mounted!=null){trickKind=(trickKind+1)%3;say(new String[]{"BUNNY HOP","TAILWHIP","180 SPIN"}[trickKind]);}
 }
 void finishJump(){grounded=true;airY=airV=jumpTime=0;
  if(mounted!=null&&mounted.scooter){if(trickKind==2){mounted.heading+=180;mounted.speed=-mounted.speed;}combo=comboTimer>0?Math.min(combo+1,5):1;comboTimer=4;int points=100*combo;score+=points;money+=points/10;tricks++;say("LANDING +"+points);save();}
 }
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
  noticeTime=Math.max(0,noticeTime-dt);fx=Math.max(0,fx-dt);if(!grounded){airAge+=dt;airV-=12*dt;airY+=airV*dt;jumpTime=Math.max(0,airDuration-airAge);if(airY<=0)finishJump();}
  if(mounted==null){
   float dx=MathUtils.sinDeg(yaw)*joyY+MathUtils.cosDeg(yaw)*joyX;
   float dz=MathUtils.cosDeg(yaw)*joyY-MathUtils.sinDeg(yaw)*joyX;
   if(Math.abs(dx)+Math.abs(dz)>.02f)facing=MathUtils.atan2(dx,dz)*MathUtils.radiansToDegrees;
   moveX=Arcade.approach(moveX,dx*5,dt*22);moveZ=Arcade.approach(moveZ,dz*5,dt*22);
   if(!blocked(pos.x+moveX*dt,pos.z,.35f))pos.x+=moveX*dt;else moveX=0;
   if(!blocked(pos.x,pos.z+moveZ*dt,.35f))pos.z+=moveZ*dt;else moveZ=0;
  }else{
   Vehicle v=mounted;float max=v.scooter?14:v.maxSpeed;
   rideLean=MathUtils.lerp(rideLean,v.scooter?-joyX*Math.min(22,Math.abs(v.speed)*2.1f):0,Math.min(1,dt*8));
   v.speed=Arcade.approach(v.speed,joyY>=0?joyY*max:joyY*max*.35f,dt*(v.scooter?13:9));
   v.heading+=joyX*dt*(v.scooter?95:58)*Arcade.clamp(Math.abs(v.speed)/2,.18f,1)*(v.speed<0?-1:1);
   float nx=v.x+MathUtils.sinDeg(v.heading)*v.speed*dt,nz=v.z+MathUtils.cosDeg(v.heading)*v.speed*dt;
   if(!blocked(nx,nz,v.scooter?.35f:1.35f)&&!vehicleBlocked(v,nx,nz)){v.x=nx;v.z=nz;}else{v.speed*=-.2f;}
   pos.set(v.x,0,v.z);facing=v.heading;
   if(look<0&&!first)yaw+=MathUtils.sinDeg(v.heading-yaw)*dt*70;
  }
  streamCity();
  for(int i=0;i<vehicles.size;i++){
   Vehicle v=vehicles.get(i);
   if(v!=mounted&&Vector2.dst2(pos.x,pos.z,v.x,v.z)>240*240){
    int gx=tileX+rng.nextInt(7)-3,gz=tileZ+rng.nextInt(7)-3;
    v.x=Arcade.clamp(gx*STEP+(v.scooter?6.3f:2.3f),-990,990);v.z=Arcade.clamp(gz*STEP+10+rng.nextInt(25),-990,990);
   }
   if(!v.traffic)continue;
   float next=v.z+MathUtils.cosDeg(v.heading)*7*dt;
   if(!vehicleBlocked(v,v.x,next))v.z=next;
   if(v.z>LIMIT)v.z=-LIMIT;if(v.z<-LIMIT)v.z=LIMIT;
  }
  for(Walker w:walkers){
   if(Vector2.dst2(pos.x,pos.z,w.x,w.z)>230*230){w.x=Arcade.clamp((tileX+rng.nextInt(7)-3)*STEP+6.3f,-990,990);w.z=Arcade.clamp((tileZ+rng.nextInt(7)-3)*STEP+10+rng.nextInt(25),-990,990);w.fall=0;}
   if(w.fall>0){w.fall=Math.max(0,w.fall-dt);float nx=w.x+w.vx*dt,nz=w.z+w.vz*dt;if(!blocked(nx,nz,.3f)){w.x=nx;w.z=nz;}else{w.vx=0;w.vz=0;}w.vx*=Math.max(0,1-dt*3);w.vz*=Math.max(0,1-dt*3);w.fallAngle= w.fall>.5f?MathUtils.lerp(w.fallAngle,85,Math.min(1,dt*14)):85*w.fall/.5f;continue;}
   w.fallAngle=0;w.phase+=dt*6;float next=w.z+MathUtils.cosDeg(w.heading)*dt*1.35f;if(!blocked(w.x,next,.28f))w.z=next;else w.heading+=180;
   if(mounted!=null&&Math.abs(mounted.speed)>2&&airY<.7f&&Vector2.dst2(w.x,w.z,mounted.x,mounted.z)<(mounted.scooter?.82f:2.2f)){
    float impulse=Math.min(9,Math.abs(mounted.speed)*.72f);w.vx=MathUtils.sinDeg(mounted.heading)*impulse*Math.signum(mounted.speed);w.vz=MathUtils.cosDeg(mounted.heading)*impulse*Math.signum(mounted.speed);w.heading=mounted.heading;w.fall=3.0f;w.fallAngle=0;mounted.speed*=.68f;impacts++;say("Collision");
   }
  }
  if(smoke && (mounted==null||mounted.scooter)){smokeClock+=dt;if(smokeClock>.11f){smokeClock=0;if(puffs.size<35)puffs.add(new Puff(pos.x+MathUtils.sinDeg(facing)*.3f,1.75f,pos.z+MathUtils.cosDeg(facing)*.3f));}}
  for(int i=puffs.size-1;i>=0;i--){Puff p=puffs.get(i);p.t+=dt;p.y+=dt*.8f;p.x+=dt*.25f;if(p.t>1.3f)puffs.removeIndex(i);}
 }
 float lift(){return airY;}
 void camera(float dt){
  float a=yaw+(fx>0?MathUtils.sin(elapsed*3)*6:0);
  float rad=pitch*MathUtils.degreesToRadians;
  float sy=MathUtils.sinDeg(a),cy=MathUtils.cosDeg(a);
  float eye=first?(mounted!=null&&!mounted.scooter?1.38f:1.72f):1.47f;
  float focusY=eye+lift();
  if(first){cameraTarget.set(pos.x+sy*.14f,focusY,pos.z+cy*.14f);cam.position.set(cameraTarget);
   cam.direction.set(sy*MathUtils.cos(rad),MathUtils.sin(rad),cy*MathUtils.cos(rad)).nor();cam.up.set(Vector3.Y);
  }else{
   float dist=mounted!=null&&!mounted.scooter?7.4f:5.1f;
   float orbit=MathUtils.clamp(.22f-rad,-.34f,.85f);
   float safe=dist;
   for(float d=.35f;d<=dist;d+=.3f)if(blocked(pos.x-sy*MathUtils.cos(orbit)*d,pos.z-cy*MathUtils.cos(orbit)*d,.25f)){safe=Math.max(.35f,d-.35f);break;}
   cameraTarget.set(pos.x-sy*MathUtils.cos(orbit)*safe,Math.max(.7f,focusY+MathUtils.sin(orbit)*safe),pos.z-cy*MathUtils.cos(orbit)*safe);
   if(cam.position.dst2(cameraTarget)>100||blocked(cam.position.x,cam.position.z,.2f))cam.position.set(cameraTarget);else cam.position.lerp(cameraTarget,1-(float)Math.exp(-dt*13));
   cam.up.set(Vector3.Y);cam.lookAt(pos.x+sy*1.1f,focusY,pos.z+cy*1.1f);
  }
  cam.fieldOfView=fx>0?74+MathUtils.sin(elapsed*5)*9:74;cam.update();
 }
 int renderedFrames=0;
 @Override public void render(){
  float dt=Math.min(.05f,Gdx.graphics.getDeltaTime());update(dt);camera(dt);
  Gdx.gl.glViewport(0,0,Gdx.graphics.getBackBufferWidth(),Gdx.graphics.getBackBufferHeight());
  float light=night?.28f:.93f;
  sky.set(night?.08f:.63f,night?.13f:.78f,night?.24f:.88f,1);
  sunlight.color.set(light,light*.95f,night?.42f:light*.85f,1);
  ((ColorAttribute)env.get(ColorAttribute.AmbientLight)).color.set(night?.24f:.42f,night?.28f:.46f,night?.42f:.53f,1);
  ((ColorAttribute)env.get(ColorAttribute.Fog)).color.set(sky);
  cam.far=highQuality?210:115;cam.update();
  Gdx.gl.glClearColor(sky.r,sky.g,sky.b,1);Gdx.gl.glClear(GL20.GL_COLOR_BUFFER_BIT|GL20.GL_DEPTH_BUFFER_BIT);
  renderer.begin(cam);
  for(Map.Entry<Long,CityTile> e:tiles.entrySet()){int tx=(int)(e.getKey()>>32),tz=(int)(long)e.getKey();if(Vector2.dst2(pos.x,pos.z,tx*STEP+24,tz*STEP+24)<(highQuality?210*210:130*130))renderer.render(e.getValue().mesh,env);}
  if(highQuality){for(Vehicle v:vehicles)if(Vector2.dst2(pos.x,pos.z,v.x,v.z)<45*45)drawShadow(v.x,v.z,v.heading,v.scooter?.85f:2.7f,v.scooter?1.9f:4.7f);for(Walker w:walkers)if(Vector2.dst2(pos.x,pos.z,w.x,w.z)<35*35)drawShadow(w.x,w.z,w.heading,.75f,w.fall>0?1.9f:.75f);drawShadow(pos.x,pos.z,facing,.8f,.9f);}
  marker.transform.setToTranslation(missionX,.16f,missionZ).scale(3,.14f,3);renderer.render(marker,env);
  for(Vehicle v:vehicles)if(Vector2.dst2(pos.x,pos.z,v.x,v.z)<130*130 && !(first&&v==mounted&&!v.scooter))
   {float h=v.heading;float progress=grounded?0:Math.min(1,airAge/airDuration);if(v==mounted&&v.scooter&&!grounded){if(trickKind==1)v.heading+=360*progress;else if(trickKind==2)v.heading+=180*progress;}v.draw(v==mounted?lift():0,v==mounted&&v.scooter&&!grounded?MathUtils.sin(progress*MathUtils.PI)*-22:0);v.heading=h;}
  for(Walker w:walkers)if(Vector2.dst2(pos.x,pos.z,w.x,w.z)<80*80)drawParts(w.body,w.x,w.fallAngle>0?.23f:0,w.z,w.heading,w.fallAngle,w.fall>0?0:MathUtils.sin(w.phase)*.15f);
  if(!first&&(mounted==null||mounted.scooter))drawParts(mounted==null?player:rider,pos.x,lift()+(mounted==null?0:.18f),pos.z,facing,mounted==null?0:4,mounted==null?MathUtils.sin(elapsed*10)*.13f*Math.min(1,Math.abs(joyX)+Math.abs(joyY)):0,mounted==null?0:rideLean);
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
  ui.setColor(.48f,.57f,.56f,1);for(int i=-3;i<=3;i++){float u=i*STEP/200*100-(pos.x-tileX*STEP)/2;float v=i*STEP/200*100-(pos.z-tileZ*STEP)/2;if(Math.abs(u)<49)ui.rect(W-291+u,H-122,2,100);if(Math.abs(v)<49)ui.rect(W-342,H-72+v,100,2);}
  ui.setColor(.35f,1,.77f,1);ui.circle(W-291,H-72,3.5f,12);
  ui.setColor(1,.75f,.2f,1);ui.circle(W-291+Arcade.clamp((missionX-pos.x)/2,-46,46),H-72+Arcade.clamp((missionZ-pos.z)/2,-46,46),3.8f,12);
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
 @Override public void dispose(){for(CityTile t:tiles.values())t.mesh.dispose();for(ModelCache c:chunks)c.dispose();for(Model m:models)m.dispose();for(Texture t:textures)t.dispose();renderer.dispose();ui.dispose();sprites.dispose();font.dispose();}
}
