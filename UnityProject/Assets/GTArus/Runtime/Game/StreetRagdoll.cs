using UnityEngine;
using GTArus.Assets;
using GTArus.Map;

namespace GTArus.Game
{
    /// <summary>
    /// Verlet ragdoll port of StreetRagdoll.java. Uses the original named GLB skeleton,
    /// fixed anatomical bone lengths, shoulder/hip braces and map-aware ground contacts.
    /// No replacement mannequin or generated skeleton is used.
    /// </summary>
    public sealed class StreetRagdoll
    {
        static readonly string[] Names =
        {
            "pelvis","spine_01","spine_02","spine_03","neck_01","head",
            "clavicle_l","upperarm_l","lowerarm_l","hand_l",
            "clavicle_r","upperarm_r","lowerarm_r","hand_r",
            "thigh_l","calf_l","foot_l","thigh_r","calf_r","foot_r"
        };
        static readonly int[] Parent =
        { -1,0,1,2,3,4,3,6,7,8,3,10,11,12,0,14,15,0,17,18 };
        static readonly int[] Child =
        { 1,2,3,4,5,-1,7,8,9,-1,11,12,13,-1,15,16,-1,18,19,-1 };
        static readonly int[,] Braces =
        { {6,10},{7,11},{14,17},{6,0},{10,0},{7,4},{11,4},{3,14},{3,17} };

        readonly StreetActor actor;
        readonly StreetMapData map;
        readonly Transform[] bones = new Transform[20];
        readonly Vector3[] points = new Vector3[20];
        readonly Vector3[] previous = new Vector3[20];
        readonly Vector3[] rest = new Vector3[20];
        readonly Quaternion[] restRotation = new Quaternion[20];
        readonly Vector3[] localPosition = new Vector3[20];
        readonly Quaternion[] localRotation = new Quaternion[20];
        readonly Vector3[] localScale = new Vector3[20];
        readonly float[] lengths = new float[20];
        readonly float[] braces = new float[9];
        readonly Animator animator;
        readonly Animation[] legacyAnimations;
        readonly bool[] legacyWasEnabled;
        bool restored;

        StreetRagdoll(StreetActor source, StreetMapData city, Vector3 impulse, float spin)
        {
            actor = source;
            map = city;
            animator = source.Animator;
            legacyAnimations = source.GetComponentsInChildren<Animation>(true);
            legacyWasEnabled = new bool[legacyAnimations.Length];
            for (int i = 0; i < legacyAnimations.Length; i++)
            {
                legacyWasEnabled[i] = legacyAnimations[i].enabled;
            }
            for (int i = 0; i < Names.Length; i++)
            {
                bones[i] = FindDeep(source.transform, Names[i]);
                if (bones[i] == null) throw new MissingReferenceException("Original GLB skeleton bone missing: " + Names[i]);
                points[i] = rest[i] = bones[i].position;
                previous[i] = points[i] - new Vector3(impulse.x, impulse.y + (i % 4) * .13f, impulse.z) / 90f;
                restRotation[i] = bones[i].rotation;
                localPosition[i] = bones[i].localPosition;
                localRotation[i] = bones[i].localRotation;
                localScale[i] = bones[i].localScale;
                if (Parent[i] >= 0) lengths[i] = Mathf.Max(.018f, Vector3.Distance(points[i], points[Parent[i]]));
            }
            for (int i = 0; i < braces.Length; i++)
                braces[i] = Vector3.Distance(points[Braces[i, 0]], points[Braces[i, 1]]);
            for (int i = 0; i < legacyAnimations.Length; i++)
                legacyAnimations[i].enabled = false;
            if (animator != null) animator.enabled = false;
            float modelSpin = spin * .32f;
            for (int i = 0; i < points.Length; i++)
            {
                float bias = i == 0 || i == 3 ? 0f : (i % 3 - 1) * modelSpin;
                previous[i] -= new Vector3(bias, 0f, -bias) / 90f;
            }
        }

