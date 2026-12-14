extends RefCounted
## SI units. +Z forward, +X left, positive yaw towards +X. Game tuning.
const RATIOS := [3.25, 3.55, 2.16, 1.51, 1.14, 0.91]
const FINAL_DRIVE := 3.91
const G := 9.81

# Gameplay values for the garage. Wheel positions and radii come from the mesh.
# Mass (kg), torque (Nm), front drive share, CG height (m), speed cap (m/s),
# ride frequency (Hz), tire grip relative to the starter sedan.
const PROFILES := {
	"boattail-speedster": [1260, 258, 0.0, 0.53, 42, 1.72, 0.94],
	"streamline-coupe": [1490, 245, 0.0, 0.55, 40, 1.60, 0.92],
	"touring-car": [1570, 213, 0.0, 0.64, 31, 1.44, 0.87],
	"vintage-convertible": [1550, 228, 0.0, 0.59, 36, 1.52, 0.89],
	"vintage-coupe": [1390, 220, 0.0, 0.55, 38, 1.63, 0.91],
	"vintage-delivery-truck": [2350, 310, 0.0, 0.77, 29, 1.50, 0.85],
	"vintage-limousine": [2120, 300, 0.0, 0.62, 35, 1.40, 0.90],
	"vintage-pickup": [1710, 265, 0.0, 0.69, 33, 1.56, 0.87],
	"vintage-roadster": [1170, 212, 0.0, 0.50, 39, 1.79, 0.93],
	"vintage-sedan": [1660, 234, 0.0, 0.60, 34, 1.49, 0.90],
	"vintage-taxi": [1760, 249, 0.0, 0.61, 33, 1.54, 0.89],
	"woodie-wagon": [1810, 260, 0.0, 0.65, 35, 1.53, 0.88],
	"drag-coupe": [1530, 680, 0.0, 0.46, 64, 2.10, 1.10],
	"electric-sports-saloon": [2090, 735, 0.41, 0.44, 58, 2.16, 1.09],
	"hypercar": [1470, 760, 0.35, 0.38, 72, 2.61, 1.20],
	"mid-engine-sports-coupe": [1330, 455, 0.0, 0.41, 60, 2.33, 1.12],
	"pocket-rocket-hatch": [1080, 252, 1.0, 0.51, 46, 2.02, 1.03],
	"targa-sports-car": [1370, 370, 0.0, 0.44, 54, 2.19, 1.07],
	"track-day-coupe": [1210, 430, 0.0, 0.39, 59, 2.72, 1.21],
	"v12-grand-coupe": [1810, 618, 0.0, 0.47, 65, 2.05, 1.09],
	"widebody-drift-coupe": [1290, 525, 0.0, 0.43, 55, 2.28, 1.04],
	"city-van": [1510, 238, 1.0, 0.62, 38, 1.73, 0.96],
	"crew-van": [2100, 358, 0.50, 0.71, 40, 1.72, 0.97],
	"electric-van": [2360, 415, 1.0, 0.60, 37, 1.78, 0.95],
	"high-roof-van": [2580, 385, 0.0, 0.87, 35, 1.62, 0.92],
	"panel-van": [2080, 320, 1.0, 0.70, 36, 1.65, 0.94],
	"passenger-van": [2230, 365, 0.0, 0.72, 39, 1.58, 0.96],
	"refrigerated-van": [2790, 404, 0.0, 0.81, 34, 1.69, 0.92],
	"retro-camper": [1770, 206, 0.0, 0.76, 31, 1.43, 0.86],
	"tradesman-van": [2280, 379, 0.45, 0.74, 38, 1.76, 0.95],
}

class Tire:
	var center: Vector3
	var radius: float
	var front: bool
	var steer := 0.0
	var angular_speed := 0.0
	var slip_angle := 0.0
	var slip_ratio := 0.0
	var wheelspin := 0.0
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
var electric := false
var drift_setup := false
var tire_grip := 1.0
var suspension_rate := 142.0
var bump_travel := 0.14
var droop_travel := 0.12
var compression_damping := 15.0
var rebound_damping := 19.0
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

