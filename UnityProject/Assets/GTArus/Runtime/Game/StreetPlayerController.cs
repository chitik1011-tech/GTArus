using System;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.EnhancedTouch;
using System.Collections.Generic;
using GTArus.Assets;
using GTArus.Map;
using GTArus.Save;
using Touch = UnityEngine.InputSystem.EnhancedTouch.Touch;

namespace GTArus.Game
{
    [RequireComponent(typeof(CharacterController))]
    public sealed class StreetPlayerController : MonoBehaviour
    {
        public const float OriginalWalkSpeed = 1.25f;
        public const float OriginalJumpVelocity = 4.3f;
        [SerializeField] StreetActor actor;
        [SerializeField] StreetMapWorld mapWorld;
        [SerializeField] float walkSpeed = OriginalWalkSpeed;
        [SerializeField] float runSpeed = 2.8f;
        [SerializeField] float jumpVelocity = OriginalJumpVelocity;
        [SerializeField] float gravity = 12f;

        CharacterController body;
        StreetMapData map;
        StreetVehicleController mounted;
        Vector3 velocity;
        Vector2 moveInput;
        float yaw, pitch, fallTimer, saveTimer, messageTimer, pedalPhase;
        string message = "Explore Arzamas";
        int joystickTouch = -1, lookTouch = -1, gasTouch = -1, brakeTouch = -1, runTouch = -1;
        bool jumpPressed, ridePressed, sprintHeld, interactPressed, punchPressed;
        public event Action InteractRequested;
        public event Action PunchRequested;
        bool interiorMode;
        StreetSaveData save;
        StreetRagdoll ragdoll;
        Texture2D whitePixel;
        readonly List<StreetMapData.Road> minimapRoads = new List<StreetMapData.Road>(512);
        float minimapRefreshTimer;

        public StreetActor Actor => actor;
        public StreetVehicleController MountedVehicle => mounted;
        public float Yaw { get => yaw; set => yaw = Mathf.Repeat(value, 360f); }
        public float Pitch { get => pitch; set => pitch = Mathf.Clamp(value, -68f, 65f); }
        public bool IsFallen => fallTimer > 0f;
        public StreetMapData Map => map;
        public StreetSaveData Progress => save;

        void Awake()
        {
            body = GetComponent<CharacterController>();
            body.height = 1.72f;
            body.radius = .32f;
            body.center = new Vector3(0f, .86f, 0f);
            body.stepOffset = .28f;
            body.slopeLimit = 48f;
            save = StreetSaveData.Load();
            EnhancedTouchSupport.Enable();
            if (actor == null) actor = GetComponentInChildren<StreetActor>(true);
            whitePixel = new Texture2D(1, 1, TextureFormat.RGBA32, false);
            whitePixel.hideFlags = HideFlags.HideAndDontSave;
            whitePixel.SetPixel(0, 0, Color.white);
            whitePixel.Apply(false, true);
        }

        public void Initialize(StreetMapWorld world, StreetMapData data, Vector3 spawn)
        {
            mapWorld = world;
            map = data;
            transform.position = spawn;
            velocity = Vector3.zero;
            if (actor != null) actor.PlayBestClip("idle", "stand");
        }

        public void SetInteriorMode(bool enabled)
        {
            interiorMode = enabled;
            velocity = Vector3.zero;
            moveInput = Vector2.zero;
            if (enabled) sprintHeld = false;
        }

