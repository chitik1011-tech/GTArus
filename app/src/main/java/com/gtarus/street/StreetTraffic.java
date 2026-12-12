package com.gtarus.street;

import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.math.Vector2;
import com.badlogic.gdx.utils.Array;

final class StreetTraffic {
 private final StreetGame game;

 StreetTraffic(StreetGame game) {
  this.game=game;
 }

 void advance(StreetGame.Vehicle car,float dt) {
  StreetMap.Road road=car.route;
  if (road==null) {
   game.spawnVehicle(car);
   return;
  }
  car.prevX=car.x;car.prevZ=car.z;car.prevHeading=car.heading;
  float prior=car.speed;
  float speed=planSpeed(car,road);
  car.speed=Arcade.approach(car.speed,speed,dt*(speed<car.speed?7.2f:2.9f));
  car.braking=speed<prior-.16f||speed<.1f&&prior<.4f;
  if (car.speed<.065f) {
   car.stuck=0;
   car.suspension.follow(0,0,car.speed,prior,car.style,dt);
   return;
  }

  float direction=car.routeForward?1:-1;
  float t=car.routeT+direction*car.speed*dt;
  if (t<0||t>road.len) {
   enterNextRoad(car,road);
   car.suspension.follow(0,0,car.speed,prior,car.style,dt);
   return;
  }
  float dx=road.px(t,car.routeSide)-car.x,dz=road.pz(t,car.routeSide)-car.z;
  float distance=Vector2.len(dx,dz);
  if (distance<.001f) {
   car.routeT=t;
   return;
  }
  float step=Math.min(1,car.speed*dt/distance);
  float x=car.x+dx*step,z=car.z+dz*step;
  float target=headingToLane(car,road,dx,dz);
  float heading=game.turnTowards(car.heading,target,dt,Math.max(28f,102f-car.speed*6f));
  if (!game.vehicleBlocked(car,x,z,heading)&&!game.carBlocked(car,x,z,heading)) {
   car.x=x;car.z=z;car.heading=heading;
   if (distance<=car.speed*dt+.045f) car.routeT=t;
   car.stuck=0;
  } else {
   car.braking=true;
   car.speed=0;
   nudgeStoppedCar(car,road,dt);
  }
  float travelled=Vector2.dst(car.prevX,car.prevZ,car.x,car.z);
  car.suspension.follow(StreetDriving.headingChange(car.prevHeading,car.heading),travelled,car.speed,prior,car.style,dt);
 }

 private float planSpeed(StreetGame.Vehicle car,StreetMap.Road road) {
  float dir=car.routeForward?1:-1;
  float frontX=road.dx*dir,frontZ=road.dz*dir;
  float speed=road.w<5.2f?3.4f:road.w<8.5f?5.8f:8.1f;
  float intersection=car.routeForward?road.len-car.routeT:car.routeT;
  if (intersection<9) speed=Math.min(speed,3.8f+intersection*.35f);

  StreetMap.Road crossing=game.city.crossing(road,car.routeForward);
  boolean yield=crossing!=null&&occupiedCrossing(crossing);
  boolean signal=game.city.signal(road,car.routeForward);
  if (yield||signal) {
   float line=game.city.approachT(road,car.routeForward)-dir*1.40f;
   // Project the car onto the lane. routeT can lag during a lane transition.
   float along=(car.x-road.x)*road.dx+(car.z-road.z)*road.dz;
   float gap=(line-along)*dir-car.style.halfLength;
   int phase=StreetDriving.phase(road,car.routeForward,game.elapsed);
   boolean stop=yield||signal&&(phase==StreetDriving.RED||phase==StreetDriving.AMBER&&
       gap>car.speed*car.speed/12f+.25f);
   if (stop&&gap>=-.36f&&gap<18)
    speed=StreetDriving.followingSpeed(speed,gap+.42f,car.speed*.45f);
  }

  for (int i=0;i<game.vehicles.size;i++) {
   StreetGame.Vehicle other=game.vehicles.get(i);
   if (other==car) continue;
   float dx=other.x-car.x,dz=other.z-car.z;
   if (Math.abs(dx)>17||Math.abs(dz)>17) continue;
   float along=dx*frontX+dz*frontZ,lateral=Math.abs(dx*frontZ-dz*frontX);
   if (along<=0||along>16||lateral>car.style.halfWidth+other.halfWidth()*.72f+.19f) continue;
   float parallel=MathUtils.cosDeg(other.heading)*frontZ+MathUtils.sinDeg(other.heading)*frontX;
   float projected=Math.abs(parallel)*other.halfLength()+
       (float)Math.sqrt(Math.max(0,1-parallel*parallel))*other.halfWidth();
   float gap=along-car.style.halfLength-projected;
   speed=StreetDriving.followingSpeed(speed,gap,car.speed);
  }
  for (int i=0;i<game.walkers.size;i++) {
   StreetGame.Walker walker=game.walkers.get(i);
   float dx=walker.x-car.x,dz=walker.z-car.z;
   if (Math.abs(dx)>10||Math.abs(dz)>10) continue;
   float along=dx*frontX+dz*frontZ;
   if (along>0&&along<10&&Math.abs(dx*frontZ-dz*frontX)<car.style.halfWidth+.25f)
    speed=StreetDriving.followingSpeed(speed,along-car.style.halfLength-.16f,car.speed);
  }
  if (game.mounted==null) {
   float dx=game.pos.x-car.x,dz=game.pos.z-car.z,along=dx*frontX+dz*frontZ;
   if (along>0&&along<11&&Math.abs(dx*frontZ-dz*frontX)<car.style.halfWidth+.30f)
    speed=StreetDriving.followingSpeed(speed,along-car.style.halfLength-.25f,car.speed);
  }
  return speed;
 }

