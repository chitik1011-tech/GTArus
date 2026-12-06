using System;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.SceneManagement;
using GTArus.Assets;
using GTArus.Game;
using GTArus.Map;

namespace GTArus.Editor
{
    /// <summary>
    /// Reproducibly assembles the actual game scene from staged original GLB/OSM content.
    /// Fails fast if original assets are not imported; never emits an empty placeholder APK.
    /// </summary>
    public static class GTArusGameSceneSetup
    {
        const string ScenePath = "Assets/GTArus/Scenes/GTArusGame.unity";
        const string CatalogPath = "Assets/Resources/GTArusAssetCatalog.asset";
        const string ArtPath = "Assets/GTArus/Art/SourceGLB/";

        [MenuItem("GTArus/Build Playable Arzamas Scene")]
        public static void CreatePlayableScene()
        {
            GTArusUrpSetup.Configure();
            GTArusAndroidBuildSettings.ConfigureAndroid();
            AssetDatabase.Refresh();

            EnsureFolder("Assets/Resources");
            StreetAssetCatalog catalog = CreateOriginalAssetCatalog();
            Material asphalt = CreateMaterial("Asphalt", new Color(.105f, .115f, .12f), .78f);
            Material pavement = CreateMaterial("Pavement", new Color(.43f, .44f, .42f), .42f);
            Material building = CreateMaterial("Building", new Color(.62f, .58f, .51f), .22f);
            Material grass = CreateMaterial("Grass", new Color(.20f, .31f, .17f), .05f);
            Material water = CreateMaterial("Water", new Color(.045f, .22f, .31f), .12f);

            EnsureFolder("Assets/GTArus/Scenes");
            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            RenderSettings.ambientMode = AmbientMode.Trilight;
            RenderSettings.ambientSkyColor = new Color(.48f, .55f, .65f);
            RenderSettings.ambientEquatorColor = new Color(.34f, .36f, .34f);
            RenderSettings.ambientGroundColor = new Color(.16f, .17f, .15f);
            RenderSettings.fog = true;
            RenderSettings.fogColor = new Color(.58f, .67f, .73f);
            RenderSettings.fogMode = FogMode.ExponentialSquared;
            RenderSettings.fogDensity = .0018f;

            var lightObject = new GameObject("Arzamas_Sun");
            Light sun = lightObject.AddComponent<Light>();
            sun.type = LightType.Directional;
            sun.intensity = 1.25f;
            sun.color = new Color(1f, .91f, .78f);
            sun.shadows = LightShadows.Soft;
            lightObject.transform.rotation = Quaternion.Euler(48f, -32f, 0f);

            var mapObject = new GameObject("Original_Arzamas_OSM");
            StreetMapWorld world = mapObject.AddComponent<StreetMapWorld>();
            var serialized = new SerializedObject(world);
            serialized.FindProperty("asphalt").objectReferenceValue = asphalt;
            serialized.FindProperty("pavement").objectReferenceValue = pavement;
            serialized.FindProperty("building").objectReferenceValue = building;
            serialized.FindProperty("grass").objectReferenceValue = grass;
            serialized.FindProperty("water").objectReferenceValue = water;
            serialized.ApplyModifiedPropertiesWithoutUndo();

            var gameObject = new GameObject("GTArus_Gameplay");
            StreetGameBootstrap bootstrap = gameObject.AddComponent<StreetGameBootstrap>();
            var bootstrapSerialized = new SerializedObject(bootstrap);
            bootstrapSerialized.FindProperty("mapWorld").objectReferenceValue = world;
            bootstrapSerialized.FindProperty("assets").objectReferenceValue = catalog;
            bootstrapSerialized.FindProperty("spawnTraffic").boolValue = true;
            bootstrapSerialized.ApplyModifiedPropertiesWithoutUndo();

            EditorSceneManager.SaveScene(scene, ScenePath);
            EditorBuildSettings.scenes = new[]
            {
                new EditorBuildSettingsScene(ScenePath, true)
            };
            AssetDatabase.SaveAssets();
            Debug.Log("GTArus playable scene created with original Arzamas OSM, GLB human, scooter, sedan and URP materials.");
        }