        void Update()
        {
            ReadInput();
            float dt = Mathf.Min(Time.deltaTime, .05f);
            if (messageTimer > 0f) messageTimer -= dt;
            saveTimer += dt;
            if (saveTimer >= 20f) { saveTimer = 0f; SaveProgress(); }

            if (ridePressed) { ridePressed = false; ToggleVehicle(); }
            if (interactPressed) { interactPressed = false; InteractRequested?.Invoke(); }
            if (punchPressed) { punchPressed = false; PunchRequested?.Invoke(); }
            if (mounted != null)
            {
                if (lookTouch < 0)
                    yaw = Mathf.LerpAngle(yaw, mounted.Heading, 1f - Mathf.Exp(-6.5f * dt));
                if (jumpPressed) { mounted.TryHop(); jumpPressed = false; }
                if (actor != null)
                {
                    if (mounted.Kind == StreetVehicleKind.Car)
                    {
                        actor.ClearProceduralPose();
                        actor.SetVisible(false);
                    }
                    else
                    {
                        actor.SetVisible(true);
                        if (mounted.Kind == StreetVehicleKind.Scooter)
                            actor.SetRidePose(mounted.transform, mounted.WheelieAngle / 43f);
                        else
                        {
                            pedalPhase += dt * Mathf.Max(.35f, mounted.Speed) * 1.6f;
                            actor.SetBikePose(mounted.transform,
                                mounted.Kind == StreetVehicleKind.Bicycle ? 1 : 2, pedalPhase);
                        }
                        actor.SetAnimationSpeed(Mathf.Clamp01(mounted.Speed / 5f));
                    }
                }
                return;
            }

            if (fallTimer > 0f)
            {
                jumpPressed = false;
                ridePressed = false;
                fallTimer = Mathf.Max(0f, fallTimer - dt);
                ragdoll?.Step(dt);
                if (fallTimer == 0f)
                {
                    Vector3 recovery = ragdoll != null ? ragdoll.Center : transform.position;
                    ragdoll?.Restore();
                    ragdoll = null;
                    transform.position = new Vector3(recovery.x, 0f, recovery.z);
                    if (actor != null) actor.PlayBestClip("idle", "stand");
                    body.enabled = true;
                    velocity = Vector3.zero;
                }
                else return;
            }

            Vector2 input = Vector2.ClampMagnitude(moveInput, 1f);
            float angle = yaw * Mathf.Deg2Rad;
            Vector3 forward = new Vector3(Mathf.Sin(angle), 0f, Mathf.Cos(angle));
            Vector3 right = new Vector3(-Mathf.Cos(angle), 0f, Mathf.Sin(angle));
            Vector3 direction = forward * input.y + right * input.x;
            float speed = sprintHeld ? runSpeed : walkSpeed;
            Vector3 target = direction * speed;
            velocity.x = Mathf.MoveTowards(velocity.x, target.x, dt * 4f);
            velocity.z = Mathf.MoveTowards(velocity.z, target.z, dt * 4f);

            if (direction.sqrMagnitude > .0025f)
            {
                Quaternion facing = Quaternion.LookRotation(direction.normalized, Vector3.up);
                transform.rotation = Quaternion.RotateTowards(transform.rotation, facing, 540f * dt);
            }

            bool grounded = body.isGrounded;
            if (grounded && velocity.y < 0f) velocity.y = -1.5f;
            if (jumpPressed && grounded)
            {
                velocity.y = jumpVelocity;
                if (actor != null) actor.PlayBestClip("jump", "hop");
            }
            jumpPressed = false;
            velocity.y -= gravity * dt;

            Vector3 horizontal = new Vector3(velocity.x, 0f, velocity.z);
            Vector3 next = transform.position + horizontal * dt;
            if (!interiorMode && map != null && (map.IsBlocked(next.x, next.z, body.radius) ||
                (map.IsInWater(next.x, next.z, body.radius) && !map.IsOnBridge(next.x, next.z, body.radius))))
            {
                velocity.x = 0f;
                velocity.z = 0f;
            }
            body.Move(velocity * dt);

            if (actor != null && fallTimer <= 0f)
            {
                float planar = new Vector2(velocity.x, velocity.z).magnitude;
                if (planar > .12f)
                {
                    actor.PlayBestClip(sprintHeld ? "run" : "walk", "walking", "locomotion");
                    actor.SetAnimationSpeed(Mathf.Clamp(planar / 1.25f, .7f, 1.8f));
                }
                else
                {
                    actor.PlayBestClip("idle", "stand");
                    actor.SetAnimationSpeed(1f);
                }
            }
        }

