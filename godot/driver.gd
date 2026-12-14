extends Node3D
## Driver and pedestrian share Sam's skeleton, the stunt IK solver and the
## street ragdoll. All targets are in metres, car forward +Z, left +X.
enum State { FREE, APPROACH, ENTER, EXIT, FALL }
const DOOR_TIME := 1.46
const HALF_HEIGHT := 0.88
var game
var player:CharacterBody3D
var actor:Node3D
var anim:AnimationPlayer
var rig:Skeleton3D
var state := State.FREE
var car:Node3D
var door:Node3D
var door_rest:Basis
var wheel := Vector3.ZERO
var side := 1.0
var stand_point:Vector3
var route:Array[Vector3]=[]
var age := 0.0
var jump_buffer := 0.0
var jumping := false
var landing := 0.0
var invulnerable := 0.0
var hip_rest:Vector3
var seated_transform:=Transform3D.IDENTITY
var pose_view := false
var button := Button.new()
var capsule := CapsuleShape3D.new()

func setup(city) -> void:
	game=city
	player=city.player
	actor=city.actor
	anim=city.actor_anim
	rig=actor.find_children("*","Skeleton3D",true,false)[0]
	var pelvis:=rig.get_bone_global_rest(rig.find_bone("pelvis"))
	hip_rest=actor.to_local(rig.to_global(pelvis.origin))
	capsule.radius=0.34
	capsule.height=2*HALF_HEIGHT
	for clip in ["Walk_Relaxed","Walk_Brisk","Jog","Run"]:
		if anim.has_animation(clip):
			anim.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
	var layer:=CanvasLayer.new()
	layer.layer=49
	add_child(layer)
	layer.add_child(button)
	button.text="Прыжок"
	button.focus_mode=Control.FOCUS_NONE
	button.mouse_filter=Control.MOUSE_FILTER_IGNORE
	button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	button.size=Vector2(124,48)
	button.position=game.hud.size-Vector2(233,133)

func _process(_dt:float) -> void:
	button.visible=not game.active and not game.stunts.is_riding and not busy()

func _input(event:InputEvent) -> void:
	if not game or game.active or game.stunts.is_riding or busy() or game.hud.credits_dialog.visible or jumping:
		return
	var key:bool=event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_SPACE
	var touch:bool=event is InputEventScreenTouch and event.pressed
	var click:bool=event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed
	if key or ((touch or click) and button.get_global_rect().has_point(event.position)):
		jump_buffer=0.13
		get_viewport().set_input_as_handled()

func busy() -> bool:
	return state!=State.FREE

func _play(clip:String,rate:=1.0) -> void:
	if not anim.has_animation(clip):
		clip=game.actor_walk
	if clip!="" and anim.current_animation!=clip:
		anim.play(clip,0.13)
	anim.speed_scale=rate

func _gait(speed:float) -> void:
	if speed<0.15:
		_play(game.actor_idle)
	elif speed<1.35:
		_play("Walk_Relaxed",clampf(speed/1.16,0.44,1.22))
	elif speed<2.1:
		_play("Walk_Brisk",speed/1.62)
	elif speed<3.65:
		_play("Jog",speed/2.82)
	else:
		_play("Run",speed/4.95)

func walk(dt:float,move:Vector3) -> void:
	invulnerable=maxf(0,invulnerable-dt)
	var amount:=move.length()
	var speed:=1.65*minf(1,amount/0.52)+3.55*smoothstep(0.52,1,amount)
	if Input.is_physical_key_pressed(KEY_SHIFT):
		speed=minf(speed,1.55)
	var velocity:=player.velocity.slide(Vector3.UP)
	velocity=velocity.move_toward(move.normalized()*speed,dt*(20 if player.is_on_floor() else 5))
	player.velocity=velocity+Vector3.UP*player.velocity.y
	if jump_buffer>0 and player.is_on_floor():
		jump_buffer=0
		player.velocity.y=5.45
		jumping=true
		anim.active=false
		rig.reset_bone_poses()
	else:
		player.velocity.y-=14*dt
	jump_buffer=maxf(0,jump_buffer-dt)
	player.move_and_slide()
	if velocity.length_squared()>0.05:
		actor.rotation.y=lerp_angle(actor.rotation.y,atan2(velocity.x,velocity.z),1-exp(-dt*13))
	if jumping:
		if not player.is_on_floor():
			_jump_pose()
			return
		jumping=false
		landing=0.19
		_restore_actor(actor.rotation.y)
	landing=maxf(0,landing-dt)
	actor.position.y=-HALF_HEIGHT-0.09*sin(PI*landing/0.19)
	_gait(player.velocity.slide(Vector3.UP).length())

func _restore_actor(angle:float) -> void:
	actor.transform=Transform3D(Basis(Vector3.UP,angle),Vector3.DOWN*HALF_HEIGHT)
	actor.visible=not game.first_person
	anim.active=true
	_play(game.actor_idle)
	anim.advance(0)

