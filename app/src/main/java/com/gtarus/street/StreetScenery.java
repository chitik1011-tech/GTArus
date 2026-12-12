package com.gtarus.street;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.Color;
import com.badlogic.gdx.graphics.GL20;
import com.badlogic.gdx.graphics.VertexAttributes;
import com.badlogic.gdx.graphics.g3d.Material;
import com.badlogic.gdx.graphics.g3d.Model;
import com.badlogic.gdx.graphics.g3d.ModelInstance;
import com.badlogic.gdx.graphics.g3d.attributes.ColorAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.BlendingAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.FloatAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.IntAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.TextureAttribute;
import com.badlogic.gdx.graphics.g3d.utils.MeshPartBuilder;
import com.badlogic.gdx.graphics.g3d.utils.ModelBuilder;
import com.badlogic.gdx.graphics.g3d.utils.shapebuilders.BoxShapeBuilder;
import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.math.Matrix4;
import com.badlogic.gdx.math.Vector3;
import com.badlogic.gdx.math.collision.BoundingBox;
import com.badlogic.gdx.utils.Array;
import com.badlogic.gdx.utils.ObjectMap;
import java.util.Random;
import net.mgsx.gltf.loaders.glb.GLBLoader;
import net.mgsx.gltf.scene3d.attributes.PBRTextureAttribute;
import net.mgsx.gltf.scene3d.scene.SceneAsset;

/** Deterministic scenery. Static geometry is emitted by material into the city tile. */
final class StreetScenery {
 private static final long COLORED=VertexAttributes.Usage.Position|VertexAttributes.Usage.Normal|VertexAttributes.Usage.ColorUnpacked;
 private static final long GRASS_ATTRIBUTES=VertexAttributes.Usage.Position|VertexAttributes.Usage.Normal|VertexAttributes.Usage.ColorPacked;
 private static final String[] SURFACES={"687b58","373d43","a4a4a0","90989a","897961","476d82"};
 private static final Color GROUND=new Color(.18f,.23f,.13f,1);
 private static final Color GRASS=new Color(.32f,.38f,.20f,1);
 private static final Color BLADE_TIP=new Color(.49f,.52f,.28f,1);
 private static final Color BARK=Color.valueOf("5c5246");
 private static final Color[] LEAVES={Color.valueOf("657051"),Color.valueOf("4b5c45"),Color.valueOf("526148"),Color.valueOf("697452")};
 private static final Color[] LENS={Color.valueOf("e04336"),Color.valueOf("d7a24f"),Color.valueOf("57c579")};

 static final class Grass {
  final float x,z,size,phase;
  final ModelInstance mesh;
  Grass(Model model,float x,float z,float size,float phase){
   this.x=x;this.z=z;this.size=size;this.phase=phase;mesh=new ModelInstance(model);
  }
 }

 static final class Signal {
  final StreetMap.Road road;
  final boolean forward;
  final float x,z,heading;
  final ModelInstance lens;
  Signal(StreetMap.Road road,boolean forward,float x,float z,float heading,Model model){
   this.road=road;this.forward=forward;
   this.x=x;this.z=z;this.heading=heading;
   lens=new ModelInstance(model);
  }
 }

 private static final class Patch {
  final String color;
  final float x,y,z,w,d,angle;
  final int sides;
  Patch(String color,float x,float y,float z,float w,float d,float angle,int sides){
   this.color=color;this.x=x;this.y=y;this.z=z;this.w=w;this.d=d;this.angle=angle;this.sides=sides;
  }
 }

 private static final class Prop {
  final SceneAsset model;
  final BoundingBox bounds=new BoundingBox();
  final Vector3 center=new Vector3();
  final Vector3 dimensions=new Vector3();

  Prop(String name){
   model=new GLBLoader().load(Gdx.files.internal("street/dressing/"+name+".glb"));
   try{
    ModelInstance sample=new ModelInstance(model.scene.model);
    sample.calculateBoundingBox(bounds);
    bounds.getCenter(center);
    bounds.getDimensions(dimensions);
    if(dimensions.y<.03f)throw new IllegalArgumentException("Invalid street prop bounds "+name);
    for(Material material:model.scene.model.materials){
     PBRTextureAttribute base=(PBRTextureAttribute)material.get(PBRTextureAttribute.BaseColorTexture);
     if(base!=null)material.set(TextureAttribute.createDiffuse(base.textureDescription.texture));
     material.set(ColorAttribute.createDiffuse(Color.WHITE));
     if(name.startsWith("district_tree_")){
      material.set(new BlendingAttribute(GL20.GL_SRC_ALPHA,GL20.GL_ONE_MINUS_SRC_ALPHA,1f));
      material.set(FloatAttribute.createAlphaTest(.45f));
      material.set(IntAttribute.createCullFace(GL20.GL_NONE));
     }
    }
   }catch(RuntimeException e){
    model.dispose();
    throw e;
   }
  }

