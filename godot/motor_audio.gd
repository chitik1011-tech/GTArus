extends Node
## Synthesize short mono PCM loops once. The native mixer resamples and blends
## them as load and contact change, keeping per-sample work off the game loop.
const RATE := 16000
const FRAMES := RATE / 2
const REFERENCE_RPM := 2400.0
const Dynamics = preload("res://vehicle_dynamics.gd")
var game
var car: Node3D
var exhaust := AudioStreamPlayer.new()
var intake := AudioStreamPlayer.new()
var tires := AudioStreamPlayer.new()
var road := AudioStreamPlayer.new()
var shift := AudioStreamPlayer.new()
var layers := [exhaust,intake,tires,road,shift]
var banks := {}
var profile := ""
var rpm := 0.0
var throttle := 0.0
var previous_gear := 1
var skid := 0.0
var unfocused := false
var suspended := false

func setup(city) -> void:
	game = city
	for player: AudioStreamPlayer in layers:
		add_child(player)
		player.volume_db = -80
	_make_road()

func _type(id:String) -> String:
	if id.begins_with("electric-") or id=="fastback":
		return "electric"
	if id.ends_with("-van") or id in ["retro-camper","vintage-pickup","vintage-delivery-truck","offroader"]:
		return "diesel"
	if id in ["v12-grand-coupe","hypercar","supercar"]:
		return "twelve"
	if id in ["muscle","suv","limousine","drag-coupe","boattail-speedster","vintage-limousine"]:
		return "eight"
	if id in ["widebody-drift-coupe","coupe","tourer","saloon","mid-engine-sports-coupe","targa-sports-car","track-day-coupe"]:
		return "six"
	if id.begins_with("vintage-") or id in ["streamline-coupe","touring-car","woodie-wagon","retro"]:
		return "classic"
	return "four"

func _pcm(samples: PackedFloat32Array, loop: bool=true) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size()*2)
	for i in samples.size():
		data.encode_s16(i*2,roundi(30000.0*clampf(samples[i],-1,1)))
	var stream := AudioStreamWAV.new()
	stream.mix_rate = RATE
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = data
	if loop:
		stream.loop_end = samples.size()
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return stream

func _make_road() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 308
	var hiss := PackedFloat32Array()
	var squeal := PackedFloat32Array()
	var click := PackedFloat32Array()
	var low := 0.0
	var high := 0.0
	for i in FRAMES:
		var time := float(i)/RATE
		var p := TAU*time
		var x := rng.randf_range(-1,1)
		low = lerpf(low,x,0.09)
		high = lerpf(high,x,0.62)
		var edge := smoothstep(0.0,0.003,minf(time,0.5-time))
		hiss.append((low*1.42+high*0.36)*edge)
		var bend := p*774+4.3*sin(p*12)+0.58*sin(p*26)
		var friction := sin(bend)*0.35+sin(bend*2+0.32)*0.11+sin(p*1046+sin(p*36))*0.19
		squeal.append((friction*(0.72+0.28*sin(p*6))+0.48*(high-low))*edge)
		if time<0.125:
			click.append((0.72*sin(p*(148-510*time))+high*0.55)*exp(-time*42)*edge)
	road.stream = _pcm(hiss)
	tires.stream = _pcm(squeal)
	shift.stream = _pcm(click,false)

func _bank(kind:String) -> Array:
	if banks.has(kind):
		return banks[kind]
	var bass := PackedFloat32Array()
	var bright := PackedFloat32Array()
	var cylinders: int = {"classic":4,"four":4,"diesel":4,"six":6,"eight":8,"twelve":12,"electric":0}[kind]
	var rough: float = {"classic":0.63,"diesel":0.84,"eight":0.56,"twelve":0.08}.get(kind,0.24)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2000+cylinders
	var filtered := 0.0
	for i in FRAMES:
		var t := TAU*i/FRAMES
		if kind=="electric":
			bass.append(0.36*sin(64*t)+0.15*sin(128*t)+0.06*sin(192*t))
			bright.append(0.26*sin(320*t+0.35*sin(6*t))+0.11*sin(480*t))
			continue
		# Ten complete four-stroke cycles at reference RPM. Uneven banks,
		# intake resonance and turbulence give each layout its own timbre.
		var cycle := t*10+rough*(0.052*sin(2*t)+0.016*sin(7*t))
		var fire := cycle*cylinders+rough*0.26*sin(3*cycle)
		var beat := 0.80+rough*(0.15*sin(cycle)+0.13*sin(cycle*3))
		var pulse := sin(fire)*0.47+sin(2*fire-0.55)*0.21+sin(3*fire+0.7)*0.13
		var rumble := sin(2*cycle)*0.24+sin(3*cycle+0.3)*0.20
		bass.append((pulse+rough*rumble)*beat)
		filtered = lerpf(filtered,rng.randf_range(-1,1),0.36)
		var air := filtered*(0.29+rough*0.51)*smoothstep(0.0,0.035,minf(t,TAU-t))
		var rasp := sin(4*fire+0.7)*0.20+sin(5*fire)*0.14+sin(7*fire)*0.08
		bright.append((rasp+air+sin(2*fire+0.72)*0.24)*beat)
	banks[kind] = [_pcm(bass),_pcm(bright)]
	return banks[kind]

