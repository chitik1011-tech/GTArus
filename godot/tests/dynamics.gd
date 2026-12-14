extends SceneTree

const Dynamics = preload("res://vehicle_dynamics.gd")
const CATALOG = preload("res://garage/catalog.gd").MODELS
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func garage_checks() -> void:
	var seen := {}
	for id in CATALOG:
		check(Dynamics.PROFILES.has(id),"Missing garage profile for "+id)
		var car := Dynamics.new(id,[],[])
		var tuned := Dynamics.new(id,[],[],3)
		var signature := Vector4(car.mass,car.torque,car.front_drive,car.limit)
		check(not seen.has(signature),"Duplicate powertrain for "+id)
		seen[signature] = true
		for i in 180:
			car.step(1.0/30,Vector2.UP,false,false)
			tuned.step(1.0/30,Vector2.UP,false,false)
		check(car.velocity.z>15 and absf(car.velocity.x)<0.01,"Straight launch for "+id)
		check(tuned.velocity.z>car.velocity.z+0.5 and tuned.limit>car.limit,"Engine tuning for "+id)
		check(tuned.suspension_rate>car.suspension_rate and tuned.tire_grip>car.tire_grip,"Chassis tuning for "+id)
		if id.begins_with("electric-"):
			check(car.gear==1 and car.shift_time==0.0 and car.rpm>4500,"Fixed reduction for "+id)
		else:
			check(car.gear>=2,"Automatic upshift for "+id)
	check(seen.size()>=30,"Expected at least 30 garage powertrains")
	check(Dynamics.new("city-van",[],[],-5).torque==Dynamics.new("city-van",[],[]).torque,"Clamp negative tune")
	check(Dynamics.new("city-van",[],[],5).torque==Dynamics.new("city-van",[],[],3).torque,"Clamp excessive tune")
	check(Dynamics.new("scooter",[],[],3).limit==9.0,"Car tuning must leave scooter unchanged")
	var road := Dynamics.new("vintage-limousine",[],[])
	var track := Dynamics.new("track-day-coupe",[],[])
	for car in [road,track]:
		car.velocity.z = 15.0
		for i in 45:
			car.step(1.0/60,Vector2.RIGHT,false,false)
	check(road.bump_travel>track.bump_travel and absf(road.roll)>absf(track.roll),"Softer suspension allows more body roll")
	print("Garage profiles=",seen.size()," roll (degrees) limo=",rad_to_deg(road.roll)," track=",rad_to_deg(track.roll))

func drift_checks() -> void:
	var drift := Dynamics.new("widebody-drift-coupe",[],[])
	var coast := Dynamics.new("widebody-drift-coupe",[],[])
	var track := Dynamics.new("track-day-coupe",[],[])
	for car in [drift,coast,track]:
		car.velocity.z = 15.0
		for i in 42:
			car.step(1.0/60,Vector2(0.72,-1),false,false)
	var slip := drift.velocity.rotated(Vector3.UP,-drift.heading).x
	check(slip>2 and slip>track.velocity.rotated(Vector3.UP,-track.heading).x*1.5,"Power oversteer on drift tires")
	check(drift.tires[2].wheelspin>0.4 and drift.tires[0].wheelspin==0.0,"Only driven wheels break traction under power")
	for i in 90:
		drift.step(1.0/60,Vector2.LEFT if i<28 else Vector2.ZERO,false,false)
		coast.step(1.0/60,Vector2.ZERO,false,false)
	check(absf(drift.yaw_rate)<0.02 and absf(drift.heading)<absf(coast.heading)*0.5,"Countersteer arrests rotation sooner")
	check(drift.tires[2].wheelspin<0.001 and drift.velocity.length()>13,"Drift recovery preserves momentum")
	print("Drift lateral speed=",slip," recovered yaw (degrees)=",rad_to_deg(drift.heading)," coasting=",rad_to_deg(coast.heading))