  void place(StreetGame g,float x,float y,float z,float height,float heading){
   ModelInstance instance=new ModelInstance(model.scene.model);
   instance.transform.setToTranslation(x,y,z).rotate(Vector3.Y,heading)
       .scl(height/dimensions.y).translate(-center.x,-bounds.min.y,-center.z);
   g.pieces.add(instance);
  }
 }

 private final Array<Patch> surfaces=new Array<>();
 final Array<Grass> moving=new Array<>();
 final Array<Signal> signals=new Array<>();
 private final ObjectMap<String,Color> colors=new ObjectMap<>();
 private final Matrix4 transform=new Matrix4();
 private final MeshPartBuilder.VertexInfo[] corners={
  new MeshPartBuilder.VertexInfo(),new MeshPartBuilder.VertexInfo(),
  new MeshPartBuilder.VertexInfo(),new MeshPartBuilder.VertexInfo()
 };
 private final Color tint=new Color();
 private final short[][] leafRings=new short[3][8];
 private Model grassModel,signalLens;
 private MeshPartBuilder street,grass;
 private Prop lamp,barrier,treeNear,treeFar;
 private boolean treesChecked;
 private boolean lampChecked,barrierChecked;

 void begin(){
  surfaces.clear();moving.clear();signals.clear();street=null;grass=null;
 }

 void surface(String color,float x,float y,float z,float w,float d,float angle){
  surfaces.add(new Patch(color,x,y,z,w,d,angle,0));
 }

 void roundSurface(String color,float x,float y,float z,float radius,int sides){
  surfaces.add(new Patch(color,x,y,z,radius,0,0,sides));
 }

 void emitSurfaces(StreetGame g){
  for(String color:SURFACES){
   MeshPartBuilder part=null;
   for(Patch p:surfaces){
    if(!p.color.equals(color))continue;
    if(part==null){
     Material material=g.graphics.surfaceMaterial(color,g.surface(color));
     part=g.mapBuilder.part("surface_"+color,GL20.GL_TRIANGLES,StreetGame.ATTR,material);
    }
    float repeat=color.equals("687b58")?3.8f:color.equals("a4a4a0")?2.0f:3.0f;
    if(p.sides>0){
     short center=part.vertex(surfaceVertex(corners[0],p,0,0,1,0,repeat));
     short first=0,previous=0;
     for(int i=0;i<p.sides;i++){
      float a=i*MathUtils.PI2/p.sides;
      short current=part.vertex(surfaceVertex(corners[0],p,MathUtils.cos(a)*p.w,MathUtils.sin(a)*p.w,1,0,repeat));
      if(i==0)first=current;
      else part.triangle(center,current,previous);
      previous=current;
     }
     part.triangle(center,first,previous);
    }else{
     float c=MathUtils.cosDeg(p.angle),s=MathUtils.sinDeg(p.angle);
     part.rect(surfaceVertex(corners[0],p,-p.w/2,p.d/2,c,s,repeat),surfaceVertex(corners[1],p,p.w/2,p.d/2,c,s,repeat),
         surfaceVertex(corners[2],p,p.w/2,-p.d/2,c,s,repeat),surfaceVertex(corners[3],p,-p.w/2,-p.d/2,c,s,repeat));
    }
   }
  }
  surfaces.clear();
 }

 private MeshPartBuilder.VertexInfo surfaceVertex(MeshPartBuilder.VertexInfo info,Patch p,float u,float v,float c,float s,float repeat){
  float x=p.x+u*c+v*s,z=p.z-u*s+v*c;
  info.reset();
  return info.setPos(x,p.y,z).setNor(Vector3.Y).setUV(x/repeat,z/repeat);
 }

 private MeshPartBuilder street(StreetGame g){
  if(street==null)street=g.mapBuilder.part("street_dressing",GL20.GL_TRIANGLES,COLORED,
      new Material(ColorAttribute.createDiffuse(Color.WHITE)));
  return street;
 }

