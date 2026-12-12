package com.gtarus.street;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.g3d.ModelInstance;
import com.badlogic.gdx.graphics.g3d.utils.AnimationController;
import com.badlogic.gdx.math.Vector3;
import com.badlogic.gdx.math.Matrix4;
import com.badlogic.gdx.math.Quaternion;
import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.graphics.g3d.*;
import com.badlogic.gdx.graphics.g3d.model.Node;
import com.badlogic.gdx.graphics.g3d.attributes.ColorAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.TextureAttribute;
import net.mgsx.gltf.scene3d.attributes.PBRTextureAttribute;
import com.badlogic.gdx.graphics.Color;
import com.badlogic.gdx.utils.Array;
import com.badlogic.gdx.utils.Pool;
import com.badlogic.gdx.math.collision.BoundingBox;
import net.mgsx.gltf.loaders.glb.GLBLoader;
import net.mgsx.gltf.scene3d.scene.SceneAsset;
import java.util.Locale;
import java.util.EnumMap;
import java.util.HashMap;
import net.mgsx.gltf.scene3d.attributes.PBRColorAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.FloatAttribute;

final class StreetAssets {
 static final class Asset {
  final SceneAsset glb;
  final BoundingBox bounds=new BoundingBox();
  final Vector3 center=new Vector3(), dim=new Vector3();
  final float scale,rotation; final ModelCache cache; final Vector3 rear=new Vector3(), gripL=new Vector3(), gripR=new Vector3();
  Asset(String name,float height,boolean vehicle){
   glb=new GLBLoader().load(Gdx.files.internal("street/"+name+".glb"));
   for(Material m:glb.scene.model.materials){ColorAttribute base=(ColorAttribute)m.get(PBRColorAttribute.BaseColorFactor);if(base!=null)m.set(ColorAttribute.createDiffuse(base.color));PBRTextureAttribute color=(PBRTextureAttribute)m.get(PBRTextureAttribute.BaseColorTexture);if(color!=null)m.set(new TextureAttribute(TextureAttribute.Diffuse,color.textureDescription));m.set(FloatAttribute.createShininess(24));if(name.equals("sedan")&&m.id.equalsIgnoreCase("glass"))m.set(ColorAttribute.createSpecular(.55f,.61f,.65f,1));}
   ModelInstance test=new ModelInstance(glb.scene.model);
   test.calculateBoundingBox(bounds);bounds.getCenter(center);bounds.getDimensions(dim);
   if(dim.y<.001f)throw new IllegalStateException("Invalid model bounds "+name);
   scale=(name.equals("knife")||name.equals("pistol"))?height/Math.max(dim.x,Math.max(dim.y,dim.z)):height/dim.y;
   rotation=name.equals("scooter")?-90:((name.equals("bicycle")||name.equals("pitbike")||name.equals("pistol")||name.equals("knife"))&&dim.x>dim.z?-90:0);
   if(name.equals("scooter")){rear.set(-.44042f,.125f,0).sub(center.x,bounds.min.y,center.z).rotate(Vector3.Y,rotation).scl(scale);gripL.set(.38658f,1.175f,.221f).sub(center.x,bounds.min.y,center.z).rotate(Vector3.Y,rotation).scl(scale);gripR.set(.38658f,1.175f,-.221f).sub(center.x,bounds.min.y,center.z).rotate(Vector3.Y,rotation).scl(scale);}
   if(vehicle){cache=new ModelCache(new ModelCache.Sorter(),new ModelCache.TightMeshPool());cache.begin();cache.add(test);cache.end();}else cache=null;
   Gdx.app.log("GTArus","ASSET_OK "+name+" "+dim+" bones="+glb.maxBones);
  }
  ModelInstance instance(){return new ModelInstance(glb.scene.model);}
  void place(ModelInstance m,float x,float y,float z,float heading,float pitch,float roll){
   matrix(m.transform,x,y,z,heading,pitch,roll);
  }
  void matrix(Matrix4 m,float x,float y,float z,float heading,float pitch,float roll){
   m.setToTranslation(x,y,z).rotate(Vector3.Y,heading);
   if(cache!=null&&rear.len2()>0){m.translate(rear.x,rear.y,rear.z).rotate(Vector3.X,pitch).rotate(Vector3.Z,roll).translate(-rear.x,-rear.y,-rear.z);}else m.rotate(Vector3.X,pitch).rotate(Vector3.Z,roll);
   m.scl(scale).rotate(Vector3.Y,rotation).translate(-center.x,-bounds.min.y,-center.z);
  }
 }
 enum OptionalModel {
  BICYCLE("bicycle",1.05f,true), PITBIKE("pitbike",1.08f,true),
  PHONE("phone",.15f,false), PISTOL("pistol",.19f,false), KNIFE("knife",.203f,false),
  SODA("soda",.115f,false), SOFA("sofa",.80f,false), TABLE("table",.45f,false),
  TOWER_A("tower_a",38f,false), TOWER_B("tower_b",30f,false),
  HOUSE("house_suburban",7f,false), BRIDGE("river_bridge",5f,false);

