using NUnit.Framework;
using UnityEngine;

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
    }
}