func _jump_pose() -> void:
	var u:=clampf(0.5-player.velocity.y/10.9,0,1)
	var arc:=sin(PI*u)
	var local:=rig.global_transform.affine_inverse()*actor.global_transform
	for s:float in [1.0,-1.0]:
		var foot:=Vector3(s*0.15,0.085+(0.27+0.09*s)*arc,0.05+s*0.25*arc)
		var wrist:=Vector3(s*(0.25+0.17*arc),0.93+arc*(0.42-s*0.16),0.04-s*0.29*arc)
		_limbs(s,local,foot,wrist)

func _limbs(s:float,local:Transform3D,foot:Vector3,wrist:Vector3) -> void:
	var suffix:="_l" if s>0 else "_r"
	var pole:=local*(foot+Vector3(0.07*s,0.5,0.56))
	var basis:=local.basis.orthonormalized()
	game.stunts.solve_limb(rig,"thigh","calf","foot",suffix,local*foot,pole,basis)
	var elbow:=local*(wrist+Vector3(0.25*s,-0.24,-0.36))
	game.stunts.solve_limb(rig,"upperarm","lowerarm","hand",suffix,local*wrist,elbow,basis*Basis(Vector3.UP,-s*0.55))

func traffic_hit(other:Node3D,speed:float) -> void:
	if busy() or invulnerable>0 or game.active or game.stunts.is_riding or speed<3.3:
		return
	var p:=other.to_local(player.global_position)
	var size:Vector3=other.get_meta("body_size",Vector3(1.95,1.45,4.6))
	if absf(p.x)>size.x*0.5+0.23 or p.y>size.y+0.7 or p.z>size.z*0.5+0.5 or p.z<0:
		return
	var velocity:=other.global_basis.z*minf(4.5,speed*0.54)+Vector3.UP*1.2
	game.encounters._knock({"node":actor,"speed":0.0},velocity,2.1)
	if game.encounters.states.has(actor):
		state=State.FALL
		_start_view()
		player.velocity=Vector3.ZERO
		jumping=false
		jump_buffer=0
		_restore_actor(actor.rotation.y)

func _start_view() -> void:
	pose_view=game.first_person
	game.first_person=false
	player.visible=true
	actor.visible=true

func _end_view() -> void:
	state=State.FREE
	game.first_person=pose_view
	actor.visible=not pose_view
	game.chase_initialized=false

func _fall() -> void:
	if not game.encounters.states.has(actor):
		invulnerable=1.5
		_end_view()
		return
	var pelvis:Vector3=game.encounters.states[actor].p[0]
	var motion:=(pelvis-player.global_position).slide(Vector3.UP).limit_length(0.16)
	player.move_and_collide(motion)

# Test the full capsule and the swept door volume. The centre curb is drawn
# slightly above the ground plane so the floor ray determines standing height.
func _path_clear(query:PhysicsShapeQueryParameters3D,a:Vector3,b:Vector3) -> bool:
	var space:=get_world_3d().direct_space_state
	query.transform=Transform3D(Basis.IDENTITY,a)
	query.motion=b-a
	var result:=space.cast_motion(query)
	query.motion=Vector3.ZERO
	query.transform.origin=b
	return (result.is_empty() or result[0]>=0.999) and space.intersect_shape(query,1).is_empty()

func _side_clear(candidate:Node3D,s:float,entering:bool) -> bool:
	var size:Vector3=candidate.get_meta("body_size",Vector3(2,1.5,4.5))
	var x:=size.x*0.5
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=capsule
	q.exclude=[player.get_rid()]
	# Long vans have forward cabins. Align the approach and swing clearance
	# to the imported door pivot, keeping a fallback for older vehicles.
	var hinge:=candidate.find_child("Door_L" if s>0 else "Door_R",true,false) as Node3D
	var hinge_z:=candidate.to_local(hinge.global_position).z if hinge else 0.52
	var destination:=candidate.to_global(Vector3(s*(x+0.55),0.94,hinge_z-1.09))
	var floor_ray:=PhysicsRayQueryParameters3D.create(destination,destination-Vector3.UP*1.6)
	floor_ray.exclude=q.exclude
	var floor_hit:=get_world_3d().direct_space_state.intersect_ray(floor_ray)
	if floor_hit.is_empty() or absf(floor_hit.position.y-candidate.global_position.y)>0.31:
		return false
	destination.y=floor_hit.position.y+HALF_HEIGHT+0.02
	var swing:=candidate.to_global(Vector3(s*(x+0.76),0.94,hinge_z))
	if not _path_clear(q,destination,swing):
		return false
	route.clear()
	if entering:
		var start:=player.global_position+Vector3.UP*0.02
		if not _path_clear(q,start,destination):
			var at:=candidate.to_local(start)
			var end:=size.z*0.5+0.47
			var corner:=candidate.to_global(Vector3(s*(x+0.51),0.90,end if at.z>0 else -end))
			if not _path_clear(q,start,corner) or not _path_clear(q,corner,destination):
				return false
			route.append(corner)
		route.append(destination)
	side=s
	stand_point=destination
	return true

