using UnityEngine;

namespace GTArus.Game
{
    [RequireComponent(typeof(Rigidbody))]
    public sealed class StreetVehicleController : MonoBehaviour
    {
        [SerializeField] bool scooter;
        [SerializeField] bool traffic;
        [SerializeField] float maximumSpeed;
        [SerializeField] float acceleration = 4.2f;
        [SerializeField] float braking = 8f;
        Rigidbody body;
        float steer, throttle, brake, speed;
        bool playerControlled;

        public bool IsScooter => scooter;
        public bool IsTraffic => traffic;
        public bool IsPlayerControlled => playerControlled;
        public float Speed => speed;
        public float MaximumSpeed => maximumSpeed;
        public float Heading => transform.eulerAngles.y;

        public void Initialize(bool isScooter, bool isTraffic, float maxSpeed)
        {
            scooter = isScooter;
            traffic = isTraffic;
            maximumSpeed = maxSpeed;
            body = GetComponent<Rigidbody>();
            body.mass = scooter ? 85f : 1250f;
            body.drag = scooter ? .65f : .45f;
            body.angularDrag = 3.5f;
            body.interpolation = RigidbodyInterpolation.Interpolate;
            body.collisionDetectionMode = CollisionDetectionMode.ContinuousDynamic;
            body.constraints = RigidbodyConstraints.FreezeRotationX | RigidbodyConstraints.FreezeRotationZ;
            if (GetComponent<Collider>() == null)
            {
                var box = gameObject.AddComponent<BoxCollider>();
                box.size = scooter ? new Vector3(.65f, 1.25f, 1.55f) : new Vector3(1.8f, 1.45f, 4.1f);
                box.center = scooter ? new Vector3(0f, .62f, 0f) : new Vector3(0f, .68f, 0f);
            }
        }

        public void SetDriveInput(float steering, bool gas, bool brakeInput)
        {
            if (!playerControlled) return;
            steer = Mathf.Clamp(steering, -1f, 1f);
            throttle = gas ? 1f : 0f;
            brake = brakeInput ? 1f : 0f;
        }

        public void SetPlayerControlled(bool value)
        {
            playerControlled = value;
            traffic = false;
            steer = throttle = brake = 0f;
            if (body == null) body = GetComponent<Rigidbody>();
            body.isKinematic = false;
            if (!value) body.velocity = Vector3.zero;
        }

        void FixedUpdate()
        {
            if (!playerControlled || body == null || body.isKinematic) return;
            Vector3 planar = Vector3.ProjectOnPlane(body.velocity, Vector3.up);
            speed = planar.magnitude;
            float targetSpeed = brake > 0f ? 0f : throttle * maximumSpeed;
            float current = Vector3.Dot(planar, transform.forward);
            float next = Mathf.MoveTowards(current, targetSpeed,
                Time.fixedDeltaTime * (brake > 0f ? braking : throttle > 0f ? acceleration : 1.6f));
            Vector3 desired = transform.forward * next;
            body.velocity = new Vector3(desired.x, body.velocity.y, desired.z);
            float steeringRate = scooter ? 65f : 43f;
            float speedFactor = Mathf.Clamp(Mathf.Abs(next) / 2f, .18f, 1f);
            float yaw = -steer * steeringRate * speedFactor * Time.fixedDeltaTime;
            body.MoveRotation(body.rotation * Quaternion.Euler(0f, yaw, 0f));
            if (planar.sqrMagnitude < .04f && throttle <= 0f) body.velocity = new Vector3(0f, body.velocity.y, 0f);
        }

        public void SetTrafficKinematic(bool value)
        {
            if (body == null) body = GetComponent<Rigidbody>();
            body.isKinematic = value;
            traffic = value;
        }

        public void SetTrafficPose(Vector3 position, float heading, float trafficSpeed)
        {
            if (body == null) body = GetComponent<Rigidbody>();
            speed = trafficSpeed;
            Quaternion rotation = Quaternion.Euler(0f, heading, 0f);
            if (body.isKinematic)
            {
                body.position = position;
                body.rotation = rotation;
            }
            else
            {
                transform.SetPositionAndRotation(position, rotation);
            }
        }

        void OnCollisionEnter(Collision collision)
        {
            StreetPlayerController player = FindFirstObjectByType<StreetPlayerController>();
            if (player == null) return;
            Vector3 impulse = collision.relativeVelocity;
            bool hitPlayer = collision.collider.GetComponentInParent<StreetPlayerController>() != null;
            if (playerControlled)
            {
                if (impulse.magnitude > 5f) player.ApplyVehicleImpact(this, impulse);
            }
            else if (hitPlayer && impulse.magnitude > 5f)
            {
                player.ApplyImpact(impulse);
            }
        }
    }
}
