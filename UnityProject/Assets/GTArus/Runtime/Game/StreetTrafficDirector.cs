using System.Collections;
using System.Collections.Generic;
using UnityEngine;
using GTArus.Assets;
using GTArus.Map;

namespace GTArus.Game
{
    /// <summary>
    /// Ports the original StreetGame realWorld population: 34 road vehicles and 100
    /// pedestrians. Simulation is fixed-rate and visual/Animator work is distance culled.
    /// </summary>
    public sealed class StreetTrafficDirector : MonoBehaviour
    {
        sealed class CarAgent
        {
            public StreetVehicleController Vehicle;
            public StreetMapData.Road Road;
            public float Distance, Side, Speed;
            public bool Forward, RecoveryReversed;
            public float Stuck;
            public Renderer[] Renderers;
        }

        sealed class WalkerAgent
        {
            public GameObject Root;
            public StreetActor Actor;
            public StreetMapData.Road Road;
            public float Distance, Speed, Wait;
            public bool Forward;
            public Renderer[] Renderers;
            public Animator Animator;
            public CapsuleCollider Collider;
            public StreetRagdoll Ragdoll;
            public float FallTimer;
        }

        readonly List<CarAgent> cars = new List<CarAgent>(34);
        readonly List<WalkerAgent> walkers = new List<WalkerAgent>(100);
        readonly Dictionary<StreetActor, WalkerAgent> walkerByActor = new Dictionary<StreetActor, WalkerAgent>(100);
        StreetMapData map;
        StreetAssetCatalog assets;
        Transform player;
        System.Random random = new System.Random(73129);
        float tick;

        public int TrafficVehicleCount => cars.Count;
        public int PedestrianCount => walkers.Count;

        public void Initialize(StreetMapData city, StreetAssetCatalog catalog, Transform playerTransform)
        {
            map = city;
            assets = catalog;
            player = playerTransform;
            if (map == null || assets == null || player == null)
                throw new System.ArgumentException("Traffic requires the original Arzamas map, asset catalogue and player.");

            StartCoroutine(SpawnOriginalPopulation());
        }

        IEnumerator SpawnOriginalPopulation()
        {
            GameObject sedan = assets.Require("sedan");
            for (int i = 0; i < 34; i++)
            {
                GameObject instance = Instantiate(sedan, Vector3.zero, Quaternion.identity, transform);
                instance.name = "Arzamas_Traffic_" + i;
                StreetVehicleController controller = instance.GetComponent<StreetVehicleController>();
                if (controller == null) controller = instance.AddComponent<StreetVehicleController>();
                controller.Initialize(StreetVehicleKind.Car, true, 5.2f);
                controller.SetMap(map);
                controller.SetTrafficKinematic(true);
                var agent = new CarAgent
                {
                    Vehicle = controller,
                    Renderers = instance.GetComponentsInChildren<Renderer>(true)
                };
                cars.Add(agent);
                SpawnCar(agent, true);
                if ((i + 1) % 2 == 0) yield return null;
            }

            for (int i = 0; i < 100; i++)
            {
                bool womanActor = i % 7 == 0;
                GameObject prefab = womanActor ? assets.Get("woman") : assets.Require("human");
                if (prefab == null) prefab = assets.Require("human");
                GameObject instance = Instantiate(prefab, Vector3.zero, Quaternion.identity, transform);
                instance.name = "Arzamas_Pedestrian_" + i;
                StreetActor actor = instance.GetComponent<StreetActor>();
                if (actor == null) actor = instance.AddComponent<StreetActor>();
                actor.SetImportedClips(assets.GetActorAnimations(womanActor));
                Color[] shirts = { new Color(.32f,.56f,.78f), new Color(.80f,.58f,.32f),
                                   new Color(.35f,.48f,.31f), new Color(.68f,.40f,.50f) };
                actor.SetClothingTint(shirts[i % shirts.Length], shirts[(i + 2) % shirts.Length]);
                actor.PlayBestClip("walk", "walking", "locomotion");
                CapsuleCollider pedestrianCollider = instance.GetComponent<CapsuleCollider>();
                if (pedestrianCollider == null) pedestrianCollider = instance.AddComponent<CapsuleCollider>();
                pedestrianCollider.height = 1.72f;
                pedestrianCollider.radius = .29f;
                pedestrianCollider.center = new Vector3(0f, .86f, 0f);
                var agent = new WalkerAgent
                {
                    Root = instance,
                    Actor = actor,
                    Renderers = instance.GetComponentsInChildren<Renderer>(true),
                    Animator = actor.Animator,
                    Collider = pedestrianCollider,
                    Speed = womanActor ? .65f + (float)random.NextDouble() * .22f :
                                          1.04f + (float)random.NextDouble() * .48f
                };
                walkers.Add(agent);
                walkerByActor[actor] = agent;
                SpawnWalker(agent, true);
                if ((i + 1) % 4 == 0) yield return null;
            }
            Debug.Log($"GTArus AI ready: {cars.Count} original-model traffic cars, {walkers.Count} skinned pedestrians.");
        }

