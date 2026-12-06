using NUnit.Framework;
using UnityEngine;
using GTArus.Map;

namespace GTArus.Game.Tests
{
    public sealed class StreetGameplayTests
    {
        [Test]
        public void PlayerMovementRetainsOriginalStreetGameTuning()
        {
            Assert.AreEqual(1.25f, StreetPlayerController.OriginalWalkSpeed, .0001f);
            Assert.AreEqual(4.3f, StreetPlayerController.OriginalJumpVelocity, .0001f);
        }

        [Test]
        public void VehicleUsesOriginalScooterAndCarTopSpeeds()
        {
            GameObject scooter = new GameObject("scooter-test");
            try
            {
                scooter.AddComponent<Rigidbody>();
                StreetVehicleController controller = scooter.AddComponent<StreetVehicleController>();
                controller.Initialize(true, false, 9.5f);
                Assert.IsTrue(controller.IsScooter);
                Assert.AreEqual(9.5f, controller.MaximumSpeed, .0001f);
                Assert.IsNotNull(scooter.GetComponent<Collider>());
                Assert.AreEqual(85f, scooter.GetComponent<Rigidbody>().mass, .001f);
            }
            finally { Object.DestroyImmediate(scooter); }

            GameObject car = new GameObject("car-test");
            try
            {
                car.AddComponent<Rigidbody>();
                StreetVehicleController controller = car.AddComponent<StreetVehicleController>();
                controller.Initialize(false, false, 18f);
                Assert.IsFalse(controller.IsScooter);
                Assert.AreEqual(18f, controller.MaximumSpeed, .0001f);
                Assert.AreEqual(1250f, car.GetComponent<Rigidbody>().mass, .001f);
            }
            finally { Object.DestroyImmediate(car); }
        }

        [Test]
        public void BicycleAndPitbikeUseSeparateMassAndDriveProfiles()
        {
            GameObject bicycle = new GameObject("bicycle-test");
            try
            {
                bicycle.AddComponent<Rigidbody>();
                StreetVehicleController controller = bicycle.AddComponent<StreetVehicleController>();
                controller.Initialize(StreetVehicleKind.Bicycle, false, 6.5f);
                Assert.AreEqual(StreetVehicleKind.Bicycle, controller.Kind);
                Assert.AreEqual(18f, bicycle.GetComponent<Rigidbody>().mass, .001f);
                Assert.AreEqual(6.5f, controller.MaximumSpeed, .0001f);
            }
            finally { Object.DestroyImmediate(bicycle); }

            GameObject pitbike = new GameObject("pitbike-test");
            try
            {
                pitbike.AddComponent<Rigidbody>();
                StreetVehicleController controller = pitbike.AddComponent<StreetVehicleController>();
                controller.Initialize(StreetVehicleKind.Pitbike, false, 12.5f);
                Assert.IsTrue(controller.IsMotorcycle);
                Assert.AreEqual(110f, pitbike.GetComponent<Rigidbody>().mass, .001f);
                Assert.AreEqual(12.5f, controller.MaximumSpeed, .0001f);
            }
            finally { Object.DestroyImmediate(pitbike); }
        }

        [Test]
        public void ArzamasRoadGraphFindsConnectedSegmentsForTrafficAndMinimap()
        {
            const string json = @"{
              ""city"":""Arzamas"",
              ""roads"":[[0,0,10,0,5,1],[10,0,20,0,5,1]],
              ""buildings"":[],
              ""green"":[],
              ""water"":[]
            }";
            StreetMapData map = StreetMapData.Parse(json);
            Assert.AreEqual(2, map.DriveRoads.Count);
            Assert.AreEqual(2, new System.Collections.Generic.List<StreetMapData.Road>(
                map.NearbyDriveRoads(5f, 0f, 12f)).Count);
            bool nextForward;
            StreetMapData.Road next = map.FindConnectedRoad(map.DriveRoads[0], true, true, out nextForward);
            Assert.AreSame(map.DriveRoads[1], next);
            Assert.IsTrue(nextForward);
            Assert.Greater(map.WalkRoads.Count, 0);
        }

