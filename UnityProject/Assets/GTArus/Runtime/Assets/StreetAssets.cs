using System;
using UnityEngine;
using UnityEngine.Animations;
using UnityEngine.Playables;

namespace GTArus.Assets
{
    /// <summary>
    /// Explicit catalogue for the original GTArus GLB content. Prefabs are populated
    /// from the same GLB files fetched by ci/fetch_assets.py; missing content is an
    /// error, never replaced with a generated cube or another vehicle.
    /// </summary>
    [CreateAssetMenu(menuName = "GTArus/Asset Catalog", fileName = "GTArusAssetCatalog")]
    public sealed class StreetAssetCatalog : ScriptableObject
    {
        [Header("Original characters")]
        public GameObject human;
        public GameObject woman;

        [Header("Original imported skeletal clips")]
        public AnimationClip[] humanAnimations;
        public AnimationClip[] womanAnimations;

        [Header("Original transport")]
        public GameObject scooter;
        public GameObject sedan;
        public GameObject bicycle;
        public GameObject pitbike;

        [Header("Original props")]
        public GameObject phone;
        public GameObject pistol;
        public GameObject knife;
        public GameObject soda;
        public GameObject sofa;
        public GameObject table;
        public GameObject towerA;
        public GameObject towerB;
        public GameObject suburbanHouse;
        public GameObject riverBridge;

        public GameObject Require(string assetId)
        {
            GameObject value = Get(assetId);
            if (value == null)
                throw new InvalidOperationException("Required original GTArus asset is not assigned: " + assetId);
            return value;
        }

        public AnimationClip[] GetActorAnimations(bool womanActor)
            => womanActor && womanAnimations != null && womanAnimations.Length > 0
                ? womanAnimations : humanAnimations;

        public GameObject Get(string assetId)
        {
            switch ((assetId ?? string.Empty).ToLowerInvariant())
            {
                case "human": return human;
                case "woman": return woman;
                case "scooter": return scooter;
                case "sedan": return sedan;
                case "bicycle": return bicycle;
                case "pitbike": return pitbike;
                case "phone": return phone;
                case "pistol": return pistol;
                case "knife": return knife;
                case "soda": return soda;
                case "sofa": return sofa;
                case "table": return table;
                case "tower_a": return towerA;
                case "tower_b": return towerB;
                case "house_suburban": return suburbanHouse;
                case "river_bridge": return riverBridge;
                default: throw new ArgumentOutOfRangeException(nameof(assetId), assetId, "Unknown GTArus asset id");
            }
        }

        public GameObject InstantiateRequired(string assetId, Vector3 position, Quaternion rotation, Transform parent = null)
        {
            GameObject prefab = Require(assetId);
            return Instantiate(prefab, position, rotation, parent);
        }
    }

    /// <summary>
    /// Runtime animation and first-person visibility adapter for imported skinned GLB actors.
    /// Animator state names are supplied by the imported controller; no synthetic clips are added.
    /// </summary>
    public sealed class StreetActor : MonoBehaviour
    {
        [SerializeField] Animator animator;
        [SerializeField] Renderer[] renderers;
        [SerializeField] AnimationClip[] importedClips;
        PlayableGraph animationGraph;
        string currentImportedClip;
        Animation legacyAnimation;

        public Animator Animator => animator != null ? animator : animator = GetComponentInChildren<Animator>(true);

        void Awake()
        {
            if (renderers == null || renderers.Length == 0)
                renderers = GetComponentsInChildren<Renderer>(true);
            legacyAnimation = GetComponentInChildren<Animation>(true);
            if (importedClips == null || importedClips.Length == 0)
            {
                var clips = new System.Collections.Generic.List<AnimationClip>();
                if (Animator != null && Animator.runtimeAnimatorController != null)
                    clips.AddRange(Animator.runtimeAnimatorController.animationClips);
                foreach (Animation legacy in GetComponentsInChildren<Animation>(true))
                    foreach (AnimationState state in legacy)
                        if (state.clip != null && !clips.Contains(state.clip)) clips.Add(state.clip);
                importedClips = clips.ToArray();
            }
        }

        public bool PlayBestClip(params string[] keywords)
        {
            if (importedClips == null || importedClips.Length == 0) return false;
            foreach (string keyword in keywords)
            {
                if (string.IsNullOrEmpty(keyword)) continue;
                foreach (AnimationClip clip in importedClips)
                    if (clip != null && clip.name.IndexOf(keyword, StringComparison.OrdinalIgnoreCase) >= 0)
                        return PlayImportedClip(clip.name);
            }
            // The original libGDX actor falls back to the first animation when a named
            // locomotion state is absent. Keep that behavior for differently named GLB clips.
            foreach (AnimationClip clip in importedClips)
                if (clip != null) return PlayImportedClip(clip.name);
            return false;
        }