        void ReadInput()
        {
            moveInput = Vector2.zero;
            sprintHeld = false;
            Keyboard keyboard = Keyboard.current;
            if (keyboard != null)
            {
                if (keyboard.wKey.isPressed || keyboard.upArrowKey.isPressed) moveInput.y += 1f;
                if (keyboard.sKey.isPressed || keyboard.downArrowKey.isPressed) moveInput.y -= 1f;
                if (keyboard.aKey.isPressed || keyboard.leftArrowKey.isPressed) moveInput.x -= 1f;
                if (keyboard.dKey.isPressed || keyboard.rightArrowKey.isPressed) moveInput.x += 1f;
                sprintHeld = keyboard.leftShiftKey.isPressed || keyboard.rightShiftKey.isPressed;
                if (keyboard.spaceKey.wasPressedThisFrame) jumpPressed = true;
                if (keyboard.eKey.wasPressedThisFrame) ridePressed = true;
                if (keyboard.fKey.wasPressedThisFrame) interactPressed = true;
                if (keyboard.qKey.wasPressedThisFrame) punchPressed = true;
            }

            foreach (Touch touch in Touch.activeTouches)
            {
                Vector2 p = touch.screenPosition;
                if (touch.phase == UnityEngine.InputSystem.TouchPhase.Began)
                {
                    if (p.x < Screen.width * .42f && p.y < Screen.height * .48f && joystickTouch < 0)
                        joystickTouch = touch.touchId;
                    else if (p.x > Screen.width - 210f &&
                             p.y > Screen.height - 330f && p.y <= Screen.height - 230f)
                        interactPressed = true;
                    else if (p.x > Screen.width - 210f &&
                             p.y > Screen.height - 430f && p.y <= Screen.height - 330f)
                        punchPressed = true;
                    else if (p.x > Screen.width - 210f && p.y < 230f)
                    {
                        if (p.y < 105f && p.x > Screen.width - 115f) ridePressed = true;
                        else if (p.y < 105f && p.x > Screen.width - 225f) jumpPressed = true;
                        else if (p.y < 215f && p.x > Screen.width - 115f) gasTouch = touch.touchId;
                        else if (p.y < 215f && p.x > Screen.width - 225f) brakeTouch = touch.touchId;
                    }
                    else if (p.x > Screen.width * .43f && lookTouch < 0)
                        lookTouch = touch.touchId;
                    else if (p.x < Screen.width * .55f && p.y > Screen.height * .45f && runTouch < 0)
                        runTouch = touch.touchId;
                }
                if (touch.touchId == joystickTouch)
                {
                    Vector2 centre = new Vector2(112f, 112f);
                    moveInput = Vector2.ClampMagnitude((p - centre) / 68f, 1f);
                    if (moveInput.magnitude < .13f) moveInput = Vector2.zero;
                    else moveInput = moveInput.normalized * ((moveInput.magnitude - .13f) / .87f);
                }
                if (touch.touchId == runTouch) sprintHeld = true;
                if (touch.touchId == lookTouch && touch.phase == UnityEngine.InputSystem.TouchPhase.Moved)
                {
                    yaw -= touch.delta.x * .20f;
                    pitch = Mathf.Clamp(pitch + touch.delta.y * .18f, -68f, 65f);
                }
                if (touch.phase == UnityEngine.InputSystem.TouchPhase.Ended ||
                    touch.phase == UnityEngine.InputSystem.TouchPhase.Canceled)
                {
                    if (touch.touchId == joystickTouch) { joystickTouch = -1; moveInput = Vector2.zero; }
                    if (touch.touchId == lookTouch) lookTouch = -1;
                    if (touch.touchId == gasTouch) gasTouch = -1;
                    if (touch.touchId == brakeTouch) brakeTouch = -1;
                    if (touch.touchId == runTouch) runTouch = -1;
                }
            }
            if (mounted != null)
            {
                mounted.SetDriveInput(moveInput.x, gasTouch >= 0 || (keyboard != null && keyboard.wKey.isPressed),
                    brakeTouch >= 0 || (keyboard != null && keyboard.sKey.isPressed), moveInput.y);
            }
        }

        public void ToggleVehicle()
        {
            if (fallTimer > 0f || map == null) return;
            if (mounted != null)
            {
                Vector3 forward = mounted.transform.forward;
                Vector3 right = mounted.transform.right;
                Vector3[] exits = { mounted.transform.position + right * 1.4f, mounted.transform.position - right * 1.4f,
                                    mounted.transform.position - forward * 1.5f };
                foreach (Vector3 candidate in exits)
                {
                    if (map.IsBlocked(candidate.x, candidate.z, .38f) ||
                        (map.IsInWater(candidate.x, candidate.z, .38f) && !map.IsOnBridge(candidate.x, candidate.z, .38f)) ||
                        Physics.CheckSphere(candidate + Vector3.up * .45f, .32f, ~0, QueryTriggerInteraction.Ignore))
                        continue;
                    mounted.ScooterTrickLanded -= OnScooterTrickLanded;
                    mounted.SetPlayerControlled(false);
                    actor?.ClearProceduralPose();
                    actor?.SetVisible(true);
                    mounted = null;
                    body.enabled = true;
                    transform.SetParent(null, true);
                    transform.position = candidate;
                    velocity = Vector3.zero;
                    actor?.PlayBestClip("idle", "stand");
                    ShowMessage("On foot");
                    return;
                }
                ShowMessage("No safe place to exit");
                return;
            }

            StreetVehicleController[] vehicles = FindObjectsByType<StreetVehicleController>(FindObjectsSortMode.None);
            StreetVehicleController nearest = null;
            float best = 2.2f * 2.2f;
            foreach (StreetVehicleController vehicle in vehicles)
            {
                float distance = (vehicle.transform.position - transform.position).sqrMagnitude;
                if (distance < best) { best = distance; nearest = vehicle; }
            }
            if (nearest == null) { ShowMessage("Move closer to a vehicle"); return; }
            mounted = nearest;
            Yaw = nearest.Heading;
            mounted.ScooterTrickLanded += OnScooterTrickLanded;
            mounted.SetPlayerControlled(true);
            body.enabled = false;
            transform.SetParent(mounted.transform, false);
            transform.localPosition = new Vector3(0f, .08f, -.05f);
            transform.localRotation = Quaternion.identity;
            if (actor != null)
            {
                if (mounted.Kind == StreetVehicleKind.Car)
                {
                    actor.ClearProceduralPose();
                    actor.SetVisible(false);
                }
                else
                {
                    actor.SetVisible(true);
                    if (mounted.Kind == StreetVehicleKind.Scooter) actor.SetRidePose(mounted.transform, 0f);
                    else actor.SetBikePose(mounted.transform, mounted.Kind == StreetVehicleKind.Bicycle ? 1 : 2, 0f);
                }
            }
            ShowMessage("Driving");
        }

