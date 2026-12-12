package com.gtarus.street;

import com.badlogic.gdx.graphics.*;
import com.badlogic.gdx.graphics.g3d.*;
import com.badlogic.gdx.graphics.g3d.attributes.*;
import com.badlogic.gdx.graphics.g3d.utils.*;
import com.badlogic.gdx.math.*;
import com.badlogic.gdx.utils.Array;
import java.util.Random;

/** Bounded, deterministic street dressing. Static meshes are merged into city chunks. */
final class StreetScenery {
 private static final long ATTR=VertexAttributes.Usage.Position|VertexAttributes.Usage.Normal|VertexAttributes.Usage.ColorUnpacked;
 private static final Color DARK=Color.valueOf("3b5429"), MID=Color.valueOf("678446"), TIP=Color.valueOf("a5b66b");
 private static final Color WHITE=Color.WHITE;
 static final class Grass {
  final float x,z,size,phase;
  final ModelInstance mesh;
  Grass(Model model,float x,float z,float size,float phase){this.x=x;this.z=z;this.size=size;this.phase=phase;mesh=new ModelInstance(model);}
 }
 static final class Patch {
  final String color; final float x,y,z,w,d,angle;
  Patch(String color,float x,float y,float z,float w,float d,float angle){this.color=color;this.x=x;this.y=y;this.z=z;this.w=w;this.d=d;this.angle=angle;}
 }
 final Array<Patch> surfaces=new Array<>();
 final Array<Grass> moving=new Array<>();
 Model grassModel;
 void begin(){surfaces.clear();moving.clear();}
 void surface(String color,float x,float y,float z,float w,float d,float angle){surfaces.add(new Patch(color,x,y,z,w,d,angle));}
 void emitSurfaces(StreetGame g){
  for(String color:new String[]{"687b58","373d43","a4a4a0","90989a","897961","476d82"}){
   MeshPartBuilder part=null;
   for(Patch p:surfaces)if(p.color.equals(color)){
    if(part==null){
     Material m=new Material(ColorAttribute.createDiffuse(Color.WHITE),TextureAttribute.createDiffuse(g.surface(color)));
     part=g.mapBuilder.part("surface_"+color,GL20.GL_TRIANGLES,StreetGame.ATTR,m);
    }
    float c=MathUtils.cosDeg(p.angle),s=MathUtils.sinDeg(p.angle),repeat=color.equals("687b58")?3.8f:color.equals("a4a4a0")?2.0f:3.0f;
    part.rect(vertex(p,-p.w/2,p.d/2,c,s,repeat),vertex(p,p.w/2,p.d/2,c,s,repeat),vertex(p,p.w/2,-p.d/2,c,s,repeat),vertex(p,-p.w/2,-p.d/2,c,s,repeat));
   }
  }
  surfaces.clear();
 }
 private MeshPartBuilder.VertexInfo vertex(Patch p,float u,float v,float c,float s,float repeat){
  float x=p.x+u*c+v*s,z=p.z-u*s+v*c;
  return new MeshPartBuilder.VertexInfo().setPos(x,p.y,z).setNor(Vector3.Y).setUV(x/repeat,z/repeat);
 }
 private static Material grassMaterial(){return new Material(ColorAttribute.createDiffuse(WHITE),IntAttribute.createCullFace(GL20.GL_NONE));}
 private static MeshPartBuilder.VertexInfo v(float x,float y,float z,Color color){return new MeshPartBuilder.VertexInfo().setPos(x,y,z).setNor(Vector3.Y).setCol(color);}
 private static void tuft(MeshPartBuilder b,float x,float z,float size,float angle){
  for(int n=0;n<4;n++){
   float a=angle+n*1.5707963f,c=MathUtils.cos(a),s=MathUtils.sin(a),w=.038f*size,h=(.15f+.045f*n)*size;
   b.triangle(v(x-c*w,-.037f,z-s*w,DARK),v(x+c*w,-.037f,z+s*w,MID),v(x+c*.10f*size,h-.037f,z+s*.10f*size,TIP));
  }
 }
 private Model grassModel(StreetGame g){
  if(grassModel==null){
   ModelBuilder mb=new ModelBuilder();mb.begin();
   tuft(mb.part("wind_grass",GL20.GL_TRIANGLES,ATTR,grassMaterial()),0,0,1,0);
   grassModel=mb.end();g.models.add(grassModel);
  }
  return grassModel;
 }
 private static boolean clear(StreetMap map,float x,float z,float margin){
  if(!map.walkable(x,z)||map.blocked(x,z,margin)||map.onCarriageway(x,z,margin+1.9f)||map.inWater(x,z,margin))return false;
  int cx=StreetMap.cell(x),cz=StreetMap.cell(z);
  for(int i=cx-1;i<=cx+1;i++)for(int j=cz-1;j<=cz+1;j++){
   Array<StreetMap.Road> paths=map.walkTiles.get(StreetMap.key(i,j));
   if(paths==null)continue;
   for(StreetMap.Road r:paths)if(StreetMap.pointSegmentDistance2(x,z,r.x,r.z,r.u,r.v)<(r.w*.5f+margin)*(r.w*.5f+margin))return false;
  }
  return true;
 }
 void decorate(StreetGame g,StreetMap map,int ix,int iz){
  Random rand=new Random(731L+ix*73856093L+iz*19349663L);
  float x=ix*StreetMap.STEP,z=iz*StreetMap.STEP;
  MeshPartBuilder part=null;int count=0;
  // Small patches rather than a uniform lawn. Keep paths, buildings and lanes clear.
  for(int i=0;i<200&&count<100;i++){
   float px=x+rand.nextFloat()*48,pz=z+rand.nextFloat()*48;
   if(!clear(map,px,pz,.22f)||(!map.inGreen(px,pz)&&rand.nextFloat()>.42f))continue;
   float size=.65f+rand.nextFloat()*1.20f;
   if(count%10==0)moving.add(new Grass(grassModel(g),px,pz,size,rand.nextFloat()*6.28f));
   else {
    if(part==null)part=g.mapBuilder.part("grass_tufts",GL20.GL_TRIANGLES,ATTR,grassMaterial());
    tuft(part,px,pz,size,rand.nextFloat()*6.28f);
   }
   count++;
  }
  // Park furniture and incidental street litter, using a fixed palette.
  for(int i=0;i<16;i++){
   float px=x+3+rand.nextFloat()*42,pz=z+3+rand.nextFloat()*42;
   if(!clear(map,px,pz,.75f))continue;
   switch(i%5){
    case 0:
     g.box("656d6a",px,.20f,pz,.64f,.40f,.48f);g.box("84918c",px,.43f,pz,.70f,.06f,.53f);break;
    case 1:
     g.box("5b5147",px,.46f,pz,1.55f,.09f,.38f);g.box("5b5147",px,.77f,pz+.17f,1.55f,.34f,.07f);
     for(int s:new int[]{-1,1})g.box("3c4243",px+s*.55f,.22f,pz,.09f,.44f,.30f);break;
    case 2:
     g.part(g.pieces,"cyl","475451",px,.29f,pz,.31f,.58f,.31f);g.part(g.pieces,"cyl","303b3a",px,.59f,pz,.35f,.07f,.35f);break;
    case 3:
     for(int k=0;k<4;k++){float fx=px+(k%2)*.24f,fz=pz+(k/2)*.24f;g.part(g.pieces,"sphere","648447",fx,.09f,fz,.22f,.19f,.22f);g.part(g.pieces,"sphere",k%2==0?"d7b957":"d9d4c7",fx,.20f,fz,.10f,.07f,.10f);}break;
    default:
     for(int k=0;k<3;k++)g.angled(g.pieces,"box",k==0?"c9c1a8":"98978d",px+(rand.nextFloat()-.5f)*.6f,-.015f,pz+(rand.nextFloat()-.5f)*.6f,.12f,.018f,.17f,0,0);break;
   }
  }
  Array<StreetMap.Road> roads=map.roadTiles.get(StreetMap.key(ix,iz));
  if(roads!=null)for(StreetMap.Road r:roads){
   if(!r.drive||r.len<14||r.w<6||rand.nextFloat()>.23f)continue;
   float t=r.len*.5f,side=(rand.nextBoolean()?1:-1)*(r.w/2+2.7f);
   float px=r.px(t,side),pz=r.pz(t,side);
   if(!clear(map,px,pz,.25f))continue;
   g.part(g.pieces,"cyl","7d3430",px,.33f,pz,.22f,.66f,.22f);
   g.part(g.pieces,"cyl","a64a3b",px,.68f,pz,.28f,.12f,.28f);
   g.box("6e2d29",px,.43f,pz,.42f,.14f,.15f);
  }
 }
 void draw(StreetGame g,Array<Grass> blades){
  for(Grass a:blades){
   if(g.distance(a.x,a.z)>26*26)continue;
   float wind=MathUtils.sin(g.elapsed*1.8f+a.phase)*7+MathUtils.sin(g.elapsed*.65f+a.x*.12f)*4;
   a.mesh.transform.setToTranslation(a.x,0,a.z).rotate(Vector3.Y,a.phase*57.3f).rotate(Vector3.Z,wind).scale(a.size,a.size,a.size);
   g.opaque.add(a.mesh);
  }
 }
}