        public void SetAnimationSpeed(float speed)
        {
            if (animationGraph.IsValid() && animationGraph.GetRootPlayableCount() > 0)
            {
                if (Animator != null) Animator.speed = 1f;
                animationGraph.GetRootPlayable(0).SetSpeed(Mathf.Max(0f, speed));
            }
            else if (Animator != null) Animator.speed = Mathf.Max(0f, speed);
            foreach (Animation legacy in GetComponentsInChildren<Animation>(true))
            {
                string clipName = !string.IsNullOrEmpty(currentImportedClip)
                    ? currentImportedClip : legacy.clip != null ? legacy.clip.name : null;
                if (string.IsNullOrEmpty(clipName)) continue;
                AnimationState state = legacy[clipName];
                if (state != null) state.speed = speed;
            }
        }

        /// <summary>Plays a clip imported directly from the original animated GLB, without requiring a replacement controller.</summary>
        public bool PlayImportedClip(string clipName)
        {
            if (importedClips == null) return false;
            AnimationClip selected = null;
            foreach (AnimationClip clip in importedClips)
                if (clip != null && clip.name.IndexOf(clipName, StringComparison.OrdinalIgnoreCase) >= 0)
                { selected = clip; break; }
            if (selected == null) return false;
            if (selected.name == currentImportedClip &&
                (animationGraph.IsValid() || (legacyAnimation != null && legacyAnimation.IsPlaying(selected.name))))
                return true;
            if (Animator == null)
            {
                if (legacyAnimation == null || legacyAnimation[selected.name] == null) return false;
                legacyAnimation.Play(selected.name);
                currentImportedClip = selected.name;
                return true;
            }

            if (animationGraph.IsValid()) animationGraph.Destroy();
            animationGraph = PlayableGraph.Create("GTArus.GLTF.Actor");
            animationGraph.SetTimeUpdateMode(DirectorUpdateMode.GameTime);
            AnimationPlayableOutput output = AnimationPlayableOutput.Create(animationGraph, "GTArusActor", Animator);
            AnimationClipPlayable playable = AnimationClipPlayable.Create(animationGraph, selected);
            playable.SetApplyFootIK(false);
            playable.SetApplyPlayableIK(false);
            output.SetSourcePlayable(playable);
            animationGraph.Play();
            currentImportedClip = selected.name;
            return true;
        }

        public void StopImportedClip()
        {
            if (animationGraph.IsValid()) animationGraph.Destroy();
            currentImportedClip = null;
            if (legacyAnimation != null) legacyAnimation.Stop();
        }

        void OnDisable() => StopImportedClip();
        void OnDestroy() => StopImportedClip();

        public bool PlayState(string stateName, float crossFadeSeconds = .12f, int layer = 0)
        {
            Animator target = Animator;
            if (target == null || target.runtimeAnimatorController == null) return false;
            int hash = UnityEngine.Animator.StringToHash(stateName);
            if (!target.HasState(layer, hash)) return false;
            target.CrossFadeInFixedTime(hash, Mathf.Max(0f, crossFadeSeconds), layer);
            return true;
        }

        public void SetFirstPersonParts(bool enabled, bool showLegs = false, bool hideArms = false)
        {
            if (renderers == null) Awake();
            foreach (Renderer renderer in renderers)
            {
                string id = renderer.name ?? string.Empty;
                bool firstPerson = id.StartsWith("FP_", StringComparison.Ordinal);
                bool leg = id.StartsWith("FP_LEG_", StringComparison.Ordinal);
                bool phone = id.StartsWith("Phone", StringComparison.Ordinal);
                renderer.enabled = !phone && (enabled == firstPerson) && (!leg || showLegs) &&
                                   !(hideArms && firstPerson && !leg);
            }
        }

        public void SetImportedClips(AnimationClip[] clips)
        {
            if (clips == null || clips.Length == 0) return;
            importedClips = clips;
            if (Animator == null && GetComponentInChildren<Animation>(true) == null)
                animator = gameObject.AddComponent<Animator>();
        }

        public void SetClothingTint(Color top, Color bottom)
        {
            if (renderers == null) Awake();
            var block = new MaterialPropertyBlock();
            Material[] materials = null;
            foreach (Renderer renderer in renderers)
            {
                materials = renderer.sharedMaterials;
                for (int i = 0; i < materials.Length; i++)
                {
                    Material material = materials[i];
                    if (material == null) continue;
                    string id = material.name.ToLowerInvariant();
                    if (!id.Contains("original top") && !id.Contains("original bottom")) continue;
                    renderer.GetPropertyBlock(block, i);
                    block.SetColor("_BaseColor", id.Contains("original top") ? top : bottom);
                    renderer.SetPropertyBlock(block, i);
                    block.Clear();
                }
            }
        }
    }
}
