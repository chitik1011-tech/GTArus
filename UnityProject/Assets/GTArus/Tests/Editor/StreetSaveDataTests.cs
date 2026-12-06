using NUnit.Framework;
using UnityEngine;

namespace GTArus.Save.Tests
{
    public sealed class StreetSaveDataTests
    {
        [SetUp]
        public void SetUp() => PlayerPrefs.DeleteAll();

        [TearDown]
        public void TearDown() => PlayerPrefs.DeleteAll();

        [Test]
        public void NewInstallUsesOriginalGameDefaults()
        {
            var data = new StreetSaveData();
            Assert.AreEqual(500, data.Money);
            Assert.AreEqual(12, data.Cigarettes);
            Assert.IsTrue(data.HighQuality);
            Assert.IsTrue(data.Minimap);
        }

        [Test]
        public void UnitySaveRoundTripsProgressAndInventory()
        {
            var expected = new StreetSaveData
            {
                Money = 4380, Cigarettes = 7, Mission = 2, Tricks = 19,
                Deliveries = 6, Score = 123.5f, Night = true, HighQuality = false,
                MotionBlur = true, ValeraStage = 3, ValeraProgress = 8,
                ValeraActive = true, BoostUnlocked = true, Minimap = false,
                Debt = 1200, DebtDue = 73.5f, Drinks = 2, Vapes = 4,
                Rolls = 1, Tokens = 3, Snacks = 9, Sodas = 5,
                StarterVapeInitialized = true, CourierCompleted = 12
            };

            expected.Save();
            StreetSaveData actual = StreetSaveData.Load();

            Assert.AreEqual(expected.Money, actual.Money);
            Assert.AreEqual(expected.Cigarettes, actual.Cigarettes);
            Assert.AreEqual(expected.Mission, actual.Mission);
            Assert.AreEqual(expected.Tricks, actual.Tricks);
            Assert.AreEqual(expected.Deliveries, actual.Deliveries);
            Assert.AreEqual(expected.Score, actual.Score);
            Assert.AreEqual(expected.Night, actual.Night);
            Assert.AreEqual(expected.HighQuality, actual.HighQuality);
            Assert.AreEqual(expected.MotionBlur, actual.MotionBlur);
            Assert.AreEqual(expected.ValeraStage, actual.ValeraStage);
            Assert.AreEqual(expected.ValeraProgress, actual.ValeraProgress);
            Assert.AreEqual(expected.ValeraActive, actual.ValeraActive);
            Assert.AreEqual(expected.BoostUnlocked, actual.BoostUnlocked);
            Assert.AreEqual(expected.Minimap, actual.Minimap);
            Assert.AreEqual(expected.Debt, actual.Debt);
            Assert.AreEqual(expected.DebtDue, actual.DebtDue);
            Assert.AreEqual(expected.Drinks, actual.Drinks);
            Assert.AreEqual(expected.Vapes, actual.Vapes);
            Assert.AreEqual(expected.Rolls, actual.Rolls);
            Assert.AreEqual(expected.Tokens, actual.Tokens);
            Assert.AreEqual(expected.Snacks, actual.Snacks);
            Assert.AreEqual(expected.Sodas, actual.Sodas);
            Assert.IsTrue(actual.StarterVapeInitialized);
            Assert.AreEqual(expected.CourierCompleted, actual.CourierCompleted);
        }
    }
}
