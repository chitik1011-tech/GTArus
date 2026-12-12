package com.gtarus.street;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.Color;
import com.badlogic.gdx.graphics.g3d.Material;
import com.badlogic.gdx.graphics.g3d.ModelInstance;
import com.badlogic.gdx.graphics.g3d.attributes.ColorAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.FloatAttribute;
import com.badlogic.gdx.graphics.g3d.model.Node;
import com.badlogic.gdx.graphics.g3d.model.NodePart;
import com.badlogic.gdx.math.Vector3;
import net.mgsx.gltf.loaders.glb.GLBLoader;
import net.mgsx.gltf.scene3d.attributes.PBRColorAttribute;
import net.mgsx.gltf.scene3d.scene.SceneAsset;

/** Render-thread cache. Paint, glass, wheel positions and lights are per car instance. */
final class StreetCars {
 enum Style {
  SEDAN("sedan","Sedan",2.70f,.33f,21,5.7f,9.5f,.92f,1.15f,2.34f,1.47f),
  SALOON("saloon","Saloon",2.60f,.28f,19,5.2f,9.0f,1.0f,.97f,2.26f,1.43f),
  COUPE("coupe","Sports coupe",2.76f,.28f,27,7.5f,11.3f,.62f,1.03f,2.16f,1.21f),
  ROADSTER("roadster","Roadster",2.49f,.27f,25,7.1f,11.1f,.68f,.92f,2.02f,1.22f),
  SUV("suv","SUV",2.85f,.38f,20,5.8f,9.4f,1.28f,1.12f,2.34f,1.78f),
  COMPACT("compact","City compact",2.18f,.32f,17,5.4f,9.3f,.94f,.90f,1.82f,1.47f),
  VAN("van","Delivery van",3.33f,.37f,16,4.3f,8.0f,1.36f,1.12f,2.65f,2.46f),
  HATCHBACK("hatchback","Hatchback",2.41f,.30f,19,5.6f,9.6f,.87f,1.02f,1.94f,1.52f);

  final String asset, label;
  final float wheelbase, wheelRadius, maxSpeed, acceleration, braking, compliance;
  final float halfWidth, halfLength, height;

  Style(String asset,String label,float wheelbase,float wheelRadius,float maxSpeed,
        float acceleration,float braking,float compliance,float halfWidth,float halfLength,float height) {
   this.asset=asset;this.label=label;this.wheelbase=wheelbase;this.wheelRadius=wheelRadius;
   this.maxSpeed=maxSpeed;this.acceleration=acceleration;this.braking=braking;this.compliance=compliance;
   this.halfWidth=halfWidth;this.halfLength=halfLength;this.height=height;
  }
 }

 private static final Style[] STYLES=Style.values();
 private static final String[] WHEEL_NAMES={"FrontLeft","FrontRight","RearLeft","RearRight"};
 private final SceneAsset[] assets=new SceneAsset[STYLES.length];
 private final boolean[] requested=new boolean[STYLES.length], failed=new boolean[STYLES.length];

 static Style style(int number) {
  return STYLES[Math.floorMod(number,STYLES.length)];
 }

 Visual visual(Style style, String paint) {
  SceneAsset entry=assets[style.ordinal()];
  if (entry==null) {
   requested[style.ordinal()]=true;
   return null;
  }
  return new Visual(entry,paint);
 }

 void update() {
  for (Style style:STYLES) {
   int index=style.ordinal();
   if (!requested[index]||failed[index]||assets[index]!=null) continue;
   try {
    assets[index]=new GLBLoader().load(Gdx.files.internal("street/vehicles/"+style.asset+".glb"));
    Gdx.app.log("GTArus","VEHICLE_MODEL_OK "+style.asset);
   } catch (RuntimeException error) {
    failed[index]=true;
    Gdx.app.error("GTArus","Vehicle model could not load "+style.asset,error);
   }
   return;
  }
 }

 void dispose() {
  for (SceneAsset entry:assets) if (entry!=null) entry.dispose();
 }

 static final class Visual {
  final ModelInstance model;
  private final Node body, distant;
  private final Node[] wheels=new Node[WHEEL_NAMES.length];
  private final ColorAttribute head, tail;
  private boolean useDistant;

  Visual(SceneAsset asset, String color) {
   model=new ModelInstance(asset.scene.model);
   body=model.getNode("Body");
   distant=model.getNode("Distant");
   for (int i=0;i<wheels.length;i++) wheels[i]=model.getNode(WHEEL_NAMES[i]);
   Color paint=Color.valueOf(color);
   ColorAttribute headLight=null,tailLight=null;
   for (Material material:model.materials) {
    ColorAttribute base=(ColorAttribute)material.get(PBRColorAttribute.BaseColorFactor);
    if (base!=null) material.set(ColorAttribute.createDiffuse(base.color));
    switch (material.id) {
     case "Paint":
     case "PaintAccent":
      float shade=material.id.equals("Paint")?1f:.71f;
      material.set(ColorAttribute.createDiffuse(paint.r*shade,paint.g*shade,paint.b*shade,1),
          ColorAttribute.createSpecular(.38f,.40f,.42f,1), FloatAttribute.createShininess(55),
          ColorAttribute.createReflection(.055f+paint.r*.04f,.056f+paint.g*.04f,.06f+paint.b*.04f,.26f));
      break;
     case "Glass":
      material.set(ColorAttribute.createDiffuse(.045f,.058f,.067f,1),ColorAttribute.createSpecular(.65f,.73f,.78f,1),
          FloatAttribute.createShininess(95),ColorAttribute.createReflection(.118f,.15f,.19f,.15f));
      break;
     case "Metal":
      material.set(ColorAttribute.createSpecular(.46f,.49f,.51f,1),FloatAttribute.createShininess(42),
          ColorAttribute.createReflection(.22f,.24f,.26f,.36f));
      break;
     case "Headlamp":
      headLight=ColorAttribute.createEmissive(.14f,.16f,.19f,1);
      material.set(headLight);
      break;
     case "Taillamp":
      tailLight=ColorAttribute.createEmissive(.08f,.013f,.009f,1);
      material.set(tailLight);
      break;
     default:
      break;
    }
   }
   head=headLight;
   tail=tailLight;
   visible(distant,false);
  }

  private static void visible(Node node, boolean show) {
   for (NodePart part:node.parts) part.enabled=show;
  }

  void place(float x,float y,float z,float heading,StreetDriving.Suspension suspension,
             boolean far,boolean night,boolean braking) {
   model.transform.setToTranslation(x,y,z).rotate(Vector3.Y,heading);
   if (far!=useDistant) {
    useDistant=far;
    visible(distant,far);
    visible(body,!far);
    for (Node wheel:wheels) visible(wheel,!far);
   }
   if (!far) {
    body.translation.y=suspension.heave;
    body.rotation.setEulerAngles(0,suspension.pitch,suspension.roll);
    for (int i=0;i<wheels.length;i++)
     wheels[i].rotation.setEulerAngles(i<2?suspension.steer:0,suspension.spin,0);
    model.calculateTransforms();
   }
   if (head!=null) {
    if (night) head.color.set(.68f,.74f,.85f,1);
    else head.color.set(.14f,.16f,.19f,1);
   }
   if (tail!=null) {
    if (braking) tail.color.set(.83f,.049f,.019f,1);
    else tail.color.set(night?.27f:.065f,.012f,.008f,1);
   }
  }
 }
}
