package com.gtarus.street;

import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.utils.Array;

/** Street-facing building details emitted into the site's static tile mesh. */
final class StreetArchitecture {
 private final StreetScenery scenery;
 private final StreetGame game;
 private final StreetMap map;
 private final StreetMap.Building building;
 private float x,z,ux,uz,nx,nz,width,heading,frontWinding;

 StreetArchitecture(StreetScenery scenery,StreetGame game,StreetMap map,StreetMap.Building building){
  this.scenery=scenery;this.game=game;this.map=map;this.building=building;
 }

 void build(){
  if(!findFront())return;
  switch(building.kind){
   case "shop": shop();break;
   case "office": office();break;
   case "garage":
   case "industrial": workshop();break;
   default: residence();break;
  }
 }

 private boolean findFront(){
  float[] p=building.p;
  float area=0;
  for(int i=0,j=p.length-2;i<p.length;j=i,i+=2)area+=p[j]*p[i+1]-p[i]*p[j+1];
  float orientation=area>=0?1:-1,best=Float.MAX_VALUE;
  for(int i=0,j=p.length-2;i<p.length;j=i,i+=2){
   float dx=p[i]-p[j],dz=p[i+1]-p[j+1],length=(float)Math.sqrt(dx*dx+dz*dz);
   if(length<3)continue;
   float tx=(p[i]+p[j])*.5f,tz=(p[i+1]+p[j+1])*.5f;
   float outwardX=dz*orientation/length,outwardZ=-dx*orientation/length;
   if(map.blocked(tx+outwardX*.9f,tz+outwardZ*.9f,.30f))continue;
   float distance=roadDistance(tx+outwardX*1.6f,tz+outwardZ*1.6f)+32/length;
   if(distance<best){
    x=tx;z=tz;width=length;ux=dx/length;uz=dz/length;
    nx=outwardX;nz=outwardZ;best=distance;
   }
  }
  heading=MathUtils.atan2(-uz,ux)*MathUtils.radiansToDegrees;
  frontWinding=orientation;
  return width>0;
 }

 private float roadDistance(float x,float z){
  int cx=StreetMap.cell(x),cz=StreetMap.cell(z);
  float closest=5000;
  for(int i=cx-1;i<=cx+1;i++)for(int j=cz-1;j<=cz+1;j++){
   Array<StreetMap.Road> roads=map.roadTiles.get(StreetMap.key(i,j));
   if(roads==null)continue;
   for(StreetMap.Road r:roads)if(r.drive)
    closest=Math.min(closest,StreetMap.pointSegmentDistance2(x,z,r.x,r.z,r.u,r.v));
  }
  return closest;
 }

 private void part(String color,float across,float height,float outward,float w,float h,float depth){
  scenery.streetBox(game,color,x+ux*across+nx*outward,height,z+uz*across+nz*outward,w,h,depth,heading);
 }

 private void door(float middle,float size,String color){
  part("777972",middle,1.15f,.065f,size+.15f,2.24f,.15f);
  part(color,middle,1.16f,.15f,size,2.09f,.055f);
  part("97968a",middle+size*.28f,1.05f,.183f,.04f,.25f,.025f);
  part("898a7e",middle,.112f,.32f,size+.27f,.16f,.66f);
  part("797d71",middle,.048f,.62f,size+.40f,.09f,.48f);
 }

 private void glass(float middle,float y,float width,float height){
  part("5d6663",middle,y,.059f,width+.09f,height+.075f,.12f);
  part("537077",middle,y,.126f,width,height,.038f);
  part("82938d",middle,y+height*.31f,.149f,width*.97f,.11f,.020f);
  part("89918a",middle,y,.148f,.045f,height,.025f);
 }

 private void shop(){
  float front=Math.min(11.8f,width-1.0f);
  if(front<3){door(0,1.05f,"506163");return;}
  part("6b665a",0,1.53f,.07f,front,2.86f,.18f);
  door(0,1.47f,"4e6266");
  float width=(front-2.0f)*.5f;
  glass(-(.95f+width*.5f),1.48f,width-.18f,1.59f);
  glass(.95f+width*.5f,1.48f,width-.18f,1.59f);
  part("625046",0,2.65f,.58f,front+.18f,.15f,1.24f);
  part("826e5b",0,2.62f,1.17f,front+.25f,.24f,.075f);
  sign("MARKET",3.17f,"495a54");
  part("9a9075",-front*.40f,2.41f,1.06f,.17f,.11f,.13f);
  part("9a9075",front*.40f,2.41f,1.06f,.17f,.11f,.13f);
 }

 private void office(){
  float bay=Math.min(6.6f,width-.70f);
  door(0,1.85f,"52666d");
  if(bay<3.6f)return;
  float side=Math.min(1.9f,bay*.32f);
  glass(-side,1.61f,1.26f,2.55f);
  glass(side,1.61f,1.26f,2.55f);
  part("585e5c",0,3.04f,.75f,bay,.20f,1.57f);
  part("89928d",0,3.17f,1.43f,bay,.055f,.09f);
  for(int i=-1;i<=1;i+=2){
   part("777d7a",i*(bay*.46f),1.56f,1.33f,.11f,2.92f,.11f);
   part("8a8b7e",i*(bay*.53f),.30f,.44f,.56f,.59f,.61f);
  }
  sign("OFFICE",3.68f,"4d6265");
  roofUnit(-.8f);
 }