        public static bool TryCreate(StreetActor actor, StreetMapData map, Vector3 impulse,
            float spin, out StreetRagdoll ragdoll)
        {
            ragdoll = null;
            if (actor == null) return false;
            try
            {
                ragdoll = new StreetRagdoll(actor, map, impulse, spin);
                return true;
            }
            catch (MissingReferenceException exception)
            {
                Debug.LogWarning("GTArus original skeleton does not expose the complete ragdoll bone set: " + exception.Message);
                return false;
            }
        }

        public Vector3 Center => points[0];
        public Vector3 Head => points[5];

        public void Step(float dt)
        {
            if (restored) return;
            for (int i = 0; i < points.Length; i++)
            {
                Vector3 current = points[i];
                Vector3 displacement = (current - previous[i]) * .989f;
                previous[i] = current;
                points[i] += displacement + Vector3.down * (9.81f * dt * dt);
            }

            for (int iteration = 0; iteration < 9; iteration++)
            {
                for (int i = 1; i < points.Length; i++) Constrain(Parent[i], i, lengths[i], 1f);
                for (int i = 0; i < braces.Length; i++) Constrain(Braces[i, 0], Braces[i, 1], braces[i], .8f);
                for (int i = 0; i < points.Length; i++)
                {
                    float floor = Radius(i) + .08f;
                    if (points[i].y < floor)
                    {
                        points[i].y = floor;
                        previous[i].y = floor + (previous[i].y - floor) * -.10f;
                        previous[i].x = Mathf.Lerp(previous[i].x, points[i].x, .36f);
                        previous[i].z = Mathf.Lerp(previous[i].z, points[i].z, .36f);
                    }
                    if (map != null &&
                        (map.IsBlocked(points[i].x, points[i].z, Radius(i)) ||
                         (map.IsInWater(points[i].x, points[i].z, Radius(i)) &&
                          !map.IsOnBridge(points[i].x, points[i].z, Radius(i)))))
                    {
                        points[i].x = previous[i].x;
                        points[i].z = previous[i].z;
                    }
                }
            }
            ApplyPose();
        }

        void Constrain(int a, int b, float target, float stiffness)
        {
            Vector3 delta = points[b] - points[a];
            float distance = delta.magnitude;
            if (distance < .00001f) return;
            Vector3 correction = delta * ((distance - target) / distance * .5f * stiffness);
            points[a] += correction;
            points[b] -= correction;
        }

        void ApplyPose()
        {
            for (int i = 0; i < bones.Length; i++)
            {
                int child = Child[i];
                Vector3 originalDirection = child >= 0 ? rest[child] - rest[i] :
                    Parent[i] >= 0 ? rest[i] - rest[Parent[i]] : Vector3.up;
                Vector3 simulatedDirection = child >= 0 ? points[child] - points[i] :
                    Parent[i] >= 0 ? points[i] - points[Parent[i]] : Vector3.up;
                Quaternion delta = originalDirection.sqrMagnitude > 1e-8f && simulatedDirection.sqrMagnitude > 1e-8f
                    ? Quaternion.FromToRotation(originalDirection, simulatedDirection) : Quaternion.identity;
                bones[i].position = points[i];
                bones[i].rotation = delta * restRotation[i];
            }
        }

        public void Restore()
        {
            if (restored) return;
            restored = true;
            for (int i = 0; i < bones.Length; i++)
            {
                if (bones[i] == null) continue;
                bones[i].localPosition = localPosition[i];
                bones[i].localRotation = localRotation[i];
                bones[i].localScale = localScale[i];
            }
            if (animator != null) animator.enabled = true;
            for (int i = 0; i < legacyAnimations.Length; i++)
                if (legacyAnimations[i] != null) legacyAnimations[i].enabled = legacyWasEnabled[i];
        }

        static float Radius(int index)
            => index == 5 ? .13f : index == 0 || index == 3 ? .15f :
               index == 9 || index == 13 ? .055f : .075f;

        static Transform FindDeep(Transform root, string name)
        {
            if (string.Equals(root.name, name, System.StringComparison.OrdinalIgnoreCase)) return root;
            for (int i = 0; i < root.childCount; i++)
            {
                Transform found = FindDeep(root.GetChild(i), name);
                if (found != null) return found;
            }
            return null;
        }
    }
}
