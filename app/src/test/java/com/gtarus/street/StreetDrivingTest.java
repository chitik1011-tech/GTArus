package com.gtarus.street;

import org.junit.Test;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotEquals;
import static org.junit.Assert.assertTrue;

public final class StreetDrivingTest {
 @Test public void wheelAngleDropsWithSpeedAndStationaryCarDoesNotTurn() {
  StreetDriving.Suspension suspension=new StreetDriving.Suspension();
  StreetCars.Style sedan=StreetCars.Style.SEDAN;

  assertEquals(0,suspension.turn(1,0,sedan,1),.01f);
  assertEquals(-32,suspension.steer,.01f);
  float heading=suspension.turn(1,24,sedan,1);
  assertEquals(-9,suspension.steer,.01f);
  assertTrue(heading<0&&heading>-19);
 }

 @Test public void serviceBrakeWinsOverThrottleAndStopsAtZero() {
  StreetDriving.Suspension suspension=new StreetDriving.Suspension();
  StreetCars.Style sedan=StreetCars.Style.SEDAN;

  float speed=19;
  for (int step=0;step<180;step++) speed=suspension.nextSpeed(speed,true,true,sedan,1f/90);
  assertEquals(0,speed,.01f);
  assertTrue(suspension.nextSpeed(0,true,false,sedan,.1f)>.5f);
 }

 @Test public void wheelSpinUsesGroundTravelAndBrakePitchSettles() {
  StreetDriving.Suspension suspension=new StreetDriving.Suspension();
  StreetCars.Style sedan=StreetCars.Style.SEDAN;

  for (int step=0;step<45;step++) suspension.animate(0,0,2,2.1f,sedan,1f/90);
  assertTrue(suspension.pitch>1);
  assertEquals(0,suspension.spin,.001f);
  suspension.animate(0,sedan.wheelRadius,2,2,sedan,1f/90);
  assertEquals(57.296f,suspension.spin,.01f);
  for (int step=0;step<120;step++) suspension.animate(0,0,0,0,sedan,1f/90);
  assertEquals(0,suspension.pitch,.03f);
 }

 @Test public void oppositePhasesDoNotGivePerpendicularCarsGreenTogether() {
  StreetMap.Road x=new StreetMap.Road(-17,5,4,5,9);
  StreetMap.Road z=new StreetMap.Road(4,5,4,-21,9);
  StreetMap.Road opposite=new StreetMap.Road(39,5,4,5,9);
  for (float time=0;time<48;time+=.25f) {
   int phase=StreetDriving.phase(x,true,time);
   assertEquals(phase,StreetDriving.phase(opposite,true,time));
   if (phase==StreetDriving.GREEN)
    assertNotEquals(StreetDriving.GREEN,StreetDriving.phase(z,false,time));
  }
 }

 @Test public void orientedFootprintsAllowParallelLaneGapAndBlockCrossCollisions() {
  assertFalse(StreetDriving.footprintsOverlap(2.6f,0,0,1.05f,2.35f,0,1.0f,2.05f));
  assertTrue(StreetDriving.footprintsOverlap(1.7f,0,0,1.05f,2.35f,90,1.0f,2.05f));
  assertTrue(StreetDriving.footprintsOverlap(0,4.2f,0,1.05f,2.35f,0,1.0f,2.05f));
  assertFalse(StreetDriving.footprintsOverlap(0,4.5f,0,1.05f,2.35f,0,1.0f,2.05f));
 }
}