        void OnControllerColliderHit(ControllerColliderHit hit)
        {
            StreetActor pedestrian = hit.collider.GetComponentInParent<StreetActor>();
            if (pedestrian != null)
            {
                StreetTrafficDirector traffic = FindFirstObjectByType<StreetTrafficDirector>();
                if (traffic != null) traffic.TryHitWalker(pedestrian, new Vector3(velocity.x, .6f, velocity.z));
            }
            StreetVehicleController vehicle = hit.collider.GetComponentInParent<StreetVehicleController>();
            if (vehicle != null && vehicle.Speed > 5f)
                ApplyImpact(vehicle.transform.forward * vehicle.Speed);
        }

        public void ApplyImpact(Vector3 impulse)
        {
            if (mounted != null || fallTimer > 0f || impulse.magnitude < 3f) return;
            fallTimer = 2.4f;
            velocity = impulse * .35f;
            body.enabled = false;
            actor?.ClearProceduralPose();
            actor?.SetVisible(true);
            if (actor != null && !StreetRagdoll.TryCreate(actor, map, impulse, 1.1f, out ragdoll))
                actor.PlayBestClip("fall", "hit", "stumble");
            ShowMessage("Fell down");
        }

        public void ApplyVehicleImpact(StreetVehicleController vehicle, Vector3 impulse)
        {
            if (vehicle == null || !vehicle.IsScooter || mounted != vehicle ||
                fallTimer > 0f || impulse.magnitude < 5f) return;
            vehicle.ScooterTrickLanded -= OnScooterTrickLanded;
            vehicle.SetPlayerControlled(false);
            mounted = null;
            transform.SetParent(null, true);
            fallTimer = 2.4f;
            velocity = impulse * .45f;
            body.enabled = false;
            actor?.ClearProceduralPose();
            actor?.SetVisible(true);
            if (actor != null && !StreetRagdoll.TryCreate(actor, map, impulse, 2.1f, out ragdoll))
                actor.PlayBestClip("fall", "hit", "stumble");
            ShowMessage("Wipeout");
        }

        public void ShowMessage(string text)
        {
            message = text;
            messageTimer = 3.2f;
        }

        void OnScooterTrickLanded(int points)
        {
            if (save == null) return;
            save.Tricks++;
            save.Score += points;
            save.Money += points / 10;
            ShowMessage("Landing +" + points);
            SaveProgress();
        }

        public void SaveProgress()
        {
            if (save == null) return;
            save.Save();
        }

        void OnApplicationPause(bool paused)
        {
            if (paused) SaveProgress();
        }

        void OnApplicationQuit() => SaveProgress();

        void OnDestroy()
        {
            if (mounted != null) mounted.ScooterTrickLanded -= OnScooterTrickLanded;
            if (whitePixel != null) Destroy(whitePixel);
        }

        void DrawMapLine(Vector2 a, Vector2 b, float thickness, Color color)
        {
            Vector2 delta = b - a;
            float length = delta.magnitude;
            if (length < .5f) return;
            Vector2 centre = (a + b) * .5f;
            Matrix4x4 old = GUI.matrix;
            GUIUtility.RotateAroundPivot(Mathf.Atan2(delta.y, delta.x) * Mathf.Rad2Deg, centre);
            GUI.color = color;
            GUI.DrawTexture(new Rect(centre.x - length * .5f, centre.y - thickness * .5f,
                length, thickness), whitePixel);
            GUI.matrix = old;
        }

