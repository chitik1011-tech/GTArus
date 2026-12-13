extends RefCounted
## SI units. +Z forward, +X left, positive yaw towards +X. Game tuning.
const RATIOS := [3.25, 3.55, 2.16, 1.51, 1.14, 0.91]
const FINAL_DRIVE := 3.91
const G := 9.81

class Tire:
	var center: Vector3
	var radius: float
	var front: bool
	var steer := 0.0
	var angular_speed := 0.0
	var slip_angle := 0.0
	var slip_ratio := 0.0
	var lock_fraction := 0.0
	var load := 0.0
	var compression := 0.0
	var ground := 0.0
	var grip := 1.0
	var offset := 0.0
	var vertical_speed := 0.0
	var force := Vector2.ZERO

	func _init(point: Vector3, size: float) -> void:
		center = point
		front = point.z > 0.0
		radius = size

var tires: Array[Tire] = []
var mass := 1450.0
var torque := 257.0
var front_drive := 0.38
var height := 0.53
var wheelbase := 0.0
var track := 0.0
var radius := 0.0
var limit := 40.0
var scooter := false
var rpm := 900.0
var gear := 1
var shift_time := 0.0
var yaw_rate := 0.0
var steering := 0.0
var acceleration := Vector2.ZERO
var pitch := 0.0
var roll := 0.0
var heave := 0.0
var velocity := Vector3.ZERO
var heading := 0.0
var distance := Vector3.ZERO
var predicted_velocity := Vector3.INF
var last_position := Vector3.INF
var body_rest := Vector3.ZERO

func _init(model: String, centers: Array[Vector3], radii: Array[float]) -> void:
	match model:
		"compact", "saloon", "retro":
			mass = 1260.0
			torque = 207.0
			front_drive = 1.0
		"muscle", "coupe", "fastback", "supercar":
			front_drive = 0.0
			height = 0.43
			torque = 380.0 if model == "supercar" else 310.0
			limit = 49.0
		"suv", "offroader", "limousine":
			mass = 1980.0
			torque = 335.0
			height = 0.67
			front_drive = 0.5
		"scooter":
			scooter = true
			limit = 9.0
			mass = 145.0
			torque = 10.0
			front_drive = 0.0
	# Scooter and collision fixtures have no four-wheel mesh.
	for i in 4:
		var point := Vector3(0.80 if i%2 else -0.80, 0.34, 1.35 if i<2 else -1.35)
		if scooter:
			point *= 0.42
		elif centers.size() == 4:
			point = centers[i]
		var tire := Tire.new(point, radii[i] if radii.size()==4 else point.y)
		tires.append(tire)
		wheelbase += absf(point.z)*0.5
		track += absf(point.x)*0.5
		radius += tire.radius*0.25

func _engine(dt: float, pedal: float, speed: float) -> float:
	shift_time = maxf(0.0, shift_time-dt)
	if absf(speed)<0.35 and not is_zero_approx(pedal):
		gear = 0 if pedal<0.0 else 1
	var shaft := absf(speed)/radius * FINAL_DRIVE * 60.0/TAU
	if shift_time<=0.0 and gear>0:
		if shaft*RATIOS[gear]>6100 and gear<5:
			gear += 1
			shift_time = 0.17
		elif shaft*RATIOS[gear]<2450 and gear>1:
			gear -= 1
			shift_time = 0.13
	var ratio: float = RATIOS[gear]
	rpm = move_toward(rpm, maxf(900.0+absf(pedal)*750.0,shaft*ratio),dt*17500.0)
	var curve := clampf(1.0-0.000000027*pow(rpm-3900.0,2),0.50,1.0)
	var governor := clampf(((6.0 if gear==0 else limit)-absf(speed))*0.8,0.0,1.0)
	var clutch := 0.15 if shift_time>0.05 else 0.90
	return torque*curve*pedal*ratio*FINAL_DRIVE*clutch*governor

func _impact_response() -> void:
	# The city resolves collisions after step(). Only feed lost velocity
	# into the suspension, once, without applying another horizontal impulse.
	if not predicted_velocity.is_finite() or velocity.length_squared()>=predicted_velocity.length_squared():
		return
	var change := (velocity-predicted_velocity).rotated(Vector3.UP,-heading)
	if change.length_squared()<0.25:
		return
	var kick := Vector2(0.0 if scooter else change.x/track,change.z/wheelbase)*height
	kick = kick.limit_length(1.05)
	for t in tires:
		t.vertical_speed += kick.x*signf(t.center.x)+kick.y*signf(t.center.z)

func _suspension(t: Tire, dt: float, axle_twist: float) -> void:
	# Sprung quarter mass referenced to static sag. Positive longitudinal
	# acceleration unloads the front, positive lateral the left.
	var transfer := -acceleration.y*height*signf(t.center.z)/(2.0*wheelbase)
	if not scooter:
		transfer -= acceleration.x*height*signf(t.center.x)/(2.0*track)
	var compression := clampf(t.ground-t.offset,-0.12,0.14)
	# Progressive bump stops soften the transition into the travel limit.
	var bump := maxf(compression-0.08,0.0)
	var damping := 15.0 if compression>t.compression else 19.0
	var spring := 142.0*compression + 920.0*bump*bump + damping*clampf((compression-t.compression)/dt,-1.6,1.6)
	spring += axle_twist*signf(t.center.x)*(24.0 if t.front else 17.0)
	t.compression = compression
	t.load = maxf(0.0,(G+spring)*mass*0.25)
	t.vertical_speed += (4.0*t.load/mass-G-4.0*transfer)*dt
	t.offset = clampf(t.offset+t.vertical_speed*dt,t.ground-0.14,t.ground+0.12)
	if absf(t.ground-t.offset)>=0.119 and signf(t.vertical_speed)==signf(t.offset-t.ground):
		t.vertical_speed *= 0.45

