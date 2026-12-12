package com.gtarus.street;

import com.badlogic.gdx.math.MathUtils;

/** Speed-dependent steering, suspension response, and the shared intersection phases. */
final class StreetDriving {
 static final int RED=0, AMBER=1, GREEN=2;

 static final class Suspension {
  float steer, pitch, roll, heave, spin;
  private float pitchVelocity, rollVelocity, heaveVelocity;

  void reset() {
   steer=pitch=roll=heave=spin=0;
   pitchVelocity=rollVelocity=heaveVelocity=0;
  }

  float nextSpeed(float speed, boolean throttle, boolean brake, StreetCars.Style style, float dt) {
   if (brake) return Arcade.approach(speed,0,style.braking*dt);
   if (!throttle) return Arcade.approach(speed,0,(.72f+speed*.048f)*dt);
   float power=MathUtils.lerp(1f,.30f,MathUtils.clamp(speed/style.maxSpeed,0,1));
   return Arcade.approach(speed,style.maxSpeed,power*style.acceleration*dt);
  }

  float turn(float steeringInput, float speed, StreetCars.Style style, float dt) {
   float limit=MathUtils.lerp(32f,9f,MathUtils.clamp(speed/16f,0,1));
   steer=Arcade.approach(steer,-steeringInput*limit,dt*100);
   float rate=speed* MathUtils.sinDeg(steer)/(style.wheelbase*MathUtils.cosDeg(steer));
   float maxRate=7.6f/Math.max(1f,speed);
   return MathUtils.clamp(rate,-maxRate,maxRate)*MathUtils.radiansToDegrees*dt;
  }

  void follow(float headingChange, float distance, float speed, float previousSpeed,
              StreetCars.Style style, float dt) {
   float turnRate=headingChange*MathUtils.degreesToRadians/Math.max(.001f,dt);
   float angle=MathUtils.atan2(turnRate*style.wheelbase,Math.max(1,speed))*MathUtils.radiansToDegrees;
   steer=Arcade.approach(steer,MathUtils.clamp(angle,-30,30),dt*85);
   animate(headingChange,distance,speed,previousSpeed,style,dt);
  }

  void animate(float headingChange, float distance, float speed, float previousSpeed,
               StreetCars.Style style, float dt) {
   float acceleration=MathUtils.clamp((speed-previousSpeed)/Math.max(.001f,dt),-12,9);
   float lateral=speed*headingChange*MathUtils.degreesToRadians/Math.max(.001f,dt);
   float pitchTarget=MathUtils.clamp(acceleration*-.39f,-3.0f,4.2f)*style.compliance;
   float rollTarget=MathUtils.clamp(lateral*.51f,-5.5f,5.5f)*style.compliance;
   float heaveTarget=-Math.min(.035f,Math.abs(acceleration)*.0028f+Math.abs(lateral)*.0018f);
   pitchVelocity+=((pitchTarget-pitch)*61-pitchVelocity*12)*dt;
   rollVelocity+=((rollTarget-roll)*47-rollVelocity*11)*dt;
   heaveVelocity+=((heaveTarget-heave)*90-heaveVelocity*15)*dt;
   pitch+=pitchVelocity*dt;
   roll+=rollVelocity*dt;
   heave+=heaveVelocity*dt;
   spin=(spin+distance/style.wheelRadius*MathUtils.radiansToDegrees)%360f;
  }
 }

 static int phase(StreetMap.Road road, boolean forward, float time) {
  float x=forward?road.u:road.x, z=forward?road.v:road.z;
  int phaseOffset=Math.floorMod(Math.round(x)*13+Math.round(z)*19,24);
  float axisOffset=Math.abs(road.dx)>Math.abs(road.dz)?0:12;
  float seconds=(time+phaseOffset+axisOffset)%24;
  if (seconds<9) return GREEN;
  return seconds<11?AMBER:RED;
 }

 static float followingSpeed(float wanted, float gap, float currentSpeed) {
  float reactionSpace=.75f+currentSpeed*.52f;
  float safeSpeed=(float)Math.sqrt(Math.max(0,2*4.3f*(gap-reactionSpace)));
  return Math.min(wanted,safeSpeed);
 }

 static float headingChange(float previous, float next) {
  return ((next-previous+180)%360+360)%360-180;
 }

 static boolean footprintsOverlap(float x,float z,float heading,float halfWidth,float halfLength,
                                  float otherHeading,float otherWidth,float otherLength) {
  float sin=MathUtils.sinDeg(heading),cos=MathUtils.cosDeg(heading);
  float otherSin=MathUtils.sinDeg(otherHeading),otherCos=MathUtils.cosDeg(otherHeading);
  float parallel=Math.abs(cos*otherCos+sin*otherSin),perpendicular=Math.abs(sin*otherCos-cos*otherSin);
  return Math.abs(x*sin+z*cos)<halfLength+parallel*otherLength+perpendicular*otherWidth&&
      Math.abs(x*cos-z*sin)<halfWidth+perpendicular*otherLength+parallel*otherWidth&&
      Math.abs(x*otherSin+z*otherCos)<otherLength+parallel*halfLength+perpendicular*halfWidth&&
      Math.abs(x*otherCos-z*otherSin)<otherWidth+perpendicular*halfLength+parallel*halfWidth;
 }

 private StreetDriving() {}
}
