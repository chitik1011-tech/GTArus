package com.gtarus.street;

import org.junit.Test;
import static org.junit.Assert.*;

public class CityGeometryTest {
 @Test public void buildingAndWaterFootprintsIncludeActorRadius(){
  float[] square={0,0,10,0,10,10,0,10};
  assertTrue(StreetMap.circleIntersectsPolygon(square,10.4f,5f,.5f));
  assertFalse(StreetMap.circleIntersectsPolygon(square,10.6f,5f,.5f));
  assertTrue(StreetMap.circleIntersectsPolygon(square,5f,5f,0));
 }
}
