using UnityEditor;
using UnityEditor.Build;
using UnityEditor.Build.Reporting;
using System.Linq;
using UnityEngine;
using UnityEngine.Rendering;

namespace GTArus.Editor
{
    /// <summary>Applies the original Android identity and the ARM64/Vulkan mobile target.</summary>
    public sealed class GTArusAndroidBuildSettings : IPreprocessBuildWithReport
    {
        public int callbackOrder => -1000;

        public void OnPreprocessBuild(BuildReport report)
        {
            if (report.summary.platform == BuildTarget.Android)
                ConfigureAndroid();
        }

        [MenuItem("GTArus/Configure Android ARM64")]
        public static void ConfigureAndroid()
        {
            const BuildTargetGroup group = BuildTargetGroup.Android;
            // The CI builder selects Android before invoking the build; do not switch
            // platforms from a preprocess callback.
            PlayerSettings.SetApplicationIdentifier(group, "com.gtarus.street");
            PlayerSettings.SetScriptingBackend(group, ScriptingImplementation.IL2CPP);
            PlayerSettings.SetApiCompatibilityLevel(group, ApiCompatibilityLevel.NET_Standard);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel26;
            PlayerSettings.Android.targetSdkVersion = AndroidSdkVersions.AndroidApiLevel35;
            PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[]
            {
                GraphicsDeviceType.Vulkan,
                GraphicsDeviceType.OpenGLES3
            });
            PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.Android, false);
            PlayerSettings.colorSpace = ColorSpace.Linear;
            ConfigureInputSystemBackend();
            PlayerSettings.stripEngineCode = true;
            PlayerSettings.SetManagedStrippingLevel(group, ManagedStrippingLevel.Medium);
            Debug.Log("GTArus Android target configured: package=com.gtarus.street, ARM64, Vulkan + GLES3, min API 26.");
        }

        static void ConfigureInputSystemBackend()
        {
            // Unity 6.1+ templates default to the new Input System. Set the serialized
            // PlayerSettings value explicitly so EnhancedTouch is live in Android builds.
            PlayerSettings settings = Resources.FindObjectsOfTypeAll<PlayerSettings>().FirstOrDefault();
            if (settings == null)
                throw new System.InvalidOperationException("Unity PlayerSettings asset is unavailable.");
            var serialized = new SerializedObject(settings);
            SerializedProperty input = serialized.FindProperty("activeInputHandler");
            if (input == null)
                throw new System.InvalidOperationException("Unity activeInputHandler setting was not found.");
            input.intValue = 1; // Input System Package (New)
            serialized.ApplyModifiedProperties();
        }
    }
}
