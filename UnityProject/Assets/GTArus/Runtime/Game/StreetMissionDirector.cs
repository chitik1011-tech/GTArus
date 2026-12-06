using UnityEngine;
using GTArus.Map;
using GTArus.Save;

namespace GTArus.Game
{
    /// <summary>
    /// Ports the original four-step StreetGame mission loop into the streamed OSM city.
    /// The original libGDX mission targets were disabled when the OSM map was active;
    /// Unity anchors those targets to the real road graph around the spawn instead.
    /// </summary>
    public sealed class StreetMissionDirector : MonoBehaviour
    {
        const float ArrivalRadius = 10f;
        const int MissionReward = 250;

        static readonly string[] Objectives =
        {
            "Visit the skate park",
            "Perform 3 scooter tricks",
            "Drive a car to the gas station",
            "Deliver to the warehouse"
        };

        static readonly Vector2[] OriginalOffsets =
        {
            new Vector2(24f, 24f),
            new Vector2(24f, 24f),
            new Vector2(-24f, 17f),
            new Vector2(109f, 35f)
        };

        StreetPlayerController player;
        StreetMapData map;
        StreetSaveData progress;
        Vector3[] targets = new Vector3[4];
        float completionCooldown;
        GameObject marker;
        Renderer markerRenderer;

        public int CurrentMission => progress == null ? 0 : Mathf.Clamp(progress.Mission, 0, 3);
        public string CurrentObjective => Objectives[CurrentMission];
        public Vector3 CurrentTarget => targets[CurrentMission];

        public void Initialize(StreetPlayerController controller, StreetMapData city, Vector3 spawn)
        {
            player = controller;
            map = city;
            progress = controller != null && controller.Progress != null
                ? controller.Progress : StreetSaveData.Load();
            for (int i = 0; i < targets.Length; i++)
            {
                Vector2 offset = OriginalOffsets[i];
                Vector3 desired = spawn + new Vector3(offset.x, 0f, offset.y);
                StreetMapData.Road road = map != null
                    ? map.FindNearestRoad(desired.x, desired.z, true, 180f) : null;
                if (road != null)
                {
                    float t = Mathf.Clamp((desired.x - road.X) * road.Dx +
                                          (desired.z - road.Z) * road.Dz, 0f, road.Length);
                    targets[i] = road.Point(t, 0f);
                }
                else targets[i] = desired;
            }
            CreateMarker();
            UpdateMarker();
        }

        void Update()
        {
            if (player == null || progress == null) return;
            float dt = Mathf.Min(Time.deltaTime, .1f);
            completionCooldown = Mathf.Max(0f, completionCooldown - dt);
            if (completionCooldown > 0f) return;

            int mission = CurrentMission;
            Vector3 position = player.transform.position;
            bool ridingNonScooter = player.MountedVehicle != null &&
                                    player.MountedVehicle.Kind != StreetVehicleKind.Scooter;
            bool complete = IsObjectiveComplete(mission, position, targets[mission],
                ridingNonScooter, progress.Tricks);

            if (complete) CompleteCurrentMission();
            UpdateMarker();
        }

        public static bool IsObjectiveComplete(int mission, Vector3 position, Vector3 target,
            bool ridingNonScooter, int tricks)
        {
            if (mission < 0 || mission >= Objectives.Length) return false;
            if (mission == 1) return tricks >= 3;
            if (mission == 2 && !ridingNonScooter) return false;
            float radius = mission == 2 ? 12f : ArrivalRadius;
            float dx = position.x - target.x;
            float dz = position.z - target.z;
            return dx * dx + dz * dz <= radius * radius;
        }

        void CompleteCurrentMission()
        {
            progress.Money += MissionReward;
            progress.Deliveries++;
            progress.Tricks = 0;
            progress.Mission = (CurrentMission + 1) % Objectives.Length;
            completionCooldown = 2f;
            player.ShowMessage("Mission complete! +250");
            player.SaveProgress();
            UpdateMarker();
        }

        void CreateMarker()
        {
            marker = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            marker.name = "GTArus_Mission_Target";
            marker.transform.localScale = new Vector3(.9f, .12f, .9f);
            Collider collider = marker.GetComponent<Collider>();
            if (collider != null) Destroy(collider);
            markerRenderer = marker.GetComponent<Renderer>();
            Shader shader = Shader.Find("Universal Render Pipeline/Unlit");
            if (shader == null) shader = Shader.Find("Unlit/Color");
            if (shader != null)
            {
                Material material = new Material(shader);
                if (material.HasProperty("_BaseColor")) material.SetColor("_BaseColor", new Color(1f, .68f, .12f, .9f));
                else if (material.HasProperty("_Color")) material.SetColor("_Color", new Color(1f, .68f, .12f, .9f));
                markerRenderer.material = material;
            }
        }

        void UpdateMarker()
        {
            if (marker == null || progress == null) return;
            Vector3 target = targets[CurrentMission];
            marker.transform.position = target + Vector3.up * .16f;
            marker.SetActive(CurrentMission != 1);
        }

        void OnGUI()
        {
            if (progress == null) return;
            const float width = 300f;
            GUI.color = new Color(.025f, .035f, .045f, .82f);
            GUI.Box(new Rect(Screen.width - width - 18f, 16f, width, 66f), GUIContent.none);
            GUI.color = Color.white;
            string detail = CurrentMission == 1
                ? $"Трюки: {Mathf.Min(progress.Tricks, 3)}/3"
                : $"Цель: {Vector3.Distance(player.transform.position, CurrentTarget):0} м";
            GUI.Label(new Rect(Screen.width - width, 24f, width - 28f, 24f),
                $"ЗАДАНИЕ {CurrentMission + 1}/4 — {CurrentObjective}");
            GUI.Label(new Rect(Screen.width - width, 50f, width - 28f, 22f), detail);
        }

        void OnDestroy()
        {
            if (marker != null) Destroy(marker);
            if (markerRenderer != null && markerRenderer.sharedMaterial != null)
                Destroy(markerRenderer.sharedMaterial);
        }
    }
}