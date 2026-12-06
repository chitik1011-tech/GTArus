using UnityEngine;
using GTArus.Save;
namespace GTArus.Game
{
 public enum StreetInventoryItem { Cigarettes, Beer, Vape, Roll, Token, Kirieshki, Soda }
 public sealed class StreetLifeSystem : MonoBehaviour
 {
  static readonly string[] Names={"Cigarettes x10","Beer","Vape prop","Rolled prop","Fictional token","Kirieshki","Soda"};
  static readonly int[] Prices={50,40,120,60,100,25,35};
  StreetPlayerController player; StreetPoliceDirector police; StreetSaveData data; int page; bool overdueNotified;
  public StreetSaveData Data=>data;
  public void Initialize(StreetPlayerController p,StreetPoliceDirector wanted){player=p;police=wanted;data=p!=null&&p.Progress!=null?p.Progress:StreetSaveData.Load();overdueNotified=data.DebtDue<0f;if(!data.StarterVapeInitialized){data.Vapes=Mathf.Max(1,data.Vapes);data.StarterVapeInitialized=true;Save();}}
  public static int PriceOf(StreetInventoryItem item){int i=(int)item;return i>=0&&i<Prices.Length?Prices[i]:int.MaxValue;}
  public static int CountOf(StreetSaveData s,StreetInventoryItem item){if(s==null)return 0;switch(item){case StreetInventoryItem.Cigarettes:return s.Cigarettes;case StreetInventoryItem.Beer:return s.Drinks;case StreetInventoryItem.Vape:return s.Vapes;case StreetInventoryItem.Roll:return s.Rolls;case StreetInventoryItem.Token:return s.Tokens;case StreetInventoryItem.Kirieshki:return s.Snacks;case StreetInventoryItem.Soda:return s.Sodas;default:return 0;}}
  static void SetCount(StreetSaveData s,StreetInventoryItem item,int value){value=Mathf.Max(0,value);switch(item){case StreetInventoryItem.Cigarettes:s.Cigarettes=value;break;case StreetInventoryItem.Beer:s.Drinks=value;break;case StreetInventoryItem.Vape:s.Vapes=value;break;case StreetInventoryItem.Roll:s.Rolls=value;break;case StreetInventoryItem.Token:s.Tokens=value;break;case StreetInventoryItem.Kirieshki:s.Snacks=value;break;case StreetInventoryItem.Soda:s.Sodas=value;break;}}
  public static bool TryPurchase(StreetSaveData s,StreetInventoryItem item){if(s==null)return false;int price=PriceOf(item);if(price==int.MaxValue||s.Money<price)return false;s.Money-=price;SetCount(s,item,CountOf(s,item)+(item==StreetInventoryItem.Cigarettes?10:1));return true;}
  public static bool TryUse(StreetSaveData s,StreetInventoryItem item){if(s==null||CountOf(s,item)<=0)return false;if(item!=StreetInventoryItem.Vape&&item!=StreetInventoryItem.Roll)SetCount(s,item,CountOf(s,item)-1);return true;}
  public static bool TryBorrow(StreetSaveData s){if(s==null||s.Debt>0)return false;s.Debt=1200;s.DebtDue=180;s.Money+=1000;return true;}
  public static bool TryRepay(StreetSaveData s){if(s==null||s.Debt<=0||s.Money<s.Debt)return false;s.Money-=s.Debt;s.Debt=0;s.DebtDue=0;return true;}
  public bool Borrow(){if(!TryBorrow(data))return false;overdueNotified=false;player?.ShowMessage("Loan received: 1000 / repay 1200");Save();return true;}
  public bool Repay(){if(!TryRepay(data))return false;overdueNotified=false;player?.ShowMessage("Debt repaid");Save();return true;}
  public bool Buy(StreetInventoryItem item){if(!TryPurchase(data,item)){player?.ShowMessage("Not enough money");return false;}player?.ShowMessage("Added to inventory: "+Names[(int)item]);Save();return true;}
  public bool Use(StreetInventoryItem item){if(!TryUse(data,item)){player?.ShowMessage("Item unavailable");return false;}string msg=item==StreetInventoryItem.Kirieshki?"Eating Kirieshki":item==StreetInventoryItem.Soda?"Drinking soda":item==StreetInventoryItem.Beer?"Beer used":item==StreetInventoryItem.Token?"Fictional effect activated":item==StreetInventoryItem.Cigarettes?"Cigarette selected":item==StreetInventoryItem.Vape?"Vape prop selected":"Rolled prop selected";player?.ShowMessage(msg);Save();return true;}
  void Update(){if(data==null||data.Debt<=0||overdueNotified)return;if(data.DebtDue>0){data.DebtDue=Mathf.Max(0,data.DebtDue-Time.deltaTime);if(data.DebtDue>0)return;}overdueNotified=true;data.DebtDue=-1;player?.ShowMessage("Phone: collector is calling. Repay your debt.");Save();}
  void Save(){data?.Save();player?.SaveProgress();}
  void OnGUI(){if(data==null)return;GUILayout.BeginArea(new Rect(Screen.width-270,12,258,330),GUI.skin.box);GUILayout.BeginHorizontal();if(GUILayout.Button("PHONE"))page=1;if(GUILayout.Button("SHOP"))page=2;if(GUILayout.Button("BAG"))page=3;GUILayout.EndHorizontal();GUILayout.Label("Cash: "+data.Money);
   if(page==1){GUILayout.Label("Debt: "+data.Debt+" | due: "+Mathf.Max(0,(int)data.DebtDue)+"s");if(GUILayout.Button(data.Debt==0?"Borrow 1000":"Repay "+data.Debt)){if(data.Debt==0&&!Borrow())player?.ShowMessage("Loan unavailable");else if(data.Debt>0&&!Repay())player?.ShowMessage("Not enough money to repay");}}
   else if(page==2){for(int i=0;i<Names.Length;i++){StreetInventoryItem item=(StreetInventoryItem)i;GUILayout.BeginHorizontal();GUILayout.Label(Names[i]+"  "+Prices[i],GUILayout.Width(158));if(GUILayout.Button("BUY",GUILayout.Width(64)))Buy(item);GUILayout.EndHorizontal();}if(GUILayout.Button("STEAL +120 (wanted)")){data.Money+=120;police?.RegisterCrime(2);player?.ShowMessage("Shop robbed: +120");Save();}}
   else if(page==3){for(int i=0;i<Names.Length;i++){StreetInventoryItem item=(StreetInventoryItem)i;GUILayout.BeginHorizontal();GUILayout.Label(Names[i]+": "+CountOf(data,item),GUILayout.Width(158));if(GUILayout.Button("USE",GUILayout.Width(64)))Use(item);GUILayout.EndHorizontal();}}
   if(GUILayout.Button("CLOSE"))page=0;GUILayout.EndArea();}
 }
}