using System.Collections.Generic;
using UnityEngine;
using GTArus.Assets;
using GTArus.Map;
using GTArus.Save;

namespace GTArus.Game
{
    /// <summary>Ports Valera's four-stage quest, its legacy save keys and reward flow.</summary>
    public sealed class StreetValeraDirector : MonoBehaviour
    {
        const float TalkRadius = 6f;
        const int Reward = 250;
        static readonly string[] Tasks =
        {
            "Knock down 3 pedestrians",
            "Bring 2 scooters to Valera",
            "Win 3 fist encounters",
            "Collect 20 fictional tokens",
            "Booster unlocked"
        };

        StreetPlayerController player;
        StreetMapData map;
        StreetSaveData save;
        StreetAssetCatalog assets;
        StreetActor valeraActor;
        GameObject marker;
        readonly List<GameObject> tokens = new List<GameObject>();
        readonly List<StreetVehicleController> deliveryScooters = new List<StreetVehicleController>();
        readonly Dictionary<StreetActor, int> punchCounts = new Dictionary<StreetActor, int>();
        Texture2D pixel;

        public int Stage => save == null ? 0 : Mathf.Clamp(save.ValeraStage, 0, 4);
        public int Progress => save == null ? 0 : Mathf.Max(0, save.ValeraProgress);
        public int Goal => Stage == 0 || Stage == 2 ? 3 : Stage == 1 ? 2 : Stage == 3 ? 20 : 0;
        public static int GoalForStage(int stage)
            => stage == 0 || stage == 2 ? 3 : stage == 1 ? 2 : stage == 3 ? 20 : 0;

        public void Initialize(StreetPlayerController controller, StreetMapData city, StreetAssetCatalog catalog)
        {
            player = controller;
            map = city;
            assets = catalog;
            save = controller != null && controller.Progress != null
                ? controller.Progress : StreetSaveData.Load();
            Vector3 spawn = city.GetSpawnPosition();
            StreetMapData.Road road = city.FindNearestRoad(spawn.x, spawn.z, false, 80f);
            Vector3 position = road != null ? road.Point(Mathf.Clamp(
                (spawn.x - road.X) * road.Dx + (spawn.z - road.Z) * road.Dz, 0f, road.Length), 0f) : spawn;
            GameObject root = new GameObject("GTArus_Valera");
            root.transform.SetPositionAndRotation(position, Quaternion.identity);
            GameObject model = Instantiate(assets.Require("human"), root.transform, false);
            model.name = "Original_Valera";
            valeraActor = model.GetComponent<StreetActor>();
            if (valeraActor == null) valeraActor = model.AddComponent<StreetActor>();
            valeraActor.SetImportedClips(assets.GetActorAnimations(false));
            valeraActor.PlayBestClip("idle", "stand");
            var block = new MaterialPropertyBlock();
            foreach (Renderer renderer in model.GetComponentsInChildren<Renderer>(true))
            {
                renderer.GetPropertyBlock(block);
                block.SetColor("_BaseColor", new Color(.40f, .35f, .28f));
                block.SetColor("_Color", new Color(.40f, .35f, .28f));
                renderer.SetPropertyBlock(block);
            }
            marker = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            marker.name = "Valera_Marker";
            marker.transform.position = position + Vector3.up * .12f;
            marker.transform.localScale = new Vector3(.9f, .12f, .9f);
            Destroy(marker.GetComponent<Collider>());
            SetMarkerMaterial(marker.GetComponent<Renderer>(), new Color(1f, .78f, .12f));
            player.InteractRequested += Talk;
            player.PunchRequested += Punch;
            if (save.ValeraActive) PrepareCurrentStage();
            pixel = new Texture2D(1, 1, TextureFormat.RGBA32, false);
            pixel.hideFlags = HideFlags.HideAndDontSave;
            pixel.SetPixel(0, 0, Color.white);
            pixel.Apply(false, true);
        }

        static void SetMarkerMaterial(Renderer renderer, Color color)
        {
            if (renderer == null) return;
            Shader shader = Shader.Find("Universal Render Pipeline/Unlit");
            if (shader == null) shader = Shader.Find("Unlit/Color");
            if (shader == null) return;
            Material material = new Material(shader);
            if (material.HasProperty("_BaseColor")) material.SetColor("_BaseColor", color);
            if (material.HasProperty("_Color")) material.SetColor("_Color", color);
            renderer.sharedMaterial = material;
        }

        void PrepareCurrentStage()
        {
            ClearStageObjects();
            if (Stage == 1) SpawnDeliveryScooters();
            if (Stage == 3) SpawnTokens();
        }

