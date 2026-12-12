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
import com.badlogic.gdx.graphics.g3d.environment.DirectionalShadowLight;
import com.badlogic.gdx.graphics.g3d.shaders.DepthShader;
import com.badlogic.gdx.graphics.g3d.utils.DepthShaderProvider;
import com.badlogic.gdx.graphics.g3d.utils.ModelBuilder;
import com.badlogic.gdx.graphics.g3d.utils.MeshPartBuilder;
import com.badlogic.gdx.utils.ShortArray;
import com.badlogic.gdx.graphics.g3d.shaders.DefaultShader;
import com.badlogic.gdx.graphics.g3d.utils.DefaultShaderProvider;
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
 static final class CityTile { ModelCache mesh; Array<float[]> collision=new Array<>(); Array<StreetScenery.Grass> grass=new Array<>(); }
 final StreetScenery scenery=new StreetScenery();
 StreetExtras extras; StreetLife life; StreetInterior interior; StreetMap city; final Vector3 spawnPos=new Vector3(3,0,9); float spawnYaw;
 ModelBuilder mapBuilder; MeshPartBuilder wallsPart,roofPart,trimPart; final Array<StreetMap.Building> tileBuildings=new Array<>(); Texture facade; final Texture[] facadeTextures=new Texture[4]; final String[] facadeNames={"daytime_residential","facade_stone","facade_glass","house_front"};
 StreetRagdoll playerRag; float beerTime,beerGesture,drunk,punchTime,partyTime,effectGesture,effectTime,aiClock,smokeDizzy,kickTime,boostTime,stumbleCooldown; int kickSide=1; boolean kickHit; boolean minimap=true; StreetAssets.Actor valera; float valeraX,valeraZ; int valeraStage=0,valeraProgress=0; boolean valeraActive=false,boostUnlocked=false; final Array<Vector2> missionTokens=new Array<>(); final Array<Vehicle> deliveryScooters=new Array<>(); ModelInstance valeraMarker,tokenMarker,boostProp; final Array<ModelInstance> tokenModels=new Array<>(); boolean cameraSnap=true; final Vector3 propViewTarget=new Vector3(); boolean cleanHud=true; int punchHand; boolean punchHit; ModelInstance beerBody,beerNeck,beerLabel,beerCap;
 float spitTime;boolean spitEmitted;final Array<SpitDrop> spitDrops=new Array<>();ModelInstance spitMesh;
 class SpitDrop{final Vector3 p,v;float age;final ModelInstance mesh;SpitDrop(Vector3 p,Vector3 v){this.p=p;this.v=v;mesh=new ModelInstance(spitMesh.model);}}
 float fallTime,fallVX,fallVZ,fallSpin,fallLift,fallVertical,balanceTime; Vehicle fallenScooter;
 float airY,airV,airAge,airDuration=.8f,rideLean,moveX,moveZ; boolean grounded=true; int impacts=0;
 final Array<Vehicle> vehicles=new Array<>();
 final Array<Walker> walkers=new Array<>();
 final Array<Puff> puffs=new Array<>();
 final HashMap<String,Model> palette=new HashMap<>();
 PerspectiveCamera cam; Environment env; ModelBatch renderer; ShapeRenderer ui; SpriteBatch sprites; BitmapFont font;
 final Matrix4 hud=new Matrix4().setToOrtho2D(0,0,W,H);
 final Vector3 pos=new Vector3(3,0,9), cameraTarget=new Vector3();
 float yaw=0,pitch=0, facing=0, elapsed=0, joyX,joyY,jumpTime=0,fx=0,smokeClock=0,score=0,noticeTime=0;
 int joy=-1,look=-1; float lastX,lastY; boolean first=true,smoke=false; Vehicle mounted;
 String notice="Explore the city";
 Preferences prefs;
 int money=500, cigarettes=12, mission=0, tricks=0, deliveries=0;
 boolean paused=false, night=false, highQuality=true;
 StreetAssets assets; StreetAssets.Actor avatar; int gasPointer=-1, brakePointer=-1, manualPointer=-1; float manualLift,joyOriginX=105,joyOriginY=98,lookCooldown,frameDt; int nextTrick=0; float collisionShake;
 float saveClock=0, smokeLeft=0, missionX=24, missionZ=24, missionCooldown=0, comboTimer=0;
 int combo=0, trickKind=-1; int wantedLevel=0; float wantedTimer=0,policeTimer=0; Vehicle policeUnit;
 ModelInstance marker, shadow, moon;
 DirectionalLight sunlight;
 DirectionalShadowLight sunShadow; ModelBatch depthBatch; StreetPost post; boolean motionBlur=true; float lastYaw,lastPitch,manualSeconds; final Vector3 shadowCenter=new Vector3(),sunScreen=new Vector3(); final Array<RenderableProvider> opaque=new Array<>(),casters=new Array<>();
 final Color sky=new Color();
 final String[] objectives={"Visit the skate park","Perform 3 scooter tricks","Drive to the gas station","Deliver to the warehouse"};
 float distance(float x,float z){return Vector2.dst2(pos.x,pos.z,x,z);}
 void save(){
  if(life!=null)life.persist();
  prefs.putInteger("money",money).putInteger("cigarettes",cigarettes).putInteger("mission",mission).putInteger("tricks",tricks).putInteger("deliveries",deliveries).putFloat("score",score).putBoolean("night",night).putBoolean("quality",highQuality).putBoolean("blur-v10",motionBlur).putInteger("valeraStage",valeraStage).putInteger("valeraProgress",valeraProgress).putBoolean("valeraActive",valeraActive).putBoolean("boostUnlocked",boostUnlocked).putBoolean("minimap",minimap).flush();
 }
 void restore(){
  prefs=Gdx.app.getPreferences("street-sandbox-v2");money=prefs.getInteger("money",500);cigarettes=prefs.getInteger("cigarettes",12);mission=prefs.getInteger("mission",0)%4;tricks=prefs.getInteger("tricks",0);deliveries=prefs.getInteger("deliveries",0);score=prefs.getFloat("score",0);night=prefs.getBoolean("night",false);highQuality=prefs.getBoolean("quality",true);motionBlur=prefs.getBoolean("blur-v10",false);valeraStage=MathUtils.clamp(prefs.getInteger("valeraStage",0),0,4);valeraProgress=Math.max(0,prefs.getInteger("valeraProgress",0));valeraActive=prefs.getBoolean("valeraActive",false);boostUnlocked=prefs.getBoolean("boostUnlocked",false);minimap=prefs.getBoolean("minimap",true);missionTarget();
 }
 void missionTarget(){
  if(city!=null){missionX=spawnPos.x;missionZ=spawnPos.z;return;}
  switch(mission){case 0:case 1:missionX=24;missionZ=24;break;case 2:missionX=-24;missionZ=17;break;default:missionX=109;missionZ=35;}
 }
 void completeMission(){
  money+=250;mission=(mission+1)%4;tricks=0;deliveries++;missionTarget();missionCooldown=2;say("Mission complete! +250");save();
 }
 void interact(){
  if(city!=null){talkValera();return;}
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
  float x,z,heading,speed,lane; int type=0; float maxSpeed=8.5f; StreetMap.Road route; float routeT; boolean routeForward; float routeSide; float topple,stuck,prevX,prevZ,prevHeading; boolean scooter,traffic,delivery,police,recoveryReversed; ModelInstance redBeacon,blueBeacon; StreetExtras.Bike bike; float pedalPhase; Array<ModelInstance> body=new Array<>(); StreetAssets.VehicleMesh detailed;
  Vehicle(float x,float z,float heading,boolean scooter,boolean traffic,String paint){
   this.x=prevX=x;this.z=prevZ=z;this.heading=prevHeading=heading;this.scooter=scooter;this.traffic=traffic;lane=x;
   detailed=new StreetAssets.VehicleMesh(scooter?assets.scooter:assets.car,paint);maxSpeed=scooter?9.5f:18.0f;
  }
  void draw(float lift,float tilt){
   if(bike!=null){bike.draw(x,lift,z,heading,tilt,this==mounted?rideLean:topple);return;}
   StreetAssets.Asset a=scooter?assets.scooter:assets.car;a.matrix(detailed.transform,x,lift,z,heading,tilt,this==mounted?rideLean:topple);opaque.add(detailed);if(Vector2.dst2(pos.x,pos.z,x,z)<48*48)casters.add(detailed);if(police){float pulse=(MathUtils.sin(elapsed*8)>0)?1f:.22f;redBeacon.transform.setToTranslation(x+MathUtils.sinDeg(heading)*.08f,1.30f,z+MathUtils.cosDeg(heading)*.08f).rotate(Vector3.Y,heading).scale(.22f,.12f,.18f);blueBeacon.transform.setToTranslation(x-MathUtils.sinDeg(heading)*.08f,1.30f,z-MathUtils.cosDeg(heading)*.08f).rotate(Vector3.Y,heading).scale(.22f,.12f,.18f);redBeacon.materials.first().set(ColorAttribute.createDiffuse(pulse>.5f?Color.RED:Color.valueOf("552222")));blueBeacon.materials.first().set(ColorAttribute.createDiffuse(pulse>.5f?Color.valueOf("224477"):Color.BLUE));opaque.add(redBeacon);opaque.add(blueBeacon);}
  }
 }
 class Walker {
  float x,z,heading,phase,fall,vx,vz,fallAngle,fallRoll,fallY,fallV,spin; StreetAssets.Actor actor; StreetRagdoll rag; StreetMap.Road route; float routeT,routeSide; boolean routeForward; float waitTurn,stuck; boolean elderly; float stature=1,walkSpeed=1.2f,panic,animationRate=1,prevX,prevZ,prevHeading; boolean recovering,disabled; int countedStage=-1,bruises; float stagger;
  Walker(float x,float z,String shirt){this.x=x;this.z=z;heading=rng.nextInt(4)*90;phase=rng.nextFloat()*6;elderly=rng.nextInt(7)==0;actor=assets.new Actor(elderly||rng.nextBoolean()?assets.woman:assets.human);Color c=Color.valueOf(shirt);actor.tint(c.r,c.g,c.b);stature=elderly?.91f:.94f+rng.nextFloat()*.12f;if(elderly)actor.older();if(rng.nextInt(5)==0)actor.skinTone(.53f+rng.nextFloat()*.30f);walkSpeed=elderly?.65f+rng.nextFloat()*.22f:1.04f+rng.nextFloat()*.48f;animationRate=walkSpeed/1.28f;}
 }
 class Puff { float x,y,z,t; ModelInstance inst; Puff(float x,float y,float z){this.x=x;this.y=y;this.z=z;inst=new ModelInstance(smokeQuad);} }

 final Array<ModelInstance> player=new Array<>(),rider=new Array<>();
 ModelInstance cigarette,filter,ember; Model smokeQuad; final Vector3 smokeTip=new Vector3(), cigAxis=new Vector3(0,1,0), cigHand=new Vector3(); boolean smokeAnchorReady=false; float smokeGesture,stuntCamera; final Quaternion billRotation=new Quaternion();
 @Override public void create(){
  assets=new StreetAssets();avatar=assets.new Actor();avatar.tint(.18f,.22f,.27f);
  String vs=DefaultShader.getDefaultVertexShader().replace("v_fog = min(fog, 1.0);","v_fog = 1.0-exp(-max(0.0,sqrt(dot(flen,flen))-65.0)*0.0045);");
  String fs=DefaultShader.getDefaultFragmentShader();
  int sa=fs.indexOf("float getShadowness"),sb=fs.indexOf("#endif //shadowMapFlag",sa);
  if(sa>=0&&sb>sa)fs=fs.substring(0,sa)+"float getShadowness(vec2 offset){const vec4 bits=vec4(1.0,1.0/255.0,1.0/65025.0,1.0/16581375.0);return step(v_shadowMapUv.z-0.0007,dot(texture2D(u_shadowTexture,v_shadowMapUv.xy+offset),bits));}\nfloat getShadow(){if(v_shadowMapUv.x<0.012||v_shadowMapUv.x>0.988||v_shadowMapUv.y<0.012||v_shadowMapUv.y>0.988)return 1.0;float light=0.0;for(int y=-2;y<=2;y++){for(int x=-2;x<=2;x++){light+=getShadowness(vec2(float(x),float(y))*u_shadowPCFOffset*0.58);}}return mix(0.20,1.0,light/25.0);}\n"+fs.substring(sb);
  DefaultShader.Config shader=new DefaultShader.Config(vs,fs);shader.numBones=assets.maxBones();shader.numDirectionalLights=1;shader.numPointLights=0;shader.numSpotLights=0;renderer=new ModelBatch(new DefaultShaderProvider(shader));
  DepthShader.Config dc=new DepthShader.Config();dc.numBones=assets.maxBones();depthBatch=new ModelBatch(new DepthShaderProvider(dc));post=new StreetPost();ui=new ShapeRenderer();sprites=new SpriteBatch();font=new BitmapFont();font.getData().setScale(1.05f);
  cam=new PerspectiveCamera(72,Gdx.graphics.getWidth(),Gdx.graphics.getHeight());cam.near=.045f;cam.far=230;
  env=new Environment();env.set(new ColorAttribute(ColorAttribute.AmbientLight,.34f,.38f,.43f,1));sunShadow=new DirectionalShadowLight(4096,4096,48,48,.5f,100);sunShadow.set(.95f,.89f,.77f,-.55f,-.85f,-.38f);sunlight=sunShadow;env.add(sunShadow);
  env.set(new ColorAttribute(ColorAttribute.Fog,.63f,.78f,.88f,1));
  Gdx.app.log("GTArus","Creating city");if(Gdx.files.internal("street/city.json").exists()){city=new StreetMap();spawnPos.set(city.spawn.px(city.spawnT,city.spawnSide),0,city.spawn.pz(city.spawnT,city.spawnSide));spawnYaw=city.spawn.heading();pos.set(spawnPos);yaw=facing=spawnYaw;}world();Gdx.app.log("GTArus","City created");
  beerBody=new ModelInstance(model("cyl","65401e"));beerNeck=new ModelInstance(model("cyl","65401e"));beerLabel=new ModelInstance(makeBeerLabel());beerCap=new ModelInstance(model("cyl","c2ab68"));cigarette=new ModelInstance(model("cyl","eeeae0"));filter=new ModelInstance(model("cyl","b48a51"));ember=new ModelInstance(model("cyl","8c5040"));smokeQuad=makeSmoke();marker=new ModelInstance(model("cyl","f5c64c"));shadow=makeShadow();spitMesh=new ModelInstance(model("sphere","d1e1dc"));restore();
  Gdx.input.setInputProcessor(new InputAdapter(){
   @Override public boolean touchDown(int sx,int sy,int pointer,int button){
    float x=ux(sx),y=uy(sy);
    if(life!=null&&life.page!=0){life.touch(x,y);return true;}
    if(extras!=null&&extras.menu){if(x>=W/2-225&&x<W/2+225&&y>=84&&y<346){int col=x<W/2?0:1,row=(int)((346-y)/68);int i=row*2+col;if(i>=0&&i<8)extras.choose(i);}else extras.menu=false;return true;}
    if(!paused&&life!=null&&life.touch(x,y))return true;
    if(!paused&&x>570&&x<690&&y>H-55&&extras!=null){extras.menu=true;clearInput();return true;}
    if(paused){if(x>W/2-150&&x<W/2+150){if(y>280){paused=false;}else if(y>222){night=!night;save();}else if(y>164){highQuality=!highQuality;save();}else if(y>106){motionBlur=!motionBlur;save();}else if(y>48){if(interior!=null&&interior.inside)interior.leave();pos.set(spawnPos);yaw=facing=spawnYaw;mounted=null;playerRag=null;avatar.resetAfterRagdoll();grounded=true;airY=airV=manualLift=fallTime=fallLift=balanceTime=0;paused=false;clearInput();save();}}return true;}
    if(x>450&&x<550&&y>H-55){paused=true;clearInput();save();return true;}
    if(x>W-585&&x<W-485&&y<72){spit();return true;}
    if(x>W-485&&x<W-370&&y>=75&&y<142&&interior!=null){interior.toggle();return true;}
    if(x>W-126&&y>H-65){first=!first;cameraSnap=true;Gdx.app.log("GTArus","CAMERA_MODE "+first);say(first?"FIRST PERSON":"THIRD PERSON");return true;}
    if(x>W-126&&y>H-125){beerTime=effectTime=0;toggleSmoke();Gdx.app.log("GTArus","SMOKE_MODE "+smoke);return true;}
    if(x>W-126&&y>H-185&&y<=H-125){if(fallTime<=0&&(mounted==null||mounted.scooter)){smoke=false;effectTime=0;beerTime=3.0f;drunk=Math.min(1,drunk+.24f);Gdx.app.log("GTArus","DRINK_START");say("Drink / bottle");}return true;}
    if(x>W-126&&y<72){ride();return true;}
    if(x>W-126&&y<138){trick();return true;}
    if(x>W-126&&y<198){if(mounted==null){if(extras!=null)extras.useWeapon();else punch();return true;}nextTrick=(nextTrick+1)%3;say(new String[]{"BUNNY HOP","TAILWHIP","180 SPIN"}[nextTrick]);return true;}
    if(mounted!=null&&x>W-248&&x<W-130&&y<80){gasPointer=pointer;return true;}
    if(mounted!=null&&x>W-248&&x<W-130&&y<146){brakePointer=pointer;return true;}
    
    if(x<245&&y<220&&joy<0){joy=pointer;joyOriginX=105;joyOriginY=98;joystick(x,y);return true;}
    if(x<176&&y>H-168&&y<H-70){minimap=!minimap;save();return true;}
    if(x>W-250&&x<W-130&&y>145&&y<212&&mounted!=null&&mounted.scooter){kick();return true;}
    if(x>W-365&&x<W-250&&y>=75&&y<142){talkValera();return true;}
    if(x>W-485&&x<W-370&&y<70&&boostUnlocked&&fallTime<=0){boostTime=30;effectTime=2.4f;beerTime=0;smoke=false;say("BOOSTER / distorted vision");Gdx.app.log("GTArus","BOOST_START");return true;}
    if(x>W-365&&x<W-250&&y<70){if(fallTime<=0&&(mounted==null||mounted.scooter)){effectTime=3.0f;effectGesture=0;smoke=false;beerTime=0;partyTime=20;Gdx.app.log("GTArus","FICTIONAL_EFFECT_START");say("Fictional effect");}return true;}
    if(x<85&&y>H-70){cleanHud=!cleanHud;Gdx.app.log("GTArus","HUD_MODE "+cleanHud);return true;}
    if(look<0){look=pointer;lastX=x;lastY=y;lookCooldown=2;}return true;
   }
   @Override public boolean touchDragged(int sx,int sy,int p){
    float x=ux(sx),y=uy(sy);
    if(paused||(extras!=null&&extras.menu)||(life!=null&&life.page!=0))return true;
    if(p==joy)joystick(x,y);
    else if(p==look){yaw-= (x-lastX)*.20f;pitch=Arcade.clamp(pitch+(y-lastY)*.18f,-68,65);lastX=x;lastY=y;lookCooldown=2;}
    return true;
   }
   @Override public boolean touchUp(int x,int y,int p,int b){release(p);return true;}
   @Override public boolean touchCancelled(int x,int y,int p,int b){release(p);return true;}
  });
  initValera();extras=new StreetExtras(this);extras.init();life=new StreetLife(this);interior=new StreetInterior(this);say("Find Valera on the minimap");
 }
 float ux(float x){return x*W/Gdx.graphics.getWidth();} float uy(float y){return H-y*H/Gdx.graphics.getHeight();}
 void joystick(float x,float y){joyX=(x-joyOriginX)/64;joyY=(y-joyOriginY)/64;float m=(float)Math.sqrt(joyX*joyX+joyY*joyY);if(m<.13f){joyX=joyY=0;}else{float n=Math.min(1,(m-.13f)/.87f);joyX=joyX/m*n;joyY=joyY/m*n;}}
 void release(int p){if(p==joy){joy=-1;joyX=joyY=0;}if(p==look)look=-1;if(p==gasPointer)gasPointer=-1;if(p==brakePointer)brakePointer=-1;if(p==manualPointer)manualPointer=-1;}
 void clearInput(){joy=look=gasPointer=brakePointer=manualPointer=-1;joyX=joyY=0;}
 void say(String s){notice=s;noticeTime=3.5f;}
 Model model(String kind,String hex){
  String key=kind+hex;Model m=palette.get(key);if(m!=null)return m;
  Material mat=new Material(ColorAttribute.createDiffuse(Color.valueOf(hex)),ColorAttribute.createSpecular(.025f,.025f,.025f,1));ModelBuilder mb=new ModelBuilder();
  if(kind.equals("box")&&(hex.equals("b39585")||hex.equals("a58f81"))){TextureAttribute a=TextureAttribute.createDiffuse(surface("brick"));a.scaleU=5;a.scaleV=6;mat.set(a);}
  if(kind.equals("box")&&(hex.equals("373d43")||hex.equals("a4a4a0")||hex.equals("687b58")||hex.equals("90989a"))){mat.set(ColorAttribute.createDiffuse(Color.valueOf(hex.equals("373d43")?"b4b8bc":hex.equals("687b58")?"b0c68e":hex.equals("a4a4a0")?"d1cfc7":"c2c5bd")));TextureAttribute a=TextureAttribute.createDiffuse(surface(hex));a.scaleU=7;a.scaleV=7;mat.set(a);}
  if(kind.equals("sphere"))m=mb.createSphere(1,1,1,16,12,mat,ATTR);
  else if(kind.equals("cone"))m=mb.createCone(1,1,1,8,mat,ATTR);
  else if(kind.equals("cyl"))m=mb.createCylinder(1,1,1,20,mat,ATTR);
  else m=mb.createBox(1,1,1,mat,ATTR);
  models.add(m);palette.put(key,m);return m;
 }
 Texture surface(String hex){
  Texture t=groundTextures.get(hex);if(t!=null)return t;
  String filename=hex.equals("373d43")?"asphalt":hex.equals("a4a4a0")?"pavement":hex.equals("687b58")?"grass":hex.equals("90989a")?"concrete":hex.equals("brick")?"brick":hex.equals("897961")?"concrete":hex.equals("476d82")?"asphalt":null;
  if(filename!=null&&Gdx.files.internal("street/city_"+filename+".png").exists()){t=new Texture(Gdx.files.internal("street/city_"+filename+".png"),true);t.setFilter(Texture.TextureFilter.MipMapLinearLinear,Texture.TextureFilter.Linear);t.setWrap(Texture.TextureWrap.Repeat,Texture.TextureWrap.Repeat);textures.add(t);groundTextures.put(hex,t);return t;}
  if(filename!=null&&Gdx.files.internal("street/"+filename+".jpg").exists()){t=new Texture(Gdx.files.internal("street/"+filename+".jpg"),true);t.setFilter(Texture.TextureFilter.MipMapLinearLinear,Texture.TextureFilter.Linear);t.setWrap(Texture.TextureWrap.Repeat,Texture.TextureWrap.Repeat);textures.add(t);groundTextures.put(hex,t);return t;}
  Pixmap p=new Pixmap(128,128,Pixmap.Format.RGBA8888);
  Random noise=new Random(hex.hashCode());
  Color base=Color.valueOf(hex.equals("brick")?"e0c3ae":hex);
  for(int y=0;y<128;y++)for(int x=0;x<128;x++){
   float grain=.78f+noise.nextFloat()*.30f;
   if(hex.equals("a4a4a0")&&(x%32==0||y%32==0))grain*=.65f;if(hex.equals("brick")&&(y%16<2||((x+(y/16%2)*16)%32)<2))grain*=.58f;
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
  else{for(int k=0;k<6;k++){float a=k*60;float ox=MathUtils.sinDeg(a)*.95f,oz=MathUtils.cosDeg(a)*.95f;angled(pieces,"cyl","6f5842",x+ox*.4f,2.4f,z+oz*.4f,.17f,1.9f,.17f,oz*30,-ox*30);part(pieces,"sphere",k%2==0?"557445":"64834e",x+ox,3.5f+(k%3)*.33f,z+oz,2.3f,2.1f,2.4f);}part(pieces,"sphere","66834d",x,4.55f,z,2.6f,2.3f,2.6f);}
 }
 void cache(){if(pieces.size==0)return;ModelCache c=new ModelCache();c.begin();for(ModelInstance a:pieces)c.add(a);c.end();chunks.add(c);pieces.clear();}
 void building(float x,float z,float w,float d,int floors,String color){
  float h=floors*3.1f;box(color,x,h/2,z,w,h,d);box("777d7c",x,.48f,z,w+.1f,.96f,d+.1f);box("414c55",x,h+.15f,z,w+.45f,.3f,d+.45f);
  for(int f=0;f<floors;f++)for(float a=-w/2+1.4f;a<w/2-0.8f;a+=2.6f){
   box("c0bab0",x+a,f*3.1f+1.8f,z+d/2+.035f,1.57f,1.66f,.10f);box("30495a",x+a,f*3.1f+1.8f,z+d/2+.11f,1.4f,1.5f,.07f);box("7b8b94",x+a,f*3.1f+1.8f,z+d/2+.15f,.06f,1.5f,.04f);
   box("91b7c5",x+a,f*3.1f+2.35f,z+d/2+.08f,1.4f,.2f,.04f);
   box("354c59",x+a,f*3.1f+1.8f,z-d/2-.03f,1.4f,1.5f,.07f);
  }
  for(int f=0;f<floors;f++)for(float a=-d/2+1.4f;a<d/2-0.8f;a+=2.8f){
   box("354c59",x+w/2+.03f,f*3.1f+1.8f,z+a,.07f,1.5f,1.4f);
   box("354c59",x-w/2-.03f,f*3.1f+1.8f,z+a,.07f,1.5f,1.4f);
  }
  box("26343d",x,1.15f,z+d/2+.06f,1.15f,2.3f,.1f);if(floors>2){for(int f=1;f<floors;f+=2){box("97958d",x,f*3.1f+.95f,z+d/2+.5f,3.1f,.14f,1.1f);box("555f64",x,f*3.1f+1.45f,z+d/2+1.0f,3.1f,.65f,.08f);}}box("7b8488",x,2.65f,z+d/2+.45f,2.7f,.16f,.9f);
  solid.add(new float[]{x,z,w,d});
 }
 void house(float x,float z,String c){
  building(x,z,10,9,1,c);
  part(pieces,"cone","586270",x,4.0f,z,13,2,12);
  box("c7c3af",x,.08f,z+7,2.3f,.15f,5);
 }
 long tileKey(int x,int z){return ((long)x<<32)^(z&0xffffffffL);}
 void streamCity(){
  if(indoors())return;
  int ix=MathUtils.floor(pos.x/STEP),iz=MathUtils.floor(pos.z/STEP);
  boolean moved=ix!=tileX||iz!=tileZ;if(!moved&&tiles.size()>=(highQuality?81:49))return;tileX=ix;tileZ=iz;
  int radius=highQuality?4:3;
  Iterator<Map.Entry<Long,CityTile>> it=tiles.entrySet().iterator();
  while(it.hasNext()){Map.Entry<Long,CityTile> e=it.next();int x=(int)(e.getKey()>>32),z=(int)(long)e.getKey();
   if(Math.abs(x-ix)>radius||Math.abs(z-iz)>radius){e.getValue().mesh.dispose();for(float[] b:e.getValue().collision)solid.removeValue(b,true);it.remove();}
  }
  int budget=renderedFrames==0?25:2;for(int r=0;r<=radius&&budget>0;r++)for(int x=ix-r;x<=ix+r&&budget>0;x++)for(int z=iz-r;z<=iz+r&&budget>0;z++){
   if(x<-21||x>20||z<-21||z>20||tiles.containsKey(tileKey(x,z)))continue;generateTile(x,z);budget--;
  }
 }
 void generateTile(int i,int j){
  rng.setSeed(104L+i*73856093L+j*19349663L);
  if(city!=null){startMapGeometry();scenery.begin();city.tile(this,i,j);scenery.decorate(this,city,i,j);scenery.emitSurfaces(this);finishMapGeometry();Model source=mapBuilder.end();if(source.meshes.size>0)pieces.add(new ModelInstance(source));CityTile tile=new CityTile();tile.grass.addAll(scenery.moving);tile.mesh=new ModelCache();tile.mesh.begin();for(ModelInstance a:pieces)tile.mesh.add(a);tile.mesh.end();pieces.clear();source.dispose();tiles.put(tileKey(i,j),tile);return;}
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
  if(city!=null){realWorld();return;}
  vehicles.add(new Vehicle(5,8,0,true,false,"f4c52a"));
  
  vehicles.add(new Vehicle(-3,12,180,false,false,"c8433d"));
  vehicles.add(new Vehicle(-3,-8,180,false,false,"487caf"));
  for(int i=0;i<64;i++){float lane=(i%7-3)*STEP+(i%2==0?2.3f:-2.3f);float z=-130+(i/7)*28;vehicles.add(new Vehicle(lane,z,i%2==0?0:180,false,true,new String[]{"ad5145","c6c8c4","3d6282","776b55","242c35","789182"}[i%6]));}
  for(int i=0;i<90;i++){Walker w=new Walker((i%7-3)*STEP+(i%2==0?6.3f:-6.3f),-140+(i/7)*22,new String[]{"5290bc","d09b57","6b8c5b","ad6680"}[i%4]);w.heading=i%2==0?0:180;walkers.add(w);}
  
 }
 void realWorld(){
  StreetMap.Road r=city.spawn;float t=city.spawnT,side=city.spawnSide;
  vehicles.add(new Vehicle(r.px(t+2,side),r.pz(t+2,side),r.heading(),true,false,"f4c52a"));
  for(int i=0;i<34;i++){Vehicle v=new Vehicle(0,0,0,false,true,new String[]{"ad5145","c6c8c4","3d6282","776b55","242c35","789182"}[i%6]);spawnVehicle(v);vehicles.add(v);}
  for(int i=0;i<100;i++){Walker w=new Walker(0,0,new String[]{"5290bc","d09b57","6b8c5b","ad6680"}[i%4]);spawnWalker(w);walkers.add(w);}
 }
 void initValera(){
  if(city==null)return;
  StreetMap.Road r=city.recoveryRoad(spawnPos.x,spawnPos.z);
  if(r==null)r=city.nearbyWalk(new Random(94),spawnPos.x,spawnPos.z,60);
  if(r!=null){float t=MathUtils.clamp((spawnPos.x-r.x)*r.dx+(spawnPos.z-r.z)*r.dz,0,r.len);valeraX=r.px(t,0);valeraZ=r.pz(t,0);}
  else{valeraX=spawnPos.x;valeraZ=spawnPos.z;}
  valera=assets.new Actor(assets.human);valera.older();valera.tint(.40f,.35f,.28f);
  valeraMarker=new ModelInstance(model("cyl","f5c64c"));
  tokenMarker=new ModelInstance(model("sphere","8c70b5"));for(int i=0;i<20;i++)tokenModels.add(new ModelInstance(tokenMarker.model));
  boostProp=new ModelInstance(model("cyl","8c70b5"));
  prepareValeraStage();
 }
 int valeraGoal(){return valeraStage==0?3:valeraStage==1?2:valeraStage==2?3:valeraStage==3?20:0;}
 String valeraTask(){switch(valeraStage){case 0:return "Knock down 3 pedestrians";case 1:return "Bring 2 scooters to Valera";case 2:return "Win 3 fist encounters";case 3:return "Collect 20 fictional tokens";default:return "All jobs complete";}}
 void countValera(int stage,Walker w){
  if(!valeraActive||valeraStage!=stage||valeraProgress>=valeraGoal()||w.countedStage==stage)return;
  w.countedStage=stage;valeraProgress++;say("Valera: "+valeraProgress+"/"+valeraGoal());save();
 }
 void prepareValeraStage(){
  if(city==null||!valeraActive)return;
  if(valeraStage==1){
   Random rr=new Random(7319+valeraProgress);
   for(int i=deliveryScooters.size;i<2-valeraProgress;i++){
    for(int k=0;k<200;k++){StreetMap.Road r=city.nearbyWalk(rr,valeraX,valeraZ,150);if(r==null)continue;float t=r.len*.5f,side=rr.nextBoolean()?1:-1;float x=r.px(t,side*1.6f),z=r.pz(t,side*1.6f),d=Vector2.dst2(x,z,valeraX,valeraZ);
     if(d<40*40||d>145*145||city.onCarriageway(x,z,1)||blocked(x,z,.55f)||!city.walkable(x,z))continue;
     boolean free=true;for(Vehicle other:vehicles)if(Vector2.dst2(x,z,other.x,other.z)<12*12){free=false;break;}if(!free)continue;
     Vehicle v=new Vehicle(x,z,r.heading(),true,false,"e9b72a");v.delivery=true;vehicles.add(v);deliveryScooters.add(v);break;
    }
   }
  }else if(valeraStage==3){
   Random rr=new Random(11173);
   for(int i=missionTokens.size;i<20-valeraProgress;i++){
    for(int k=0;k<150;k++){StreetMap.Road r=city.nearbyWalk(rr,valeraX,valeraZ,100);if(r==null)continue;float t=rr.nextFloat()*r.len,x=r.px(t,0),z=r.pz(t,0);if(!city.walkable(x,z)||Vector2.dst2(x,z,valeraX,valeraZ)<36)continue;boolean free=true;for(Vector2 p:missionTokens)if(p.dst2(x,z)<16){free=false;break;}if(free){missionTokens.add(new Vector2(x,z));break;}}
   }
  }
 }
 void talkValera(){
  if(indoors()){say("Exit house first");return;}
  if(valera==null){say("Valera unavailable");return;}
  if(distance(valeraX,valeraZ)>36){say("Find Valera / yellow minimap dot");return;}
  if(valeraActive&&valeraStage==1&&mounted!=null&&mounted.delivery){
   Vehicle v=mounted;ride();if(mounted==v)return;vehicles.removeValue(v,true);deliveryScooters.removeValue(v,true);valeraProgress=Math.min(2,valeraProgress+1);say("Scooter delivered: "+valeraProgress+"/2");save();
  }
  if(valeraStage>=4){say("VALERA: Booster unlocked");return;}
  if(!valeraActive){valeraActive=true;valeraProgress=0;prepareValeraStage();say("VALERA: "+valeraTask());save();Gdx.app.log("GTArus","VALERA_MISSION "+valeraStage);return;}
  if(valeraProgress<valeraGoal()){if((valeraStage==1&&deliveryScooters.size<2-valeraProgress)||(valeraStage==3&&missionTokens.size<20-valeraProgress))prepareValeraStage();say("VALERA: "+valeraTask()+" "+valeraProgress+"/"+valeraGoal());return;}
  money+=250;valeraStage++;valeraProgress=0;missionTokens.clear();
  if(valeraStage>=4){boostUnlocked=true;valeraActive=false;say("VALERA: Fictional booster unlocked");Gdx.app.log("GTArus","VALERA_COMPLETE");}
  else{prepareValeraStage();say("VALERA: "+valeraTask());Gdx.app.log("GTArus","VALERA_MISSION "+valeraStage);}save();
 }
 void spit(){if(fallTime>0||spitTime>0||mounted!=null&&!mounted.scooter)return;spitTime=.72f;spitEmitted=false;smoke=false;beerTime=effectTime=0;if(life!=null){life.foodTime=0;life.phoneTime=0;}Gdx.app.log("GTArus","SPIT_START");}
 void kick(){
  if(mounted==null||!mounted.scooter||fallTime>0||kickTime>0||!grounded)return;
  kickSide=1;float best=3.0f*3.0f;for(Walker w:walkers){if(w.fall>0)continue;float d=distance(w.x,w.z);if(d<best){best=d;float lateral=(w.x-pos.x)*MathUtils.cosDeg(mounted.heading)-(w.z-pos.z)*MathUtils.sinDeg(mounted.heading);kickSide=lateral>0?1:-1;}}
  kickTime=.52f;kickHit=false;beerTime=effectTime=0;smoke=false;Gdx.app.log("GTArus","KICK_START");
 }
 void knockWalker(Walker w,float dx,float dz,float impulse){
  w.fall=3.2f;w.actor.resetAfterRagdoll();w.actor.pose("idle",0,false);w.actor.asset.place(w.actor.model,w.x,0,w.z,w.heading,0,0);w.actor.model.transform.scale(w.stature,w.stature,w.stature);
  w.rag=new StreetRagdoll(w.actor,dx*impulse,.65f,dz*impulse,1.3f);
 }
 void hitKick(){
  if(mounted==null||!mounted.scooter||indoors())return;
  float sn=MathUtils.sinDeg(mounted.heading),cs=MathUtils.cosDeg(mounted.heading);
  Walker target=null;float best=.36f*.36f;
  float px=pos.x+cs*kickSide*.77f+sn*.19f,pz=pos.z-sn*kickSide*.77f+cs*.19f;
  for(Walker w:walkers){if(w.fall>0||w.disabled)continue;float d=Vector2.dst2(px,pz,w.x,w.z);if(d<best&&!blocked((px+w.x)*.5f,(pz+w.z)*.5f,.05f)){best=d;target=w;}}
  if(target!=null){knockWalker(target,cs*kickSide,-sn*kickSide,1.35f);countValera(0,target);mounted.speed*=.96f;collisionShake=.12f;Gdx.app.log("GTArus","KICK_CONTACT");}
 }
 boolean vehicleContact(Vehicle v,Walker w){
  float sn=MathUtils.sinDeg(v.heading),cs=MathUtils.cosDeg(v.heading);
  float dx=w.x-v.x,dz=w.z-v.z,side=dx*cs-dz*sn,front=dx*sn+dz*cs;
  float halfWidth=v.scooter?(v.type==0?.19f:.26f):.80f,halfLength=v.scooter?(v.type==0?.48f:.72f):1.95f;
  // Circle against actual oriented vehicle footprint, with only one physics-step sweep.
  float swept=Vector2.dst(v.prevX,v.prevZ,v.x,v.z);
  float a=Math.max(0,Math.abs(side)-halfWidth),b=Math.max(0,Math.max(front-halfLength,-front-halfLength-swept));
  return a*a+b*b<.19f*.19f&&front>-.15f;
 }

 void spawnVehicle(Vehicle v){
  for(int attempt=0;attempt<30;attempt++){StreetMap.Road r=city.nearby(rng,pos.x,pos.z,150);boolean forward=rng.nextBoolean();float t=r.len*(.10f+rng.nextFloat()*.80f),side=v.scooter?(forward?1:-1)*(r.w/2+1.25f):(forward?1:-1)*r.w*.24f;
   float x=r.px(t,side),z=r.pz(t,side);if(distance(x,z)<(v.traffic?625:100)||blocked(x,z,v.scooter?.4f:1.2f)||vehicleBlocked(v,x,z))continue;
   v.route=r;v.routeT=t;v.routeSide=side;v.routeForward=forward;v.x=v.prevX=x;v.z=v.prevZ=z;v.heading=v.prevHeading=r.heading()+(forward?0:180);v.topple=0;v.stuck=0;v.speed=v.traffic?4:0;return;}
  if(v.route==null){v.x=997;v.z=997;v.stuck=-1.5f;}
 }
 void advanceVehicle(Vehicle v,float dt){
  StreetMap.Road r=v.route;if(r==null){spawnVehicle(v);return;}
  v.prevX=v.x;v.prevZ=v.z;v.prevHeading=v.heading;float speed=r.w<4.2f?2.5f:5.2f;float frontX=MathUtils.sinDeg(v.heading),frontZ=MathUtils.cosDeg(v.heading);
  for(Vehicle other:vehicles){if(other==v)continue;float dx=other.x-v.x,dz=other.z-v.z,along=dx*frontX+dz*frontZ,lateral=Math.abs(dx*frontZ-dz*frontX);
   if(along>0&&along<10&&lateral<1.6f)speed=Math.min(speed,Math.max(0,(along-3.5f)*1.6f));}
  for(Walker w:walkers){if(w.fall>0)continue;float dx=w.x-v.x,dz=w.z-v.z,along=dx*frontX+dz*frontZ;if(along>0&&along<7&&Math.abs(dx*frontZ-dz*frontX)<1.1f)speed=Math.min(speed,Math.max(0,(along-2.0f)*1.2f));}
  v.speed=Arcade.approach(v.speed,speed,dt*(speed<v.speed?8:3));
  float t=v.routeT+(v.routeForward?1:-1)*v.speed*dt;
  if(t<0||t>r.len){float x=v.routeForward?r.u:r.x,z=v.routeForward?r.v:r.z;StreetMap.Road n=city.next(r,v.routeForward,rng);boolean f=Vector2.dst2(x,z,n.x,n.z)<Vector2.dst2(x,z,n.u,n.v);if(n==r)f=!v.routeForward;v.route=n;v.routeForward=f;v.routeT=f?0:n.len;v.routeSide=(f?1:-1)*Math.max(.55f,n.w*.20f);return;}
  float x=r.px(t,v.routeSide),z=r.pz(t,v.routeSide),dx=x-v.x,dz=z-v.z,d=Vector2.len(dx,dz);
  if(d<.001f){v.routeT=t;return;}float k=Math.min(1,Math.max(.6f,v.speed)*dt/d),nx=v.x+dx*k,nz=v.z+dz*k;
  if(v.speed>.08f&&!vehicleBlocked(v,nx,nz)&&!blocked(nx,nz,1.05f)){v.x=nx;v.z=nz;if(d<=Math.max(.6f,v.speed)*dt+.06f)v.routeT=t;v.heading=turnTowards(v.heading,MathUtils.atan2(dx,dz)*MathUtils.radiansToDegrees,dt,100);v.stuck=0;v.recoveryReversed=false;}
  else{
   v.stuck+=dt;
   if(v.stuck>=2.0f&&v.stuck-dt<2.0f)Gdx.app.log("GTArus","TRAFFIC_STOP reason="+(blocked(nx,nz,1.05f)?"static_obstacle":"vehicle_or_pedestrian_gap")+" road="+r.kind);
   // Shift laterally over several simulation steps; never snap a blocked car into an adjacent lane.
   if(v.stuck>2.2f){
    float lane=Math.max(.9f,Math.min(1.7f,r.w*.18f));
    float targetSide=v.routeSide>=0?-lane:lane;
    float side=Arcade.approach(v.routeSide,targetSide,dt*1.25f);
    float sx=r.px(v.routeT,side),sz=r.pz(v.routeT,side);
    if(Math.abs(side-v.routeSide)>.001f&&!blocked(sx,sz,.95f)&&!vehicleBlocked(v,sx,sz)){
     v.routeSide=side;v.x=sx;v.z=sz;v.heading=turnTowards(v.heading,r.heading()+(v.routeForward?0:180),dt,120);v.speed=Math.max(v.speed,.65f);
    }
   }
   // Only recycle traffic outside the active play area. Nearby vehicles recover by reversing on their current road.
   if(v.stuck>8.0f&&distance(v.x,v.z)>85*85){spawnVehicle(v);v.stuck=0;}
   else if(v.stuck>8.0f&&!v.recoveryReversed){v.routeForward=!v.routeForward;v.recoveryReversed=true;v.speed=0;v.stuck=0;Gdx.app.log("GTArus","TRAFFIC_RECOVERY reverse road="+r.kind);}
  }
 }
 void punch(){if(fallTime>0||punchTime>0||mounted!=null)return;smoke=false;beerTime=effectTime=0;punchTime=.46f;punchHand=1-punchHand;punchHit=false;Gdx.app.log("GTArus","PUNCH_START");}
 void reportFight(){
  wantedLevel=Math.min(3,wantedLevel+1);wantedTimer=45f;
  say(wantedLevel>=3?"POLICE WARNING: stop fighting":"Police warning: stop fighting");
  Gdx.app.log("GTArus","WANTED_LEVEL "+wantedLevel);
  if(policeUnit==null&&city!=null){
   StreetMap.Road best=null;float bestT=0,bestSide=0,bestD=Float.MAX_VALUE;
   for(StreetMap.Road r:city.driveRoads){float t=MathUtils.clamp((pos.x-r.x)*r.dx+(pos.z-r.z)*r.dz,0,r.len);for(int side=-1;side<=1;side++){float off=side==0?0:side*(r.w*.28f),x=r.px(t,off),z=r.pz(t,off),d=Vector2.dst2(pos.x,pos.z,x,z);if(d<bestD&&d>18*18&&d<42*42&&!blocked(x,z,1.3f)){bestD=d;best=r;bestT=t;bestSide=off;}}}
   if(best!=null){float x=best.px(bestT,bestSide),z=best.pz(bestT,bestSide);policeUnit=new Vehicle(x,z,best.heading(),false,false,"e4e6e8");policeUnit.police=true;policeUnit.redBeacon=new ModelInstance(model("box","d64545"));policeUnit.blueBeacon=new ModelInstance(model("box","356bdb"));vehicles.add(policeUnit);policeTimer=18f;Gdx.app.log("GTArus","POLICE_ARRIVED");}
  }else if(policeUnit!=null)policeTimer=18f;
 }
 void hitPunch(){
  if(indoors())return;
  Walker hit=null;float best=.40f*.40f;
  float sn=MathUtils.sinDeg(yaw),cs=MathUtils.cosDeg(yaw),side=punchHand==0?-.13f:.13f;
  float px=pos.x+sn*.63f+cs*side,pz=pos.z+cs*.63f-sn*side;
  for(Walker w:walkers){if(w.fall>0||w.disabled)continue;float d=Vector2.dst2(px,pz,w.x,w.z);if(d<best&&!blocked((pos.x+w.x)*.5f,(pos.z+w.z)*.5f,.08f)){best=d;hit=w;}}
  if(hit!=null){reportFight();hit.bruises++;if(hit.bruises>=2){hit.bruises=0;knockWalker(hit,sn,cs,1.5f);countValera(2,hit);}else{hit.stagger=.48f;hit.waitTurn=.25f;hit.panic=2;hit.heading=turnTowards(hit.heading,yaw+180,1,120);}Gdx.app.log("GTArus","PUNCH_CONTACT");}
 }
 float turnTowards(float a,float b,float dt,float speed){float diff=((b-a+540)%360+360)%360-180;return a+Arcade.clamp(diff,-speed*dt,speed*dt);}
 void spawnWalker(Walker w){
  w.disabled=false;w.bruises=0;w.stagger=0;
  for(int i=0;i<60;i++){StreetMap.Road r=city.nearbyWalk(rng,pos.x,pos.z,110);if(r==null)break;float t=r.len*rng.nextFloat(),x=r.px(t,0),z=r.pz(t,0);
   if(distance(x,z)<64||distance(x,z)>105*105||!city.walkable(x,z))continue;
   boolean clear=true;for(int j=0;j<walkers.size;j++){Walker other=walkers.get(j);if(other!=w&&Vector2.dst2(x,z,other.x,other.z)<1.5f*1.5f){clear=false;break;}}if(!clear)continue;
   w.route=r;w.routeT=t;w.routeSide=0;w.routeForward=rng.nextBoolean();w.x=w.prevX=x;w.z=w.prevZ=z;w.heading=w.prevHeading=r.heading()+(w.routeForward?0:180);w.recovering=false;w.fall=0;w.rag=null;w.stuck=0;w.waitTurn=0;w.panic=0;return;
  }
  w.route=null;w.x=w.prevX=997;w.z=w.prevZ=997;w.waitTurn=1.4f;w.recovering=false;
 }
 void advanceWalker(Walker w,float dt){
  StreetMap.Road r=w.route;if(r==null){if(w.waitTurn<=0)spawnWalker(w);else w.waitTurn-=dt;return;}
  w.prevX=w.x;w.prevZ=w.z;w.prevHeading=w.heading;if(w.waitTurn>0){w.waitTurn-=dt;return;}
  w.panic=Math.max(0,w.panic-dt);
  if(mounted!=null&&mounted.speed>4&&Vector2.dst2(w.x,w.z,pos.x,pos.z)<25&&w.panic<=0){float ahead=(pos.x-w.x)*r.dx+(pos.z-w.z)*r.dz;w.routeForward=ahead<0;w.panic=2.5f;}
  float speed=w.walkSpeed*(w.panic>0&&!w.elderly?1.8f:1),dir=w.routeForward?1:-1,t=w.routeT+dir*speed*dt;
  if(t<0||t>r.len){
   float x=w.routeForward?r.u:r.x,z=w.routeForward?r.v:r.z;StreetMap.Road n=city.nextWalk(r,w.routeForward,rng);boolean f=Vector2.dst2(x,z,n.x,n.z)<Vector2.dst2(x,z,n.u,n.v);if(n==r)f=!w.routeForward;
   w.route=n;w.routeForward=f;w.routeT=f?0:n.len;w.routeSide=0;if(n==r)w.waitTurn=.25f+rng.nextFloat()*.45f;return;
  }
  float x=r.px(t,0),z=r.pz(t,0),dx=x-w.x,dz=z-w.z,d=Vector2.len(dx,dz);
  if(d<.001f){w.routeT=t;return;}
  float k=Math.min(1,speed*dt/d),nx=w.x+dx*k,nz=w.z+dz*k;boolean clear=city.walkable(nx,nz)||(w.recovering&&!blocked(nx,nz,.30f));
  for(int j=0;j<walkers.size;j++){Walker other=walkers.get(j);if(other!=w&&other.fall==0&&Vector2.dst2(nx,nz,other.x,other.z)<.62f*.62f&&Vector2.dst2(nx,nz,other.x,other.z)<Vector2.dst2(w.x,w.z,other.x,other.z)){clear=false;break;}}
  if(!clear&&city.walkable(nx,nz)){
   for(int side:new int[]{1,-1}){float ax=nx+dz/d*side*.20f,az=nz-dx/d*side*.20f;if(!city.walkable(ax,az))continue;boolean free=true;for(int j=0;j<walkers.size;j++){Walker other=walkers.get(j);if(other!=w&&other.fall==0&&Vector2.dst2(ax,az,other.x,other.z)<.58f*.58f){free=false;break;}}if(free){nx=ax;nz=az;clear=true;break;}}
  }
  if(clear){w.x=nx;w.z=nz;w.heading=turnTowards(w.heading,MathUtils.atan2(dx,dz)*MathUtils.radiansToDegrees,dt,120);if(d<=speed*dt+.08f){w.routeT=t;w.recovering=false;}w.stuck=0;}
  else{w.stuck+=dt;if(w.stuck>1.8f){w.routeForward=!w.routeForward;w.stuck=0;w.waitTurn=.5f+rng.nextFloat()*.6f;}}
 }

 void roadStrip(String c,float x,float y,float z,float width,float length,float h){ModelInstance a=new ModelInstance(model("box",c));a.transform.setToTranslation(x,y,z).rotate(Vector3.Y,h).scale(width,.09f,length);pieces.add(a);}
 void startMapGeometry(){
  if(facade==null){Pixmap p=new Pixmap(128,128,Pixmap.Format.RGBA8888);Random r=new Random(21);for(int y=0;y<128;y++)for(int x=0;x<128;x++){float v=.80f+r.nextFloat()*.15f;boolean border=x>25&&x<103&&y>20&&y<91,glass=x>31&&x<97&&y>26&&y<85;if(y%16==0)v*=.83f;if(border)v=.64f;if(glass){float f=.18f+.16f*(1-y/128f);p.drawPixel(x,y,Color.rgba8888(f*.8f,f,Math.min(1,f*1.22f),1));}else p.drawPixel(x,y,Color.rgba8888(v,v,v,1));}facade=new Texture(p,true);p.dispose();facade.setFilter(Texture.TextureFilter.MipMapLinearLinear,Texture.TextureFilter.Linear);facade.setWrap(Texture.TextureWrap.Repeat,Texture.TextureWrap.Repeat);textures.add(facade);}
  mapBuilder=new ModelBuilder();mapBuilder.begin();tileBuildings.clear();
  for(int n=0;n<facadeNames.length;n++){String name=facadeNames[n];Texture tex=facade;if(Gdx.files.internal("street/"+name+".jpg").exists()){String k="map_"+name;tex=groundTextures.get(k);if(tex==null){tex=new Texture(Gdx.files.internal("street/"+name+".jpg"),true);tex.setFilter(Texture.TextureFilter.MipMapLinearLinear,Texture.TextureFilter.Linear);tex.setWrap(Texture.TextureWrap.Repeat,Texture.TextureWrap.Repeat);groundTextures.put(k,tex);textures.add(tex);}}facadeTextures[n]=tex;}
 }
 int facadeStyle(StreetMap.Building b){if(b.kind.equals("house")||b.kind.equals("garage")||b.h<5.5f)return 3;int style=b.kind.contains("panel")?0:b.kind.contains("stalinka")?1:b.h>25?2:Math.floorMod((int)b.minX+(int)b.minZ,3);return style;}
 void mapBuilding(StreetMap.Building b){
  float cx=(b.minX+b.maxX)*.5f,cz=(b.minZ+b.maxZ)*.5f,w=Math.max(2,b.maxX-b.minX),d=Math.max(2,b.maxZ-b.minZ);
  StreetAssets.Asset asset=null;
  if(b.h>25)asset=((Math.abs((int)(b.minX*7+b.minZ*3))&1)==0?assets.towerA:assets.towerB);
  else if(b.h<6.5f&&(b.kind.equals("house")||b.kind.equals("detached")||b.kind.equals("residential")))asset=assets.house;

  if(asset!=null){
   ModelInstance inst=asset.instance();asset.place(inst,cx,0,cz,0,0,0);
   float modelW=Math.max(.1f,asset.dim.x*asset.scale),modelD=Math.max(.1f,asset.dim.z*asset.scale);
   float fit=Math.min(1f,Math.min(w/modelW,d/modelD));inst.transform.scl(fit,1,fit);pieces.add(inst);return;
  }
  tileBuildings.add(b);
 }
 void mapBridge(StreetMap.Road r){
  if(assets.bridge==null)return;
  ModelInstance inst=assets.bridge.instance();assets.bridge.place(inst,(r.x+r.u)*.5f,0,(r.z+r.v)*.5f,r.heading(),0,0);
  float sx=Math.max(.7f,r.w/Math.max(.1f,assets.bridge.dim.x*assets.bridge.scale));
  float sz=Math.max(1f,r.len/Math.max(.1f,assets.bridge.dim.z*assets.bridge.scale));
  inst.transform.scl(sx,1,sz);pieces.add(inst);
 }
 void finishMapGeometry(){
  if(tileBuildings.size==0)return;
  long attr=ATTR|VertexAttributes.Usage.ColorUnpacked;
  for(int style=0;style<facadeTextures.length;style++){boolean used=false;for(StreetMap.Building b:tileBuildings)if(facadeStyle(b)==style){if(!used){wallsPart=mapBuilder.part("facades_"+style,GL20.GL_TRIANGLES,attr,new Material(TextureAttribute.createDiffuse(facadeTextures[style]),ColorAttribute.createDiffuse(Color.WHITE)));used=true;}emitWalls(b,style);}}
  roofPart=mapBuilder.part("roofs",GL20.GL_TRIANGLES,VertexAttributes.Usage.Position|VertexAttributes.Usage.Normal|VertexAttributes.Usage.ColorUnpacked,new Material(ColorAttribute.createDiffuse(Color.WHITE)));
  for(StreetMap.Building b:tileBuildings)emitRoof(b);
 }
 void emitWalls(StreetMap.Building b,int style){
  float[] p=b.p;float area=0;for(int i=0,j=p.length-2;i<p.length;j=i,i+=2)area+=p[j]*p[i+1]-p[i]*p[j+1];
  boolean photo=groundTextures.containsKey("map_"+facadeNames[style]);Color col=Color.valueOf(b.kind.equals("house")?new String[]{"eed6ae","c8ddca","d9b4a1","e2dbcc","a8c8db"}[Math.floorMod((int)(b.minX*7+b.minZ*3),5)]:b.material.equals("brick")?"bc9e8d":photo?"eee8df":b.kind.contains("panel")?"b4b1a6":b.kind.contains("stalinka")?"cbb28c":"b88f78");Color base=col.cpy().mul(.83f,.84f,.86f,1);
  for(int i=0,j=p.length-2;i<p.length;j=i,i+=2){float ax=p[j],az=p[j+1],bx=p[i],bz=p[i+1];float dx=bx-ax,dz=bz-az,len=Vector2.len(dx,dz);if(len<.1f)continue;float sign=area>0?1:-1;Vector3 n=new Vector3(dz*sign,0,-dx*sign).nor();float u=Math.max(1,Math.round(len/(photo?(style==2?13:style==3?7:9):3.2f))),v=Math.max(1,Math.round(b.h/(photo?(style==2?13:style==3?7:9):3.1f)));
   MeshPartBuilder.VertexInfo a=new MeshPartBuilder.VertexInfo().setPos(ax,0,az).setNor(n).setUV(0,0).setCol(base),c=new MeshPartBuilder.VertexInfo().setPos(ax,b.h,az).setNor(n).setUV(0,v).setCol(col),d=new MeshPartBuilder.VertexInfo().setPos(bx,b.h,bz).setNor(n).setUV(u,v).setCol(col),e=new MeshPartBuilder.VertexInfo().setPos(bx,0,bz).setNor(n).setUV(u,0).setCol(base);
   if(area>0)wallsPart.rect(a,c,d,e);else wallsPart.rect(e,d,c,a);
   if(len>2){float midx=(ax+bx)/2,midz=(az+bz)/2,heading=MathUtils.atan2(dx,dz)*MathUtils.radiansToDegrees;for(float level:new float[]{.35f,b.h-.10f}){ModelInstance ledge=new ModelInstance(model("box",level<1?"777a75":"777e83"));ledge.transform.setToTranslation(midx+n.x*.045f,level,midz+n.z*.045f).rotate(Vector3.Y,heading).scale(.20f,.22f,len+.08f);pieces.add(ledge);}
    if(len>5&&b.h>4&&style!=2&&!photo){float width=Math.min(1.35f,len*.24f);for(float level=1.5f;level<b.h-.7f;level+=3.1f){int windows=Math.min(12,Math.max(1,(int)(len/3.3f)));for(int wi=0;wi<windows;wi++){float t=(wi+.5f)/windows,wx=ax+dx*t,wz=az+dz*t;ModelInstance frame=new ModelInstance(model("box","b5b1a7"));frame.transform.setToTranslation(wx+n.x*.045f,level,wz+n.z*.045f).rotate(Vector3.Y,heading).scale(.10f,1.42f,width);pieces.add(frame);ModelInstance glass=new ModelInstance(model("box","435866"));glass.transform.setToTranslation(wx+n.x*.105f,level,wz+n.z*.105f).rotate(Vector3.Y,heading).scale(.035f,1.21f,width-.17f);pieces.add(glass);}}}
    if(b.h>8&&len>8&&b.kind.contains("panel")&&Math.abs((int)(ax+az))%3==0){for(float level=3;level<b.h-1;level+=6.2f){for(float t=.25f;t<.9f;t+=.43f){float x=ax+dx*t,z=az+dz*t;ModelInstance balcony=new ModelInstance(model("box","aaa8a1"));balcony.transform.setToTranslation(x+n.x*.55f,level,z+n.z*.55f).rotate(Vector3.Y,heading).scale(1.05f,.14f,Math.min(3.0f,len*.24f));pieces.add(balcony);ModelInstance railing=new ModelInstance(model("box","555c60"));railing.transform.setToTranslation(x+n.x*1.03f,level+.35f,z+n.z*1.03f).rotate(Vector3.Y,heading).scale(.065f,.56f,Math.min(3.0f,len*.24f));pieces.add(railing);}}}
   }
  }
 }
 void emitRoof(StreetMap.Building b){float[] p=b.p;
  ShortArray idx=new EarClippingTriangulator().computeTriangles(p);
  Color roof=Color.valueOf(b.kind.equals("house")?new String[]{"775148","58636b","6d7669","72645b"}[Math.floorMod((int)(b.minX+b.minZ),4)]:"626a70");
  if(b.roof.equals("gabled")&&p.length==8&&b.h<10){Vector3 a=new Vector3(p[0],b.h,p[1]),c=new Vector3(p[2],b.h,p[3]),d=new Vector3(p[4],b.h,p[5]),e=new Vector3(p[6],b.h,p[7]);if(a.dst2(c)<c.dst2(d)){Vector3 tmp=a;a=c;c=d;d=e;e=tmp;}float rise=MathUtils.clamp(c.dst(d)*.26f,.55f,2.4f);Vector3 r=a.cpy().lerp(e,.5f).add(0,rise,0),q=c.cpy().lerp(d,.5f).add(0,rise,0);roofTriangle(a,c,q,roof);roofTriangle(a,q,r,roof);roofTriangle(e,r,q,roof);roofTriangle(e,q,d,roof);roofTriangle(a,r,e,roof);roofTriangle(c,d,q,roof);return;}
  for(int i=0;i<idx.size;i+=3){int a=idx.get(i)*2,c=idx.get(i+1)*2,d=idx.get(i+2)*2;Vector3 x=new Vector3(p[a],b.h,p[a+1]),y=new Vector3(p[c],b.h,p[c+1]),z=new Vector3(p[d],b.h,p[d+1]);if(y.cpy().sub(x).crs(z.cpy().sub(x)).y<0){Vector3 t=y;y=z;z=t;}roofPart.triangle(new MeshPartBuilder.VertexInfo().setPos(x).setNor(Vector3.Y).setCol(roof),new MeshPartBuilder.VertexInfo().setPos(y).setNor(Vector3.Y).setCol(roof),new MeshPartBuilder.VertexInfo().setPos(z).setNor(Vector3.Y).setCol(roof));}
 }
 void roofTriangle(Vector3 a,Vector3 b,Vector3 c,Color color){Vector3 n=b.cpy().sub(a).crs(c.cpy().sub(a)).nor();if(n.y<0){Vector3 t=b;b=c;c=t;n.scl(-1);}roofPart.triangle(new MeshPartBuilder.VertexInfo().setPos(a).setNor(n).setCol(color),new MeshPartBuilder.VertexInfo().setPos(b).setNor(n).setCol(color),new MeshPartBuilder.VertexInfo().setPos(c).setNor(n).setCol(color));}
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
 boolean indoors(){return interior!=null&&interior.inside;}
 boolean blocked(float x,float z,float radius){
  if(indoors())return interior.blocked(x,z,radius);
  if(Math.abs(x)>LIMIT||Math.abs(z)>LIMIT)return true;
  if(city!=null)return city.blocked(x,z,radius)||(city.inWater(x,z,radius)&&!city.onBridge(x,z,radius));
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
 boolean vehicleBlocksPlayer(float x,float z){
  for(Vehicle v:vehicles){float radius=v.scooter?.52f:1.18f;float reach=radius+.35f;if(Vector2.dst2(x,z,v.x,v.z)<reach*reach)return true;}
  return false;
 }
 void ride(){
  if(indoors()){say("Exit house first");return;}
  if(!grounded||fallTime>0)return;
  if(mounted!=null){clearInput();cameraSnap=true;manualLift=0;float ex=mounted.x+MathUtils.cosDeg(mounted.heading)*1.4f,ez=mounted.z-MathUtils.sinDeg(mounted.heading)*1.4f;if(blocked(ex,ez,.35f)){ex=mounted.x-MathUtils.cosDeg(mounted.heading)*1.4f;ez=mounted.z+MathUtils.sinDeg(mounted.heading)*1.4f;if(blocked(ex,ez,.35f))return;}pos.set(ex,0,ez);mounted.speed=0;mounted=null;say("On foot");return;}
  Vehicle nearest=null;float best=2.2f*2.2f;
  for(Vehicle v:vehicles){float d=Vector2.dst2(pos.x,pos.z,v.x,v.z);if(d<best){best=d;nearest=v;}}
  if(nearest==null){say("Move closer to a vehicle");return;}
  mounted=nearest;cameraSnap=true;mounted.speed=0;mounted.topple=0;mounted.traffic=false;balanceTime=manualLift=0;pos.set(mounted.x,0,mounted.z);yaw=mounted.heading;facing=yaw;lookCooldown=0;Gdx.app.log("GTArus","RIDE_OK "+mounted.scooter);say(mounted.type==1?"Bicycle":mounted.type==2?"Pit bike":mounted.scooter?"Electric scooter / GAS + STEER":"Car");
 }
 void trick(){if(!grounded||fallTime>0)return;if(mounted!=null&&!mounted.scooter){say("Scooters only");return;}
  grounded=false;airY=.01f;airV=mounted==null?4.3f:5.5f;airAge=0;airDuration=2*airV/12f;jumpTime=airDuration;
  if(mounted!=null){trickKind=nextTrick;Gdx.app.log("GTArus","TRICK_STARTED "+trickKind);say(new String[]{"BUNNY HOP","TAILWHIP","180 SPIN"}[trickKind]);}
 }
 void finishJump(){grounded=true;airY=airV=jumpTime=0;
  if(mounted!=null&&mounted.scooter){if(trickKind==2){mounted.heading+=180;mounted.speed=0;yaw=mounted.heading;}combo=comboTimer>0?Math.min(combo+1,5):1;comboTimer=4;int points=100*combo;score+=points;money+=points/10;tricks++;say("LANDING +"+points);Gdx.app.log("GTArus","TRICK_LANDED "+trickKind);save();}
 }
 void update(float dt){
  if(paused||(extras!=null&&extras.menu)||(life!=null&&life.page!=0))return;
  spitTime=Math.max(0,spitTime-dt);for(int i=spitDrops.size-1;i>=0;i--){SpitDrop d=spitDrops.get(i);d.age+=dt;d.v.y-=9.8f*dt;d.p.mulAdd(d.v,dt);if(d.age>1.1f||d.p.y<.03f||blocked(d.p.x,d.p.z,.025f))spitDrops.removeIndex(i);}
  if(life!=null)life.update(dt);
  if(extras!=null&&!indoors())extras.update(dt);
  elapsed+=dt;if(wantedTimer>0){wantedTimer=Math.max(0,wantedTimer-dt);if(wantedTimer==0){wantedLevel=0;say("Police warning expired");}}if(policeUnit!=null){float pdx=pos.x-policeUnit.x,pdz=pos.z-policeUnit.z,pdist=Vector2.len(pdx,pdz);if(pdist>9.5f&&pdist>.01f){float step=Math.min(pdist-9.5f,dt*5.2f),nx=policeUnit.x+pdx/pdist*step,nz=policeUnit.z+pdz/pdist*step;if(!blocked(nx,nz,1.25f)){policeUnit.prevX=policeUnit.x;policeUnit.prevZ=policeUnit.z;policeUnit.x=nx;policeUnit.z=nz;policeUnit.heading=MathUtils.atan2(pdx,pdz)*MathUtils.radiansToDegrees;}}policeTimer-=dt;if(policeTimer<=0){vehicles.removeValue(policeUnit,true);policeUnit=null;Gdx.app.log("GTArus","POLICE_DEPARTED");}}aiClock+=dt;boolean aiTick=aiClock>=1f/30f;float aiDt=aiTick?aiClock:0;if(aiTick)aiClock=0;lookCooldown=Math.max(0,lookCooldown-dt);collisionShake=Math.max(0,collisionShake-dt*3);comboTimer=Math.max(0,comboTimer-dt);missionCooldown=Math.max(0,missionCooldown-dt);
  boostTime=Math.max(0,boostTime-dt);stumbleCooldown=Math.max(0,stumbleCooldown-dt);if(stumbleCooldown<=0&&fallTime<=0&&effectTime<=0&&grounded&&(boostTime>0||partyTime>4)){float risk=boostTime>0?.23f:.08f;if(rng.nextFloat()<risk*dt){stumbleCooldown=7;stumble();}}if(kickTime>0){kickTime=Math.max(0,kickTime-dt);if(kickTime<.26f&&!kickHit){kickHit=true;hitKick();}}if(aiTick&&!indoors()&&valeraActive&&valeraStage==3){for(int i=missionTokens.size-1;i>=0;i--){Vector2 p=missionTokens.get(i);if(distance(p.x,p.y)<1.7f*1.7f){missionTokens.removeIndex(i);valeraProgress++;say("Tokens "+valeraProgress+"/20");save();}}}effectTime=Math.max(0,effectTime-dt);effectGesture=Arcade.approach(effectGesture,effectTime>.65f&&effectTime<2.3f?1:0,dt*2.8f);beerTime=Math.max(0,beerTime-dt);drunk=Math.max(0,drunk-dt*.009f);partyTime=Math.max(0,partyTime-dt);if(punchTime>0){punchTime=Math.max(0,punchTime-dt);if(punchTime<.23f&&!punchHit){punchHit=true;hitPunch();}}beerGesture=Arcade.approach(beerGesture,beerTime>.75f&&beerTime<2.65f?1:0,dt*2.5f);
  smokeDizzy=Math.max(0,smokeDizzy-dt*.055f);if(smoke){smokeLeft-=dt;if(smokeLeft<=0){smoke=false;smokeAnchorReady=false;}float phase=(18-smokeLeft)%4.2f;smokeGesture=Arcade.approach(smokeGesture,phase>.25f&&phase<1.95f?1:0,dt*2.4f);if(phase>1.3f&&phase<1.6f)smokeDizzy=Math.min(.65f,smokeDizzy+dt*.40f);}else smokeGesture=Arcade.approach(smokeGesture,0,dt*3);
  if(city==null&&missionCooldown==0){
   if(mission==0&&distance(missionX,missionZ)<100)completeMission();
   else if(mission==1&&tricks>=3)completeMission();
   else if(mission==2&&mounted!=null&&!mounted.scooter&&distance(missionX,missionZ)<144)completeMission();
   else if(mission==3&&distance(missionX,missionZ)<100)completeMission();
  }
  saveClock+=dt;if(saveClock>20){saveClock=0;save();}
  noticeTime=Math.max(0,noticeTime-dt);fx=Math.max(0,fx-dt);if(!grounded){airAge+=dt;airV-=12*dt;airY+=airV*dt;jumpTime=Math.max(0,airDuration-airAge);if(airY<=0)finishJump();}
  if(fallTime>0){fallTime=Math.max(0,fallTime-dt);if(playerRag!=null){playerRag.step(dt,this);Vector3 c=playerRag.center();pos.set(c.x,0,c.z);}if(fallenScooter!=null){fallenScooter.topple=Arcade.approach(fallenScooter.topple,fallSpin>0?78:-78,dt*230);float nx=fallenScooter.x+fallVX*dt*.48f,nz=fallenScooter.z+fallVZ*dt*.48f;if(!blocked(nx,nz,.35f)){fallenScooter.x=nx;fallenScooter.z=nz;}fallVX*=Math.max(0,1-4.2f*dt);fallVZ*=Math.max(0,1-4.2f*dt);}if(fallTime==0){playerRag=null;avatar.resetAfterRagdoll();Gdx.app.log("GTArus","RIDER_RECOVERED");say(fallenScooter!=null?"Get back on the scooter":"Recovered");}}
  else if(mounted==null){
   float dx=MathUtils.sinDeg(yaw)*joyY-MathUtils.cosDeg(yaw)*joyX;
   float dz=MathUtils.cosDeg(yaw)*joyY+MathUtils.sinDeg(yaw)*joyX;
   if(Math.abs(dx)+Math.abs(dz)>.02f)facing=MathUtils.atan2(dx,dz)*MathUtils.radiansToDegrees;
   // Human walking speed: at most 1.25 metres/sec (4.5 km/h).
   float input=Vector2.len(dx,dz),speed=1.25f;
   if(input>1){dx/=input;dz/=input;input=1;}
   float wobble=grounded?Math.max(Math.min(1,partyTime/3),boostTime>0?1:0):0;
   if(input>.05f&&wobble>0){float a=MathUtils.sin(elapsed*3.1f)*wobble*.72f;float cx=MathUtils.cos(a),sx=MathUtils.sin(a),tx=dx;dx=tx*cx-dz*sx;dz=tx*sx+dz*cx;speed*=.75f;}
   moveX=Arcade.approach(moveX,dx*speed,dt*4);moveZ=Arcade.approach(moveZ,dz*speed,dt*4);
   float actual=Vector2.len(moveX,moveZ);if(actual>1.25f){moveX*=1.25f/actual;moveZ*=1.25f/actual;}
   if(!blocked(pos.x+moveX*dt,pos.z,.35f)&&!vehicleBlocksPlayer(pos.x+moveX*dt,pos.z))pos.x+=moveX*dt;else moveX=0;
   if(!blocked(pos.x,pos.z+moveZ*dt,.35f)&&!vehicleBlocksPlayer(pos.x,pos.z+moveZ*dt))pos.z+=moveZ*dt;else moveZ=0;
  }else{
   Vehicle v=mounted;float max=v.maxSpeed;v.pedalPhase+=Math.abs(v.speed)*dt*1.6f;
   rideLean=MathUtils.lerp(rideLean,v.scooter?joyX*Math.min(22,Math.abs(v.speed)*2.1f):0,Math.min(1,dt*8));
   float throttle=gasPointer>=0?1:0;float braking=brakePointer>=0?1:0;float priorSpeed=v.speed;
   float target=braking>0?0:throttle*max;v.speed=Arcade.approach(Math.max(0,v.speed),target,dt*(braking>0?8:throttle>0?4.2f:1.6f));
   float oldManual=manualLift;boolean wheelie=v.scooter&&grounded&&v.speed>.75f&&joyY<-.48f;manualLift=Arcade.approach(manualLift,wheelie?MathUtils.lerp(23,43,Arcade.clamp((-joyY-.48f)/.52f,0,1)):0,dt*(wheelie?70:100));if(manualLift>16&&wheelie)manualSeconds+=dt;else if(manualSeconds>0){if(manualSeconds>.5f){int pts=(int)(manualSeconds*120);score+=pts;say("WHEELIE +"+pts);Gdx.app.log("GTArus","WHEELIE_LANDED "+pts);}manualSeconds=0;}if(oldManual<=16&&manualLift>16)Gdx.app.log("GTArus","WHEELIE_ACTIVE");
   v.heading-=joyX*dt*(v.scooter?(manualLift>15?38:65):43)*Arcade.clamp(Math.abs(v.speed)/2,.18f,1)*(v.speed<0?-1:1);
   v.prevX=v.x;v.prevZ=v.z;float nx=v.x+MathUtils.sinDeg(v.heading)*v.speed*dt,nz=v.z+MathUtils.cosDeg(v.heading)*v.speed*dt;
   if(!blocked(nx,nz,v.scooter?.35f:1.35f)&&!vehicleBlocked(v,nx,nz)){v.x=nx;v.z=nz;}else{if(v.scooter&&v.speed>4.1f)wipeout(v,"impact");else{v.speed=0;collisionShake=.24f;}}
   if(mounted==v){pos.set(v.x,0,v.z);facing=v.heading;if(priorSpeed<2&&v.speed>=2)Gdx.app.log("GTArus","FORWARD_SPEED_OK");if(wheelie&&manualLift>38&&joyY<-.92f){balanceTime+=dt;if(balanceTime>2.6f)wipeout(v,"lost balance");}else balanceTime=Math.max(0,balanceTime-dt*2);}
   if(mounted==v&&look<0&&lookCooldown<=0){float err=((v.heading-yaw+540)%360+360)%360-180;yaw+=err*Math.min(1,dt*6.5f);}
  }
  
  if(!indoors()){
  if(aiTick)for(int i=0;i<vehicles.size;i++){
   Vehicle v=vehicles.get(i);
   if(city!=null&&v!=mounted){if(v.traffic){if(Vector2.dst2(pos.x,pos.z,v.x,v.z)>210*210){if(v.stuck<0)v.stuck+=aiDt;else spawnVehicle(v);}else advanceVehicle(v,aiDt);}else if(!v.scooter&&v!=fallenScooter&&Vector2.dst2(pos.x,pos.z,v.x,v.z)>220*220)spawnVehicle(v);continue;}
   if(v!=mounted&&!v.scooter&&Vector2.dst2(pos.x,pos.z,v.x,v.z)>240*240){
    int gx=tileX+rng.nextInt(7)-3,gz=tileZ+rng.nextInt(7)-3;
    v.x=Arcade.clamp(gx*STEP+(v.scooter?6.3f:2.3f),-990,990);v.z=Arcade.clamp(gz*STEP+10+rng.nextInt(25),-990,990);
   }
   if(!v.traffic)continue;
   float next=v.z+MathUtils.cosDeg(v.heading)*7*dt;
   if(!vehicleBlocked(v,v.x,next))v.z=next;
   if(v.z>LIMIT)v.z=-LIMIT;if(v.z<-LIMIT)v.z=LIMIT;
  }
  for(Walker w:walkers){
   if(w.disabled){if(city!=null&&distance(w.x,w.z)>85*85){spawnWalker(w);}else{w.fall=20;if(w.rag!=null)w.rag.step(dt,this);}continue;}
   if(city!=null&&Vector2.dst2(pos.x,pos.z,w.x,w.z)>145*145){if(!aiTick)continue;if(w.waitTurn>0){w.waitTurn-=aiDt;continue;}spawnWalker(w);if(w.route==null)continue;}
   else if(city==null&&Vector2.dst2(pos.x,pos.z,w.x,w.z)>230*230){w.x=Arcade.clamp((tileX+rng.nextInt(7)-3)*STEP+6.3f,-990,990);w.z=Arcade.clamp((tileZ+rng.nextInt(7)-3)*STEP+10+rng.nextInt(25),-990,990);w.fall=0;}
   if(w.fall>0){w.fall=Math.max(0,w.fall-dt);if(w.rag!=null){w.rag.step(dt,this);Vector3 c=w.rag.center();w.x=c.x;w.z=c.z;}if(w.fall<=0){w.rag=null;w.actor.resetAfterRagdoll();if(city!=null){StreetMap.Road safe=city.recoveryRoad(w.x,w.z);if(safe!=null){w.route=safe;w.routeT=MathUtils.clamp((w.x-safe.x)*safe.dx+(w.z-safe.z)*safe.dz,0,safe.len);w.routeForward=rng.nextBoolean();w.recovering=!city.walkable(w.x,w.z);w.prevX=w.x;w.prevZ=w.z;w.prevHeading=w.heading;w.panic=3;w.waitTurn=.4f;}else if(distance(w.x,w.z)>60*60)spawnWalker(w);else{w.route=null;w.waitTurn=2;}}}continue;}
   w.stagger=Math.max(0,w.stagger-dt);if(w.stagger>0){w.prevX=w.x;w.prevZ=w.z;continue;}
   w.fallAngle=w.fallRoll=w.fallY=0;w.phase+=dt*6;if(city!=null){if(aiTick)advanceWalker(w,aiDt);}else{float next=w.z+MathUtils.cosDeg(w.heading)*dt*1.35f;if(!blocked(w.x,next,.28f))w.z=next;else w.heading+=180;}
   if(mounted!=null&&Math.abs(mounted.speed)>1.8f&&airY<.45f&&vehicleContact(mounted,w)){
    float impulse=Math.min(3.2f,Math.abs(mounted.speed)*.48f);w.vx=MathUtils.sinDeg(mounted.heading)*impulse*Math.signum(mounted.speed);w.vz=MathUtils.cosDeg(mounted.heading)*impulse*Math.signum(mounted.speed);w.heading=mounted.heading;w.fall=3.0f;w.fallAngle=0;w.fallV=Math.min(3,impulse*.5f);w.fallY=.03f;w.spin=(rng.nextBoolean()?1:-1)*35;w.actor.pose("walk",0,false);w.actor.asset.place(w.actor.model,w.x,0,w.z,w.heading,0,0);w.actor.model.transform.scale(w.stature,w.stature,w.stature);w.rag=new StreetRagdoll(w.actor,w.vx,w.fallV,w.vz,w.spin*.055f);Vehicle hit=mounted;float prior=hit.speed;hit.speed*=hit.scooter?.86f:.68f;collisionShake=.25f;impacts++;if(hit.scooter){countValera(0,w);if(prior>4.1f&&manualLift>28)wipeout(hit,"unstable collision");else say("Contact");}else say("Collision");
   }
  }
  }
  if(smoke&&smokeAnchorReady){smokeClock+=dt;if(smokeClock>.12f){smokeClock=0;if(puffs.size<22)puffs.add(new Puff(smokeTip.x,smokeTip.y,smokeTip.z));}}
  for(int i=puffs.size-1;i>=0;i--){Puff p=puffs.get(i);p.t+=dt;p.y+=dt*.22f;p.x+=dt*.07f;p.z+=dt*.08f;if(p.t>1.8f)puffs.removeIndex(i);}
 }
 void stumble(){if(mounted!=null){wipeout(mounted,"lost balance");return;}avatar.firstPerson(false);avatar.resetAfterRagdoll();assets.human.place(avatar.model,pos.x,0,pos.z,facing,0,0);fallTime=2.4f;fallenScooter=null;fallVX=moveX;fallVZ=moveZ;fallSpin=1;playerRag=new StreetRagdoll(avatar,moveX*.65f,.4f,moveZ*.65f,1.1f);moveX=moveZ=0;beerTime=effectTime=0;smoke=false;clearInput();collisionShake=.7f;Gdx.app.log("GTArus","EFFECT_STUMBLE");say("Lost balance");}
 void wipeout(Vehicle v,String cause){if(mounted!=v)return;float speed=v.speed;fallTime=2.4f;fallVX=MathUtils.sinDeg(v.heading)*speed*.85f;fallVZ=MathUtils.cosDeg(v.heading)*speed*.85f;fallLift=.15f+airY;fallVertical=1.5f;fallSpin=joyX<0?-1:1;fallenScooter=v;avatar.firstPerson(false);if(renderedFrames<2){avatar.pose("idle",0,false);assets.human.place(avatar.model,v.x,.18f,v.z,v.heading,0,0);}playerRag=new StreetRagdoll(avatar,fallVX,1.9f,fallVZ,fallSpin*2.1f);beerTime=effectTime=0;pos.set(v.x,0,v.z);v.speed=0;v.traffic=false;mounted=null;grounded=true;airY=airV=manualLift=balanceTime=manualSeconds=0;smoke=false;clearInput();collisionShake=1;Gdx.app.log("GTArus","RIDER_FALL "+cause);say("Wipeout: "+cause);}
 float lift(){return airY;}
 void camera(float dt){
  float a=yaw+(collisionShake>0?MathUtils.sin(elapsed*24)*collisionShake*1.4f:0)+MathUtils.sin(elapsed*1.7f)*drunk*2.0f+MathUtils.sin(elapsed*1.15f)*Math.min(1,partyTime/4)*4.0f+MathUtils.sin(elapsed*1.3f)*smokeDizzy*1.2f;
  float rad=pitch*MathUtils.degreesToRadians;
  float sy=MathUtils.sinDeg(a),cy=MathUtils.cosDeg(a);
  float eye=first?(mounted==null?1.64f:mounted.type>0?1.48f:mounted.scooter?1.63f:1.38f):1.50f;
  float focusY=fallTime>0&&playerRag!=null?MathUtils.clamp(playerRag.head().y+.16f,.52f,1.7f):eye+lift();
  stuntCamera= MathUtils.lerp(stuntCamera,mounted!=null&&mounted.scooter?Math.max(manualLift/43f,grounded?0:.65f):0,Math.min(1,dt*8));
  if(first){float scooter=mounted!=null&&mounted.scooter?1:0;float offset=scooter*(-.26f-.48f*stuntCamera)+(1-scooter)*.10f;cameraTarget.set(pos.x+sy*offset,focusY-.035f*scooter+stuntCamera*.10f,pos.z+cy*offset);if(fallTime>0&&playerRag!=null){Vector3 head=playerRag.head();cameraTarget.set(head.x,MathUtils.clamp(head.y+.20f,.52f,1.85f),head.z);}if(cameraSnap||cam.position.dst2(cameraTarget)>16)cam.position.set(cameraTarget);else if(fallTime>0)cam.position.lerp(cameraTarget,1-(float)Math.exp(-dt*9));else cam.position.set(cameraTarget);
   float viewRad=rad-scooter*.23f+stuntCamera*.17f+MathUtils.sin(elapsed*1.6f)*drunk*.045f-.10f*Math.max(smokeGesture,Math.max(beerGesture,effectGesture));cam.direction.set(sy*MathUtils.cos(viewRad),MathUtils.sin(viewRad),cy*MathUtils.cos(viewRad)).nor();cam.up.set(Vector3.Y).rotate(cam.direction,MathUtils.sin(elapsed*1.15f)*drunk*4f);
  }else{
   float dist=mounted!=null&&!mounted.scooter?6.5f:3.9f;
   float orbit=MathUtils.clamp(.13f-rad,-.34f,.85f);
   float safe=dist;
   for(float d=.35f;d<=dist;d+=.3f)if(blocked(pos.x-sy*MathUtils.cos(orbit)*d,pos.z-cy*MathUtils.cos(orbit)*d,.25f)){safe=Math.max(.35f,d-.35f);break;}
   cameraTarget.set(pos.x-sy*MathUtils.cos(orbit)*safe,Math.max(.7f,focusY+MathUtils.sin(orbit)*safe),pos.z-cy*MathUtils.cos(orbit)*safe);
   if(cameraSnap||cam.position.dst2(cameraTarget)>100||blocked(cam.position.x,cam.position.z,.2f))cam.position.set(cameraTarget);else cam.position.lerp(cameraTarget,1-(float)Math.exp(-dt*13));
   cam.up.set(Vector3.Y);cam.lookAt(pos.x+sy*1.1f,focusY,pos.z+cy*1.1f);
  }
  cam.fieldOfView=(first?86+stuntCamera*3:68)+MathUtils.sin(elapsed*1.6f)*Math.min(1,partyTime/4)*6f;cam.update();cameraSnap=false;
 }
 int renderedFrames=0;
 @Override public void render(){
  float dt=Math.min(.10f,Gdx.graphics.getDeltaTime());frameDt=dt;float left=dt;while(left>0){float step=Math.min(left,1f/90f);update(step);left-=step;}camera(dt);streamCity();
  Gdx.gl.glViewport(0,0,Gdx.graphics.getBackBufferWidth(),Gdx.graphics.getBackBufferHeight());
  float light=indoors()?.35f:night?.22f:.94f;
  sky.set(night?.07f:.53f,night?.12f:.73f,night?.22f:.91f,1);
  sunlight.color.set(light,light*.95f,night?.42f:light*.85f,1);
  ((ColorAttribute)env.get(ColorAttribute.AmbientLight)).color.set(indoors()?.79f:night?.20f:.39f,indoors()?.74f:night?.25f:.43f,indoors()?.66f:night?.36f:.49f,1);
  ((ColorAttribute)env.get(ColorAttribute.Fog)).color.set(sky);
  cam.far=highQuality?300:155;cam.update();
  opaque.clear();casters.clear();if(indoors()){interior.draw();}else{
  if(extras!=null)extras.draw();
  for(Map.Entry<Long,CityTile> e:tiles.entrySet()){int tx=(int)(e.getKey()>>32),tz=(int)(long)e.getKey();if(Vector2.dst2(pos.x,pos.z,tx*STEP+24,tz*STEP+24)<(highQuality?285*285:155*155)){opaque.add(e.getValue().mesh);scenery.draw(this,e.getValue().grass);if(Vector2.dst2(pos.x,pos.z,tx*STEP+24,tz*STEP+24)<78*78)casters.add(e.getValue().mesh);}}
  if(city==null){marker.transform.setToTranslation(missionX,.16f,missionZ).scale(3,.14f,3);opaque.add(marker);}if(valera!=null&&distance(valeraX,valeraZ)<100*100){valera.pose("idle",paused?0:frameDt,false);valera.asset.place(valera.model,valeraX,0,valeraZ,MathUtils.atan2(pos.x-valeraX,pos.z-valeraZ)*MathUtils.radiansToDegrees,5,0);valera.model.transform.scale(.96f,.96f,.96f);opaque.add(valera.model);casters.add(valera.model);valeraMarker.transform.setToTranslation(valeraX,2.08f+MathUtils.sin(elapsed*2)*.08f,valeraZ).scale(.30f,.15f,.30f);opaque.add(valeraMarker);}
  for(int ti=0;ti<missionTokens.size;ti++){Vector2 token=missionTokens.get(ti);if(distance(token.x,token.y)>=60*60)continue;ModelInstance m=tokenModels.get(ti);m.transform.setToTranslation(token.x,.4f+MathUtils.sin(elapsed*2)*.08f,token.y).scale(.32f,.32f,.32f);opaque.add(m);}
  for(Vehicle v:vehicles)if(Vector2.dst2(pos.x,pos.z,v.x,v.z)<130*130 && !(first&&v==mounted&&!v.scooter))
   {float h=v.heading,ox=v.x,oz=v.z;if(city!=null&&v.traffic&&v!=mounted){float f=MathUtils.clamp(aiClock*30,0,1);v.x=MathUtils.lerp(v.prevX,v.x,f);v.z=MathUtils.lerp(v.prevZ,v.z,f);v.heading=v.prevHeading+(((h-v.prevHeading+540)%360+360)%360-180)*f;}float progress=grounded?0:Math.min(1,airAge/airDuration);if(v==mounted&&v.scooter&&!grounded){if(trickKind==1)v.heading+=360*progress;else if(trickKind==2)v.heading+=180*progress;}v.draw(v==mounted?lift():0,v==mounted&&v.scooter?(-manualLift+(grounded?0:MathUtils.sin(progress*MathUtils.PI)*-22)):0);v.heading=h;v.x=ox;v.z=oz;}
  for(Walker w:walkers)if(Vector2.dst2(pos.x,pos.z,w.x,w.z)<85*85){
   if(w.rag!=null&&w.fall>0)w.rag.apply();else{w.actor.pose(w.stagger>0||w.waitTurn>0||w.stuck>.12f?"idle":w.panic>0&&!w.elderly?"run":"walk",paused?0:frameDt*w.animationRate,false);float interp=city==null?1:MathUtils.clamp(aiClock*30,0,1);float wx=MathUtils.lerp(w.prevX,w.x,interp),wz=MathUtils.lerp(w.prevZ,w.z,interp),wh=w.prevHeading+(((w.heading-w.prevHeading+540)%360+360)%360-180)*interp;w.actor.asset.place(w.actor.model,wx,0,wz,wh,w.stagger>0?-MathUtils.sin(w.stagger/.48f*MathUtils.PI)*12:w.elderly?7:0,0);w.actor.model.transform.scale(w.stature,w.stature,w.stature);}opaque.add(w.actor.model);if(Vector2.dst2(pos.x,pos.z,w.x,w.z)<40*40)casters.add(w.actor.model);
  }
  }
  if(playerRag!=null&&fallTime>0){avatar.firstPerson(false);playerRag.apply();if(!first)opaque.add(avatar.model);casters.add(avatar.model);}
  else if(mounted==null||mounted.scooter){
   avatar.firstPerson(first,first||kickTime>0,first&&mounted==null&&extras!=null&&extras.weapon!=0);
   if(mounted!=null){
    if(mounted.type==0)avatar.ridePose(paused?0:frameDt,grounded?manualLift/43f:.7f,false,0);else avatar.bikePose(paused?0:frameDt,mounted.type,mounted.pedalPhase);
    if(kickTime>0)avatar.kickPose(1-kickTime/.52f,kickSide);
    float tilt=-manualLift+(grounded?0:-22*MathUtils.sin(Math.min(1,airAge/airDuration)*MathUtils.PI));
    float h=facing+(!grounded&&trickKind==2?180*Math.min(1,airAge/airDuration):0);
    Matrix4 m=avatar.model.transform;if(mounted.type==0)m.setToTranslation(pos.x,lift(),pos.z).rotate(Vector3.Y,h).translate(assets.scooter.rear).rotate(Vector3.X,tilt).rotate(Vector3.Z,rideLean).translate(-assets.scooter.rear.x,-assets.scooter.rear.y,-assets.scooter.rear.z).translate(0,.18f,-.13f).scl(assets.human.scale).translate(-assets.human.center.x,-assets.human.bounds.min.y,-assets.human.center.z);else m.setToTranslation(pos.x,lift(),pos.z).rotate(Vector3.Y,h).rotate(Vector3.X,tilt).rotate(Vector3.Z,rideLean).translate(0,0,-.10f).scl(assets.human.scale).translate(-assets.human.center.x,-assets.human.bounds.min.y,-assets.human.center.z);
   }else{avatar.pose(Vector2.len(moveX,moveZ)>.10f?"walk":"idle",paused?0:frameDt*MathUtils.clamp(Vector2.len(moveX,moveZ)/1.25f,.40f,1f),false);assets.human.place(avatar.model,pos.x,fallTime>0?fallLift+.20f:lift(),pos.z,first?yaw:facing,fallTime>0?Math.min(84,fallTime*110):0,fallTime>0?fallSpin*20:0);if(punchTime>0)avatar.punchPose(punchTime,punchHand);}
   if(spitTime>0){avatar.spitPose(spitTime);if(!spitEmitted&&spitTime<.42f){spitEmitted=true;Vector3 origin=avatar.mouthWorld();Vector3 dir=new Vector3(MathUtils.sinDeg(yaw),-.15f,MathUtils.cosDeg(yaw)).nor();for(int i=0;i<5;i++){Vector3 v=dir.cpy().scl(2.4f+rng.nextFloat()*.7f).add((rng.nextFloat()-.5f)*.38f,rng.nextFloat()*.26f,(rng.nextFloat()-.5f)*.38f);spitDrops.add(new SpitDrop(origin.cpy().mulAdd(dir,.04f),v));}}}else if(smoke)avatar.smokeArm(smokeGesture);else if(beerTime>0)avatar.drinkArm(beerGesture);else if(effectTime>0)avatar.effectArm(effectGesture);

   if(extras!=null){if(life==null||(life.phoneTime<=0&&life.foodTime<=0))extras.drawHeld();if(!indoors())extras.drawCourier();}if(life!=null){life.drawFood();if(life.foodTime<=0)life.drawPhone();}if(boostProp!=null&&boostTime>27.5f&&effectTime>0){Vector3 hand=avatar.gripAnchor();boostProp.transform.setToTranslation(hand).scale(.035f,.12f,.035f);opaque.add(boostProp);}if(!first||fallTime<=0){opaque.add(avatar.model);casters.add(avatar.model);}
  }
  if(beerTime>0&&(mounted==null||mounted.scooter)&&fallTime<=0){
   Vector3 hand=avatar.gripAnchor(),axis=new Vector3(0,1,0);
   Vector3 mouth=avatar.mouthWorld(),towards=mouth.cpy().sub(hand);
   float t=beerGesture*beerGesture*(3-2*beerGesture);
   if(towards.len2()>.0001f)axis.lerp(towards.nor(),t).nor();
   // All bottle components share the actual animated hand grip.
   placeCig(beerBody,hand.cpy().mulAdd(axis,.085f),axis,.052f,.145f);
   placeCig(beerLabel,hand.cpy().mulAdd(axis,.095f),axis,.053f,.060f);
   placeCig(beerNeck,hand.cpy().mulAdd(axis,.177f),axis,.024f,.055f);
   placeCig(beerCap,hand.cpy().mulAdd(axis,.225f),axis,.026f,.018f);
   opaque.add(beerBody);opaque.add(beerLabel);opaque.add(beerNeck);opaque.add(beerCap);
  }
  if(smoke&&fallTime<=0&&(mounted==null||mounted.scooter)){
   cigHand.set(avatar.propAnchor());
   cigAxis.set(avatar.cigaretteDirection());if(cigAxis.len2()<.5f)cigAxis.set(avatar.forwardWorld());
   Vector3 away=cigHand.cpy().sub(avatar.mouthWorld());if(away.len2()>.0001f)cigAxis.lerp(away.nor(),smokeGesture*smokeGesture).nor();
   placeCig(filter,cigHand,cigAxis,.009f,.026f);
   placeCig(cigarette,cigHand.cpy().mulAdd(cigAxis,.043f),cigAxis,.009f,.061f);
   smokeTip.set(cigHand).mulAdd(cigAxis,.078f);placeCig(ember,smokeTip,cigAxis,.009f,.009f);
   opaque.add(filter);opaque.add(cigarette);opaque.add(ember);smokeAnchorReady=true;
  }else smokeAnchorReady=false;
  for(SpitDrop d:spitDrops){float size=.024f*(1-.45f*d.age);d.mesh.transform.setToTranslation(d.p).scale(size,size,size);opaque.add(d.mesh);}
  for(Puff p:puffs){float size=.045f+p.t*.21f;billRotation.setFromCross(Vector3.Z,cam.direction.cpy().scl(-1));p.inst.transform.setToTranslation(p.x,p.y,p.z).rotate(billRotation).scale(size,size,size);((BlendingAttribute)p.inst.materials.first().get(BlendingAttribute.Type)).opacity=.24f*(1-p.t/1.8f);opaque.add(p.inst);}
  if(!indoors()&&highQuality){shadowCenter.set(Math.round(pos.x*8)/8f,6,Math.round(pos.z*8)/8f);sunShadow.begin(shadowCenter,cam.direction);depthBatch.begin(sunShadow.getCamera());for(RenderableProvider r:casters)depthBatch.render(r);depthBatch.end();sunShadow.end();env.shadowMap=sunShadow;}else if(!highQuality||indoors())env.shadowMap=null;
  post.begin(highQuality?.88f:.72f);
  Gdx.gl.glClearColor(sky.r,sky.g,sky.b,1);Gdx.gl.glClear(GL20.GL_COLOR_BUFFER_BIT|GL20.GL_DEPTH_BUFFER_BIT);
  renderer.begin(cam);for(RenderableProvider r:opaque)renderer.render(r,env);renderer.end();
  {float pan=((yaw-lastYaw+540)%360+360)%360-180;sunScreen.set(pos).mulAdd(sunlight.direction,-100).add(0,45,0);if(cam.direction.dot(sunScreen.cpy().sub(cam.position))>0){cam.project(sunScreen);sunScreen.x/=Gdx.graphics.getBackBufferWidth();sunScreen.y/=Gdx.graphics.getBackBufferHeight();}else sunScreen.set(-2,-2,0);post.end(motionBlur&&mounted!=null?Math.min(.022f,Math.abs(mounted.speed)*.0015f):0,motionBlur?Arcade.clamp(pan*.0015f,-.018f,.018f):0,motionBlur?Arcade.clamp((pitch-lastPitch)*.0015f,-.018f,.018f):0,highQuality,!night,Math.max(Math.min(1.2f,partyTime/3),boostTime>0?1.65f:0),smokeDizzy,elapsed,sunScreen.x,sunScreen.y);}lastYaw=yaw;lastPitch=pitch;
  drawHud();if(++renderedFrames==30)Gdx.app.log("GTArus","FIRST_30_FRAMES_OK");
 }
 Model makeBeerLabel(){
  Pixmap p=new Pixmap(256,128,Pixmap.Format.RGBA8888);p.setColor(Color.valueOf("eee1bb"));p.fill();p.setColor(Color.valueOf("27563b"));p.fillRectangle(0,0,256,17);p.fillRectangle(0,111,256,17);p.setColor(Color.valueOf("a78645"));p.fillRectangle(0,18,256,3);p.fillRectangle(0,107,256,3);for(int x=32;x<256;x+=128){p.setColor(Color.valueOf("a78645"));p.fillCircle(x,64,39);p.setColor(Color.valueOf("326245"));p.fillCircle(x,64,35);p.setColor(Color.valueOf("f4d184"));p.fillRectangle(x-3,42,6,40);for(int j=0;j<4;j++){p.fillCircle(x-9,48+j*8,6);p.fillCircle(x+9,48+j*8,6);}}
  Texture t=new Texture(p,true);p.dispose();t.setFilter(Texture.TextureFilter.MipMapLinearLinear,Texture.TextureFilter.Linear);textures.add(t);Material material=new Material(TextureAttribute.createDiffuse(t),ColorAttribute.createDiffuse(Color.WHITE));Model m=new ModelBuilder().createCylinder(1,1,1,24,material,ATTR);models.add(m);return m;
 }
 Model makeSmoke(){
  Pixmap p=new Pixmap(64,64,Pixmap.Format.RGBA8888);p.setBlending(Pixmap.Blending.None);
  for(int y=0;y<64;y++)for(int x=0;x<64;x++){float dx=(x-31.5f)/31.5f,dy=(y-31.5f)/31.5f;float d=dx*dx+dy*dy;float n=.82f+.18f*MathUtils.sin(x*.31f+y*.19f);float alpha=Math.max(0,1-d);p.drawPixel(x,y,Color.rgba8888(.78f,.81f,.82f,alpha*alpha*n));}
  Texture t=new Texture(p);p.dispose();t.setFilter(Texture.TextureFilter.Linear,Texture.TextureFilter.Linear);textures.add(t);
  Material m=new Material(TextureAttribute.createDiffuse(t),new BlendingAttribute(GL20.GL_SRC_ALPHA,GL20.GL_ONE_MINUS_SRC_ALPHA,.35f),new DepthTestAttribute(GL20.GL_LEQUAL,false));
  Model sm=new ModelBuilder().createRect(-.5f,-.5f,0,.5f,-.5f,0,.5f,.5f,0,-.5f,.5f,0,0,0,1,m,ATTR);models.add(sm);return sm;
 }
 void placeCig(ModelInstance m,Vector3 p,Vector3 dir,float width,float length){m.transform.setToTranslation(p).rotate(new Quaternion().setFromCross(Vector3.Y,dir)).scale(width,length,width);}
 void panel(float x,float y,float w,float h){ui.setColor(.055f,.08f,.11f,.76f);ui.rect(x,y,w,h);}
 void button(float y){ui.setColor(.04f,.06f,.08f,.52f);ui.circle(W-64,y+25,27,32);}
 void driveButton(float y,boolean active){ui.setColor(active?.25f:.06f,active?.55f:.08f,.12f,.62f);ui.circle(W-187,y+25,27,32);}
 void drawMinimap(){
  if(city==null||indoors())return;
  float cx=94,cy=H-107,scale=.48f;float left=cx-74,right=cx+74,bottom=cy-54,top=cy+54;
  ui.setColor(.40f,.44f,.45f,.86f);
  for(int tx=tileX-4;tx<=tileX+4;tx++)for(int tz=tileZ-3;tz<=tileZ+3;tz++){Array<StreetMap.Road> rs=city.roadTiles.get(StreetMap.key(tx,tz));if(rs==null)continue;for(int k=0;k<rs.size;k++){StreetMap.Road r=rs.get(k);if(!r.drive)continue;float ax=cx+(r.x-pos.x)*scale,az=cy+(r.z-pos.z)*scale,bx=cx+(r.u-pos.x)*scale,bz=cy+(r.v-pos.z)*scale;if(ax>=left&&ax<=right&&az>=bottom&&az<=top&&bx>=left&&bx<=right&&bz>=bottom&&bz<=top)ui.rectLine(ax,az,bx,bz,Math.max(1,r.w*scale*.45f));}}
  if(valera!=null){ui.setColor(1,.79f,.25f,1);mapDot(valeraX,valeraZ,cx,cy,scale,4.2f);}
  if(extras!=null){if(extras.barReady){ui.setColor(.96f,.55f,.72f,1);mapDot(extras.bar.x,extras.bar.y,cx,cy,scale,3.8f);}if(extras.restaurantReady&&extras.order!=2){ui.setColor(1,.48f,.18f,1);mapDot(extras.restaurant.x,extras.restaurant.y,cx,cy,scale,3.8f);}if(extras.order==2){ui.setColor(.22f,1,.28f,1);mapDot(extras.destination.x,extras.destination.y,cx,cy,scale,4.8f);}}
  ui.setColor(.44f,.88f,1,1);for(Vehicle v:vehicles)if(v.scooter&&v!=mounted)mapDot(v.x,v.z,cx,cy,scale,2.7f);
  ui.setColor(.78f,.48f,.94f,1);for(Vector2 p:missionTokens)mapDot(p.x,p.y,cx,cy,scale,2.3f);
  float dx=MathUtils.sinDeg(yaw),dz=MathUtils.cosDeg(yaw);ui.setColor(.32f,1,.73f,1);ui.triangle(cx+dx*7,cy+dz*7,cx-dx*4+dz*4,cy-dz*4-dx*4,cx-dx*4-dz*4,cy-dz*4+dx*4);
 }
 void mapDot(float x,float z,float cx,float cy,float scale,float radius){ui.circle(cx+MathUtils.clamp((x-pos.x)*scale,-72,72),cy+MathUtils.clamp((z-pos.z)*scale,-52,52),radius,14);}
 boolean drawModal(){
  boolean em=extras!=null&&extras.menu,lm=life!=null&&life.page!=0;if(!em&&!lm&&!paused)return false;
  ui.setProjectionMatrix(hud);ui.begin(ShapeRenderer.ShapeType.Filled);ui.setColor(0,0,0,.36f);ui.rect(0,0,W,H);
  if(em){ui.setColor(.025f,.045f,.06f,1);ui.rect(W/2-245,58,490,320);for(int i=0;i<8;i++){float bx=W/2-225+(i%2)*230,by=288-(i/2)*68;panel(bx,by,220,58);}}
  else if(lm){life.shapes();}
  else{ui.setColor(.025f,.045f,.06f,1);ui.rect(W/2-170,35,340,365);for(int i=0;i<5;i++)panel(W/2-150,48+i*58,300,50);}
  ui.end();sprites.setProjectionMatrix(hud);sprites.begin();font.setColor(Color.WHITE);
  if(em){font.draw(sprites,"SANDBOX / TRANSPORT & JOBS",W/2-195,365);for(int i=0;i<8;i++)font.draw(sprites,StreetExtras.ITEMS[i],W/2-210+(i%2)*230,322-(i/2)*68);}
  else if(lm)life.labels();
  else{font.draw(sprites,"STREET SANDBOX / PAUSED",W/2-140,382);font.draw(sprites,"RESUME",W/2-135,316);font.draw(sprites,night?"TIME: NIGHT":"TIME: DAY",W/2-135,258);font.draw(sprites,highQuality?"SHADOWS: HIGH":"SHADOWS: OFF",W/2-135,200);font.draw(sprites,motionBlur?"MOTION BLUR: ON":"MOTION BLUR: OFF",W/2-135,142);font.draw(sprites,"RETURN TO SPAWN",W/2-135,84);}
  sprites.end();Gdx.gl.glDisable(GL20.GL_BLEND);return true;
 }
 void drawHud(){
  Gdx.gl.glDisable(GL20.GL_DEPTH_TEST);Gdx.gl.glEnable(GL20.GL_BLEND);Gdx.gl.glBlendFunc(GL20.GL_SRC_ALPHA,GL20.GL_ONE_MINUS_SRC_ALPHA);
  if(drawModal())return;
  ui.setProjectionMatrix(hud);ui.begin(ShapeRenderer.ShapeType.Filled);
  ui.setColor(.04f,.06f,.08f,.46f);ui.circle(W-325,41,26,32);ui.circle(W-535,41,26,32);
  if(!cleanHud){panel(15,H-85,170,70);panel(198,H-52,245,38);}
  float jx=105,jy=98;ui.setColor(.10f,.13f,.16f,.48f);ui.circle(jx,jy,59,48);ui.setColor(.82f,.86f,.89f,.67f);ui.circle(jx+joyX*43,jy+joyY*43,22,32);if(mounted!=null&&mounted.scooter){ui.setColor(.8f,.86f,.9f,.62f);ui.triangle(jx-8,jy-39,jx+8,jy-39,jx,jy-49);}
  for(float y:new float[]{16,82,145,H-60,H-120,H-180})button(y);if(mounted!=null){driveButton(16,gasPointer>=0);driveButton(82,brakePointer>=0);}
  if(minimap){panel(14,H-168,160,122);drawMinimap();}
  if(!cleanHud&&!minimap){panel(W-350,H-128,118,112);
  ui.setColor(.48f,.57f,.56f,1);if(city==null){for(int i=-3;i<=3;i++){float u=i*STEP/200*100-(pos.x-tileX*STEP)/2;float v=i*STEP/200*100-(pos.z-tileZ*STEP)/2;if(Math.abs(u)<49)ui.rect(W-291+u,H-122,2,100);if(Math.abs(v)<49)ui.rect(W-342,H-72+v,100,2);}}else{for(int tx=tileX-2;tx<=tileX+2;tx++)for(int tz=tileZ-2;tz<=tileZ+2;tz++){com.badlogic.gdx.utils.Array<StreetMap.Road> rs=city.roadTiles.get(StreetMap.key(tx,tz));if(rs==null)continue;for(int k=0;k<rs.size;k++){StreetMap.Road r=rs.get(k);if(!r.drive)continue;float ax=(r.x-pos.x)/2,az=(r.z-pos.z)/2,bx=(r.u-pos.x)/2,bz=(r.v-pos.z)/2;if(Math.abs(ax)<49&&Math.abs(az)<49&&Math.abs(bx)<49&&Math.abs(bz)<49)ui.rectLine(W-291+ax,H-72+az,W-291+bx,H-72+bz,Math.max(1,r.w*.13f));}}}
  ui.setColor(.35f,1,.77f,1);ui.circle(W-291,H-72,3.5f,12);
  if(city==null){ui.setColor(1,.75f,.2f,1);ui.circle(W-291+Arcade.clamp((missionX-pos.x)/2,-46,46),H-72+Arcade.clamp((missionZ-pos.z)/2,-46,46),3.8f,12);}
  }
  if(mounted!=null&&mounted.scooter)driveButton(145,kickTime>0);ui.setColor(.04f,.06f,.08f,.52f);ui.circle(W-325,107,27,32);if(boostUnlocked)ui.circle(W-427,41,26,32);
  if(extras!=null){panel(570,H-55,120,44);if(extras.menu){ui.setColor(.025f,.045f,.06f,.97f);ui.rect(W/2-245,58,490,320);for(int i=0;i<8;i++){float bx=W/2-225+(i%2)*230,by=288-(i/2)*68;panel(bx,by,220,58);}}else if(extras.flash>0){ui.setColor(.98f,.77f,.35f,.08f);ui.rect(0,0,W,H);}}
  if(interior!=null){ui.setColor(.04f,.06f,.08f,.52f);ui.circle(W-427,107,27,32);}
  if(life!=null)life.shapes();
  if(paused){ui.setColor(.025f,.045f,.06f,.96f);ui.rect(W/2-170,35,340,365);for(int i=0;i<5;i++){panel(W/2-150,48+i*58,300,50);}}
  ui.end();sprites.setProjectionMatrix(hud);sprites.begin();
  font.setColor(Color.WHITE);if(!cleanHud){font.draw(sprites,"GTARUS / STREET",26,H-29);
  font.draw(sprites,mounted==null?"ON FOOT":mounted.scooter?"E-SCOOTER":"CAR",26,H-53);
  font.draw(sprites,(mounted==null?Math.round(Vector2.len(moveX,moveZ)*3.6f):Math.round(Math.abs(mounted.speed)*3.6f))+" km/h  |  "+Gdx.graphics.getFramesPerSecond()+" FPS",26,H-76);
  
  font.draw(sprites,noticeTime>0?notice:city!=null?city.name+" / Free roam":objectives[mission],208,H-29);if(city!=null){font.getData().setScale(.65f);font.draw(sprites,"Map: OpenStreetMap contributors / ODbL",208,H-49);font.getData().setScale(1.05f);}
  
  }if(cleanHud&&city!=null){font.getData().setScale(.56f);font.draw(sprites,"© OpenStreetMap",14,12);font.getData().setScale(1.05f);}if(wantedLevel>0){font.setColor(Color.valueOf("ffd45c"));font.draw(sprites,"POLICE "+ "*".repeat(wantedLevel),W-330,H-29);font.setColor(Color.WHITE);}font.draw(sprites,"II",489,H-29);font.draw(sprites,"HUD",20,H-27);font.draw(sprites,effectTime>0?"...":"FX",W-346,46);font.draw(sprites,"SPIT",W-558,46);font.draw(sprites,"TALK",W-351,113);if(boostUnlocked)font.draw(sprites,"BOOST",W-453,46);if(mounted!=null&&mounted.scooter)font.draw(sprites,"KICK",W-207,176);if(valera!=null){font.getData().setScale(.67f);font.draw(sprites,valeraStage>=4?"VALERA: COMPLETE":valeraActive?"VALERA: "+valeraTask()+" "+valeraProgress+"/"+valeraGoal():"VALERA: find yellow dot",20,H-185);if(noticeTime>0)font.draw(sprites,notice,20,H-204);font.getData().setScale(1.05f);}
  font.draw(sprites,mounted==null?"RIDE":"EXIT",W-100,47);
  font.draw(sprites,"JUMP",W-85,113);
  font.draw(sprites,mounted==null?(extras==null?"FIST":extras.weaponName()):new String[]{"HOP","WHIP","180"}[nextTrick],W-105,176);
  font.draw(sprites,first?"CAM: FPS":"CAM: TPS",W-110,H-30);
  font.draw(sprites,smoke?"SMOKE ON":"SMOKE",W-110,H-90);font.draw(sprites,beerTime>0?"DRINK":"BEER",W-104,H-150);
  if(mounted!=null){font.draw(sprites,"GAS",W-201,47);font.draw(sprites,"BRAKE",W-212,113);if(!cleanHud&&mounted.scooter)font.draw(sprites,"PULL DOWN",48,28);}
  if(extras!=null){font.draw(sprites,"MENU",584,H-28);font.getData().setScale(.77f);if(extras.order>0)font.draw(sprites,extras.orderText(),190,H-90);else if(extras.barReady&&distance(extras.bar.x,extras.bar.y)<64)font.draw(sprites,"STREET BAR",190,H-90);font.getData().setScale(1.05f);if(extras.menu){font.draw(sprites,"SANDBOX / TRANSPORT & JOBS",W/2-195,365);for(int i=0;i<8;i++)font.draw(sprites,StreetExtras.ITEMS[i],W/2-210+(i%2)*230,322-(i/2)*68);}}
  if(interior!=null)font.draw(sprites,indoors()?"EXIT":"HOME",W-454,113);
  if(life!=null)life.labels();
  if(paused){font.draw(sprites,"STREET SANDBOX / PAUSED",W/2-140,382);font.draw(sprites,"RESUME",W/2-135,316);font.draw(sprites,night?"TIME: NIGHT":"TIME: DAY",W/2-135,258);font.draw(sprites,highQuality?"SHADOWS: HIGH":"SHADOWS: OFF",W/2-135,200);font.draw(sprites,motionBlur?"MOTION BLUR: ON":"MOTION BLUR: OFF",W/2-135,142);font.draw(sprites,"RETURN TO SPAWN",W/2-135,84);}
  sprites.end();Gdx.gl.glDisable(GL20.GL_BLEND);
 }
 @Override public void resize(int w,int h){if(cam!=null){cam.viewportWidth=w;cam.viewportHeight=h;cam.update();}}
 @Override public void pause(){clearInput();if(prefs!=null)save();}
 @Override public void dispose(){for(CityTile t:tiles.values())t.mesh.dispose();for(ModelCache c:chunks)c.dispose();for(Model m:models)m.dispose();for(Texture t:textures)t.dispose();renderer.dispose();depthBatch.dispose();sunShadow.dispose();post.dispose();assets.dispose();ui.dispose();sprites.dispose();font.dispose();}
}
