using System;
using UnityEngine;

namespace GTArus.Save
{
    /// <summary>
    /// Versioned Unity save model. The first import reads the exact Android SharedPreferences
    /// file and keys written by the libGDX implementation; the legacy file is never deleted.
    /// </summary>
    [Serializable]
    public sealed class StreetSaveData
    {
        public const string LegacyPreferencesName = "street-sandbox-v2";
        const string Prefix = "gtarus.save.v1.";

        public int Money = 500;
        public int Cigarettes = 12;
        public int Mission;
        public int Tricks;
        public int Deliveries;
        public float Score;
        public bool Night;
        public bool HighQuality = true;
        public bool MotionBlur;
        public int ValeraStage;
        public int ValeraProgress;
        public bool ValeraActive;
        public bool BoostUnlocked;
        public bool Minimap = true;
        public int Debt;
        public float DebtDue;
        public int Drinks;
        public int Vapes;
        public int Rolls;
        public int Tokens;
        public int Snacks;
        public int Sodas;
        public bool StarterVapeInitialized;
        public int CourierCompleted;

        public static StreetSaveData Load()
        {
            if (PlayerPrefs.GetInt(Prefix + "migrated", 0) == 1)
                return LoadUnity();
#if UNITY_ANDROID && !UNITY_EDITOR
            StreetSaveData legacy = LegacyAndroidSaveBridge.Read();
            legacy.SaveUnity();
            PlayerPrefs.SetInt(Prefix + "migrated", 1);
            PlayerPrefs.Save();
            return legacy;
#else
            StreetSaveData defaults = new StreetSaveData();
            defaults.SaveUnity();
            PlayerPrefs.SetInt(Prefix + "migrated", 1);
            PlayerPrefs.Save();
            return defaults;
#endif
        }

        public void Save()
        {
            SaveUnity();
            PlayerPrefs.SetInt(Prefix + "migrated", 1);
            PlayerPrefs.Save();
        }

        void SaveUnity()
        {
            PlayerPrefs.SetInt(Prefix + "money", Money);
            PlayerPrefs.SetInt(Prefix + "cigarettes", Cigarettes);
            PlayerPrefs.SetInt(Prefix + "mission", Mission);
            PlayerPrefs.SetInt(Prefix + "tricks", Tricks);
            PlayerPrefs.SetInt(Prefix + "deliveries", Deliveries);
            PlayerPrefs.SetFloat(Prefix + "score", Score);
            PlayerPrefs.SetInt(Prefix + "night", Night ? 1 : 0);
            PlayerPrefs.SetInt(Prefix + "quality", HighQuality ? 1 : 0);
            PlayerPrefs.SetInt(Prefix + "blur", MotionBlur ? 1 : 0);
            PlayerPrefs.SetInt(Prefix + "valeraStage", ValeraStage);
            PlayerPrefs.SetInt(Prefix + "valeraProgress", ValeraProgress);
            PlayerPrefs.SetInt(Prefix + "valeraActive", ValeraActive ? 1 : 0);
            PlayerPrefs.SetInt(Prefix + "boostUnlocked", BoostUnlocked ? 1 : 0);
            PlayerPrefs.SetInt(Prefix + "minimap", Minimap ? 1 : 0);
            PlayerPrefs.SetInt(Prefix + "debt", Debt);
            PlayerPrefs.SetFloat(Prefix + "debtDue", DebtDue);
            PlayerPrefs.SetInt(Prefix + "drinks", Drinks);
            PlayerPrefs.SetInt(Prefix + "vapes", Vapes);
            PlayerPrefs.SetInt(Prefix + "rolls", Rolls);
            PlayerPrefs.SetInt(Prefix + "tokens", Tokens);
            PlayerPrefs.SetInt(Prefix + "snacks", Snacks);
            PlayerPrefs.SetInt(Prefix + "sodas", Sodas);
            PlayerPrefs.SetInt(Prefix + "starterVapeInitialized", StarterVapeInitialized ? 1 : 0);
            PlayerPrefs.SetInt(Prefix + "courierCompleted", CourierCompleted);
        }