        void Update()
        {
            if (map == null || player == null) return;
            tick += Time.deltaTime;
            UpdateRagdolls(Mathf.Min(Time.deltaTime, .05f));
            if (tick >= 1f / 10f)
            {
                float dt = Mathf.Min(tick, .2f);
                tick = 0f;
                SimulateCars(dt);
                SimulateWalkers(dt);
            }
            UpdateVisibility();
        }

        void SpawnCar(CarAgent agent, bool initial)
        {
            agent.Vehicle.gameObject.SetActive(true);
            if (map.DriveRoads.Count == 0) throw new System.InvalidOperationException("Arzamas map has no drivable roads.");
            for (int attempt = 0; attempt < 50; attempt++)
            {
                StreetMapData.Road road = map.DriveRoads[random.Next(map.DriveRoads.Count)];
                bool forward = random.Next(2) == 0;
                float distance = road.Length * (.1f + (float)random.NextDouble() * .8f);
                float side = (forward ? 1f : -1f) * road.Width * .20f;
                Vector3 p = road.Point(distance, side);
                float playerDistance = (p - player.position).sqrMagnitude;
                if (playerDistance < (initial ? 25f * 25f : 20f * 20f) ||
                    playerDistance > 150f * 150f ||
                    map.IsBlocked(p.x, p.z, 1.05f) || map.IsInWater(p.x, p.z, 1f)) continue;
                bool crowded = false;
                foreach (CarAgent other in cars)
                    if (other != agent && other.Road != null &&
                        (other.Vehicle.transform.position - p).sqrMagnitude < 8f * 8f)
                    { crowded = true; break; }
                if (crowded) continue;
                agent.Road = road;
                agent.Distance = distance;
                agent.Side = side;
                agent.Forward = forward;
                agent.Speed = 4f;
                agent.Stuck = 0f;
                agent.RecoveryReversed = false;
                agent.Vehicle.SetTrafficPose(p, road.Heading + (forward ? 0f : 180f), agent.Speed);
                return;
            }
            agent.Road = null;
            agent.Vehicle.gameObject.SetActive(false);
        }

        void SpawnWalker(WalkerAgent agent, bool initial)
        {
            if (agent.Ragdoll != null) agent.Ragdoll.Restore();
            agent.Ragdoll = null;
            agent.FallTimer = 0f;
            if (agent.Collider != null) agent.Collider.enabled = true;
            agent.Root.SetActive(true);
            for (int attempt = 0; attempt < 70; attempt++)
            {
                if (map.WalkRoads.Count == 0) break;
                StreetMapData.Road road = map.WalkRoads[random.Next(map.WalkRoads.Count)];
                float distance = road.Length * (float)random.NextDouble();
                Vector3 p = road.Point(distance, 0f);
                float playerDistance = (p - player.position).sqrMagnitude;
                if (playerDistance < 64f * 64f ||
                    playerDistance > 105f * 105f || !map.IsWalkable(p.x, p.z)) continue;
                agent.Road = road;
                agent.Distance = distance;
                agent.Forward = random.Next(2) == 0;
                agent.Wait = (float)random.NextDouble() * 1.2f;
                agent.Root.transform.SetPositionAndRotation(p,
                    Quaternion.Euler(0f, road.Heading + (agent.Forward ? 0f : 180f), 0f));
                agent.Root.SetActive(true);
                return;
            }
            agent.Road = null;
            agent.Root.SetActive(false);
        }

