using UnityEngine;
using GTArus.Assets;
using GTArus.Map;
using GTArus.Save;

namespace GTArus.Game
{
    /// <summary>Creates the actual playable Arzamas session after the original OSM map has loaded.</summary>
    public sealed class StreetGameBootstrap : MonoBehaviour
    {
        [SerializeField] StreetMapWorld mapWorld;
        [SerializeField] StreetAssetCatalog assets;
        [SerializeField] bool spawnTraffic = true;
        StreetPlayerController player;
        bool started;

        void Awake()
        {
            if (mapWorld == null) mapWorld = FindFirstObjectByType<StreetMapWorld>();
            if (mapWorld == null) throw new MissingReferenceException("GTArus scene requires StreetMapWorld.");
            if (assets == null) assets = Resources.Load<StreetAssetCatalog>("GTArusAssetCatalog");
            if (assets == null) throw new MissingReferenceException("Original GTArusAssetCatalog is missing from Resources.");
            mapWorld.OnMapReady += StartGame;
            mapWorld.OnMapError += OnMapError;
        }

        void OnDestroy()
        {
            if (mapWorld != null)
            {
                mapWorld.OnMapReady -= StartGame;
                mapWorld.OnMapError -= OnMapError;
            }
        }

        void Start()
        {
            if (mapWorld != null && mapWorld.IsReady && !started) StartGame(mapWorld.Data);
        }

        void OnMapError(string error)
        {
            Debug.LogError("GTArus cannot start without the original Arzamas map: " + error);
        }

        void StartGame(StreetMapData data)
        {
            if (started || data == null) return;
            started = true;
            StreetSaveData progress = StreetSaveData.Load();
            Physics.gravity = new Vector3(0f, -12f, 0f);
            Vector3 spawn = data.GetSpawnPosition();
            GameObject root = new GameObject("GTArus_Player");
            root.transform.position = spawn;
            root.AddComponent<CharacterController>();
            GameObject model = Instantiate(assets.Require("human"), root.transform, false);
            model.name = "Original_Human_GLB";
            StreetActor actor = model.GetComponent<StreetActor>();
            if (actor == null) actor = model.AddComponent<StreetActor>();
            actor.SetImportedClips(assets.GetActorAnimations(false));
            actor.PlayBestClip("idle", "stand");
            player = root.AddComponent<StreetPlayerController>();
            player.Initialize(mapWorld, data, spawn);

            StreetMissionDirector missions = gameObject.AddComponent<StreetMissionDirector>();
            missions.Initialize(player, data, spawn);

            StreetValeraDirector valera = gameObject.AddComponent<StreetValeraDirector>();
            valera.Initialize(player, data, assets);

            StreetPoliceDirector police = gameObject.AddComponent<StreetPoliceDirector>();
            police.Initialize(player, data, assets);
            StreetLifeSystem life = gameObject.AddComponent<StreetLifeSystem>();
            life.Initialize(player, police);
            StreetInteriorSystem interiors = gameObject.AddComponent<StreetInteriorSystem>();
            interiors.Initialize(player, mapWorld, data, assets);
            StreetDayNightCycle dayNight = gameObject.AddComponent<StreetDayNightCycle>();
            dayNight.Initialize(progress);

            GameObject cameraObject = new GameObject("GTArus_MainCamera");
            cameraObject.tag = "MainCamera";
            Camera camera = cameraObject.AddComponent<Camera>();
            cameraObject.AddComponent<AudioListener>();
            StreetThirdPersonCamera follow = cameraObject.AddComponent<StreetThirdPersonCamera>();
            follow.Initialize(player, mapWorld);

            mapWorld.SetFocusTarget(root.transform);
            StreetMapData.Road spawnRoad = data.SpawnRoad;
            Vector3 scooterPosition = spawnRoad.Point(data.SpawnDistance + 2f, data.SpawnSide);
            GameObject scooter = Instantiate(assets.Require("scooter"), scooterPosition,
                Quaternion.Euler(0f, spawnRoad.Heading, 0f));
            scooter.name = "Original_Electric_Scooter";
            StreetVehicleController vehicle = scooter.GetComponent<StreetVehicleController>();
            if (vehicle == null) vehicle = scooter.AddComponent<StreetVehicleController>();
            vehicle.Initialize(StreetVehicleKind.Scooter, false, 9.5f);
            vehicle.SetMap(data);
            SpawnParkedVehicle(assets.Get("bicycle"), StreetVehicleKind.Bicycle, data, 6f, 3.8f, 6.5f);
            SpawnParkedVehicle(assets.Get("pitbike"), StreetVehicleKind.Pitbike, data, 11f, 3.8f, 12.5f);

            if (spawnTraffic)
            {
                StreetTrafficDirector traffic = gameObject.AddComponent<StreetTrafficDirector>();
                traffic.Initialize(data, assets, root.transform);
            }
            Debug.Log($"GTArus playable session started. Map={data.CityName}; money={progress.Money}; traffic={spawnTraffic}.");
        }

        void SpawnParkedVehicle(GameObject prefab, StreetVehicleKind kind, StreetMapData data,
            float along, float side, float topSpeed)
        {
            if (prefab == null || data.SpawnRoad == null) return;
            Vector3 position = data.SpawnRoad.Point(data.SpawnDistance + along, data.SpawnSide + side);
            if (data.IsBlocked(position.x, position.z, .55f) ||
                (data.IsInWater(position.x, position.z, .55f) && !data.IsOnBridge(position.x, position.z, .55f)))
            {
                position = data.SpawnRoad.Point(data.SpawnDistance + along, data.SpawnSide - side);
                if (data.IsBlocked(position.x, position.z, .55f) ||
                    (data.IsInWater(position.x, position.z, .55f) &&
                     !data.IsOnBridge(position.x, position.z, .55f))) return;
            }
            GameObject instance = Instantiate(prefab, position,
                Quaternion.Euler(0f, data.SpawnRoad.Heading, 0f));
            instance.name = "Original_Parked_" + kind;
            StreetVehicleController controller = instance.GetComponent<StreetVehicleController>();
            if (controller == null) controller = instance.AddComponent<StreetVehicleController>();
            controller.Initialize(kind, false, topSpeed);
            controller.SetMap(data);
        }
    }
}