func _attach(vehicle: Node3D, dynamics: Dynamics) -> void:
	detach()
	car = vehicle
	profile = _type(vehicle.get_meta("model_name","sedan"))
	var pair := _bank(profile)
	exhaust.stream = pair[0]
	intake.stream = pair[1]
	previous_gear = dynamics.gear
	rpm = dynamics.rpm

func detach() -> void:
	car = null
	profile = ""
	throttle = 0
	skid = 0
	for player: AudioStreamPlayer in layers:
		player.stop()
		player.volume_db = -80

func _layer(player:AudioStreamPlayer, gain:float, pitch:float) -> void:
	if gain<0.001:
		if player.playing:
			player.stop()
		return
	player.volume_linear = gain
	player.pitch_scale = clampf(pitch,0.26,3.1)
	if not player.playing:
		player.play()

func _mix(dt:float, dynamics:Dynamics, pedal:float, wet:bool, cabin:bool) -> void:
	var speed := dynamics.velocity.length()
	var forward := Vector3(sin(dynamics.heading),0,cos(dynamics.heading))
	var electric := profile=="electric"
	var load := absf(pedal)
	if dynamics.velocity.dot(forward)*pedal< -0.3:
		load = 0
	if not electric and dynamics.shift_time>0.05:
		load *= 0.04
	throttle = lerpf(throttle,load,1.0-exp(-dt*22))
	rpm = lerpf(rpm,dynamics.rpm,1.0-exp(-dt*32))
	var pitch := rpm/REFERENCE_RPM
	var revs := smoothstep(750.0,6700.0,rpm)
	var gain := 0.16+0.09*revs+0.14*throttle
	var resonance := 0.03+throttle*(0.11+0.13*revs)
	if electric:
		pitch = 0.33+speed*0.052
		gain = smoothstep(0,3,speed)*(0.12+throttle*0.19)
		resonance = gain*0.65
	elif profile=="diesel":
		pitch *= 0.75
	elif profile=="classic":
		pitch *= 0.86
	if dynamics.gear!=previous_gear:
		if not electric and speed>1:
			shift.pitch_scale = 0.86 if dynamics.gear>previous_gear else 1.12
			shift.volume_linear = 0.19
			shift.play()
		previous_gear = dynamics.gear
	_layer(exhaust,gain,pitch)
	_layer(intake,resonance*(0.55 if cabin else 1.0),pitch)
	var slip := 0.0
	for tire in dynamics.tires:
		if tire.load>0:
			slip = maxf(slip,maxf(absf(tire.slip_angle),absf(tire.slip_ratio)*0.52))
	var target := smoothstep(0.12,0.49,slip)*smoothstep(2.5,8.5,speed)
	skid = lerpf(skid,target,1.0-exp(-dt*17))
	var insulation := 0.55 if cabin else 1.0
	_layer(tires,skid*insulation*(0.085 if wet else 0.23),0.77+0.22*skid+0.006*speed)
	_layer(road,insulation*(0.14 if wet else 0.085)*smoothstep(0,35,speed),0.62+speed*0.021)

func _physics_process(dt:float) -> void:
	if not game or unfocused or suspended or not game.active or (game.driver and game.driver.busy()) or not is_instance_valid(game.vehicle) or not game.dynamics or game.vehicle.get_meta("scooter",false):
		if profile!="":
			detach()
		return
	if game.vehicle!=car:
		_attach(game.vehicle,game.dynamics)
	var pedal: float = Input.get_axis("ui_down","ui_up")-game.hud.move.y
	_mix(dt,game.dynamics,0.0 if game.handbrake else clampf(pedal,-1,1),game.wet,game.first_person)

func _notification(what:int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT: unfocused = true
		NOTIFICATION_APPLICATION_FOCUS_IN: unfocused = false
		NOTIFICATION_APPLICATION_PAUSED: suspended = true
		NOTIFICATION_APPLICATION_RESUMED: suspended = false
		_: return
	if unfocused or suspended:
		detach()