func _init(model: String, centers: Array[Vector3], radii: Array[float], tune: int = 0) -> void:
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
		_:
			if PROFILES.has(model):
				var spec: Array = PROFILES[model]
				mass = spec[0]
				torque = spec[1]
				front_drive = spec[2]
				height = spec[3]
				limit = spec[4]
				suspension_rate = pow(TAU*spec[5],2)
				tire_grip = spec[6]
				electric = model.begins_with("electric-")
				drift_setup = model=="widebody-drift-coupe"
	if not scooter:
		var stage := clampi(tune,0,3)
		torque *= 1.0+0.09*stage
		limit *= 1.0+0.035*stage
		tire_grip *= 1.0+0.024*stage
		suspension_rate *= 1.0+0.08*stage
		# Match damping to spring rate at each corner. Stiffer cars have less travel.
		var omega := sqrt(suspension_rate)
		compression_damping = 1.26*omega
		rebound_damping = 1.60*omega
		bump_travel = clampf(1.67/omega,0.105,0.18)
		droop_travel = bump_travel*0.86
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
	var governor := clampf(((6.0 if gear==0 else limit)-absf(speed))*0.8,0.0,1.0)
	if electric:
		# Single reduction with constant torque at launch, then constant power.
		var reduction := 9.0
		rpm = absf(speed)/radius*reduction*60.0/TAU
		return torque*pedal*reduction*0.95*governor*minf(1.0,4400.0/maxf(1.0,rpm))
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
	var compression := clampf(t.ground-t.offset,-droop_travel,bump_travel)
	# Progressive bump stops soften the transition into the travel limit.
	var bump := maxf(compression/bump_travel-0.57,0.0)
	var damping := compression_damping if compression>t.compression else rebound_damping
	var spring := suspension_rate*compression + 18.0*bump*bump + damping*clampf((compression-t.compression)/dt,-1.6,1.6)
	var bar := 0.17 if t.front else (0.21 if drift_setup else 0.12)
	spring += axle_twist*signf(t.center.x)*bar*suspension_rate
	t.compression = compression
	t.load = maxf(0.0,(G+spring)*mass*0.25)
	t.vertical_speed += (4.0*t.load/mass-G-4.0*transfer)*dt
	var next_offset := t.offset+t.vertical_speed*dt
	t.offset = clampf(next_offset,t.ground-bump_travel,t.ground+droop_travel)
	if t.offset!=next_offset and signf(t.vertical_speed)==signf(t.offset-t.ground):
		t.vertical_speed *= 0.45

func _contact(t: Tire, local: Vector2, turn: float, drive: float, brake: float, locked: bool, wet: bool, dt: float) -> Vector2:
	var x := t.center.x
	var z := t.center.z
	# Ackermann geometry and contact patch velocity including yaw.
	t.steer = atan(wheelbase*tan(turn)/(wheelbase-x*tan(turn))) if t.front else 0.0
	var axis := Vector2(sin(t.steer),cos(t.steer))
	var side := Vector2(axis.y,-axis.x)
	var patch := local+Vector2(z,-x)*yaw_rate
	var along := patch.dot(axis)
	t.slip_angle = atan2(patch.dot(side), maxf(2.4,absf(along)))
	var mu := t.grip*tire_grip*(0.70 if wet else 1.08)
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
		t.wheelspin = 0.0
		t.force = sliding_force
		t.slip_ratio = -signf(along)
		t.angular_speed = 0.0
		return t.force
	# Share grip between steering and braking at saturation.
	var stiffness := 8.4 if t.front else (4.0 if wet else 10.5)
	# Fade from peak grip into sliding friction without snapping on recovery.
	var slide := smoothstep(0.18,0.68,absf(t.slip_angle))
	var lateral := -capacity*sin(1.38*atan(stiffness*t.slip_angle))*(1.0-slide*(0.16 if wet else 0.09))
	# Overdriving the contact patch trades cornering for wheelspin. The tire
	# takes longer to hook up again on a wet surface after lifting the pedal.
	var target := 0.0
	if brake==0.0 and not scooter:
		var demand := absf(request)/maxf(1.0,capacity)
		target = smoothstep(0.85,1.65,demand+0.28*absf(lateral)/maxf(1.0,capacity))
	var response := 16.0 if target>t.wheelspin else (5.0 if wet else 9.0)
	t.wheelspin = lerpf(t.wheelspin,target,1.0-exp(-dt*response))
	lateral *= 1.0-t.wheelspin*(0.54 if drift_setup and not t.front else 0.25)
	var combined := Vector2(clampf(request,-capacity,capacity),lateral).limit_length(capacity)
	var slip := combined.x/maxf(1.0,capacity)*0.10
	if brake == 0.0:
		slip += (request-combined.x)/maxf(1.0,capacity)*0.24+signf(request)*t.wheelspin*0.28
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
		# Give the driver enough steering lock to countersteer at speed.
		var sideslip := atan2(local.x,maxf(1.0,absf(local.y)))
		if not scooter and local.y>3.0 and turn*sideslip>0.0:
			turn += -steering*smoothstep(0.07,0.42,absf(sideslip))*(0.46 if drift_setup else 0.26)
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
				twist[0 if t.front else 1] += signf(t.center.x)*clampf(t.ground-t.offset,-droop_travel,bump_travel)
		for t in tires:
			_suspension(t,dt,twist.x if t.front else twist.y)
			if t.lock_fraction>0.0 and not handbrake:
				t.lock_fraction = move_toward(t.lock_fraction,0.0,dt*t.grip*(5.0 if wet else 8.0))
			var f := _contact(t,local,turn,drive,brake,handbrake and not t.front,wet,dt)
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
		yaw_rate *= exp(-dt*(0.45+1.5*absf(sideslip)))
		if velocity.length_squared()<0.003 and is_zero_approx(drive):
			velocity = Vector3.ZERO
			yaw_rate = 0.0
		heading += yaw_rate*dt
		distance += velocity*dt
	predicted_velocity = velocity
