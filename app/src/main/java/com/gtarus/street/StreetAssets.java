package com.gtarus.street;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.g3d.ModelInstance;
import com.badlogic.gdx.graphics.g3d.utils.AnimationController;
import com.badlogic.gdx.math.Vector3;
import com.badlogic.gdx.math.collision.BoundingBox;
import net.mgsx.gltf.loaders.glb.GLBLoader;
import net.mgsx.gltf.scene3d.scene.SceneAsset;
import java.util.Locale;

final class StreetAssets {
 static final class Asset {
  final SceneAsset glb;
  final BoundingBox bounds=new BoundingBox();
  final Vector3 center=new Vector3(), dim=new Vector3();
  final float scale,rotation;
  Asset(String name,float height,boolean vehicle){
   glb=new GLBLoader().load(Gdx.files.internal("street/"+name+".glb"));
   ModelInstance test=new ModelInstance(glb.scene.model);
   test.calculateBoundingBox(bounds);bounds.getCenter(center);bounds.getDimensions(dim);
   if(dim.y<.001f)throw new IllegalStateException("Invalid model bounds "+name);
   scale=height/dim.y;
   rotation=vehicle&&dim.x>dim.z?90:0;
   Gdx.app.log("GTArus","ASSET_OK "+name+" "+dim+" bones="+glb.maxBones);
  }
  ModelInstance instance(){return new ModelInstance(glb.scene.model);}
  void place(ModelInstance m,float x,float y,float z,float heading,float pitch,float roll){
   m.transform.setToTranslation(x,y,z).rotate(Vector3.Y,heading).rotate(Vector3.X,pitch).rotate(Vector3.Z,roll)
    .scl(scale).rotate(Vector3.Y,rotation).translate(-center.x,-bounds.min.y,-center.z);
  }
 }
 final Asset scooter,car,human;
 StreetAssets(){scooter=new Asset("scooter",1.20f,true);car=new Asset("sedan",1.50f,true);human=new Asset("human",1.78f,false);}
 int maxBones(){return Math.max(12,human.glb.maxBones);}
 String clip(ModelInstance m,String word){for(com.badlogic.gdx.graphics.g3d.model.Animation a:m.animations)if(a.id.toLowerCase(Locale.ROOT).contains(word))return a.id;return m.animations.size>0?m.animations.first().id:null;}
 final class Actor {
  final ModelInstance model=human.instance();
  final AnimationController anim=new AnimationController(model);
  String current="";
  void pose(String name,float dt,boolean freeze){
   String id=clip(model,name);
   if(id!=null&&!id.equals(current)){anim.setAnimation(id,-1);current=id;}
   if(!freeze)anim.update(dt);
  }
 }
 void dispose(){scooter.glb.dispose();car.glb.dispose();human.glb.dispose();}
}