func prepare(candidate:Node3D,entering:bool) -> bool:
	if jumping:
		return false
	if not entering and game.car_velocity.length()>1.8:
		game.life._say("Остановитесь, чтобы выйти")
		return false
	if _side_clear(candidate,1,entering) or _side_clear(candidate,-1,entering):
		return true
	game.life._say("Нет места для открытия двери")
	return false

func transition(candidate:Node3D,entering:bool) -> void:
	car=candidate
	var model:Node3D=game.hero_visual if game.hero_visual else car
	door=model.find_child("Door_L" if side>0 else "Door_R",true,false) as Node3D
	if door:
		door_rest=door.basis
	var steering:=model.find_child("Steering*",true,false) as Node3D
	wheel=car.to_local(steering.global_position) if steering else Vector3(0.39,0.86,0.34)
	jump_buffer=0
	age=0
	player.collision_layer=0
	player.collision_mask=0
	state=State.APPROACH if entering else State.EXIT
	_start_view()
	if entering:
		_gait(2.8)
	else:
		_pose(1)

func advance(dt:float) -> void:
	if state==State.FREE:
		return
	if state==State.FALL:
		_fall()
		return
	if state==State.APPROACH:
		var direction:=route[0]-player.global_position
		var approach:=minf(3.4,1.55+direction.length()*1.5)
		if direction.length()>0.05:
			actor.rotation.y=lerp_angle(actor.rotation.y,atan2(direction.x,direction.z),1-exp(-dt*15))
		_gait(approach)
		player.global_position=player.global_position.move_toward(route[0],dt*approach)
		if player.global_position.is_equal_approx(route[0]):
			route.pop_front()
			if route.is_empty():
				state=State.ENTER
				_pose(0)
		return
	age=minf(DOOR_TIME,age+dt)
	var entering:=state==State.ENTER
	_pose(age/DOOR_TIME if entering else 1-age/DOOR_TIME)
	if age<DOOR_TIME:
		return
	if door:
		door.basis=door_rest
	_end_view()
	if entering:
		player.visible=door!=null
	else:
		player.global_position=stand_point
		player.collision_layer=1
		player.collision_mask=1
		_restore_actor(car.rotation.y)
		car=null
		door=null

func follow_car() -> void:
	if door:
		player.global_position=car.global_position
		actor.global_transform=car.global_transform*seated_transform

func _pose(t:float) -> void:
	anim.active=false
	rig.reset_bone_poses()
	var open:=smoothstep(0.07,0.31,t)*(1-smoothstep(0.72,0.98,t))
	if door:
		door.basis=Basis(Vector3.UP,-side*1.08*open)*door_rest
	var sit:=smoothstep(0.24,0.74,t)
	var tuck:=sin(PI*sit)
	var stand:=car.to_local(stand_point)
	var seat:=wheel-Vector3(0,0.31,0.46)
	var hip:=stand.lerp(seat,sit)-Vector3.UP*0.16*tuck
	var angle:=-side*0.61*(1-smoothstep(0.16,0.65,t))
	var lean:=0.11+0.64*tuck-0.20*sit
	var basis:=Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,lean)
	var origin:=hip-basis*hip_rest
	player.global_position=car.global_position
	actor.global_transform=car.global_transform*Transform3D(basis,origin)
	seated_transform=Transform3D(basis,origin)
	var local:=rig.global_transform.affine_inverse()*car.global_transform
	for s:float in [1.0,-1.0]:
		var delay:=0.17 if side==s else 0.0
		var stride:=smoothstep(0.21+delay,0.64+delay,t)
		var foot:=stand+Vector3(0.14*s,-0.80,0.02)
		foot=foot.lerp(seat+Vector3(0.14*s,-0.29,0.58),stride)+Vector3.UP*0.25*sin(PI*stride)
		var hand:=hip+Vector3(s*0.26,0.03,0.20)
		var grip:=wheel+Vector3(s*0.146,0.035,-0.056)
		var hold:=smoothstep(0.12,0.31,t)*(1-smoothstep(0.74,0.94,t))
		if s==side:
			var handle:=Vector3((absf(stand.x)-0.61+0.71*open)*side,0.86,-0.28+0.41*open)
			if door:
				var pivot:=car.to_local(door.global_position)
				handle=Vector3(pivot.x,clampf(wheel.y-0.04,0.74,1.19),pivot.z)
				handle+=Basis(Vector3.UP,-side*1.08*open)*Vector3(side*0.06,0,-0.84)
			hand=hand.lerp(handle,hold)
		hand=hand.lerp(grip,smoothstep(0.65,0.99,t) if s==side else smoothstep(0.27,0.59,t))
		_limbs(s,local,foot,hand)

func focus() -> Vector3:
	if state==State.FALL:
		return player.global_position-Vector3.UP*0.19
	return (player.global_position if state==State.APPROACH else stand_point).lerp(car.global_position+Vector3.UP*0.92,0.23)

func eye() -> Vector3:
	if state==State.FALL:
		return focus()+Vector3(sin(game.yaw)*3.1,1.6,cos(game.yaw)*3.1)
	return focus()+car.basis*Vector3(2.75*side,0.86,-2.22)
