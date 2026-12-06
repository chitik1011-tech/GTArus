package com.gtarus.street;
final class Arcade {
 static float approach(float a,float b,float delta) { return a<b?Math.min(a+delta,b):Math.max(a-delta,b); }
 static boolean intersects(float x,float z,float r,float bx,float bz,float w,float d) {
  float dx=Math.max(Math.abs(x-bx)-w/2,0), dz=Math.max(Math.abs(z-bz)-d/2,0);
  return dx*dx+dz*dz<r*r;
 }
 static float clamp(float a,float lo,float hi){return Math.max(lo,Math.min(hi,a));}
 static float trickAngle(float phase){ return (float)Math.sin(Math.PI*clamp(phase,0,1))*38; }
}
