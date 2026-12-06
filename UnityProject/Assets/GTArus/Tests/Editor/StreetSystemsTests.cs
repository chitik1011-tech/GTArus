using NUnit.Framework;
using UnityEngine;
using GTArus.Game;
using GTArus.Save;
namespace GTArus.Game.Tests
{
 public sealed class StreetSystemsTests
 {
  [Test] public void ShopPurchaseChargesPriceAndAddsLegacyInventory(){StreetSaveData s=new StreetSaveData{Money=100,Snacks=2};Assert.IsTrue(StreetLifeSystem.TryPurchase(s,StreetInventoryItem.Kirieshki));Assert.AreEqual(75,s.Money);Assert.AreEqual(3,s.Snacks);Assert.IsFalse(StreetLifeSystem.TryPurchase(s,StreetInventoryItem.Vape));Assert.AreEqual(75,s.Money);}
  [Test] public void ReusableVapeDoesNotConsumeInventory(){StreetSaveData s=new StreetSaveData{Vapes=1};Assert.IsTrue(StreetLifeSystem.TryUse(s,StreetInventoryItem.Vape));Assert.AreEqual(1,s.Vapes);}
  [Test] public void LoanAndRepaymentPreserveLegacyDebtTerms(){StreetSaveData s=new StreetSaveData{Money=50};Assert.IsTrue(StreetLifeSystem.TryBorrow(s));Assert.AreEqual(1050,s.Money);Assert.AreEqual(1200,s.Debt);Assert.AreEqual(180f,s.DebtDue);Assert.IsFalse(StreetLifeSystem.TryBorrow(s));Assert.IsFalse(StreetLifeSystem.TryRepay(s));s.Money=1200;Assert.IsTrue(StreetLifeSystem.TryRepay(s));Assert.AreEqual(0,s.Money);Assert.AreEqual(0,s.Debt);Assert.AreEqual(0f,s.DebtDue);}
  [Test] public void ConsumablesAreRemoved(){StreetSaveData s=new StreetSaveData{Drinks=1,Sodas=2};Assert.IsTrue(StreetLifeSystem.TryUse(s,StreetInventoryItem.Beer));Assert.IsTrue(StreetLifeSystem.TryUse(s,StreetInventoryItem.Soda));Assert.AreEqual(0,s.Drinks);Assert.AreEqual(1,s.Sodas);}
  [Test] public void WantedStarsAreBounded(){Assert.AreEqual(2,StreetPoliceDirector.AddWantedStars(0,2));Assert.AreEqual(5,StreetPoliceDirector.AddWantedStars(4,3));Assert.AreEqual(0,StreetPoliceDirector.AddWantedStars(0,-1));}
  [Test] public void InteriorDistanceUsesFootprintEdges(){Vector2[] p={new Vector2(0,0),new Vector2(10,0),new Vector2(10,10),new Vector2(0,10)};Assert.AreEqual(1,StreetInteriorSystem.DistanceToFootprintSquared(5,-1,p),.0001f);Assert.AreEqual(0,StreetInteriorSystem.DistanceToFootprintSquared(5,5,p),.0001f);}
  [Test] public void DayNightWindowIsStable(){Assert.IsTrue(StreetDayNightCycle.IsNightHour(2));Assert.IsFalse(StreetDayNightCycle.IsNightHour(12));Assert.IsTrue(StreetDayNightCycle.IsNightHour(21));Assert.IsFalse(StreetDayNightCycle.IsNightHour(18));}
  [Test] public void ValeraQuestGoalsMatchLegacyFourStageProgression()
  {
   Assert.AreEqual(3,StreetValeraDirector.GoalForStage(0));
   Assert.AreEqual(2,StreetValeraDirector.GoalForStage(1));
   Assert.AreEqual(3,StreetValeraDirector.GoalForStage(2));
   Assert.AreEqual(20,StreetValeraDirector.GoalForStage(3));
   Assert.AreEqual(0,StreetValeraDirector.GoalForStage(4));
   Assert.AreEqual(0,StreetValeraDirector.GoalForStage(-1));
  }

 }
}