        void DrawMinimap()
        {
            if (map == null || whitePixel == null || (save != null && !save.Minimap)) return;
            const float size = 136f, scale = .48f;
            Rect panel = new Rect(14f, Screen.height - size - 18f, size, size);
            GUI.color = new Color(.025f, .035f, .045f, .82f);
            GUI.Box(panel, GUIContent.none);
            Vector2 centre = panel.center;
            if (Time.unscaledTime >= minimapRefreshTimer)
            {
                minimapRoads.Clear();
                foreach (StreetMapData.Road road in map.NearbyDriveRoads(
                    transform.position.x, transform.position.z, 150f))
                    minimapRoads.Add(road);
                minimapRefreshTimer = Time.unscaledTime + .25f;
            }
            float angle = yaw * Mathf.Deg2Rad;
            float sn = Mathf.Sin(angle), cs = Mathf.Cos(angle);
            foreach (StreetMapData.Road road in minimapRoads)
            {
                Vector3 midpoint = (road.Start + road.End) * .5f;
                float dx = midpoint.x - transform.position.x;
                float dz = midpoint.z - transform.position.z;
                if (dx * dx + dz * dz > 150f * 150f) continue;
                Vector3 a = road.Start, b = road.End;
                Vector2 pa = ProjectMapPoint(a.x, a.z, centre, sn, cs, scale);
                Vector2 pb = ProjectMapPoint(b.x, b.z, centre, sn, cs, scale);
                if (Vector2.Distance(pa, centre) > size * .82f &&
                    Vector2.Distance(pb, centre) > size * .82f) continue;
                DrawMapLine(pa, pb, road.Width < 4.2f ? 1.1f : 1.8f,
                    road.Bridge ? new Color(.72f,.66f,.49f,.95f) : new Color(.58f,.63f,.66f,.9f));
            }
            Vector2 forward = new Vector2(0f, -1f);
            DrawMapLine(centre, centre + forward * 12f, 3f, new Color(.95f,.72f,.24f,1f));
            GUI.color = Color.white;
            GUI.Box(new Rect(centre.x - 3.5f, centre.y - 3.5f, 7f, 7f), GUIContent.none);
            GUI.Label(new Rect(panel.x + 6f, panel.y + 4f, 70f, 18f), "АРЗАМАС");
        }

        Vector2 ProjectMapPoint(float x, float z, Vector2 centre, float sin, float cos, float scale)
        {
            float dx = x - transform.position.x, dz = z - transform.position.z;
            return centre + new Vector2((dx * cos - dz * sin) * scale,
                                        -(dx * sin + dz * cos) * scale);
        }

        void OnGUI()
        {
            if (save == null) return;
            GUI.color = new Color(.035f, .045f, .055f, .78f);
            GUI.Box(new Rect(14, 14, 250, 76), GUIContent.none);
            GUI.color = Color.white;
            GUI.Label(new Rect(28, 22, 225, 24), $"₽ {save.Money}     Сигареты: {save.Cigarettes}");
            GUI.Label(new Rect(28, 49, 225, 24), $"Задание {save.Mission + 1}/4   Доставки: {save.Deliveries}");
            if (mounted != null)
                GUI.Label(new Rect(28, 73, 225, 22), $"{mounted.Kind}   {mounted.Speed * 3.6f:0} км/ч");
            if (messageTimer > 0f)
            {
                GUI.color = new Color(.02f, .02f, .02f, .8f);
                GUI.Box(new Rect(Screen.width * .30f, 28, Screen.width * .40f, 34), GUIContent.none);
                GUI.color = Color.white;
                GUI.Label(new Rect(Screen.width * .31f, 34, Screen.width * .38f, 24), message);
            }
            DrawMinimap();
            if (Application.isMobilePlatform)
            {
                GUI.color = new Color(.05f, .07f, .09f, .42f);
                GUI.Box(new Rect(26, Screen.height - 172, 172, 146), "MOVE");
                GUI.Box(new Rect(26, Screen.height * .14f, 90, 68), "RUN");
                GUI.Box(new Rect(Screen.width - 216, Screen.height - 102, 90, 76), mounted == null ? "JUMP" : "HOP");
                GUI.Box(new Rect(Screen.width - 112, Screen.height - 102, 90, 76), mounted == null ? "RIDE" : "EXIT");
                if (mounted != null)
                {
                    GUI.Box(new Rect(Screen.width - 216, Screen.height - 212, 90, 90), "BRAKE");
                    GUI.Box(new Rect(Screen.width - 112, Screen.height - 212, 90, 90), "GAS");
                }
                GUI.color = Color.white;
            }
        }
    }
}