        static StreetAssetCatalog CreateOriginalAssetCatalog()
        {
            GameObject human = RequirePrefab("human");
            GameObject scooter = RequirePrefab("scooter");
            GameObject sedan = RequirePrefab("sedan");
            GameObject woman = OptionalPrefab("woman");
            if (woman == null) woman = human;

            StreetAssetCatalog catalog = AssetDatabase.LoadAssetAtPath<StreetAssetCatalog>(CatalogPath);
            if (catalog == null)
            {
                catalog = ScriptableObject.CreateInstance<StreetAssetCatalog>();
                AssetDatabase.CreateAsset(catalog, CatalogPath);
            }
            catalog.human = human;
            catalog.woman = woman;
            catalog.humanAnimations = LoadOriginalAnimations("human");
            catalog.womanAnimations = LoadOriginalAnimations("woman");
            if (catalog.humanAnimations.Length == 0)
                throw new InvalidOperationException("The original human GLB imported without skeletal animation clips.");
            if (catalog.womanAnimations.Length == 0) catalog.womanAnimations = catalog.humanAnimations;
            catalog.scooter = scooter;
            catalog.sedan = sedan;
            catalog.bicycle = OptionalPrefab("bicycle");
            catalog.pitbike = OptionalPrefab("pitbike");
            catalog.phone = OptionalPrefab("phone");
            catalog.pistol = OptionalPrefab("pistol");
            catalog.knife = OptionalPrefab("knife");
            catalog.soda = OptionalPrefab("soda");
            catalog.sofa = OptionalPrefab("sofa");
            catalog.table = OptionalPrefab("table");
            catalog.towerA = OptionalPrefab("tower_a");
            catalog.towerB = OptionalPrefab("tower_b");
            catalog.suburbanHouse = OptionalPrefab("house_suburban");
            catalog.riverBridge = OptionalPrefab("river_bridge");
            EditorUtility.SetDirty(catalog);
            AssetDatabase.SaveAssets();
            return catalog;
        }

        static AnimationClip[] LoadOriginalAnimations(string name)
            => AssetDatabase.LoadAllAssetsAtPath(ArtPath + name + ".glb")
                .OfType<AnimationClip>().Where(clip => clip != null).ToArray();

        static GameObject RequirePrefab(string name)
        {
            GameObject prefab = OptionalPrefab(name);
            if (prefab == null)
                throw new InvalidOperationException("Original GLB did not import as a prefab: " +
                    ArtPath + name + ".glb. Refusing to build a placeholder game.");
            return prefab;
        }

        static GameObject OptionalPrefab(string name)
            => AssetDatabase.LoadAssetAtPath<GameObject>(ArtPath + name + ".glb");

        static Material CreateMaterial(string name, Color color, float smoothness)
        {
            string path = "Assets/GTArus/Settings/Materials/" + name + ".mat";
            EnsureFolder("Assets/GTArus/Settings");
            EnsureFolder("Assets/GTArus/Settings/Materials");
            Material material = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (material == null)
            {
                Shader shader = Shader.Find("Universal Render Pipeline/Lit");
                if (shader == null) throw new InvalidOperationException("URP Lit shader is missing.");
                material = new Material(shader);
                AssetDatabase.CreateAsset(material, path);
            }
            material.SetColor("_BaseColor", color);
            material.SetFloat("_Smoothness", smoothness);
            EditorUtility.SetDirty(material);
            return material;
        }

        static void EnsureFolder(string path)
        {
            if (AssetDatabase.IsValidFolder(path)) return;
            string parent = Path.GetDirectoryName(path)?.Replace("\\", "/");
            string leaf = Path.GetFileName(path);
            if (!AssetDatabase.IsValidFolder(parent))
                throw new DirectoryNotFoundException("Missing Unity asset folder parent: " + parent);
            AssetDatabase.CreateFolder(parent, leaf);
        }

        public static void BuildAndroid()
        {
            CreatePlayableScene();
            // game-ci selects Android before calling this method; avoid a target switch/domain reload here.
            EditorUserBuildSettings.buildAppBundle = false;
            Directory.CreateDirectory("Build");
            string[] scenes = EditorBuildSettings.scenes.Where(s => s.enabled).Select(s => s.path).ToArray();
            if (scenes.Length != 1 || scenes[0] != ScenePath)
                throw new InvalidOperationException("Playable GTArus scene is not the sole enabled build scene.");

            var options = new BuildPlayerOptions
            {
                scenes = scenes,
                locationPathName = "Build/GTArus-ARM64.apk",
                target = BuildTarget.Android,
                options = BuildOptions.None
            };
            BuildReport report = BuildPipeline.BuildPlayer(options);
            if (report.summary.result != BuildResult.Succeeded)
                throw new InvalidOperationException("GTArus Android build failed: " +
                    report.summary.result + ", errors=" + report.summary.totalErrors);
            Debug.Log("GTARUS_ANDROID_APK_OK " + report.summary.outputPath +
                      " size=" + report.summary.totalSize + " bytes");
        }
    }
}
