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
            vehicle.Initialize(true, false, 9.5f);

            if (spawnTraffic)
            {
                StreetTrafficDirector traffic = gameObject.AddComponent<StreetTrafficDirector>();
                traffic.Initialize(data, assets, root.transform);
            }
            Debug.Log($"GTArus playable session started. Map={data.CityName}; money={progress.Money}; traffic={spawnTraffic}.");
        }
    }
}
