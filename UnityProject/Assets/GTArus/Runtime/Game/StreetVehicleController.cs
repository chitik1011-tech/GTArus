using System;
using UnityEngine;
using GTArus.Map;

namespace GTArus.Game
{
    public enum StreetVehicleKind { Car, Scooter, Bicycle, Pitbike }

    [RequireComponent(typeof(Rigidbody))]
    public sealed class StreetVehicleController : MonoBehaviour
    {
        [SerializeField] StreetVehicleKind kind = StreetVehicleKind.Car;
        [SerializeField] bool scooter;
        [SerializeField] bool traffic;
        [SerializeField] float maximumSpeed;
        [SerializeField] float acceleration = 4.2f;
        [SerializeField] float braking = 8f;
        Rigidbody body;
        StreetMapData map;
        float steer, throttle, brake, speed, leanInput, wheelieAngle, wheelieTime;
        bool playerControlled, airborne, pendingScooterHop, hopHasLeftGround;
        public event Action<int> ScooterTrickLanded;

        public StreetVehicleKind Kind => kind;
        public bool IsScooter => scooter;
        public bool IsMotorcycle => kind == StreetVehicleKind.Pitbike;
        public bool IsTraffic => traffic;
        public bool IsPlayerControlled => playerControlled;
        public float Speed => speed;
        public float MaximumSpeed => maximumSpeed;
        public float WheelieAngle => wheelieAngle;
        public float Heading => transform.eulerAngles.y;

        public void SetMap(StreetMapData city) => map = city;

        public void Initialize(bool isScooter, bool isTraffic, float maxSpeed)
            => Initialize(isScooter ? StreetVehicleKind.Scooter : StreetVehicleKind.Car, isTraffic, maxSpeed);

        public void Initialize(StreetVehicleKind vehicleKind, bool isTraffic, float maxSpeed)
        {
            kind = vehicleKind;
            scooter = kind == StreetVehicleKind.Scooter;
            traffic = isTraffic;
            maximumSpeed = maxSpeed;
            body = GetComponent<Rigidbody>();
            body.mass = kind == StreetVehicleKind.Car ? 1250f :
                        kind == StreetVehicleKind.Bicycle ? 18f :
                        kind == StreetVehicleKind.Pitbike ? 110f : 85f;
            body.drag = kind == StreetVehicleKind.Car ? .45f :
                        kind == StreetVehicleKind.Bicycle ? 1.15f : .65f;
            body.angularDrag = 3.5f;
            body.interpolation = RigidbodyInterpolation.Interpolate;
            body.collisionDetectionMode = CollisionDetectionMode.ContinuousDynamic;
            bool twoWheeler = kind != StreetVehicleKind.Car;
            body.constraints = twoWheeler ? RigidbodyConstraints.FreezeRotationZ :
                RigidbodyConstraints.FreezeRotationX | RigidbodyConstraints.FreezeRotationZ;
            body.centerOfMass = kind == StreetVehicleKind.Car ? new Vector3(0f, -.28f, 0f) :
                kind == StreetVehicleKind.Bicycle ? new Vector3(0f, -.12f, 0f) : new Vector3(0f, -.18f, 0f);
            if (GetComponent<Collider>() == null)
            {
                var box = gameObject.AddComponent<BoxCollider>();
                box.size = kind == StreetVehicleKind.Car ? new Vector3(1.8f, 1.45f, 4.1f) :
                    kind == StreetVehicleKind.Bicycle ? new Vector3(.55f, 1.05f, 1.8f) :
                    kind == StreetVehicleKind.Pitbike ? new Vector3(.78f, 1.3f, 1.9f) :
                    new Vector3(.65f, 1.25f, 1.55f);
                box.center = kind == StreetVehicleKind.Car ? new Vector3(0f, .68f, 0f) :
                    kind == StreetVehicleKind.Bicycle ? new Vector3(0f, .52f, 0f) :
                    kind == StreetVehicleKind.Pitbike ? new Vector3(0f, .65f, 0f) :
                    new Vector3(0f, .62f, 0f);
            }
        }

        public void SetDriveInput(float steering, bool gas, bool brakeInput, float lean = 0f)
        {
            if (!playerControlled) return;
            steer = Mathf.Clamp(steering, -1f, 1f);
            throttle = gas ? 1f : 0f;
            brake = brakeInput ? 1f : 0f;
            leanInput = Mathf.Clamp(lean, -1f, 1f);
        }

