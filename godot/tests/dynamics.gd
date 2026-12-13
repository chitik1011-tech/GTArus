extends SceneTree

const Dynamics = preload("res://vehicle_dynamics.gd")
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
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