        List<StreetMapData.Road> QuestRoads()
            => map.WalkRoads.Count > 0 ? map.WalkRoads : map.DriveRoads;

        void SpawnDeliveryScooters()
        {
            int required = Mathf.Max(0, 2 - Progress);
            StreetMapData.Road[] roads = QuestRoads().ToArray();
            if (roads.Length == 0) return;
            for (int i = 0; i < required; i++)
            {
                bool placed = false;
                for (int attempt = 0; attempt < 160 && !placed; attempt++)
                {
                    StreetMapData.Road road = roads[(i * 73 + attempt * 19) % roads.Length];
                    float distance = road.Length * (.25f + .5f * ((attempt % 7) / 7f));
                    float side = (i % 2 == 0 ? 1f : -1f) * 1.8f;
                    Vector3 point = road.Point(distance, side);
                    if (!map.IsWalkable(point.x, point.z) || map.IsBlocked(point.x, point.z, .55f) ||
                        Vector3.Distance(point, valeraActor.transform.position) < 40f ||
                        Vector3.Distance(point, valeraActor.transform.position) > 145f) continue;
                    GameObject scooter = Instantiate(assets.Require("scooter"), point,
                        Quaternion.Euler(0f, road.Heading, 0f));
                    scooter.name = "Valera_Delivery_Scooter_" + i;
                    StreetVehicleController vehicle = scooter.GetComponent<StreetVehicleController>();
                    if (vehicle == null) vehicle = scooter.AddComponent<StreetVehicleController>();
                    vehicle.Initialize(StreetVehicleKind.Scooter, false, 9.5f);
                    vehicle.SetMap(map);
                    deliveryScooters.Add(vehicle);
                    placed = true;
                }
            }
        }

        void SpawnTokens()
        {
            ClearTokens();
            List<StreetMapData.Road> roads = QuestRoads();
            if (roads.Count == 0) return;
            int remaining = Mathf.Max(0, 20 - Progress);
            for (int i = 0; i < remaining; i++)
            {
                bool placed = false;
                for (int attempt = 0; attempt < 100 && !placed; attempt++)
                {
                    int index = (i * 97 + attempt * 31) % roads.Count;
                    StreetMapData.Road road = roads[index];
                    float distance = Mathf.Repeat(i * 13.37f + attempt * 7.19f, Mathf.Max(1f, road.Length));
                    Vector3 point = road.Point(distance, 0f);
                    if (!map.IsWalkable(point.x, point.z) ||
                        (point - valeraActor.transform.position).sqrMagnitude < 36f) continue;
                    GameObject token = GameObject.CreatePrimitive(PrimitiveType.Sphere);
                    token.name = "Valera_Fictional_Token";
                    token.transform.position = point + Vector3.up * .65f;
                    token.transform.localScale = Vector3.one * .42f;
                    Collider collider = token.GetComponent<Collider>();
                    collider.isTrigger = true;
                    Rigidbody body = token.AddComponent<Rigidbody>();
                    body.isKinematic = true;
                    body.useGravity = false;
                    StreetValeraToken pickup = token.AddComponent<StreetValeraToken>();
                    pickup.Initialize(this);
                    SetMarkerMaterial(token.GetComponent<Renderer>(), new Color(.58f, .38f, .82f));
                    tokens.Add(token);
                    placed = true;
                }
            }
        }

        void ClearTokens()
        {
            foreach (GameObject token in tokens) if (token != null) Destroy(token);
            tokens.Clear();
        }

        void ClearStageObjects()
        {
            ClearTokens();
            foreach (StreetVehicleController vehicle in deliveryScooters)
                if (vehicle != null) Destroy(vehicle.gameObject);
            deliveryScooters.Clear();
        }

        void Talk()
        {
            if (player == null || valeraActor == null) return;
            if (Vector3.Distance(player.transform.position, valeraActor.transform.position) > TalkRadius)
            {
                player.ShowMessage("Find Valera — yellow marker");
                return;
            }
            if (Stage >= 4) { player.ShowMessage("VALERA: Fictional booster unlocked"); return; }
            if (!save.ValeraActive)
            {
                save.ValeraActive = true;
                save.ValeraProgress = 0;
                PrepareCurrentStage();
                Save();
                player.ShowMessage("VALERA: " + Tasks[Stage]);
                return;
            }
            if (Stage == 1 && player.MountedVehicle != null &&
                deliveryScooters.Contains(player.MountedVehicle))
            {
                StreetVehicleController delivered = player.MountedVehicle;
                player.ToggleVehicle();
                if (player.MountedVehicle == delivered) return;
                deliveryScooters.Remove(delivered);
                Destroy(delivered.gameObject);
                save.ValeraProgress = Mathf.Min(2, save.ValeraProgress + 1);
                Save();
                player.ShowMessage("Scooter delivered: " + Progress + "/2");
            }
            if (Progress < Goal)
            {
                player.ShowMessage("VALERA: " + Tasks[Stage] + " " + Progress + "/" + Goal);
                return;
            }
            save.Money += Reward;
            save.ValeraStage = Mathf.Min(4, save.ValeraStage + 1);
            save.ValeraProgress = 0;
            save.ValeraActive = save.ValeraStage < 4;
            if (save.ValeraStage >= 4) save.BoostUnlocked = true;
            PrepareCurrentStage();
            Save();
            player.ShowMessage(save.ValeraStage >= 4
                ? "VALERA: Fictional booster unlocked"
                : "VALERA: " + Tasks[Stage] + " (+250)");
        }

