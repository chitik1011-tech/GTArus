using UnityEngine;
using UnityEngine.Rendering;
using GTArus.Save;
namespace GTArus.Game
{
 public sealed class StreetDayNightCycle:MonoBehaviour
 {
  [SerializeField,Min(120f)] float fullDaySeconds=600f;Light sun;StreetSaveData progress;float hour,updateTimer;public float Hour=>hour;
  public void Initialize(StreetSaveData save){progress=save;hour=save!=null&&save.Night?22:12;sun=RenderSettings.sun!=null?RenderSettings.sun:FindFirstObjectByType<Light>();if(sun==null){GameObject go=new GameObject("GTArus_Directional_Sun");sun=go.AddComponent<Light>();sun.type=LightType.Directional;}RenderSettings.sun=sun;RenderSettings.ambientMode=AmbientMode.Flat;ApplyLighting();}
  public static bool IsNightHour(float h)=>h<6||h>=19;
  public void SetTimeOfDay(float value){hour=Mathf.Repeat(value,24);ApplyLighting();PersistNightState();}
  void Update(){if(sun==null)return;hour=Mathf.Repeat(hour+Time.deltaTime*24/Mathf.Max(120,fullDaySeconds),24);updateTimer+=Time.deltaTime;if(updateTimer>=.25f){updateTimer=0;ApplyLighting();PersistNightState();}}
  void PersistNightState(){if(progress==null)return;bool night=IsNightHour(hour);if(progress.Night==night)return;progress.Night=night;progress.Save();}
  void ApplyLighting(){if(sun==null)return;float solar=Mathf.Sin((hour-6)*Mathf.PI/12),day=Mathf.SmoothStep(-.16f,.22f,solar),warm=Mathf.Clamp01(1-Mathf.Abs(hour-18)/2.5f);float elevation=Mathf.Asin(Mathf.Clamp(solar,-1f,1f))*Mathf.Rad2Deg;sun.transform.rotation=Quaternion.Euler(elevation,34f,0f);sun.intensity=Mathf.Lerp(.025f,1.2f,day);sun.color=Color.Lerp(new Color(.48f,.58f,.82f),Color.Lerp(Color.white,new Color(1,.66f,.42f),warm),day);sun.shadows=day>.12f?LightShadows.Soft:LightShadows.None;RenderSettings.ambientLight=Color.Lerp(new Color(.055f,.07f,.12f),new Color(.52f,.55f,.59f),day);RenderSettings.fogColor=Color.Lerp(new Color(.025f,.04f,.09f),Color.Lerp(new Color(.62f,.68f,.72f),new Color(.92f,.48f,.29f),warm),day);}
  void OnGUI(){if(progress==null)return;Rect r=new Rect(14,Screen.height-84,150,52);if(GUI.Button(r,"TIME  "+Mathf.FloorToInt(hour).ToString("00")+":00"))SetTimeOfDay(IsNightHour(hour)?12:22);}
 }
}