        static StreetSaveData LoadUnity()
        {
            return new StreetSaveData
            {
                Money = PlayerPrefs.GetInt(Prefix + "money", 500),
                Cigarettes = PlayerPrefs.GetInt(Prefix + "cigarettes", 12),
                Mission = Mathf.Clamp(PlayerPrefs.GetInt(Prefix + "mission", 0), 0, 3),
                Tricks = PlayerPrefs.GetInt(Prefix + "tricks", 0),
                Deliveries = PlayerPrefs.GetInt(Prefix + "deliveries", 0),
                Score = PlayerPrefs.GetFloat(Prefix + "score", 0f),
                Night = PlayerPrefs.GetInt(Prefix + "night", 0) != 0,
                HighQuality = PlayerPrefs.GetInt(Prefix + "quality", 1) != 0,
                MotionBlur = PlayerPrefs.GetInt(Prefix + "blur", 0) != 0,
                ValeraStage = Mathf.Clamp(PlayerPrefs.GetInt(Prefix + "valeraStage", 0), 0, 4),
                ValeraProgress = Mathf.Max(0, PlayerPrefs.GetInt(Prefix + "valeraProgress", 0)),
                ValeraActive = PlayerPrefs.GetInt(Prefix + "valeraActive", 0) != 0,
                BoostUnlocked = PlayerPrefs.GetInt(Prefix + "boostUnlocked", 0) != 0,
                Minimap = PlayerPrefs.GetInt(Prefix + "minimap", 1) != 0,
                Debt = PlayerPrefs.GetInt(Prefix + "debt", 0),
                DebtDue = PlayerPrefs.GetFloat(Prefix + "debtDue", 0f),
                Drinks = PlayerPrefs.GetInt(Prefix + "drinks", 0),
                Vapes = PlayerPrefs.GetInt(Prefix + "vapes", 0),
                Rolls = PlayerPrefs.GetInt(Prefix + "rolls", 0),
                Tokens = PlayerPrefs.GetInt(Prefix + "tokens", 0),
                Snacks = PlayerPrefs.GetInt(Prefix + "snacks", 0),
                Sodas = PlayerPrefs.GetInt(Prefix + "sodas", 0),
                StarterVapeInitialized = PlayerPrefs.GetInt(Prefix + "starterVapeInitialized", 0) != 0,
                CourierCompleted = PlayerPrefs.GetInt(Prefix + "courierCompleted", 0)
            };
        }
    }

    internal static class LegacyAndroidSaveBridge
    {
        public static StreetSaveData Read()
        {
#if UNITY_ANDROID && !UNITY_EDITOR
            using (var player = new AndroidJavaClass("com.unity3d.player.UnityPlayer"))
            using (var activity = player.GetStatic<AndroidJavaObject>("currentActivity"))
            using (var prefs = activity.Call<AndroidJavaObject>("getSharedPreferences",
                       StreetSaveData.LegacyPreferencesName, 0))
            {
                var data = new StreetSaveData
                {
                    Money = prefs.Call<int>("getInt", "money", 500),
                    Cigarettes = prefs.Call<int>("getInt", "cigarettes", 12),
                    Mission = Mathf.Clamp(prefs.Call<int>("getInt", "mission", 0), 0, 3),
                    Tricks = prefs.Call<int>("getInt", "tricks", 0),
                    Deliveries = prefs.Call<int>("getInt", "deliveries", 0),
                    Score = prefs.Call<float>("getFloat", "score", 0f),
                    Night = prefs.Call<bool>("getBoolean", "night", false),
                    HighQuality = prefs.Call<bool>("getBoolean", "quality", true),
                    MotionBlur = prefs.Call<bool>("getBoolean", "blur-v10", false),
                    ValeraStage = Mathf.Clamp(prefs.Call<int>("getInt", "valeraStage", 0), 0, 4),
                    ValeraProgress = Mathf.Max(0, prefs.Call<int>("getInt", "valeraProgress", 0)),
                    ValeraActive = prefs.Call<bool>("getBoolean", "valeraActive", false),
                    BoostUnlocked = prefs.Call<bool>("getBoolean", "boostUnlocked", false),
                    Minimap = prefs.Call<bool>("getBoolean", "minimap", true),
                    Debt = prefs.Call<int>("getInt", "debt14", 0),
                    DebtDue = prefs.Call<float>("getFloat", "debtDue14", 0f),
                    Drinks = prefs.Call<int>("getInt", "drinks14", 0),
                    Vapes = prefs.Call<int>("getInt", "vapes14", 0),
                    Rolls = prefs.Call<int>("getInt", "rolls14", 0),
                    Tokens = prefs.Call<int>("getInt", "tokens14", 0),
                    Snacks = prefs.Call<int>("getInt", "snacks14", 0),
                    Sodas = prefs.Call<int>("getInt", "sodas15", 0),
                    StarterVapeInitialized = prefs.Call<bool>("getBoolean", "starter-vape16", false),
                    CourierCompleted = prefs.Call<int>("getInt", "courier-completed", 0)
                };
                // Match StreetLife's one-time starter item migration exactly.
                if (!data.StarterVapeInitialized)
                {
                    data.Vapes = Mathf.Max(1, data.Vapes);
                    data.StarterVapeInitialized = true;
                }
                return data;
            }
#else
            return new StreetSaveData();
#endif
        }
    }
}