        public bool TryHop()
        {
            if (!playerControlled || !scooter || body == null || airborne) return false;
            if (!Physics.Raycast(transform.position + Vector3.up * .25f, Vector3.down, .48f,
                ~0, QueryTriggerInteraction.Ignore)) return false;
            body.AddForce(Vector3.up * (body.mass * 5.5f), ForceMode.Impulse);
            airborne = true;
            pendingScooterHop = true;
            hopHasLeftGround = false;
            return true;
        }

        public void SetPlayerControlled(bool value)
        {
            playerControlled = value;
            traffic = false;
            steer = throttle = brake = leanInput = 0f;
            if (body == null) body = GetComponent<Rigidbody>();
            body.isKinematic = false;
            if (!value)
            {
                body.velocity = Vector3.zero;
                wheelieAngle = wheelieTime = 0f;
                airborne = pendingScooterHop = hopHasLeftGround = false;
                body.rotation = Quaternion.Euler(0f, body.rotation.eulerAngles.y, 0f);
            }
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
            Vector3 predicted = body.position + transform.forward * next * Time.fixedDeltaTime;
            float collisionRadius = scooter || kind == StreetVehicleKind.Pitbike ? .42f :
                kind == StreetVehicleKind.Bicycle ? .32f : 1.05f;
            if (map != null && (map.IsBlocked(predicted.x, predicted.z, collisionRadius) ||
                (map.IsInWater(predicted.x, predicted.z, collisionRadius) &&
                 !map.IsOnBridge(predicted.x, predicted.z, collisionRadius))))
            {
                next = Mathf.MoveTowards(current, 0f, Time.fixedDeltaTime * braking);
            }
            Vector3 desired = transform.forward * next;
            body.velocity = new Vector3(desired.x, body.velocity.y, desired.z);
            float steeringRate = scooter ? 65f : kind == StreetVehicleKind.Bicycle ? 80f :
                kind == StreetVehicleKind.Pitbike ? 60f : 43f;
            float speedFactor = Mathf.Clamp(Mathf.Abs(next) / 2f, .18f, 1f);
            float yaw = -steer * steeringRate * speedFactor * Time.fixedDeltaTime;
            bool grounded = Physics.Raycast(transform.position + Vector3.up * .25f, Vector3.down, .48f,
                ~0, QueryTriggerInteraction.Ignore);
            float targetWheelie = scooter && grounded && next > .75f && leanInput < -.48f
                ? Mathf.Lerp(23f, 43f, Mathf.InverseLerp(.48f, 1f, -leanInput)) : 0f;
            wheelieAngle = Mathf.MoveTowards(wheelieAngle, targetWheelie,
                Time.fixedDeltaTime * (targetWheelie > wheelieAngle ? 70f : 100f));
            if (targetWheelie > 16f) wheelieTime += Time.fixedDeltaTime;
            else if (wheelieTime > 0f)
            {
                if (wheelieTime > .5f) ScooterTrickLanded?.Invoke(Mathf.RoundToInt(wheelieTime * 120f));
                wheelieTime = 0f;
            }
            body.MoveRotation(Quaternion.Euler(-wheelieAngle, body.rotation.eulerAngles.y + yaw, 0f));
            if (pendingScooterHop && !grounded) hopHasLeftGround = true;
            if (airborne && grounded && (!pendingScooterHop || hopHasLeftGround))
            {
                airborne = false;
                if (pendingScooterHop) ScooterTrickLanded?.Invoke(100);
                pendingScooterHop = false;
                hopHasLeftGround = false;
            }
            else if (!grounded) airborne = true;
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
            StreetActor pedestrian = collision.collider.GetComponentInParent<StreetActor>();
            bool hitPedestrian = pedestrian != null;
            if (hitPedestrian && impulse.magnitude > 1.8f)
            {
                StreetTrafficDirector traffic = FindFirstObjectByType<StreetTrafficDirector>();
                if (traffic != null) traffic.TryHitWalker(pedestrian, transform.forward * Mathf.Min(3.2f, impulse.magnitude * .48f));
            }
            bool hitPlayer = collision.collider.GetComponentInParent<StreetPlayerController>() != null;
            StreetVehicleController hitVehicle = collision.collider.GetComponentInParent<StreetVehicleController>();
            if (playerControlled)
            {
                if (scooter && impulse.magnitude > 5f &&
                    (!hitPedestrian || (speed > 4.1f && wheelieAngle > 28f)))
                    player.ApplyVehicleImpact(this, impulse);
            }
            else if (hitPlayer && impulse.magnitude > 5f)
            {
                player.ApplyImpact(impulse);
            }
            else if (hitVehicle != null && player.MountedVehicle == hitVehicle && impulse.magnitude > 5f)
            {
                player.ApplyVehicleImpact(hitVehicle, impulse);
            }
        }
    }
}