        void Punch()
        {
            if (!save.ValeraActive || Stage != 2 || player.MountedVehicle != null) return;
            StreetActor target = null;
            float best = 1.8f * 1.8f;
            foreach (StreetActor actor in FindObjectsByType<StreetActor>(FindObjectsSortMode.None))
            {
                if (actor == null || actor == valeraActor) continue;
                float distance = (actor.transform.position - player.transform.position).sqrMagnitude;
                if (distance < best) { best = distance; target = actor; }
            }
            if (target == null) { player.ShowMessage("No one close enough to fight"); return; }
            punchCounts.TryGetValue(target, out int hits);
            hits++;
            punchCounts[target] = hits;
            target.PlayBestClip("hit", "stagger", "fall");
            if (hits < 2) { player.ShowMessage("Hit landed — one more"); return; }
            StreetTrafficDirector traffic = FindFirstObjectByType<StreetTrafficDirector>();
            if (traffic == null || !traffic.TryHitWalker(target, player.transform.forward * 2f))
            {
                player.ShowMessage("Opponent already down");
                return;
            }
            punchCounts.Remove(target);
            if (save.ValeraActive && Stage == 2)
            {
                save.ValeraProgress = Mathf.Min(Goal, save.ValeraProgress + 1);
                Save();
                player.ShowMessage("Fight won: " + Progress + "/3");
            }
        }

        public void NotifyPedestrianKnockedDown(StreetActor actor)
        {
            if (actor == null || !save.ValeraActive || Stage != 0 || Progress >= Goal) return;
            save.ValeraProgress++;
            Save();
            player?.ShowMessage("Valera: " + Progress + "/3 pedestrians");
        }

        public void NotifyTokenCollected()
        {
            if (!save.ValeraActive || Stage != 3 || Progress >= Goal) return;
            save.ValeraProgress++;
            Save();
            player?.ShowMessage("Tokens: " + Progress + "/20");
            if (Progress >= Goal) ClearTokens();
        }

        void Save()
        {
            save.Save();
            player?.SaveProgress();
        }

        void OnGUI()
        {
            if (save == null || pixel == null) return;
            if (save.ValeraStage < 4)
            {
                Rect panel = new Rect(Screen.width - 292f, 16f, 276f, 62f);
                GUI.color = new Color(.025f, .035f, .045f, .84f);
                GUI.DrawTexture(panel, pixel);
                GUI.color = Color.white;
                GUI.Label(new Rect(panel.x + 10f, panel.y + 7f, 260f, 22f), "ВАЛЕРА — " + Tasks[Stage]);
                GUI.Label(new Rect(panel.x + 10f, panel.y + 31f, 260f, 22f), Progress + "/" + Goal + "  •  F: talk  Q: punch");
            }
            if (Application.isMobilePlatform)
            {
                GUI.color = new Color(.08f, .1f, .13f, .65f);
                GUI.Box(new Rect(Screen.width - 112f, 230f, 96f, 88f), "TALK");
                GUI.Box(new Rect(Screen.width - 112f, 330f, 96f, 88f), "PUNCH");
                GUI.color = Color.white;
            }
        }

        void OnDestroy()
        {
            if (player != null)
            {
                player.InteractRequested -= Talk;
                player.PunchRequested -= Punch;
            }
            ClearStageObjects();
            if (marker != null) Destroy(marker);
            if (pixel != null) Destroy(pixel);
        }
    }

    public sealed class StreetValeraToken : MonoBehaviour
    {
        StreetValeraDirector owner;
        public void Initialize(StreetValeraDirector director) { owner = director; }
        void OnTriggerEnter(Collider other)
        {
            if (other.GetComponentInParent<StreetPlayerController>() == null) return;
            owner?.NotifyTokenCollected();
            Destroy(gameObject);
        }
    }
}