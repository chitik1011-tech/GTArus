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
        readonly Transform[] skeleton = new Transform[20];
        readonly Quaternion[] restBoneRotations = new Quaternion[20];
        static readonly string[] BoneNames =
        {
            "pelvis","spine_01","spine_02","spine_03","neck_01","head",
            "clavicle_l","upperarm_l","lowerarm_l","hand_l",
            "clavicle_r","upperarm_r","lowerarm_r","hand_r",
            "thigh_l","calf_l","foot_l","thigh_r","calf_r","foot_r"
        };
        Transform poseVehicle;
        Vector3 pelvisRest;
        float rideCrouch, pedalPhase;
        int proceduralPose;
        bool legacyPlaybackDisabled;

        public Animator Animator => animator != null ? animator : animator = GetComponentInChildren<Animator>(true);

        void Awake()
        {
            if (renderers == null || renderers.Length == 0)
                renderers = GetComponentsInChildren<Renderer>(true);
            legacyAnimation = GetComponentInChildren<Animation>(true);
            CacheSkeleton();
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

        void CacheSkeleton()
        {
            for (int i = 0; i < BoneNames.Length; i++)
            {
                skeleton[i] = FindBone(transform, BoneNames[i]);
                if (skeleton[i] != null) restBoneRotations[i] = skeleton[i].localRotation;
            }
            if (skeleton[0] != null) pelvisRest = skeleton[0].localPosition;
        }

        static Transform FindBone(Transform root, string name)
        {
            if (string.Equals(root.name, name, StringComparison.OrdinalIgnoreCase)) return root;
            for (int i = 0; i < root.childCount; i++)
            {
                Transform found = FindBone(root.GetChild(i), name);
                if (found != null) return found;
            }
            return null;
        }

        public void SetVisible(bool visible)
        {
            if (renderers == null || renderers.Length == 0) Awake();
            foreach (Renderer renderer in renderers)
                if (renderer != null && renderer.enabled != visible) renderer.enabled = visible;
            Animator target = Animator;
            if (target != null) target.enabled = visible;
            if (!legacyPlaybackDisabled)
                foreach (Animation legacy in GetComponentsInChildren<Animation>(true))
                    if (legacy.enabled != visible) legacy.enabled = visible;
        }

        public void SetRidePose(Transform vehicle, float crouch)
        {
            if (vehicle == null) return;
            if (proceduralPose != 1) PlayBestClip("idle", "stand");
            proceduralPose = 1;
            poseVehicle = vehicle;
            rideCrouch = Mathf.Clamp01(crouch);
        }

        public void SetBikePose(Transform vehicle, int type, float phase)
        {
            if (vehicle == null) return;
            if (proceduralPose != 2) PlayBestClip("idle", "stand");
            proceduralPose = 2;
            poseVehicle = vehicle;
            pedalPhase = phase;
            rideCrouch = type;
        }

        public void ClearProceduralPose()
        {
            if (proceduralPose == 0) return;
            proceduralPose = 0;
            poseVehicle = null;
            if (skeleton[0] != null) skeleton[0].localPosition = pelvisRest;
            for (int i = 0; i < skeleton.Length; i++)
                if (skeleton[i] != null) skeleton[i].localRotation = restBoneRotations[i];
        }

        void LateUpdate()
        {
            if (proceduralPose == 0 || poseVehicle == null) return;
            if (skeleton[0] != null)
                skeleton[0].localPosition = pelvisRest + Vector3.down *
                    (proceduralPose == 1 ? .08f + rideCrouch * .12f : .18f);
            if (proceduralPose == 1)
            {
                Vector3 leftGrip = poseVehicle.TransformPoint(new Vector3(.35f, .86f, .17f));
                Vector3 rightGrip = poseVehicle.TransformPoint(new Vector3(-.35f, .86f, .17f));
                Limb(7, 8, 9, leftGrip, transform.TransformPoint(new Vector3(.35f,.86f,.17f)));
                Limb(11, 12, 13, rightGrip, transform.TransformPoint(new Vector3(-.35f,.86f,.17f)));
                Limb(14, 15, 16, poseVehicle.TransformPoint(new Vector3(.045f,.10f,.12f)),
                    transform.TransformPoint(new Vector3(.13f,.46f,.40f)));
                Limb(17, 18, 19, poseVehicle.TransformPoint(new Vector3(-.045f,.10f,-.17f)),
                    transform.TransformPoint(new Vector3(-.13f,.46f,.20f)));
            }
            else
            {
                Limb(7, 8, 9, poseVehicle.TransformPoint(new Vector3(.25f,1.02f,.56f)),
                    transform.TransformPoint(new Vector3(.38f,.9f,.24f)));
                Limb(11, 12, 13, poseVehicle.TransformPoint(new Vector3(-.25f,1.02f,.56f)),
                    transform.TransformPoint(new Vector3(-.38f,.9f,.24f)));
                float type = rideCrouch;
                float py = type == 1 ? .36f + .13f * Mathf.Sin(pedalPhase) : .34f;
                float pz = type == 1 ? .10f + .13f * Mathf.Cos(pedalPhase) : .02f;
                Limb(14, 15, 16, poseVehicle.TransformPoint(new Vector3(.15f,py,pz)),
                    transform.TransformPoint(new Vector3(.22f,.62f,.35f)));
                Limb(17, 18, 19, poseVehicle.TransformPoint(new Vector3(-.15f,
                    type == 1 ? .72f-py : py, type == 1 ? .20f-pz : pz)),
                    transform.TransformPoint(new Vector3(-.22f,.62f,.35f)));
            }
        }

        void Limb(int upper, int lower, int end, Vector3 target, Vector3 hint)
        {
            Transform a = skeleton[upper], b = skeleton[lower], c = skeleton[end];
            if (a == null || b == null || c == null) return;
            Vector3 p = a.position, middle = b.position, tip = c.position;
            float l1 = Vector3.Distance(p, middle), l2 = Vector3.Distance(middle, tip);
            if (l1 < .01f || l2 < .01f) return;
            Vector3 axis = target - p;
            float d = Mathf.Clamp(axis.magnitude, Mathf.Abs(l1-l2)+.002f, l1+l2-.002f);
            if (axis.sqrMagnitude < 1e-8f) return;
            axis.Normalize();
            Vector3 bend = Vector3.ProjectOnPlane(hint-p, axis);
            if (bend.sqrMagnitude < 1e-6f) bend = Vector3.forward;
            bend.Normalize();
            float along = (l1*l1-l2*l2+d*d)/(2f*d);
            Vector3 elbow = p + axis*along + bend*Mathf.Sqrt(Mathf.Max(0f,l1*l1-along*along));
            Aim(a,b,elbow);
            Aim(b,c,p+axis*d);
        }

        static void Aim(Transform parent, Transform child, Vector3 target)
        {
            Vector3 from = child.position-parent.position;
            Vector3 to = target-parent.position;
            if (from.sqrMagnitude < 1e-8f || to.sqrMagnitude < 1e-8f) return;
            parent.rotation = Quaternion.FromToRotation(from,to) * parent.rotation;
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
            if (Animator == null && legacyAnimation != null && legacyAnimation[selected.name] != null)
            {
                legacyAnimation.Play(selected.name);
                currentImportedClip = selected.name;
                return true;
            }
            if (Animator == null)
            {
                animator = gameObject.AddComponent<Animator>();
                legacyPlaybackDisabled = legacyAnimation != null;
                if (legacyPlaybackDisabled) legacyAnimation.enabled = false;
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
            if (legacyAnimation != null && !legacyPlaybackDisabled) legacyAnimation.Stop();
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
            if (Animator == null)
            {
                bool hasLegacyState = false;
                if (legacyAnimation != null)
                    foreach (AnimationClip clip in clips)
                        if (clip != null && legacyAnimation[clip.name] != null) { hasLegacyState = true; break; }
                if (!hasLegacyState)
                {
                    animator = gameObject.AddComponent<Animator>();
                    legacyPlaybackDisabled = legacyAnimation != null;
                    if (legacyPlaybackDisabled) legacyAnimation.enabled = false;
                }
            }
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