 private Color color(String hex){
  Color c=colors.get(hex);
  if(c==null){c=Color.valueOf(hex);colors.put(hex,c);}
  return c;
 }

 void streetBox(StreetGame g,String color,float x,float y,float z,float w,float h,float d,float heading){
  MeshPartBuilder b=street(g);
  b.setColor(color(color));
  BoxShapeBuilder.build(b,transform.setToTranslation(x,y,z).rotate(Vector3.Y,heading).scale(w,h,d));
  b.setColor(Color.WHITE);
 }

 void paint(StreetGame g,String paint,float x,float z,float w,float d,float heading){
  float c=MathUtils.cosDeg(heading),s=MathUtils.sinDeg(heading);
  Color shade=color(paint);
  street(g).rect(paintVertex(corners[0],x,z,-w/2,d/2,c,s,shade),paintVertex(corners[1],x,z,w/2,d/2,c,s,shade),
      paintVertex(corners[2],x,z,w/2,-d/2,c,s,shade),paintVertex(corners[3],x,z,-w/2,-d/2,c,s,shade));
 }

 private static MeshPartBuilder.VertexInfo paintVertex(MeshPartBuilder.VertexInfo info,float x,float z,float u,float v,
     float c,float s,Color shade){
  info.reset();
  return info.setPos(x+u*c+v*s,.079f,z-u*s+v*c).setNor(Vector3.Y).setCol(shade);
 }

 private static MeshPartBuilder.VertexInfo vertex(float x,float y,float z,Color color){
  return new MeshPartBuilder.VertexInfo().setPos(x,y,z).setNor(Vector3.Y).setCol(color);
 }

 private static Material grassMaterial(){
  return new Material(ColorAttribute.createDiffuse(Color.WHITE),IntAttribute.createCullFace(GL20.GL_NONE));
 }

 private static void tuft(MeshPartBuilder b,float x,float z,float size,float angle){
  for(int n=0;n<3;n++){
   float a=angle+n*2.0944f,c=MathUtils.cos(a),s=MathUtils.sin(a),w=.043f*size,h=(.15f+.048f*n)*size;
   b.triangle(vertex(x-c*w,-.037f,z-s*w,GROUND),vertex(x+c*w,-.037f,z+s*w,GRASS),
       vertex(x+c*.10f*size,h-.037f,z+s*.10f*size,BLADE_TIP));
  }
 }

 private Model grassModel(StreetGame g){
  if(grassModel==null){
   ModelBuilder builder=new ModelBuilder();
   builder.begin();
   tuft(builder.part("wind_grass",GL20.GL_TRIANGLES,GRASS_ATTRIBUTES,grassMaterial()),0,0,1,0);
   grassModel=builder.end();
   g.models.add(grassModel);
  }
  return grassModel;
 }

 private Model signalLens(StreetGame g){
  if(signalLens==null){
   signalLens=new ModelBuilder().createSphere(.17f,.17f,.065f,8,5,
       new Material(ColorAttribute.createDiffuse(LENS[0]),ColorAttribute.createEmissive(LENS[0])),
       VertexAttributes.Usage.Position|VertexAttributes.Usage.Normal);
   g.models.add(signalLens);
  }
  return signalLens;
 }

 void trafficLight(StreetGame g,StreetMap map,StreetMap.Road r,boolean forward,boolean detail){
  float t=map.approachT(r,forward)+(forward?1.00f:-1.00f),side=(forward?1:-1)*(r.w*.5f+1.32f);
  float x=r.px(t,side),z=r.pz(t,side),heading=r.heading()+(forward?0:180);
  if(map.blocked(x,z,.25f)||map.onCarriageway(x,z,.13f))return;
  streetBox(g,"515752",x,1.66f,z,.105f,3.32f,.105f,heading);
  streetBox(g,"323635",x,3.25f,z,.28f,.74f,.25f,heading);
  float nx=MathUtils.sinDeg(heading),nz=MathUtils.cosDeg(heading);
  for(int i=0;i<3;i++){
   float y=2.99f+i*.21f;
   streetBox(g,"222724",x-nx*.143f,y,z-nz*.143f,.17f,.165f,.04f,heading);
   streetBox(g,"2e3332",x-nx*.20f,y+.09f,z-nz*.20f,.22f,.035f,.17f,heading);
  }
  if(detail)signals.add(new Signal(r,forward,x-nx*.188f,z-nz*.188f,heading,signalLens(g)));
 }