        void SimulateCars(float dt)
        {
            foreach (CarAgent car in cars)
            {
                if (!car.Vehicle.IsTraffic || car.Vehicle.IsPlayerControlled) continue;
                if (car.Road == null) { SpawnCar(car, false); continue; }
                Vector3 position = car.Vehicle.transform.position;
                if ((position - player.position).sqrMagnitude > 210f * 210f)
                {
                    SpawnCar(car, false);
                    continue;
                }
                float target = car.Road.Width < 4.2f ? 2.5f : 5.2f;
                Vector3 forward = car.Vehicle.transform.forward;
                foreach (CarAgent other in cars)
                {
                    if (other == car || other.Road == null) continue;
                    Vector3 delta = other.Vehicle.transform.position - position;
                    float along = Vector3.Dot(delta, forward);
                    float lateral = Mathf.Abs(Vector3.Dot(delta, car.Vehicle.transform.right));
                    if (along > 0f && along < 10f && lateral < 1.6f)
                        target = Mathf.Min(target, Mathf.Max(0f, (along - 3.5f) * 1.6f));
                }
                foreach (WalkerAgent walker in walkers)
                {
                    if (walker.Road == null) continue;
                    Vector3 delta = walker.Root.transform.position - position;
                    float along = Vector3.Dot(delta, forward);
                    if (along > 0f && along < 7f && Mathf.Abs(Vector3.Dot(delta, car.Vehicle.transform.right)) < 1.1f)
                        target = Mathf.Min(target, Mathf.Max(0f, (along - 2f) * 1.2f));
                }
                car.Speed = Mathf.MoveTowards(car.Speed, target, dt * (target < car.Speed ? 8f : 3f));
                float nextDistance = car.Distance + (car.Forward ? 1f : -1f) * car.Speed * dt;
                if (nextDistance < 0f || nextDistance > car.Road.Length)
                {
                    StreetMapData.Road next = map.FindConnectedRoad(car.Road, car.Forward, true, out bool direction);
                    if (next == null || next == car.Road) { car.Forward = !car.Forward; car.Speed = 0f; }
                    else
                    {
                        car.Road = next;
                        car.Forward = direction;
                        car.Distance = direction ? 0f : next.Length;
                        car.Side = (direction ? 1f : -1f) * Mathf.Max(.55f, next.Width * .20f);
                    }
                    continue;
                }
                Vector3 destination = car.Road.Point(nextDistance, car.Side);
                if (car.Speed > 1.8f)
                {
                    foreach (WalkerAgent walker in walkers)
                    {
                        if (walker.FallTimer > 0f || walker.Road == null) continue;
                        if ((walker.Root.transform.position - destination).sqrMagnitude > 1.05f * 1.05f) continue;
                        Vector3 direction = destination - position;
                        if (direction.sqrMagnitude > .0001f)
                            TryHitWalker(walker.Actor, direction.normalized * Mathf.Min(3.2f, car.Speed * .48f));
                        car.Speed *= .68f;
                        break;
                    }
                }
                bool obstructed = target < .06f ||
                    map.IsBlocked(destination.x, destination.z, 1.05f) ||
                    map.IsInWater(destination.x, destination.z, 1f);
                if (car.Speed > .08f && !obstructed)
                {
                    car.Distance = nextDistance;
                    float desiredHeading = Mathf.Atan2(destination.x - position.x, destination.z - position.z) * Mathf.Rad2Deg;
                    float heading = Mathf.MoveTowardsAngle(car.Vehicle.Heading, desiredHeading, 100f * dt);
                    car.Vehicle.SetTrafficPose(destination, heading, car.Speed);
                    car.Stuck = 0f;
                    car.RecoveryReversed = false;
                }
                else
                {
                    car.Stuck += dt;
                    car.Speed = Mathf.MoveTowards(car.Speed, 0f, dt * 8f);
                    if (car.Stuck > 2.2f)
                    {
                        float lane = Mathf.Clamp(car.Road.Width * .18f, .9f, 1.7f);
                        float targetSide = car.Side >= 0f ? -lane : lane;
                        float side = Mathf.MoveTowards(car.Side, targetSide, dt * 1.25f);
                        Vector3 shifted = car.Road.Point(car.Distance, side);
                        if (Mathf.Abs(side - car.Side) > .001f &&
                            !map.IsBlocked(shifted.x, shifted.z, .95f) &&
                            !map.IsInWater(shifted.x, shifted.z, .9f) &&
                            !TrafficVehicleNear(car, shifted, 2.5f))
                        {
                            car.Side = side;
                            car.Vehicle.SetTrafficPose(shifted,
                                Mathf.MoveTowardsAngle(car.Vehicle.Heading,
                                    car.Road.Heading + (car.Forward ? 0f : 180f), 120f * dt), .65f);
                            car.Speed = Mathf.Max(car.Speed, .65f);
                        }
                    }
                    if (car.Stuck > 8f && (position - player.position).sqrMagnitude > 85f * 85f)
                        SpawnCar(car, false);
                    else if (car.Stuck > 8f && !car.RecoveryReversed)
                    {
                        car.Forward = !car.Forward;
                        car.RecoveryReversed = true;
                        car.Speed = 0f;
                        car.Stuck = 0f;
                    }
                }
            }
        }

        bool TrafficVehicleNear(CarAgent self, Vector3 position, float radius)
        {
            float limit = radius * radius;
            foreach (CarAgent other in cars)
                if (other != self && other.Road != null && other.Vehicle.IsTraffic &&
                    (other.Vehicle.transform.position - position).sqrMagnitude < limit) return true;
            return false;
        }

