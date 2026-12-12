package com.gtarus.street;

import com.badlogic.gdx.math.EarClippingTriangulator;
import java.util.IdentityHashMap;

/** CPU-only work. The render thread owns every model, mesh and texture. */
final class StreetChunks {
 static final int GRID = 6;
 static final byte OPEN = 0, CONCRETE = 1, WATER = 2;

 static final class Plan {
  final int x, z;
  final boolean detailed;
  final byte[] ground = new byte[GRID * GRID];
  final IdentityHashMap<StreetMap.Building, short[]> roofs = new IdentityHashMap<>();

  Plan(StreetMap map, int x, int z, boolean detailed) {
   this.x = x;
   this.z = z;
   this.detailed = detailed;
   float originX = x * StreetMap.STEP, originZ = z * StreetMap.STEP;
   for (int a = 0; a < GRID; a++) {
    for (int b = 0; b < GRID; b++) {
     float sx = originX + 4 + a * 8, sz = originZ + 4 + b * 8;
     if (map.inWater(sx, sz)) ground[a * GRID + b] = WATER;
     else if (!map.inGreen(sx, sz) && !map.blocked(sx, sz, 1)
         && map.onCarriageway(sx, sz, 3.8f)) ground[a * GRID + b] = CONCRETE;
    }
   }
   var buildings = map.buildingTiles.get(StreetMap.key(x, z));
   if (buildings == null) return;
   EarClippingTriangulator triangulator = new EarClippingTriangulator();
   for (StreetMap.Building building : buildings) {
    roofs.put(building, triangulator.computeTriangles(building.p).toArray());
   }
  }
 }

 private StreetChunks() {}
}