 void drawSignals(StreetGame g,Array<Signal> tileSignals){
  for(Signal signal:tileSignals){
   if(g.distance(signal.x,signal.z)>58*58)continue;
   int phase=StreetDriving.phase(signal.road,signal.forward,g.elapsed);
   signal.lens.transform.setToTranslation(signal.x,3.41f-.21f*phase,signal.z).rotate(Vector3.Y,signal.heading);
   Material material=signal.lens.materials.first();
   ((ColorAttribute)material.get(ColorAttribute.Diffuse)).color.set(LENS[phase]);
   ((ColorAttribute)material.get(ColorAttribute.Emissive)).color.set(LENS[phase]);
   g.opaque.add(signal.lens);
  }
 }

 private static boolean clear(StreetMap map,float x,float z,float margin){
  if(!map.walkable(x,z)||map.blocked(x,z,margin)||map.onCarriageway(x,z,margin+1.25f)||map.inWater(x,z,margin))return false;
  int cx=StreetMap.cell(x),cz=StreetMap.cell(z);
  for(int i=cx-1;i<=cx+1;i++)for(int j=cz-1;j<=cz+1;j++){
   Array<StreetMap.Road> paths=map.walkTiles.get(StreetMap.key(i,j));
   if(paths==null)continue;
   for(StreetMap.Road r:paths){
    float limit=r.w*.5f+margin;
    if(StreetMap.pointSegmentDistance2(x,z,r.x,r.z,r.u,r.v)<limit*limit)return false;
   }
  }
  return true;
 }

 void decorate(StreetGame g,StreetMap map,int ix,int iz,boolean detail){
  Random rand=new Random(731L+ix*73856093L+iz*19349663L);
  float x=ix*StreetMap.STEP,z=iz*StreetMap.STEP;
  int trees=0;
  for(int i=0;i<26&&trees<(detail?6:3);i++){
   float px=x+4+rand.nextFloat()*40,pz=z+4+rand.nextFloat()*40;
   if(!clear(map,px,pz,1.15f))continue;
   boolean green=map.inGreen(px,pz);
   if(!green&&rand.nextFloat()>.27f)continue;
   float height=green?4.8f+rand.nextFloat()*2.9f:3.5f+rand.nextFloat()*2.8f;
   long treeSeed=rand.nextLong();
   if(!treesChecked){treesChecked=true;treeNear=loadProp("district_tree_near");treeFar=loadProp("district_tree_far");}
   Prop treeModel=detail?treeNear:treeFar;
   if(treeModel!=null)treeModel.place(g,px,0,pz,height,(treeSeed&1023)*.3515625f);
   else tree(g,px,pz,height,new Random(treeSeed),detail);
   if(detail&&green){
    Random shrubs=new Random(treeSeed^76321L);
    for(int bush=0;bush<2;bush++){
     float bx=px+(shrubs.nextFloat()-.5f)*3,bz=pz+(shrubs.nextFloat()-.5f)*3;
     if(clear(map,bx,bz,.35f))crown(street(g),bx,.38f,bz,.68f,.49f,.63f,LEAVES[bush+1],shrubs);
    }
   }
   trees++;
  }
  if(detail){
   plantGrass(g,map,x,z,rand);
   for(int i=0;i<6;i++){
    float px=x+3+rand.nextFloat()*42,pz=z+3+rand.nextFloat()*42;
    if(!map.inGreen(px,pz)||!clear(map,px,pz,.70f))continue;
    if(i%2==0)bench(g,px,pz,90*(i%4));
    else wasteBin(g,px,pz,90*(i%4),false);
   }
  }

  Array<StreetMap.Road> roads=map.roadTiles.get(StreetMap.key(ix,iz));
  if(roads==null)return;
  boolean shelterBuilt=false,parkingBuilt=false;
  for(StreetMap.Road r:roads){
   if(!r.drive||r.len<14||r.w<6.5f||r.bridge)continue;
   Random lot=new Random(StreetMap.point(r.x,r.z)^Long.rotateLeft(StreetMap.point(r.u,r.v),13));
   float t=r.len*.5f,side=(lot.nextBoolean()?1:-1)*(r.w*.5f+2.10f);
   float px=r.px(t,side),pz=r.pz(t,side),heading=r.heading();
   if(lot.nextFloat()<.58f&&!map.blocked(px,pz,.30f)&&!map.onCarriageway(px,pz,.35f)){
    boolean useModel=detail&&r.w>=8.5f&&lot.nextFloat()<.45f;
    if(!useModel||!imported(g,true,px,.10f,pz,5.25f,heading+(side<0?180:0)))streetLamp(g,px,pz,heading,side>0?1:-1);
   }
   if(!detail)continue;
   if(!shelterBuilt&&r.w>=8.5f&&lot.nextFloat()<.23f){
    float offset=side+Math.signum(side)*1.13f;
    float sx=r.px(t,offset),sz=r.pz(t,offset);
    if(clear(map,sx,sz,.70f)&&clear(map,r.px(t-1.6f,offset),r.pz(t-1.6f,offset),.45f)
        &&clear(map,r.px(t+1.6f,offset),r.pz(t+1.6f,offset),.45f)){
     shelter(g,sx,sz,heading+(side<0?180:0));
     shelterBuilt=true;
    }
   }
   if(!parkingBuilt&&lot.nextFloat()<.31f)parkingBuilt=parking(g,map,r,t,side,lot);
  }
 }

