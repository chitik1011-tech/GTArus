extends SceneTree

const Dynamics = preload("res://vehicle_dynamics.gd")
const Audio = preload("res://motor_audio.gd")

class TestCity:
	var active := false
	var driver
	var vehicle := Node3D.new()
	var dynamics := Dynamics.new("sedan",[],[])
	var hud := {"move":Vector2.ZERO}
	var handbrake := false
	var wet := false
	var first_person := false

func _initialize() -> void:
	call_deferred("test")

func test() -> void:
	var city := TestCity.new()
	var motor := Audio.new()
	root.add_child(motor)
	root.add_child(city.vehicle)
	motor.setup(city)
	var dt := 1.0/60.0
	motor._physics_process(dt)
	assert(motor.profile=="" and not motor.exhaust.playing)
	city.active = true
	for id in ["sedan","saloon","suv","hypercar","retro-camper","vintage-sedan","electric-van"]:
		city.vehicle.set_meta("model_name",id)
		motor._physics_process(dt)
		for loop in motor.banks[motor.profile]:
			assert(loop.data.size()==Audio.FRAMES*2)
			assert(loop.loop_end==Audio.FRAMES and loop.loop_mode==AudioStreamWAV.LOOP_FORWARD)
			var samples: PackedByteArray = loop.data
			var peak := 0
			for i in Audio.FRAMES:
				peak = maxi(peak,absi(samples.decode_s16(2*i)))
			assert(peak>3000 and peak<=30000)
		motor.detach()
	assert(motor.banks.size()==7)
	city.vehicle.set_meta("model_name","sedan")
	motor._physics_process(dt)
	assert(motor.exhaust.playing and not motor.tires.playing and not motor.road.playing)
	var idle := motor.exhaust.pitch_scale
	var quiet := motor.intake.volume_linear
	city.hud.move = Vector2.UP
	for i in 200:
		city.dynamics.step(dt,Vector2.UP,false,false)
		motor._physics_process(dt)
	assert(motor.exhaust.pitch_scale>idle*1.5 and motor.intake.volume_linear>quiet)
	assert(motor.road.playing)
	city.dynamics.gear += 1
	city.dynamics.shift_time = 0.17
	var loud := motor.intake.volume_linear
	motor._physics_process(dt)
	assert(motor.shift.playing and motor.intake.volume_linear<loud)
	city.dynamics.tires[0].slip_angle = 0.62
	motor._physics_process(dt)
	assert(motor.tires.playing and motor.skid>0)
	var outside := motor.road.volume_linear
	city.first_person = true
	motor._physics_process(dt)
	assert(motor.road.volume_linear<outside)
	city.wet = true
	motor._physics_process(dt)
	assert(motor.road.volume_linear>outside*0.55)
	motor._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	motor._physics_process(dt)
	assert(not motor.exhaust.playing)
	motor._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	motor._physics_process(dt)
	assert(motor.exhaust.playing)
	city.active = false
	motor._physics_process(dt)
	for player in motor.layers:
		assert(not player.playing)
	city.active = true
	city.vehicle.set_meta("scooter",true)
	motor._physics_process(dt)
	assert(not motor.exhaust.playing)
	city.vehicle.set_meta("scooter",false)
	city.vehicle.set_meta("model_name","electric-sports-saloon")
	city.dynamics.velocity = Vector3.ZERO
	motor._physics_process(dt)
	assert(not motor.exhaust.playing and motor.profile=="electric")
	motor.set_physics_process(false)
	motor.detach()
	# Let the asynchronous mixer retire the stopped playbacks before shutdown.
	OS.delay_msec(350)
	await process_frame
	print("GTARUS_MOTOR_OK profiles=7 idle load rpm gear skid cabin rain focus dismount scooter ev")
	quit()