  final String file;
  final float height;
  final boolean cached;

  OptionalModel(String file,float height,boolean cached){
   this.file=file;this.height=height;this.cached=cached;
  }
 }
 final Asset scooter,car,human,woman;
 final EnumMap<OptionalModel,Asset> optionalModels=new EnumMap<>(OptionalModel.class);
 static final class VehicleMesh implements RenderableProvider {
  final Asset asset; final Matrix4 transform=new Matrix4(); final Array<Renderable> scratch=new Array<>();
  final HashMap<Material,Material> materials=new HashMap<>();final Color paint;
  VehicleMesh(Asset asset,String color){this.asset=asset;paint=Color.valueOf(color);}
  @Override public void getRenderables(Array<Renderable> out,Pool<Renderable> pool){scratch.clear();asset.cache.getRenderables(scratch,pool);for(Renderable r:scratch){Renderable copy=pool.obtain().set(r);copy.worldTransform.set(transform).mul(r.worldTransform);if(asset.rear.len2()==0&&(r.material.id.equalsIgnoreCase("white")||r.material.id.equalsIgnoreCase("blue"))){Material m=materials.get(r.material);if(m==null){m=r.material.copy();m.set(ColorAttribute.createDiffuse(paint));m.set(ColorAttribute.createSpecular(.32f,.34f,.36f,1));materials.put(r.material,m);}copy.material=m;}out.add(copy);}scratch.clear();}
 }
 StreetAssets(){
  scooter=new Asset("scooter",1.20f,true);
  car=new Asset("sedan",1.50f,true);
  human=new Asset("human",1.78f,false);
  woman=new Asset("woman",1.66f,false);
 }
 Asset optional(OptionalModel key){
  if(optionalModels.containsKey(key))return optionalModels.get(key);
  Asset asset=null;
  if(Gdx.files.internal("street/"+key.file+".glb").exists()){
   try{asset=new Asset(key.file,key.height,key.cached);}
   catch(RuntimeException e){Gdx.app.error("GTArus","OPTIONAL_ASSET_FAILED "+key.file,e);}
  }
  optionalModels.put(key,asset);
  return asset;
 }
 int maxBones(){return Math.max(12,Math.max(human.glb.maxBones,woman.glb.maxBones));}
 String clip(ModelInstance m,String word){for(com.badlogic.gdx.graphics.g3d.model.Animation a:m.animations)if(a.id.toLowerCase(Locale.ROOT).contains(word))return a.id;return m.animations.size>0?m.animations.first().id:null;}
 final class Actor {
  final Asset asset; final ModelInstance model;
  final AnimationController anim;
  String current=""; boolean manualPose;
  Actor(){this(human);}
  Actor(Asset source){asset=source;model=source.instance();anim=new AnimationController(model);firstPerson(false);}
  void resetAfterRagdoll(){for(Node n:model.nodes)resetNode(n);manualPose=false;current="";model.calculateTransforms();pose("idle",0,false);}
  void resetNode(Node n){n.isAnimated=false;for(Node c:n.getChildren())resetNode(c);}
  void firstPerson(boolean enabled){firstPerson(enabled,false);}
  void firstPerson(boolean enabled,boolean legs){firstPerson(enabled,legs,false);}
  void firstPerson(boolean enabled,boolean legs,boolean hideArms){for(Node n:model.nodes)visibility(n,enabled,legs,hideArms);}
  void visibility(Node n,boolean fp,boolean legs,boolean hideArms){if(n.parts.size>0){boolean part=n.id!=null&&n.id.startsWith("FP_"),leg=n.id!=null&&n.id.startsWith("FP_LEG_"),arm=part&&!leg;boolean phone=n.id!=null&&n.id.startsWith("Phone");for(com.badlogic.gdx.graphics.g3d.model.NodePart p:n.parts)p.enabled=!phone&&(fp==part)&&(!leg||legs)&&!(hideArms&&arm);}for(Node child:n.getChildren())visibility(child,fp,legs,hideArms);}
  final Quaternion q=new Quaternion(),pq=new Quaternion(),delta=new Quaternion(); final Vector3 a=new Vector3(),b=new Vector3(),c=new Vector3();
  void tint(float r,float g,float b){for(Material m:model.materials)if(m.id!=null&&(m.id.contains("original top")||m.id.contains("original bottom"))){boolean top=m.id.contains("top");m.set(ColorAttribute.createDiffuse(top?r:.22f,top?g:.26f,top?b:.32f,1));}}
  void older(){tint(.46f,.40f,.48f);for(Material m:model.materials){String id=m.id==null?"":m.id.toLowerCase(Locale.ROOT);if(id.contains("hair")){m.set(ColorAttribute.createDiffuse(.68f,.69f,.70f,1));}}}
  void skinTone(float tint){
   for(Material m:model.materials){String id=m.id==null?"":m.id.toLowerCase(Locale.ROOT);
    if(id.endsWith(".body")||id.endsWith(".low-poly")){ColorAttribute d=(ColorAttribute)m.get(ColorAttribute.Diffuse);Color c=d==null?Color.WHITE.cpy():d.color.cpy();c.mul(tint,tint*.91f,tint*.83f,1);m.set(ColorAttribute.createDiffuse(c));}
   }
  }
  Vector3 riderLocal(float x,float y,float z){return new Vector3(x,y,z).scl(1/asset.scale).add(asset.center.x,asset.bounds.min.y,asset.center.z);}
  void bikePose(float dt,int type,float phase){
   pose("idle",dt,false);
   Node pelvis=model.getNode("pelvis",true);
   if(pelvis!=null){pelvis.localTransform.getTranslation(a);b.set(0,-.18f,0);if(pelvis.getParent()!=null){pelvis.getParent().globalTransform.getRotation(pq,true).conjugate();b.rot(new Matrix4().set(pq));}a.add(b);pelvis.localTransform.setTranslation(a);pelvis.isAnimated=true;manualPose=true;model.calculateTransforms();}
   limb("upperarm_l","lowerarm_l","hand_l",riderLocal(.25f,1.02f,.56f),new Vector3(.38f,.9f,.24f));
   limb("upperarm_r","lowerarm_r","hand_r",riderLocal(-.25f,1.02f,.56f),new Vector3(-.38f,.9f,.24f));
   float py=type==1?.36f+.13f*MathUtils.sin(phase):.34f,pz=type==1?.10f+.13f*MathUtils.cos(phase):.02f;
   limb("thigh_l","calf_l","foot_l",riderLocal(.15f,py,pz),new Vector3(.22f,.62f,.35f));
   limb("thigh_r","calf_r","foot_r",riderLocal(-.15f,type==1?.72f-py:py,type==1?.20f-pz:pz),new Vector3(-.22f,.62f,.35f));
  }
  void weaponPose(int kind,float attack){
   float t=MathUtils.clamp(attack*3,0,1);
   Vector3 target=kind==1?new Vector3(-.12f,1.37f,.56f-.06f*t):new Vector3(-.28f,1.12f,.33f+.18f*t);
   limb("upperarm_r","lowerarm_r","hand_r",target,new Vector3(-.36f,1.04f,.25f));
   aim("hand_r","middle_01_r",joint("hand_r").add(0,.01f,.14f));
  }
  void punchPose(float time,int hand){float t=1-time/.46f,extension=MathUtils.sin(MathUtils.PI*t);Vector3 right=new Vector3(-.25f,1.27f,.34f),left=new Vector3(.25f,1.27f,.34f);if(hand==0)right.lerp(new Vector3(-.09f,1.42f,.72f),extension);else left.lerp(new Vector3(.09f,1.42f,.72f),extension);limb("upperarm_r","lowerarm_r","hand_r",right,new Vector3(-.39f,1.05f,.24f));limb("upperarm_l","lowerarm_l","hand_l",left,new Vector3(.39f,1.05f,.24f));}
  void pose(String name,float dt,boolean freeze){
   if(manualPose){for(Node n:model.nodes)resetNode(n);model.calculateTransforms();manualPose=false;}
   String id=clip(model,name);
   if(id!=null&&!id.equals(current)){anim.animate(id,-1,null,.12f);current=id;}
   if(!freeze)anim.update(dt);
  }
  Vector3 joint(String name){Node n=model.getNode(name,true);return n==null?new Vector3():n.globalTransform.getTranslation(new Vector3());}
  void aim(String parent,String child,Vector3 target){Node p=model.getNode(parent,true),ch=model.getNode(child,true);if(p==null||ch==null)return;Vector3 origin=p.globalTransform.getTranslation(a);ch.globalTransform.getTranslation(b).sub(origin);c.set(target).sub(origin);if(b.len2()<1e-8f||c.len2()<1e-8f)return;delta.setFromCross(b.nor(),c.nor());p.globalTransform.getRotation(q,true);q.mulLeft(delta);if(p.getParent()!=null){p.getParent().globalTransform.getRotation(pq,true).conjugate();q.mulLeft(pq);}p.localTransform.getTranslation(a);p.localTransform.getScale(b);p.localTransform.set(a,q.nor(),b);p.isAnimated=true;manualPose=true;model.calculateTransforms();}
  void limb(String upper,String lower,String end,Vector3 target,Vector3 hint){Vector3 p=joint(upper),m=joint(lower),e=joint(end);float l1=p.dst(m),l2=m.dst(e);if(l1<.01f||l2<.01f)return;Vector3 axis=target.cpy().sub(p);float d=MathUtils.clamp(axis.len(),Math.abs(l1-l2)+.002f,l1+l2-.002f);if(axis.len2()<1e-8f)return;axis.nor();Vector3 bend=hint.cpy().sub(p);bend.mulAdd(axis,-bend.dot(axis));if(bend.len2()<1e-6f)bend.set(0,0,1);bend.nor();float along=(l1*l1-l2*l2+d*d)/(2*d);Vector3 elbow=p.cpy().mulAdd(axis,along).mulAdd(bend,(float)Math.sqrt(Math.max(0,l1*l1-along*along)));aim(upper,lower,elbow);aim(lower,end,p.cpy().mulAdd(axis,d));}
  void ridePose(float dt,float crouch,boolean smoking,float gesture){pose("idle",dt,false);Node pelvis=model.getNode("pelvis",true);if(pelvis!=null){pelvis.localTransform.getTranslation(a);b.set(0,-.08f-crouch*.12f,0);if(pelvis.getParent()!=null){pelvis.getParent().globalTransform.getRotation(pq,true).conjugate();b.rot(new Matrix4().set(pq));}a.add(b);pelvis.localTransform.setTranslation(a);pelvis.isAnimated=true;manualPose=true;model.calculateTransforms();}
   Vector3 l=scooter.gripL.cpy(),r=scooter.gripR.cpy();l.y-=.18f;r.y-=.18f;l.z+=.13f;r.z+=.13f;l.scl(1/human.scale).add(human.center.x,human.bounds.min.y,human.center.z);r.scl(1/human.scale).add(human.center.x,human.bounds.min.y,human.center.z);
   // Model +X is anatomical left; deck is narrow, stagger the feet along its length.
   if(l.x<r.x){Vector3 t=l;l=r;r=t;}
   limb("upperarm_l","lowerarm_l","hand_l",l,new Vector3(.35f,.86f,.17f));if(smoking)smokeArm(gesture);else limb("upperarm_r","lowerarm_r","hand_r",r,new Vector3(-.35f,.86f,.17f));
   limb("thigh_l","calf_l","foot_l",new Vector3(.045f,.10f,.12f),new Vector3(.13f,.46f,.40f));limb("thigh_r","calf_r","foot_r",new Vector3(-.045f,.10f,-.17f),new Vector3(-.13f,.46f,.20f));
  }
  // Face landmarks are expressed in the Sam head bone's local coordinates.
  Vector3 facePoint(boolean nose){
   Node head=model.getNode("head",true);
   Vector3 local=nose?new Vector3(0,.015f,.094f):new Vector3(0,-.027f,.079f);
   return head==null?new Vector3(0,nose?1.635f:1.59f,nose?.148f:.135f):local.mul(head.globalTransform);
  }
  Vector3 faceForward(){
   Node head=model.getNode("head",true);
   return head==null?new Vector3(0,0,1):new Vector3(0,-.0719f,.9423f).rot(head.globalTransform).nor();
  }
  void spitPose(float time){
   Node head=model.getNode("head",true);if(head==null)return;
   float t=MathUtils.clamp(1-time/.72f,0,1),bend=MathUtils.sin(t*MathUtils.PI)*14;
   head.localTransform.getTranslation(a);head.localTransform.getRotation(q,true);head.localTransform.getScale(b);
   q.mul(new Quaternion(Vector3.X,bend));head.localTransform.set(a,q,b);head.isAnimated=true;manualPose=true;model.calculateTransforms();
  }
  Vector3 mouthWorld(){return facePoint(false).mul(model.transform);}
  Vector3 forwardWorld(){return faceForward().rot(model.transform).nor();}
  Vector3 gripLocal(){return joint("hand_r").lerp(joint("middle_01_r"),.35f);}
  Vector3 fingerLocal(){return joint("index_02_r").lerp(joint("middle_02_r"),.5f);}
  void faceGesture(int kind,float amount){
   float t=MathUtils.clamp(amount,0,1);t=t*t*(3-2*t);
   Vector3 f=faceForward(),face=facePoint(kind==2);
   Vector3 rest=new Vector3(-.25f,1.15f,.40f);
   Vector3 contact=face.cpy();
   if(kind==0)contact.mulAdd(f,.024f);
   else if(kind==1)contact.mulAdd(f,.07f).add(-.025f,-.115f,0);
   else contact.mulAdd(f,.065f).add(-.035f,-.025f,0);
   Vector3 desired=rest.lerp(contact,t);
   // Solve the held object's grip point, not just the wrist position.
   Vector3 hint=new Vector3(-.43f,1.03f,.20f);
   for(int i=0;i<3;i++){
    Vector3 wrist=joint("hand_r"),anchor=kind==0?fingerLocal():gripLocal();
    limb("upperarm_r","lowerarm_r","hand_r",wrist.add(desired.cpy().sub(anchor)),hint);
    Vector3 hand=joint("hand_r");
    Vector3 direction=kind==1?new Vector3(0,.8f,.25f):kind==2?new Vector3(.35f,.85f,.12f):f.cpy().add(.12f,.18f,0);
    aim("hand_r","middle_01_r",hand.add(direction.nor().scl(.13f)));
   }
  }
  void smokeArm(float gesture){faceGesture(0,gesture);}
  void drinkArm(float gesture){faceGesture(1,gesture);}