        [Test]
        public void OriginalNamedSkeletonCanRagdollAndRestore()
        {
            GameObject root = new GameObject("human-ragdoll-test");
            try
            {
                Transform pelvis = Bone(root.transform, "pelvis", Vector3.zero);
                Transform spine1 = Bone(pelvis, "spine_01", new Vector3(0f,.16f,0f));
                Transform spine2 = Bone(spine1, "spine_02", new Vector3(0f,.16f,0f));
                Transform spine3 = Bone(spine2, "spine_03", new Vector3(0f,.16f,0f));
                Transform neck = Bone(spine3, "neck_01", new Vector3(0f,.12f,0f));
                Bone(neck, "head", new Vector3(0f,.14f,0f));
                Transform clavicleL = Bone(spine3, "clavicle_l", new Vector3(.10f,.06f,0f));
                Transform upperL = Bone(clavicleL, "upperarm_l", new Vector3(.14f,0f,0f));
                Transform lowerL = Bone(upperL, "lowerarm_l", new Vector3(.20f,0f,0f));
                Bone(lowerL, "hand_l", new Vector3(.18f,0f,0f));
                Transform clavicleR = Bone(spine3, "clavicle_r", new Vector3(-.10f,.06f,0f));
                Transform upperR = Bone(clavicleR, "upperarm_r", new Vector3(-.14f,0f,0f));
                Transform lowerR = Bone(upperR, "lowerarm_r", new Vector3(-.20f,0f,0f));
                Bone(lowerR, "hand_r", new Vector3(-.18f,0f,0f));
                Transform thighL = Bone(pelvis, "thigh_l", new Vector3(.10f,-.08f,0f));
                Transform calfL = Bone(thighL, "calf_l", new Vector3(0f,-.30f,0f));
                Bone(calfL, "foot_l", new Vector3(0f,-.28f,.06f));
                Transform thighR = Bone(pelvis, "thigh_r", new Vector3(-.10f,-.08f,0f));
                Transform calfR = Bone(thighR, "calf_r", new Vector3(0f,-.30f,0f));
                Bone(calfR, "foot_r", new Vector3(0f,-.28f,.06f));

                StreetActor actor = root.AddComponent<StreetActor>();
                Vector3 pelvisBefore = pelvis.localPosition;
                Assert.IsTrue(StreetRagdoll.TryCreate(actor, null, new Vector3(2f,3f,1f),
                    .7f, out StreetRagdoll ragdoll));
                ragdoll.Step(1f / 60f);
                ragdoll.Restore();
                Assert.AreEqual(pelvisBefore, pelvis.localPosition);
            }
            finally { Object.DestroyImmediate(root); }
        }

        static Transform Bone(Transform parent, string name, Vector3 localPosition)
        {
            var bone = new GameObject(name).transform;
            bone.SetParent(parent, false);
            bone.localPosition = localPosition;
            return bone;
        }

        [Test]
        public void TrafficVehicleSwitchesToKinematicRouteSimulation()
        {
            GameObject car = new GameObject("traffic-test");
            try
            {
                car.AddComponent<Rigidbody>();
                StreetVehicleController controller = car.AddComponent<StreetVehicleController>();
                controller.Initialize(false, true, 5.2f);
                controller.SetTrafficKinematic(true);
                Assert.IsTrue(controller.IsTraffic);
                Assert.IsTrue(car.GetComponent<Rigidbody>().isKinematic);
            }
            finally { Object.DestroyImmediate(car); }
        }

        [Test]
        public void MissionDirectorRequiresCorrectObjectiveConditions()
        {
            Vector3 target = new Vector3(24f, 0f, 24f);
            Assert.IsTrue(StreetMissionDirector.IsObjectiveComplete(0, target, target, false, 0));
            Assert.IsFalse(StreetMissionDirector.IsObjectiveComplete(0,
                target + Vector3.forward * 10.1f, target, false, 0));

            Assert.IsFalse(StreetMissionDirector.IsObjectiveComplete(1, target, target, false, 2));
            Assert.IsTrue(StreetMissionDirector.IsObjectiveComplete(1, target, target, false, 3));

            Assert.IsFalse(StreetMissionDirector.IsObjectiveComplete(2, target, target, false, 3));
            Assert.IsTrue(StreetMissionDirector.IsObjectiveComplete(2, target, target, true, 0));
            Assert.IsFalse(StreetMissionDirector.IsObjectiveComplete(2,
                target + Vector3.forward * 12.1f, target, true, 0));

            Assert.IsTrue(StreetMissionDirector.IsObjectiveComplete(3, target, target, false, 0));
            Assert.IsFalse(StreetMissionDirector.IsObjectiveComplete(4, target, target, true, 99));
        }
    }
}