 private void workshop(){
  int bays=building.kind.equals("garage")?1:Math.min(3,Math.max(1,(int)(width/5.6f)));
  float bay=Math.min(3.9f,Math.max(2.2f,width/bays-.54f));
  for(int j=0;j<bays;j++){
   float center=(j-(bays-1)*.5f)*(bay+.42f);
   part("555753",center,1.46f,.115f,bay+.19f,2.83f,.19f);
   part("84877a",center,1.48f,.227f,bay,2.75f,.07f);
   for(int i=0;i<8;i++)part("686d66",center,.27f+i*.32f,.268f,bay-.065f,.025f,.017f);
   part("aaa490",center,2.98f,.30f,.21f,.09f,.115f);
   part("a58b59",center+bay*.53f,.36f,.59f,.085f,.72f,.085f);
  }
  if(building.h>4.1f)sign("SERVICE",3.41f,"585548");
 }

 private void residence(){
  float doorWidth=building.h>8?1.38f:1.04f;
  door(0,doorWidth,"535d56");
  part("77796e",0,2.40f,.38f,doorWidth+.82f,.12f,.77f);
  part("b9a887",0,2.34f,.18f,.24f,.055f,.11f);
  if(building.h>8&&width>7.5f){
   int columns=Math.min(4,(int)(width/4.2f));
   for(int i=0;i<columns;i++){
    float across=(i-(columns-1)*.5f)*3.65f;
    if((i&1)==0)airConditioner(across,4.21f);
    if(building.h>11&&((i+1)&1)==0)airConditioner(across,7.17f);
   }
   if(building.kind.equals("panel")){
    for(float level=3.0f;level<building.h-1.7f;level+=6.2f){
     float across=Math.min(width*.22f,3.0f);
     part("aaa397",across,level,.50f,2.15f,.14f,1.03f);
     part("656e65",across,level+.35f,1.005f,2.15f,.055f,.044f);
     for(int i=-2;i<=2;i++)part("656e65",across+i*.52f,level+.24f,.997f,.028f,.42f,.036f);
    }
   }
   roofUnit(.8f);
  }else if(building.h<7){
   if(width>6)glass(width*.25f,1.64f,1.02f,.91f);
   float fence=Math.min(width*.46f,3.5f);
   for(int side=-1;side<=1;side+=2){
    float px=x+ux*side*fence+nx*1.75f,pz=z+uz*side*fence+nz*1.75f;
    if(!map.walkable(px,pz)||map.onCarriageway(px,pz,1.4f))continue;
    part("6d7164",side*fence,.48f,1.75f,.09f,.91f,.09f);
    part("787a6d",side*(fence-.61f),.42f,1.75f,1.21f,.61f,.07f);
    part("666b62",side*(fence-.61f),.75f,1.75f,1.27f,.048f,.11f);
   }
  }
 }

 private void airConditioner(float across,float y){
  part("acaa9d",across,y,.18f,.69f,.43f,.31f);
  part("70746f",across,y,.347f,.51f,.31f,.044f);
  for(int i=-1;i<=1;i++)part("939488",across,y+i*.084f,.374f,.44f,.026f,.011f);
 }

 private void roofUnit(float xOffset){
  float rx=(building.minX+building.maxX)*.5f+xOffset,rz=(building.minZ+building.maxZ)*.5f;
  if(!StreetMap.pointInPolygon(building.p,rx,rz))return;
  scenery.streetBox(game,"767c74",rx,building.h+.29f,rz,1.64f,.58f,1.24f,heading);
  scenery.streetBox(game,"8a8d7f",rx,building.h+.63f,rz,1.73f,.11f,1.27f,heading);
 }

 private void sign(String text,float y,String background){
  float pixel=.075f,signWidth=(text.length()*4+1)*pixel;
  part(background,0,y,.10f,signWidth,.62f,.14f);
  // Three-column glyphs packed into five rows. Consecutive pixels share one stroke.
  for(int i=0;i<text.length();i++){
   int rows=glyph(text.charAt(i));
   for(int row=0;row<5;row++){
    int bits=(rows>>>((4-row)*3))&7;
    for(int col=0;col<3;){
     if((bits&(4>>col))==0){col++;continue;}
     int end=col+1;
     while(end<3&&(bits&(4>>end))!=0)end++;
     float offset=(i*4+(col+end-1)*.5f-(text.length()*4-2)*.5f)*pixel;
     part("ccc9b5",-frontWinding*offset,y+(2-row)*pixel,.175f,(end-col)*pixel,pixel*.92f,.016f);
     col=end;
    }
   }
  }
 }

 private static int glyph(char c){
  return switch(c){
   case 'A' -> 0b010_101_111_101_101;
   case 'C' -> 0b111_100_100_100_111;
   case 'E' -> 0b111_100_110_100_111;
   case 'F' -> 0b111_100_110_100_100;
   case 'I' -> 0b111_010_010_010_111;
   case 'K' -> 0b101_110_100_110_101;
   case 'M' -> 0b101_111_101_101_101;
   case 'O' -> 0b111_101_101_101_111;
   case 'R' -> 0b110_101_110_101_101;
   case 'S' -> 0b111_100_111_001_111;
   case 'T' -> 0b111_010_010_010_010;
   case 'V' -> 0b101_101_101_101_010;
   default -> 0;
  };
 }
}