func run() -> void:
	garage_checks()
	drift_checks()
	var d := Dynamics.new("sedan", [], [])
	for i in 60:
		d.step(1.0/60, Vector2.UP, false, false)
	check(d.tires[2].load>d.tires[0].load and d.pitch<0,"Acceleration must unload front axle")
	for i in 300:
		d.step(1.0/60, Vector2.UP, false, false)
	print("Gear=", d.gear, " rpm=", d.rpm, " speed=", d.velocity.z)
	check(d.gear>=2 and d.velocity.z>18,"Automatic upshift under power")
	for i in 30:
		d.step(1.0/60, Vector2.DOWN, false, false)
	check(d.tires[2].load<d.tires[0].load and d.pitch>0,"Braking must load front axle")
	for i in 260:
		d.step(1.0/60, Vector2.DOWN, false, false)
	check(d.gear==0 and d.velocity.z<0 and d.tires[0].angular_speed<0,"Reverse rotation and gear")
	d = Dynamics.new("sedan", [], [])
	d.velocity.z = 12.0
	for i in 24:
		d.step(1.0/60, Vector2.RIGHT, false, false)
	check(d.heading<0 and d.roll<0 and d.tires[1].load>d.tires[0].load,"Outside wheel must load in a right turn")
	check(d.tires[0].steer<d.tires[1].steer and d.tires[2].steer==0,"Ackermann steering")
	check(d.tires[2].angular_speed<d.tires[3].angular_speed,"Different inside and outside rolling speeds")
	d.step(1.0/60, Vector2.RIGHT, false, true)
	check(d.tires[2].angular_speed==0 and d.tires[0].angular_speed>0,"Rear lock only")
	d = Dynamics.new("sedan", [], [])
	d.velocity = Vector3(3,0,12)
	d.step(0.0, Vector2.DOWN, true, false)
	check(d.velocity == Vector3(3,0,12) and d.distance == Vector3.ZERO and d.heave == 0.0,"Paused step preserves state")
	d.step(1.0/120, Vector2.DOWN, true, false)
	for tire in d.tires:
		check(tire.force.x < 0 and tire.force.y < 0,"Wet braking retains lateral grip")
		check(tire.force.length() <= tire.load*0.70+0.01,"Combined force respects wet grip at static load")
	d = Dynamics.new("sedan", [], [])
	d.velocity = Vector3(3,0,12)
	d.step(1.0/120, Vector2.ZERO, false, true)
	var sliding := d.tires[2].force.normalized()
	check(sliding.is_equal_approx(-Vector2(3,12).normalized()),"Locked wheel opposes sliding direction")
	d.step(1.0/120, Vector2.ZERO, false, false)
	check(d.tires[2].angular_speed>0 and d.tires[2].angular_speed<d.tires[0].angular_speed*0.5,"Rear wheels spin up progressively after lock")
	for i in 15:
		d.step(1.0/120, Vector2.ZERO, false, false)
	check(absf(d.tires[2].slip_ratio)<0.01,"Rear grip recovers after release")
	d = Dynamics.new("sedan", [], [])
	d.velocity.z = 12.0
	d.step(1.0/120, Vector2.ZERO, true, true)
	for i in 16:
		d.step(1.0/120, Vector2.ZERO, true, false)
	check(d.tires[2].slip_ratio < -0.1,"Wet tires still sliding after dry release time")
	for i in 16:
		d.step(1.0/120, Vector2.ZERO, true, false)
	check(absf(d.tires[2].slip_ratio)<0.01,"Wet grip recovers after release")
	d = Dynamics.new("sedan", [], [])
	d.velocity.z = 18.0
	d.step(1.0/60, Vector2.ZERO, false, false)
	# The city clips velocity on a wall hit between simulation steps.
	d.velocity = Vector3.ZERO
	d.step(1.0/60, Vector2.ZERO, false, false)
	check(d.pitch>0.001 and d.tires[0].load>d.tires[2].load,"Impact compresses front axle")
	check(d.distance==Vector3.ZERO and absf(d.roll)<0.0001,"Head-on impact adds no drift")
	for i in 120:
		d.step(1.0/60, Vector2.ZERO, false, false)
	check(absf(d.pitch)<0.0001,"Impact settles")
	d = Dynamics.new("sedan", [], [])
	d.tires[0].ground = 0.10
	d.step(1.0/120, Vector2.ZERO, false, false)
	check(d.tires[1].load<d.tires[3].load and d.tires[1].load>0,"Anti-roll bar unloads opposite tire on a bump")
	var game := preload("res://tests/vehicle_fixture.gd").new()
	root.add_child(game)
	game.roads=[[0,-20,0,20,8,1]]
	game._reset_dynamics()
	game.vehicle.position.x = 3.3
	game._drive(1.0/60, Vector2.ZERO)
	d = game.dynamics
	check(d.tires[1].ground>0.1 and d.tires[0].ground<0.01,"Independent curb contact")
	check(d.tires[1].load>d.tires[0].load and d.heave>0.0,"Spring response")
	for i in 120:
		game._drive(1.0/60,Vector2.ZERO)
	check(absf(d.tires[1].vertical_speed)<0.001 and d.roll>0.05,"Damped curb settling")
	if not failed:
		print("GTARUS_DYNAMICS_OK")
	quit(1 if failed else 0)