  void kickPose(float gesture,int side){
   float t=MathUtils.sin(MathUtils.PI*MathUtils.clamp(gesture,0,1));
   String suffix=side<0?"_r":"_l";
   Vector3 hip=joint("thigh"+suffix),foot=joint("foot"+suffix);
   Vector3 target=foot.cpy().add(side*.46f*t,.24f*t,.32f*t);
   limb("thigh"+suffix,"calf"+suffix,"foot"+suffix,target,hip.cpy().add(side*.42f,-.35f,.48f));
  }
  Vector3 gripAnchor(){return gripLocal().mul(model.transform);}
  void effectArm(float gesture){faceGesture(2,gesture);}
  Vector3 propAnchor(){Node index=model.getNode("index_02_r",true),middle=model.getNode("middle_02_r",true);if(index!=null&&middle!=null)return cigaretteAnchor();return joint("hand_r").add(0,0,.045f).mul(model.transform);}
  Vector3 cigaretteAnchor(){Vector3 x=joint("index_02_r"),y=joint("middle_02_r");return x.lerp(y,.5f).mul(model.transform);}
  Vector3 cigaretteDirection(){if(model.getNode("index_03_r",true)==null||model.getNode("index_02_r",true)==null)return new Vector3(0,0,1).rot(model.transform).nor();return joint("index_03_r").sub(joint("index_02_r")).rot(model.transform).nor();}
 }
 void dispose(){
  release(scooter);release(car);release(human);release(woman);
  for(Asset asset:optionalModels.values())if(asset!=null)release(asset);
  optionalModels.clear();
 }
 private void release(Asset asset){
  if(asset.cache!=null)asset.cache.dispose();
  asset.glb.dispose();
 }
}
