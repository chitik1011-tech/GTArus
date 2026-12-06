using UnityEngine;
using GTArus.Map;

namespace GTArus.Game
{
    [RequireComponent(typeof(Camera))]
    public sealed class StreetThirdPersonCamera : MonoBehaviour
    {
        [SerializeField] StreetPlayerController target;
        [SerializeField] StreetMapWorld mapWorld;
        [SerializeField] float footDistance = 3.9f;
        [SerializeField] float carDistance = 6.5f;
        [SerializeField] float smooth = 13f;
        Camera view;
        bool snap = true;

        public void Initialize(StreetPlayerController player, StreetMapWorld world)
        {
            target = player;
            mapWorld = world;
            view = GetComponent<Camera>();
            view.fieldOfView = 68f;
            view.nearClipPlane = .045f;
            view.farClipPlane = 230f;
            snap = true;
        }

        void LateUpdate()
        {
            if (target == null) return;
            if (view == null) view = GetComponent<Camera>();
            float yaw = target.Yaw * Mathf.Deg2Rad;
            float pitch = target.Pitch * Mathf.Deg2Rad;
            Vector3 focus = target.transform.position + Vector3.up * 1.5f;
            float distance = target.MountedVehicle != null &&
                target.MountedVehicle.Kind == StreetVehicleKind.Car ? carDistance : footDistance;
            float orbit = Mathf.Clamp(.13f - pitch, -.34f, .85f);
            Vector3 direction = new Vector3(-Mathf.Sin(yaw) * Mathf.Cos(orbit),
                Mathf.Sin(orbit), -Mathf.Cos(yaw) * Mathf.Cos(orbit));
            float safe = distance;
            RaycastHit[] hits = Physics.SphereCastAll(focus, .22f, direction, distance,
                ~0, QueryTriggerInteraction.Ignore);
            foreach (RaycastHit hit in hits)
            {
                if (hit.collider.transform.IsChildOf(target.transform)) continue;
                StreetVehicleController vehicle = target.MountedVehicle;
                if (vehicle != null && hit.collider.transform.IsChildOf(vehicle.transform)) continue;
                safe = Mathf.Min(safe, Mathf.Max(.35f, hit.distance - .28f));
            }
            Vector3 desired = focus + direction * safe;
            if (snap || (transform.position - desired).sqrMagnitude > 100f)
                transform.position = desired;
            else transform.position = Vector3.Lerp(transform.position, desired, 1f - Mathf.Exp(-smooth * Time.deltaTime));
            transform.rotation = Quaternion.LookRotation(focus - transform.position, Vector3.up);
            snap = false;
        }

        public void Snap() => snap = true;
    }
}