 private void plantGrass(StreetGame g,StreetMap map,float x,float z,Random rand){
  int count=0;
  for(int i=0;i<98&&count<34;i++){
   float px=x+rand.nextFloat()*48,pz=z+rand.nextFloat()*48;
   if(!clear(map,px,pz,.22f)||(!map.inGreen(px,pz)&&rand.nextFloat()>.32f))continue;
   float scale=.68f+rand.nextFloat()*1.08f,phase=rand.nextFloat()*MathUtils.PI2;
   if(count==4||count==19)moving.add(new Grass(grassModel(g),px,pz,scale,phase));
   else{
    if(grass==null)grass=g.mapBuilder.part("grass_tufts",GL20.GL_TRIANGLES,GRASS_ATTRIBUTES,grassMaterial());
    tuft(grass,px,pz,scale,phase);
   }
   count++;
  }
 }

 private void tree(StreetGame g,float x,float z,float height,Random rand,boolean detail){
  MeshPartBuilder mesh=street(g);
  boolean conifer=rand.nextFloat()<.19f;
  Vector3 base=new Vector3(x,-.03f,z),branch=new Vector3(x+height*.065f,height*.6f,z-height*.025f);
  branch(mesh,base,branch,height*.035f,height*.014f);
  Color foliage=LEAVES[rand.nextInt(LEAVES.length)];
  if(!detail){
   crown(mesh,x,height*.68f,z,height*.31f,height*.34f,height*.30f,foliage,rand);
   if(conifer)crown(mesh,x+.10f,height*.88f,z,height*.18f,height*.20f,height*.16f,foliage,rand);
  }else if(conifer){
   for(int i=0;i<4;i++){
    float level=height*(.44f+i*.145f),spread=height*(.275f-i*.058f);
    crown(mesh,x+i*.08f,level,z,spread,height*.17f,spread,foliage,rand);
   }
  }else{
   float axis=rand.nextFloat()*MathUtils.PI2;
   for(int i=0;i<4;i++){
    float angle=axis+i*1.5708f;
    float dx=MathUtils.cos(angle)*height*.22f,dz=MathUtils.sin(angle)*height*.21f;
    float cy=height*(.59f+rand.nextFloat()*.11f);
    Vector3 end=new Vector3(x+dx,cy,z+dz);
    branch(mesh,base.cpy().lerp(branch,.68f),end,height*.016f,height*.0045f);
    crown(mesh,end.x,end.y+height*.08f,end.z,height*.21f,height*.235f,height*.20f,foliage,rand);
   }
   crown(mesh,branch.x,height*.82f,branch.z,height*.24f,height*.24f,height*.22f,foliage,rand);
  }
 }

 private static void branch(MeshPartBuilder mesh,Vector3 start,Vector3 end,float lower,float upper){
  Vector3 direction=end.cpy().sub(start).nor();
  Vector3 right=direction.cpy().crs(Vector3.Z).nor(),up=right.cpy().crs(direction).nor();
  for(int i=0;i<7;i++){
   float a=i*MathUtils.PI2/7,b=(i+1)*MathUtils.PI2/7;
   Vector3 n=right.cpy().scl(MathUtils.cos(a)).mulAdd(up,MathUtils.sin(a));
   Vector3 m=right.cpy().scl(MathUtils.cos(b)).mulAdd(up,MathUtils.sin(b));
   mesh.rect(new MeshPartBuilder.VertexInfo().setPos(start.cpy().mulAdd(n,lower)).setNor(n).setCol(BARK),
       new MeshPartBuilder.VertexInfo().setPos(end.cpy().mulAdd(n,upper)).setNor(n).setCol(BARK),
       new MeshPartBuilder.VertexInfo().setPos(end.cpy().mulAdd(m,upper)).setNor(m).setCol(BARK),
       new MeshPartBuilder.VertexInfo().setPos(start.cpy().mulAdd(m,lower)).setNor(m).setCol(BARK));
  }
 }

