package com.gtarus.street;
import com.badlogic.gdx.math.*;
import com.badlogic.gdx.graphics.g3d.model.Node;
import com.badlogic.gdx.utils.ObjectIntMap;

/** Articulated Verlet body with fixed anatomical segment lengths and ground contacts. */
final class StreetRagdoll {
 static final String[] BONES={"pelvis","spine_01","spine_02","spine_03","neck_01","head","clavicle_l","upperarm_l","lowerarm_l","hand_l","clavicle_r","upperarm_r","lowerarm_r","hand_r","thigh_l","calf_l","foot_l","thigh_r","calf_r","foot_r"};
 static final int[] PARENT={-1,0,1,2,3,4,3,6,7,8,3,10,11,12,0,14,15,0,17,18};
 static final int[] CHILD={1,2,3,4,5,-1,7,8,9,-1,11,12,13,-1,15,16,-1,18,19,-1};
 static final int[][] BRACES={{6,10},{7,11},{14,17},{6,0},{10,0},{7,4},{11,4},{3,14},{3,17}};
 final StreetAssets.Actor actor;
 final Vector3[] p=new Vector3[BONES.length],prev=new Vector3[BONES.length],rest=new Vector3[BONES.length];
 final Quaternion[] restQ=new Quaternion[BONES.length];
 final float[] length=new float[BONES.length],brace=new float[BRACES.length];
 final ObjectIntMap<Node> jointIndices=new ObjectIntMap<>(BONES.length);
 final Matrix4 inv=new Matrix4(),world=new Matrix4(),local=new Matrix4(),parentInverse=new Matrix4();
 final Vector3 a=new Vector3(),b=new Vector3(),scale=new Vector3(1,1,1);
 final Quaternion delta=new Quaternion(),q=new Quaternion();
 final float modelScale;
 StreetRagdoll(StreetAssets.Actor actor,float vx,float vy,float vz,float spin){
  this.actor=actor;inv.set(actor.model.transform).inv();modelScale=actor.model.transform.getScaleX();
  Quaternion root=actor.model.transform.getRotation(new Quaternion(),true);
  for(int i=0;i<BONES.length;i++){
   Node n=actor.model.getNode(BONES[i],true);
   p[i]=new Vector3();restQ[i]=new Quaternion();
   if(n!=null){jointIndices.put(n,i);n.globalTransform.getTranslation(p[i]);restQ[i].set(root).mul(n.globalTransform.getRotation(q,true));}
   p[i].mul(actor.model.transform);rest[i]=p[i].cpy();
   float bias=i==0||i==3?0:(i%3-1)*spin*.32f;
   prev[i]=p[i].cpy().sub((vx+bias)/90f,(vy+(i%4)*.13f)/90f,(vz-bias)/90f);
   if(PARENT[i]>=0)length[i]=Math.max(.018f,p[i].dst(p[PARENT[i]]));
  }
  for(int i=0;i<BRACES.length;i++)brace[i]=p[BRACES[i][0]].dst(p[BRACES[i][1]]);
 }
 float radius(int i){return i==5?.13f:i==0||i==3?.15f:i==9||i==13?.055f:.075f;}
 void constrain(int i,int j,float target,float stiffness){
  a.set(p[j]).sub(p[i]);float dist=a.len();if(dist<.00001f)return;
  a.scl((dist-target)/dist*.5f*stiffness);p[i].add(a);p[j].sub(a);
 }
 void step(float dt,StreetGame game){
  for(int i=0;i<p.length;i++){
   Vector3 x=p[i];a.set(x).sub(prev[i]).scl(.989f);prev[i].set(x);x.add(a).add(0,-9.81f*dt*dt,0);
  }
  for(int iteration=0;iteration<9;iteration++){
   for(int i=1;i<p.length;i++)constrain(PARENT[i],i,length[i],1);
   for(int i=0;i<BRACES.length;i++)constrain(BRACES[i][0],BRACES[i][1],brace[i],.8f);
   // Limit knee/elbow folding through the body without forcing a fixed animation.
   for(int i=0;i<p.length;i++){
    Vector3 x=p[i];float floor=radius(i)+.08f;
    if(x.y<floor){x.y=floor;prev[i].y=floor+(prev[i].y-floor)*-.10f;prev[i].x=MathUtils.lerp(prev[i].x,x.x,.36f);prev[i].z=MathUtils.lerp(prev[i].z,x.z,.36f);}
    if(game.blocked(x.x,x.z,radius(i))){x.x=prev[i].x;x.z=prev[i].z;}
   }
  }
 }
 Vector3 center(){return p[0];}
 Vector3 head(){return p[5];}
 void apply(){
  // Resolve parent transforms first, then update the skinning matrices once per pose.
  for(Node root:actor.model.nodes)applyNode(root);
  for(Node root:actor.model.nodes)root.calculateBoneTransforms(true);
 }
 private void applyNode(Node node){
  int i=jointIndices.get(node,-1);
  if(i>=0){
   int j=CHILD[i];
   if(j>=0){a.set(rest[j]).sub(rest[i]);b.set(p[j]).sub(p[i]);}
   else if(PARENT[i]>=0){a.set(rest[i]).sub(rest[PARENT[i]]);b.set(p[i]).sub(p[PARENT[i]]);}
   else{a.set(Vector3.Y);b.set(Vector3.Y);}
   q.set(restQ[i]);if(a.len2()>1e-8f&&b.len2()>1e-8f){delta.setFromCross(a.nor(),b.nor());q.mulLeft(delta);}
   world.set(p[i],q,scale.set(modelScale,modelScale,modelScale));
   local.set(inv).mul(world);
   if(node.getParent()!=null&&node.inheritTransform)local.mulLeft(parentInverse.set(node.getParent().globalTransform).inv());
   node.localTransform.set(local);node.isAnimated=true;
  }
  node.calculateLocalTransform();
  node.calculateWorldTransform();
  for(int child=0;child<node.getChildCount();child++)applyNode(node.getChild(child));
 }
}
