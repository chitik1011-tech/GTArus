using UnityEngine;
using UnityEngine.InputSystem;
using GTArus.Assets;
using GTArus.Map;
namespace GTArus.Game
{
 public sealed class StreetInteriorSystem:MonoBehaviour
 {
  const float InteriorHeight=120;StreetPlayerController player;StreetMapWorld mapWorld;StreetMapData map;StreetAssetCatalog assets;GameObject room;Vector3 outsidePosition;float outsideYaw,outsidePitch;bool inside;
  public bool IsInside=>inside;
  public void Initialize(StreetPlayerController p,StreetMapWorld world,StreetMapData city,StreetAssetCatalog catalog){player=p;mapWorld=world;map=city;assets=catalog;}
  public static float DistanceToFootprintSquared(float x,float z,Vector2[] polygon){if(polygon==null||polygon.Length<3)return float.PositiveInfinity;float best=float.PositiveInfinity;for(int i=0,j=polygon.Length-1;i<polygon.Length;j=i++){Vector2 a=polygon[j],b=polygon[i],e=b-a;float den=e.sqrMagnitude;float t=den>1e-8f?Mathf.Clamp01(Vector2.Dot(new Vector2(x,z)-a,e)/den):0;Vector2 q=a+e*t;best=Mathf.Min(best,(new Vector2(x,z)-q).sqrMagnitude);}return best;}
  void Update(){if(player!=null&&Keyboard.current!=null&&Keyboard.current.hKey.wasPressedThisFrame)Toggle();}
  public void Toggle(){if(inside){Exit();return;}if(player==null||map==null||player.MountedVehicle!=null||player.IsFallen){player?.ShowMessage("Enter a house on foot");return;}StreetMapData.Building nearest=null;float best=2.2f*2.2f;Vector3 pos=player.transform.position;foreach(StreetMapData.Building b in map.Buildings){float d=DistanceToFootprintSquared(pos.x,pos.z,b.Footprint);if(d<best){best=d;nearest=b;}}if(nearest==null){player.ShowMessage("Stand close to a building entrance");return;}outsidePosition=pos;outsideYaw=player.Yaw;outsidePitch=player.Pitch;Vector3 origin=new Vector3(pos.x,InteriorHeight,pos.z);BuildRoom(origin);inside=true;player.SetInteriorMode(true);player.transform.position=origin+new Vector3(0,.05f,-1.65f);player.Yaw=0;player.Pitch=0;player.ShowMessage("Home / press H to exit");if(mapWorld!=null)mapWorld.SetFocusTarget(player.transform);}
  void BuildRoom(Vector3 origin){room=new GameObject("GTArus_Reusable_Interior");room.transform.position=origin;Material wall=Mat("Interior_Wall",new Color(.78f,.73f,.64f)),floor=Mat("Interior_Floor",new Color(.36f,.29f,.22f)),trim=Mat("Interior_Trim",new Color(.23f,.19f,.16f));Cube("Floor",new Vector3(0,-.1f,0),new Vector3(8,.2f,7),floor);Cube("BackWall",new Vector3(0,1.4f,3.5f),new Vector3(8,2.8f,.16f),wall);Cube("LeftWall",new Vector3(-4,1.4f,0),new Vector3(.16f,2.8f,7),wall);Cube("RightWall",new Vector3(4,1.4f,0),new Vector3(.16f,2.8f,7),wall);Cube("FrontLeft",new Vector3(-2.45f,1.4f,-3.5f),new Vector3(3.1f,2.8f,.16f),wall);Cube("FrontRight",new Vector3(2.45f,1.4f,-3.5f),new Vector3(3.1f,2.8f,.16f),wall);Cube("DoorLintel",new Vector3(0,2.55f,-3.5f),new Vector3(1.8f,.5f,.16f),trim);Cube("Ceiling",new Vector3(0,2.85f,0),new Vector3(8,.12f,7),wall);Cube("Window",new Vector3(-2.1f,1.75f,3.39f),new Vector3(1.65f,.92f,.035f),trim);if(assets?.sofa!=null)Instantiate(assets.sofa,origin+new Vector3(-2.2f,0,1.8f),Quaternion.Euler(0,90,0),room.transform).name="Interior_Sofa";if(assets?.table!=null)Instantiate(assets.table,origin+new Vector3(-.8f,0,1.1f),Quaternion.identity,room.transform).name="Interior_Table";}
  void Cube(string n,Vector3 p,Vector3 s,Material m){GameObject o=GameObject.CreatePrimitive(PrimitiveType.Cube);o.name=n;o.transform.SetParent(room.transform,false);o.transform.localPosition=p;o.transform.localScale=s;o.GetComponent<Renderer>().sharedMaterial=m;}
  static Material Mat(string n,Color c){Shader s=Shader.Find("Universal Render Pipeline/Lit");if(s==null)s=Shader.Find("Standard");return new Material(s){name=n,color=c};}
  void Exit(){if(!inside)return;inside=false;player.SetInteriorMode(false);player.transform.position=outsidePosition;player.Yaw=outsideYaw;player.Pitch=outsidePitch;player.ShowMessage("Outside");if(room!=null)Destroy(room);room=null;}
  void OnGUI(){if(player==null)return;Rect r=new Rect(Screen.width-150,Screen.height-100,132,64);if(GUI.Button(r,inside?"EXIT HOME":"ENTER HOME"))Toggle();}
  void OnDestroy(){if(room!=null)Destroy(room);}
 }
}