 private void crown(MeshPartBuilder mesh,float x,float y,float z,float rx,float ry,float rz,Color foliage,Random rand){
  float rotation=rand.nextFloat()*MathUtils.PI2;
  for(int i=0;i<3;i++)for(int j=0;j<8;j++){
   float a=rotation+j*MathUtils.PI2/8+i*.19f;
   float radius=(i==1?1:.76f)*(.77f+rand.nextFloat()*.34f);
   float nx=MathUtils.cos(a),nz=MathUtils.sin(a),ny=(i-1)*.52f;
   tint.set(foliage).mul(.70f+i*.12f+rand.nextFloat()*.13f);
   tint.a=1;
   leafRings[i][j]=mesh.vertex(new MeshPartBuilder.VertexInfo().setPos(x+nx*rx*radius,y+ny*ry,z+nz*rz*radius)
       .setNor(nx,ny,nz).setCol(tint));
  }
  short bottom=mesh.vertex(new MeshPartBuilder.VertexInfo().setPos(x,y-ry*.68f,z).setNor(0,-1,0).setCol(foliage));
  short top=mesh.vertex(new MeshPartBuilder.VertexInfo().setPos(x+rx*.21f,y+ry,z).setNor(Vector3.Y).setCol(foliage));
  for(int j=0;j<8;j++){
   int next=(j+1)%8;
   mesh.triangle(bottom,leafRings[0][j],leafRings[0][next]);
   mesh.triangle(top,leafRings[2][next],leafRings[2][j]);
   for(int i=0;i<2;i++)mesh.rect(leafRings[i][j],leafRings[i+1][j],leafRings[i+1][next],leafRings[i][next]);
  }
 }

 private void streetLamp(StreetGame g,float x,float z,float heading,int side){
  float offset=.45f*-side,nx=MathUtils.cosDeg(heading),nz=-MathUtils.sinDeg(heading);
  streetBox(g,"535a55",x,2.38f,z,.115f,4.76f,.115f,heading);
  streetBox(g,"686d64",x+nx*offset,4.78f,z+nz*offset,1.02f,.11f,.22f,heading);
  streetBox(g,"cac6a6",x+nx*offset*1.8f,4.70f,z+nz*offset*1.8f,.28f,.06f,.15f,heading);
 }

 private void bench(StreetGame g,float x,float z,float heading){
  float nx=MathUtils.sinDeg(heading),nz=MathUtils.cosDeg(heading);
  streetBox(g,"766657",x,.46f,z,1.72f,.09f,.47f,heading);
  for(int rail=0;rail<2;rail++)streetBox(g,"766657",x+nx*.20f,.66f+rail*.14f,z+nz*.20f,1.72f,.093f,.065f,heading);
  for(int side=-1;side<=1;side+=2){
   float dx=MathUtils.cosDeg(heading)*.62f*side,dz=-MathUtils.sinDeg(heading)*.62f*side;
   streetBox(g,"4d524d",x+dx,.23f,z+dz,.09f,.46f,.40f,heading);
  }
 }

 private void wasteBin(StreetGame g,float x,float z,float heading,boolean large){
  float width=large?1.33f:.38f,depth=large?.78f:.37f,height=large?1.03f:.71f;
  streetBox(g,"50594d",x,height*.54f,z,width,height,depth,heading);
  streetBox(g,"62675d",x,height*1.08f,z,width+.05f,.085f,depth+.045f,heading);
  if(large)streetBox(g,"454846",x,.10f,z,width*.84f,.20f,depth*.84f,heading);
 }