 private boolean occupiedCrossing(StreetMap.Road crossing) {
  for (int i=0;i<game.walkers.size;i++) {
   StreetGame.Walker w=game.walkers.get(i);
   if (w.route==crossing&&project(crossing,w.x,w.z)>.67f&&project(crossing,w.x,w.z)<crossing.len-.67f)
    return true;
  }
  return false;
 }

 private float headingToLane(StreetGame.Vehicle car,StreetMap.Road lane,float dx,float dz) {
  float dir=car.routeForward?1:-1;
  float t=MathUtils.clamp(car.routeT+dir*2.7f,0,lane.len);
  float x=lane.px(t,car.routeSide)-car.x,z=lane.pz(t,car.routeSide)-car.z;
  if (x*x+z*z<.36f) {
   x=dx;
   z=dz;
  }
  return MathUtils.atan2(x,z)*MathUtils.radiansToDegrees;
 }

 private void enterNextRoad(StreetGame.Vehicle car,StreetMap.Road road) {
  float x=car.routeForward?road.u:road.x,z=car.routeForward?road.v:road.z;
  StreetMap.Road next=game.city.next(road,car.routeForward,game.rng);
  boolean forward=Vector2.dst2(x,z,next.x,next.z)<Vector2.dst2(x,z,next.u,next.v);
  if (next==road) forward=!car.routeForward;
  car.route=next;
  car.routeForward=forward;
  car.routeT=forward?0:next.len;
  car.routeSide=(forward?1:-1)*laneOffset(next);
 }

 static float laneOffset(StreetMap.Road road) {
  return Math.max(.60f,road.w*.23f);
 }

 private void nudgeStoppedCar(StreetGame.Vehicle car,StreetMap.Road road,float dt) {
  car.stuck+=dt;
  if (car.stuck<2.1f) return;
  float dir=car.routeForward?1:-1;
  float side=Arcade.approach(car.routeSide,dir*(laneOffset(road)+.48f),dt*.68f);
  float x=road.px(car.routeT,side),z=road.pz(car.routeT,side);
  if (Vector2.dst2(x,z,car.x,car.z)<.35f*.35f&&
      !game.carBlocked(car,x,z,car.heading)&&!game.vehicleBlocked(car,x,z)) {
   car.x=x;car.z=z;car.routeSide=side;
  }
  if (car.stuck>9f&&game.distance(car.x,car.z)>85*85) {
   game.spawnVehicle(car);
   car.stuck=0;
  }
 }

 boolean cross(StreetGame.Walker walker,float x,float z) {
  if (walker.crossing!=null&&walker.route==walker.crossing) {
   walker.crossing=null;
   walker.crossingCooldown=16;
   StreetMap.Road next=game.city.recoveryRoad(x,z);
   if (next!=null) {
    walker.route=next;
    walker.routeT=project(next,x,z);
    walker.routeForward=game.rng.nextBoolean();
    walker.recovering=false;
    return true;
   }
   return false;
  }
  if (!walker.crossesRoads||walker.crossingCooldown>0||walker.panic>0) return false;
  Array<StreetMap.Road> roads=game.city.collisionRoadTiles.get(StreetMap.key(StreetMap.cell(x),StreetMap.cell(z)));
  if (roads==null) return false;
  StreetMap.Road approach=null,crossing=null;
  float nearest=3f*3f;
  boolean arrival=false,crossForward=false;
  for (int i=0;i<roads.size;i++) {
   StreetMap.Road road=roads.get(i);
   for (int side=0;side<2;side++) {
    StreetMap.Road candidate=game.city.crossing(road,side==1);
    if (candidate==null) continue;
    boolean forward=Vector2.dst2(x,z,candidate.x,candidate.z)<Vector2.dst2(x,z,candidate.u,candidate.v);
    float startX=forward?candidate.x:candidate.u,startZ=forward?candidate.z:candidate.v;
    float distance=Vector2.dst2(x,z,startX,startZ);
    if (distance>=nearest||!game.city.safeLink(x,z,startX,startZ)) continue;
    nearest=distance;approach=road;crossing=candidate;arrival=side==1;crossForward=forward;
   }
  }
  if (crossing==null) return false;
  if (game.city.signal(approach,arrival)&&
      (StreetDriving.phase(approach,arrival,game.elapsed)!=StreetDriving.RED||
       StreetDriving.phase(approach,arrival,game.elapsed+4)!=StreetDriving.RED)||
      approachingCar(crossing)) {
   walker.waitTurn=.26f;
   return true;
  }
  walker.crossing=crossing;
  walker.route=crossing;
  walker.routeT=crossForward?0:crossing.len;
  walker.routeForward=crossForward;
  walker.stuck=0;
  return true;
 }

 private boolean approachingCar(StreetMap.Road crossing) {
  float x=(crossing.x+crossing.u)*.5f,z=(crossing.z+crossing.v)*.5f;
  for (int i=0;i<game.vehicles.size;i++) {
   StreetGame.Vehicle car=game.vehicles.get(i);
   float dx=x-car.x,dz=z-car.z;
   float range=car.halfLength()+.70f+Math.max(0,car.speed-.35f)*1.75f;
   if (dx*dx+dz*dz>range*range) continue;
   float frontX=MathUtils.sinDeg(car.heading),frontZ=MathUtils.cosDeg(car.heading);
   if (dx*frontX+dz*frontZ>-car.halfLength()&&
       StreetMap.pointSegmentDistance2(car.x,car.z,crossing.x,crossing.z,crossing.u,crossing.v)<range*range)
    return true;
  }
  return false;
 }

 private static float project(StreetMap.Road road,float x,float z) {
  return MathUtils.clamp((x-road.x)*road.dx+(z-road.z)*road.dz,0,road.len);
 }
}
