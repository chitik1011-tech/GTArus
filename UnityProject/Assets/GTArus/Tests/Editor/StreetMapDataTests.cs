using NUnit.Framework;
using UnityEngine;

namespace GTArus.Map.Tests
{
    public sealed class StreetMapDataTests
    {
        const string Fixture = @"{
          ""city"":""Arzamas"",
          ""roads"":[[0,0,40,0,8,1,""residential"",""asphalt"",0],[0,8,40,8,2,0,""footway"",""paving"",0]],
          ""buildings"":[
            {""h"":8,""k"":""house"",""roof"":""gabled"",""material"":""brick"",""p"":[[10,12],[16,12],[16,18],[10,18]]},
            {""h"":6,""k"":""shop"",""p"":[[5,1],[8,1],[8,4],[5,4]]},
            {""h"":9,""k"":""house"",""p"":[[15,15],[20,15],[20,20],[15,20]]}
          ],
          ""green"":[{""k"":""park"",""p"":[[-5,-5],[5,-5],[5,5],[-5,5]]}],
          ""water"":[{""k"":""river"",""p"":[[50,0],[60,0],[60,10],[50,10]]}]
        }";

        [Test]
        public void ParseRetainsCityGeometryAndAttributes()
        {
            StreetMapData map = StreetMapData.Parse(Fixture);
            Assert.AreEqual("Arzamas", map.CityName);
            Assert.AreEqual(2, map.Roads.Count);
            Assert.AreEqual(1, map.DriveRoads.Count);
            Assert.AreEqual(1, map.Buildings.Count, "Road-overlapping and overlapping footprints must be rejected.");
            Assert.AreEqual("brick", map.Buildings[0].Material);
            Assert.Greater(map.WalkRoads.Count, 0, "Safe generated sidewalks should remain available.");
            Assert.AreEqual("gabled", map.Buildings[0].Roof);
            Assert.AreEqual(1, map.GreenAreas.Count);
            Assert.AreEqual(1, map.WaterAreas.Count);
        }

        [Test]
        public void SpatialQueriesDistinguishRoadBuildingAndWater()
        {
            StreetMapData map = StreetMapData.Parse(Fixture);
            Assert.IsTrue(map.IsOnDriveway(20f, 0f));
            Assert.IsTrue(map.IsBlocked(13f, 15f, .25f));
            Assert.IsFalse(map.IsBlocked(30f, 5f, .25f));
            Assert.IsTrue(map.IsInGreenArea(0f, 0f));
            Assert.IsTrue(map.IsInWater(55f, 5f));
            Assert.IsFalse(map.IsInWater(0f, 0f));
            Assert.IsTrue(map.IsWalkable(20f, 4.43f));
        }

        [Test]
        public void SpawnIsSelectedOnDriveableRoad()
        {
            StreetMapData map = StreetMapData.Parse(Fixture);
            Assert.IsNotNull(map.SpawnRoad);
            Assert.IsTrue(map.SpawnRoad.Drive);
        }

        [Test]
        public void RejectsMalformedCityData()
        {
            Assert.Throws<System.FormatException>(() => StreetMapData.Parse(@"{""city"":""Arzamas""}"));
        }
    }
}