 private void shelter(StreetGame g,float x,float z,float heading){
  float nx=MathUtils.cosDeg(heading),nz=-MathUtils.sinDeg(heading);
  float tx=MathUtils.sinDeg(heading),tz=MathUtils.cosDeg(heading);
  streetBox(g,"77796d",x,.12f,z,1.8f,.22f,3.66f,heading);
  streetBox(g,"49524f",x,2.43f,z,1.69f,.15f,3.65f,heading);
  for(int side=-1;side<=1;side+=2){
   for(int end=-1;end<=1;end+=2){
    streetBox(g,"626b63",x+nx*.72f*side+tx*1.62f*end,1.28f,z+nz*.72f*side+tz*1.62f*end,.07f,2.32f,.07f,heading);
   }
  }
  streetBox(g,"586563",x+nx*.71f,1.28f,z+nz*.71f,.065f,1.92f,3.18f,heading);
  streetBox(g,"8a9b91",x+nx*.673f,1.53f,z+nz*.673f,.026f,1.30f,3.13f,heading);
  streetBox(g,"7b6c58",x+nx*.33f,.54f,z+nz*.33f,.43f,.125f,2.17f,heading);
  streetBox(g,"485149",x+nx*.33f,.31f,z+nz*.33f,.36f,.42f,1.74f,heading);
  streetBox(g,"52635c",x-tx*2.28f,1.32f,z-tz*2.28f,.08f,2.56f,.08f,heading);
  streetBox(g,"657c82",x-tx*2.28f,2.49f,z-tz*2.28f,.44f,.42f,.07f,heading);
  wasteBin(g,x+tx*2.13f,z+tz*2.13f,heading,false);
 }

 private boolean parking(StreetGame g,StreetMap map,StreetMap.Road road,float t,float roadside,Random rand){
  float side=Math.signum(roadside),offset=side*(road.w*.5f+5.25f);
  float w=4.8f,length=8.7f,heading=road.heading();
  for(int a=-1;a<=1;a+=2)for(int b=-1;b<=1;b+=2){
   float check=offset+a*w*.49f;
   if(!clear(map,road.px(t+b*length*.51f,check),road.pz(t+b*length*.51f,check),.47f))return false;
  }
  float x=road.px(t,offset),z=road.pz(t,offset);
  if(map.inGreen(x,z))return false;
  surface("373d43",x,.070f,z,w,length,heading);
  for(int space=-1;space<=1;space++)for(int edge=-1;edge<=1;edge+=2){
   float line=t+space*2.75f+edge*1.20f;
   paint(g,"b7b8ac",road.px(line,offset),road.pz(line,offset),4.45f,.070f,heading);
  }
  if(rand.nextFloat()<.34f){
   float back=offset+side*2.23f;
   imported(g,false,road.px(t,back),.073f,road.pz(t,back),.73f,heading+90);
  }
  return true;
 }

 private boolean imported(StreetGame g,boolean streetLamp,float x,float y,float z,float h,float heading){
  if(streetLamp&&!lampChecked){
   lampChecked=true;lamp=loadProp("street_lamp_02");
  }else if(!streetLamp&&!barrierChecked){
   barrierChecked=true;barrier=loadProp("concrete_road_barrier_02");
  }
  Prop prop=streetLamp?lamp:barrier;
  if(prop==null)return false;
  prop.place(g,x,y,z,h,heading);
  return true;
 }

 private static Prop loadProp(String name){
  try{
   return Gdx.files.internal("street/dressing/"+name+".glb").exists()?new Prop(name):null;
  }catch(RuntimeException e){
   Gdx.app.error("GTArus","CITY_PROP_FALLBACK "+name,e);
   return null;
  }
 }

 void architecture(StreetGame g,StreetMap map,StreetMap.Building building){
  new StreetArchitecture(this,g,map,building).build();
 }

 void draw(StreetGame g,Array<Grass> blades){
  for(Grass a:blades){
   if(g.distance(a.x,a.z)>26*26)continue;
   float wind=MathUtils.sin(g.elapsed*1.8f+a.phase)*7+MathUtils.sin(g.elapsed*.65f+a.x*.12f)*4;
   a.mesh.transform.setToTranslation(a.x,0,a.z).rotate(Vector3.Y,a.phase*MathUtils.radiansToDegrees)
       .rotate(Vector3.Z,wind).scale(a.size,a.size,a.size);
   g.opaque.add(a.mesh);
  }
 }

 void dispose(){
  if(lamp!=null)lamp.model.dispose();
  if(barrier!=null)barrier.model.dispose();
  if(treeNear!=null)treeNear.model.dispose();
  if(treeFar!=null)treeFar.model.dispose();
 }
}
