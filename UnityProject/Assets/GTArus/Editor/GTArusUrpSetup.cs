using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace GTArus.Editor
{
    /// <summary>
    /// Creates and activates a real URP asset with a mobile-first baseline.
    /// The Snapdragon profile favours stable 60 FPS over desktop-only effects.
    /// </summary>
    public static class GTArusUrpSetup
    {
        const string AssetPath = "Assets/GTArus/Settings/GTArus_URP.asset";

        [MenuItem("GTArus/Configure URP Mobile Renderer")]
        public static void Configure()
        {
            EnsureFolder("Assets/GTArus");
            EnsureFolder("Assets/GTArus/Settings");

            var pipeline = AssetDatabase.LoadAssetAtPath<UniversalRenderPipelineAsset>(AssetPath);
            if (pipeline == null)
            {
                pipeline = UniversalRenderPipelineAsset.Create();
                if (pipeline == null)
                    throw new System.InvalidOperationException("Unity could not create the URP renderer asset.");
                AssetDatabase.CreateAsset(pipeline, AssetPath);
            }

            pipeline.renderScale = 1f;
            pipeline.supportsHDR = false;
            pipeline.supportsCameraDepthTexture = true;
            pipeline.supportsCameraOpaqueTexture = false;
            pipeline.supportsSoftShadows = true;
            pipeline.shadowDistance = 95f;
            pipeline.shadowCascadeCount = 2;
            pipeline.mainLightShadowmapResolution = 2048;
            pipeline.maxAdditionalLightsCount = 2;
            pipeline.msaaSampleCount = 2;
            pipeline.supportsDynamicBatching = true;
            pipeline.useSRPBatcher = true;

            GraphicsSettings.defaultRenderPipeline = pipeline;
            QualitySettings.renderPipeline = pipeline;
            QualitySettings.shadows = ShadowQuality.All;
            QualitySettings.shadowResolution = ShadowResolution.High;
            QualitySettings.shadowDistance = 95f;
            QualitySettings.antiAliasing = 2;
            QualitySettings.vSyncCount = 0;
            EditorUtility.SetDirty(pipeline);
            AssetDatabase.SaveAssets();
            Debug.Log("GTArus URP mobile profile activated: 2 cascades, 2048 main shadow map, 95 m shadow distance, HDR off, 2x MSAA.");
        }

        static void EnsureFolder(string path)
        {
            if (AssetDatabase.IsValidFolder(path)) return;
            int slash = path.LastIndexOf('/');
            string parent = path.Substring(0, slash);
            string folder = path.Substring(slash + 1);
            EnsureFolder(parent);
            AssetDatabase.CreateFolder(parent, folder);
        }
    }
}