        void SimulateWalkers(float dt)
        {
            foreach (WalkerAgent walker in walkers)
            {
                if (walker.FallTimer > 0f) continue;
                if (walker.Road == null) { SpawnWalker(walker, false); continue; }
                if ((walker.Root.transform.position - player.position).sqrMagnitude > 145f * 145f)
                {
                    SpawnWalker(walker, false);
                    continue;
                }
                if (walker.Wait > 0f) { walker.Wait -= dt; continue; }
                float nextDistance = walker.Distance + (walker.Forward ? 1f : -1f) * walker.Speed * dt;
                if (nextDistance < 0f || nextDistance > walker.Road.Length)
                {
                    StreetMapData.Road next = map.FindConnectedRoad(walker.Road, walker.Forward, false, out bool direction);
                    if (next == null || next == walker.Road) { walker.Forward = !walker.Forward; walker.Wait = .4f; }
                    else { walker.Road = next; walker.Forward = direction; walker.Distance = direction ? 0f : next.Length; }
                    continue;
                }
                Vector3 p = walker.Road.Point(nextDistance, 0f);
                if (map.IsWalkable(p.x, p.z))
                {
                    walker.Distance = nextDistance;
                    Vector3 old = walker.Root.transform.position;
                    Vector3 delta = p - old;
                    float heading = delta.sqrMagnitude > .0001f ? Mathf.Atan2(delta.x, delta.z) * Mathf.Rad2Deg :
                        walker.Road.Heading + (walker.Forward ? 0f : 180f);
                    walker.Root.transform.SetPositionAndRotation(p, Quaternion.Euler(0f, heading, 0f));
                }
                else walker.Forward = !walker.Forward;
            }
        }

        public bool TryHitWalker(StreetActor actor, Vector3 impulse)
        {
            if (actor == null || impulse.magnitude < 1.2f ||
                !walkerByActor.TryGetValue(actor, out WalkerAgent walker) || walker.FallTimer > 0f)
                return false;
            walker.FallTimer = 3f;
            if (walker.Collider != null) walker.Collider.enabled = false;
            if (!StreetRagdoll.TryCreate(actor, map, impulse, .65f, out walker.Ragdoll))
                actor.PlayBestClip("fall", "hit", "stumble");
            StreetValeraDirector valera = FindFirstObjectByType<StreetValeraDirector>();
            valera?.NotifyPedestrianKnockedDown(actor);
            return true;
        }

        void UpdateRagdolls(float dt)
        {
            foreach (WalkerAgent walker in walkers)
            {
                if (walker.FallTimer <= 0f) continue;
                walker.FallTimer = Mathf.Max(0f, walker.FallTimer - dt);
                walker.Ragdoll?.Step(dt);
                if (walker.FallTimer > 0f) continue;
                Vector3 recovery = walker.Ragdoll != null
                    ? walker.Ragdoll.Center : walker.Root.transform.position;
                walker.Ragdoll?.Restore();
                walker.Ragdoll = null;
                walker.Root.transform.position = new Vector3(recovery.x, 0f, recovery.z);
                if (walker.Collider != null) walker.Collider.enabled = true;
                walker.Road = map.FindNearestRoad(recovery.x, recovery.z, false, 10f);
                if (walker.Road == null) { SpawnWalker(walker, false); continue; }
                walker.Distance = Mathf.Clamp((recovery.x - walker.Road.X) * walker.Road.Dx +
                    (recovery.z - walker.Road.Z) * walker.Road.Dz, 0f, walker.Road.Length);
                walker.Forward = true;
                walker.Wait = .4f;
                walker.Actor.PlayBestClip("walk", "walking", "locomotion");
            }
        }

        void UpdateVisibility()
        {
            Vector3 origin = player.position;
            foreach (WalkerAgent walker in walkers)
            {
                if (walker.Road == null) continue;
                float distance = (walker.Root.transform.position - origin).sqrMagnitude;
                bool visible = distance < 125f * 125f;
                foreach (Renderer renderer in walker.Renderers)
                    if (renderer != null && renderer.enabled != visible) renderer.enabled = visible;
                if (walker.Animator != null) walker.Animator.enabled = distance < 65f * 65f;
            }
            foreach (CarAgent car in cars)
            {
                if (car.Road == null) continue;
                bool visible = (car.Vehicle.transform.position - origin).sqrMagnitude < 190f * 190f;
                foreach (Renderer renderer in car.Renderers)
                    if (renderer != null && renderer.enabled != visible) renderer.enabled = visible;
            }
        }
    }
}