func _contact(t: Tire, local: Vector2, turn: float, drive: float, brake: float, locked: bool, wet: bool) -> Vector2:
	var x := t.center.x
	var z := t.center.z
	# Ackermann geometry and contact patch velocity including yaw.
	t.steer = atan(wheelbase*tan(turn)/(wheelbase-x*tan(turn))) if t.front else 0.0
	var axis := Vector2(sin(t.steer),cos(t.steer))
	var side := Vector2(axis.y,-axis.x)
	var patch := local+Vector2(z,-x)*yaw_rate
	var along := patch.dot(axis)
	t.slip_angle = atan2(patch.dot(side), maxf(2.4,absf(along)))
	var mu := t.grip*(0.70 if wet else 1.08)
	var capacity := t.load*mu*clampf(1.10-0.10*t.load/(mass*G*0.25),0.80,1.10)
	var share := front_drive if t.front else 1.0-front_drive
	var request := drive*share*0.5/t.radius
	request -= brake*mass*(0.32 if t.front else 0.18)*clampf(along*2.0,-1.0,1.0)
	var sliding_force := Vector2.ZERO
	if locked or t.lock_fraction>0.0:
		# A locked contact slides opposite its full ground velocity.
		sliding_force = -patch*(0.72*capacity/maxf(0.5,patch.length()))
	if locked:
		t.lock_fraction = 1.0
		t.force = sliding_force
		t.slip_ratio = -signf(along)
		t.angular_speed = 0.0
		return t.force
	# Share grip between steering and braking at saturation.
	var stiffness := 8.4 if t.front else (4.0 if wet else 10.5)
	# Fade from peak grip into sliding friction without snapping on recovery.
	var slide := smoothstep(0.18,0.68,absf(t.slip_angle))
	var lateral := -capacity*sin(1.38*atan(stiffness*t.slip_angle))*(1.0-slide*(0.16 if wet else 0.09))
	var combined := Vector2(clampf(request,-capacity,capacity),lateral).limit_length(capacity)
	var slip := combined.x/maxf(1.0,capacity)*0.10
	if brake == 0.0:
		slip += (request-combined.x)/maxf(1.0,capacity)*0.38
	t.slip_ratio = clampf(slip,-0.65,0.65)
	t.slip_ratio = lerpf(t.slip_ratio,-signf(along),t.lock_fraction)
	t.angular_speed = (along+t.slip_ratio*absf(along))/t.radius
	t.force = (axis*combined.x+side*combined.y).lerp(sliding_force,t.lock_fraction)
	return t.force

func step(delta: float, input: Vector2, wet: bool, handbrake: bool) -> void:
	distance = Vector3.ZERO
	if delta <= 0.0 or not is_finite(delta):
		return
	_impact_response()
	var steps := clampi(ceili(delta*120.0),1,12)
	var dt := minf(delta,0.1)/steps
	for i in steps:
		var forward := Vector3(sin(heading),0,cos(heading))
		var side := Vector3(forward.z,0,-forward.x)
		var local := Vector2(velocity.dot(side),velocity.dot(forward))
		var pedal := clampf(-input.y,-1.0,1.0)
		var braking := pedal*local.y<0.0 and absf(local.y)>0.30
		var brake := 11.0*absf(pedal) if braking else 0.0
		var drive := _engine(dt,0.0 if braking or handbrake else pedal,local.y)
		steering = move_toward(steering,input.x,dt*4.4)
		var turn := -steering*(0.085+0.45/(1.0+pow(local.y/11.0,2)))
		var force := Vector2.ZERO
		var moment := 0.0
		pitch = 0.0
		roll = 0.0
		heave = 0.0
		# Sample both sides before integrating so anti-roll forces cancel
		# on each axle regardless of the mesh wheel order.
		var twist := Vector2.ZERO
		if not scooter:
			for t in tires:
				twist[0 if t.front else 1] += signf(t.center.x)*clampf(t.ground-t.offset,-0.12,0.14)
		for t in tires:
			_suspension(t,dt,twist.x if t.front else twist.y)
			if t.lock_fraction>0.0 and not handbrake:
				t.lock_fraction = move_toward(t.lock_fraction,0.0,dt*t.grip*(5.0 if wet else 8.0))
			var f := _contact(t,local,turn,drive,brake,handbrake and not t.front,wet)
			force += f
			moment += f.x*t.center.z-f.y*t.center.x
			heave += t.offset*0.25
			pitch -= t.offset*signf(t.center.z)/(2.0*wheelbase)
			roll += t.offset*signf(t.center.x)/(2.0*track)
		var drag := 0.19+0.00045*local.y*local.y
		if is_zero_approx(pedal):
			drag += 0.56
		force.y -= mass*drag*clampf(local.y*2.0,-1.0,1.0)
		acceleration = acceleration.lerp(force/mass,1.0-exp(-dt*22.0))
		velocity += (side*force.x+forward*force.y)*dt/mass
		var inertia := mass*0.22*(wheelbase*wheelbase+track*track)
		yaw_rate += moment*dt/inertia
		yaw_rate *= exp(-dt*(0.45+1.5*absf(atan2(local.x,maxf(1.0,absf(local.y))))))
		if velocity.length_squared()<0.003 and is_zero_approx(drive):
			velocity = Vector3.ZERO
			yaw_rate = 0.0
		heading += yaw_rate*dt
		distance += velocity*dt
	predicted_velocity = velocity
