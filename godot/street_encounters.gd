extends Node3D

signal contact(kind:String, person:Node3D)
signal wanted_changed(level:int)
const BUTTON := Vector2(40,205)
const STEP := 1.0/90.0
const BONES := ["pelvis","spine_01","spine_02","spine_03","neck_01","head","clavicle_l","upperarm_l","lowerarm_l","hand_l","clavicle_r","upperarm_r","lowerarm_r","hand_r","thigh_l","calf_l","foot_l","thigh_r","calf_r","foot_r"]
const PARENTS := [-1,0,1,2,3,4,3,6,7,8,3,10,11,12,0,14,15,0,17,18]
const CHILD := [1,2,3,4,5,-1,7,8,9,-1,11,12,13,-1,15,16,-1,18,19,-1]
const BRACES := [[6,10],[7,11],[14,17],[6,0],[10,0],[7,4],[11,4],[3,14],[3,17]]
var game
var states := {}
var wanted := 0
var warning := 0.0
var remaining := 0.0
var side := 1.0
var kick := false
var struck := false
var button := Label.new()
var rig:Skeleton3D
var arm := -1
var previous_vehicle:Node3D
var previous_pos:Vector3

func setup(city) -> void:
	game=city
	process_physics_priority=10
	var layer:=CanvasLayer.new()
	layer.layer=49
	add_child(layer)
	layer.add_child(button)
	button.mouse_filter=Control.MOUSE_FILTER_IGNORE
	button.position=BUTTON-Vector2(34,28)
	button.size=Vector2(68,56)
	button.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.03,0.06,0.1,0.76)
	style.set_corner_radius_all(24)
	button.add_theme_stylebox_override("normal",style)
	button.hide()
	rig=_skeleton(game.actor)

func _skeleton(node:Node3D) -> Skeleton3D:
	var nodes:=node.find_children("*","Skeleton3D",true,false)
	return null if nodes.is_empty() else nodes[0]

func _riding() -> bool:
	var stunts=game.get("stunts")
	if stunts==null:
		return false
	return stunts.is_riding() if stunts.has_method("is_riding") else bool(stunts.get("is_riding"))

func _available() -> bool:
	if game==null or get_tree().paused or _riding() or (game.get("driver") and game.driver.busy()):
		return false
	if game.hud and (game.hud.settings_dialog.visible or game.hud.credits_dialog.visible):
		return false
	return not game.active or (game.vehicle!=null and game.vehicle.get_meta("scooter",false))

func _input(event:InputEvent) -> void:
	var tap:bool=event is InputEventScreenTouch and event.pressed and event.position.distance_to(BUTTON)<=34
	if not tap and not (event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F):
		return
	if _available():
		get_viewport().set_input_as_handled()
		attack()

func _forward() -> Vector3:
	var angle:float=game.vehicle_heading if game.active else game.yaw+PI
	return Vector3(sin(angle),0,cos(angle))

func attack() -> void:
	if remaining>0 or not _available():
		return
	kick=game.active
	remaining=0.52 if kick else 0.46
	struck=false
	side=-side
	if kick:
		var nearest:=9.0
		for data in game.pedestrians:
			var delta:Vector3=data.node.position-game.vehicle.position
			if delta.length_squared()<nearest:
				nearest=delta.length_squared()
				side=1.0 if delta.dot(Vector3.UP.cross(_forward()))>0 else -1.0
	else:
		game.actor.rotation.y=game.yaw+PI
	if rig:
		arm=rig.find_bone(("thigh" if kick else "upperarm")+("_l" if side>0 else "_r"))

func _process(_delta:float) -> void:
	if game==null:
		return
	button.visible=_available()
	button.text=("Пинок" if game.active else "Удар")+ ("\n"+"★".repeat(wanted) if wanted else "")
	button.modulate=Color.LIGHT_GRAY if remaining>0 else Color.WHITE
	if arm>=0 and remaining>0:
		var t:=sin(PI*remaining/(0.52 if kick else 0.46))
		var pose:=rig.get_bone_global_pose(arm)
		var tip:=rig.get_bone_global_pose(rig.find_bone(("calf" if kick else "lowerarm")+("_l" if side>0 else "_r")))
		var direction:=Vector3.UP.cross(_forward())*side if kick else _forward()
		var local:=rig.global_basis.inverse()*direction
		var rot:=Quaternion((tip.origin-pose.origin).normalized(),local.normalized())
		pose.basis=Basis(rot)*pose.basis
		rig.set_bone_global_pose_override(arm,pose,t,true)

func _hit() -> void:
	var origin:Vector3=game.vehicle.position if kick else game.player.position
	origin.y=0.12
	var f:=_forward()
	var lateral:=Vector3.UP.cross(f)*side
	var point:=origin+f*(0.19 if kick else 0.63)+lateral*(0.77 if kick else 0.13)
	var best:=0.36 if kick else 0.40
	var target:Dictionary={}
	for data in game.pedestrians:
		var npc:Node3D=data.node
		if not npc.visible or states.get(npc,{}).has("rag"):
			continue
		var distance:=npc.position.distance_to(point)
		if distance>=best:
			continue
		var ray:=PhysicsRayQueryParameters3D.create(origin+Vector3.UP,npc.position+Vector3.UP)
		ray.exclude=[game.player.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		best=distance
		target=data
	if target.is_empty():
		return
	var person:Node3D=target.node
	if kick:
		_knock(target,lateral*1.35,3.2)
		game.vehicle_speed*=0.96
		game.car_velocity*=0.96
		contact.emit("kick",person)
		return
	wanted=mini(3,wanted+1)
	warning=45.0
	wanted_changed.emit(wanted)
	if states.has(person):
		_knock(target,f*1.5,3.2)
		if game.get("life")!=null:
			game.life.record_npc(2,person)
		contact.emit("knockdown",person)
	else:
		states[person]={"route":target,"speed":target.speed,"time":0.48,"anchor":person.position}
		target.speed=0.0
		contact.emit("stagger",person)

func _knock(data:Dictionary,velocity:Vector3,duration:float) -> void:
	var person:Node3D=data.node
	var skeleton:=_skeleton(person)
	if skeleton==null:
		return
	var ids:=PackedInt32Array()
	var points:=PackedVector3Array()
	var prev:=PackedVector3Array()
	var poses:Array[Transform3D]=[]
	var links:=[]
	for i in BONES.size():
		var id:=skeleton.find_bone(BONES[i])
		if id<0:
			return
		ids.append(id)
		var pose:=skeleton.global_transform*skeleton.get_bone_global_pose(id)
		poses.append(pose)
		points.append(pose.origin)
		var bias:float=(i%3-1)*0.416
		prev.append(pose.origin-(velocity+Vector3(bias,0.65+(i%4)*0.13,-bias))*STEP)
		if i>0:
			links.append([PARENTS[i],i,points[i].distance_to(points[PARENTS[i]]),0.5])
	for pair in BRACES:
		links.append([pair[0],pair[1],points[pair[0]].distance_to(points[pair[1]]),0.4])
	var speed:float=states.get(person,{}).get("speed",data.speed)
	person.rotation.x=0
	var walls:Array[Rect2]=[]
	var center:=Vector2(person.global_position.x,person.global_position.z)
	# Cache only nearby footprints once per fall, outside the solver loop.
	for building in game.footprints:
		var poly:Array=building.p
		var lo:=Vector2(poly[0][0],poly[0][1])
		var hi:=Vector2(poly[2][0],poly[2][1])
		var rect:=Rect2(lo,hi-lo).abs()
		if rect.grow(6.0).has_point(center):
			walls.append(rect.grow(0.08))
	states[person]={"walls":walls,"rag":skeleton,"ids":ids,"p":points,"prev":prev,"poses":poses,"links":links,"time":duration,"acc":0.0,"route":data,"speed":speed,"anchor":person.position}
	data.speed=0.0

func _step(s:Dictionary) -> void:
	var p:PackedVector3Array=s.p
	var prev:PackedVector3Array=s.prev
	for i in p.size():
		var pos:=p[i]
		p[i]+=(pos-prev[i])*0.989+Vector3.DOWN*9.81*STEP*STEP
		prev[i]=pos
	for iteration in 9:
		for link in s.links:
			var d:=p[link[1]]-p[link[0]]
			var dist:=d.length()
			if dist>0.00001:
				var offset:Vector3=d*((dist-link[2])/dist*link[3])
				p[link[0]]+=offset
				p[link[1]]-=offset
		for i in p.size():
			for wall:Rect2 in s.walls:
				if wall.has_point(Vector2(p[i].x,p[i].z)):
					p[i].x=prev[i].x
					p[i].z=prev[i].z
			var floor_y:=0.12+(0.13 if i==5 else 0.15 if i==0 or i==3 else 0.055 if i==9 or i==13 else 0.075)
			if p[i].y<floor_y:
				p[i].y=floor_y
				prev[i]=prev[i].lerp(p[i],0.36)
				prev[i].y=floor_y

func _apply(s:Dictionary) -> void:
	var skeleton:Skeleton3D=s.rag
	var inv:=skeleton.global_transform.affine_inverse()
	var weight:=smoothstep(0.0,0.55,s.time)
	for i in BONES.size():
		var j:int=CHILD[i] if CHILD[i]>=0 else PARENTS[i]
		var pose:Transform3D=s.poses[i]
		var a:Vector3=s.poses[j].origin-pose.origin
		var b:Vector3=s.p[j]-s.p[i]
		if a.length_squared()>0.000001 and b.length_squared()>0.000001:
			pose.basis=Basis(Quaternion(a.normalized(),b.normalized()))*pose.basis
		pose.origin=s.p[i]
		skeleton.set_bone_global_pose_override(s.ids[i],inv*pose,weight,true)

func _recover(person:Node3D,s:Dictionary) -> void:
	if is_instance_valid(person):
		person.rotation.x=0
		s.route.speed=s.speed
		if s.has("rag"):
			s.rag.clear_bones_global_pose_override()
	states.erase(person)

func _vehicles() -> void:
	if not game.active or not game.vehicle or _riding():
		previous_vehicle=null
		return
	var car:Node3D=game.vehicle
	var start:=previous_pos if car==previous_vehicle else car.position
	previous_vehicle=car
	previous_pos=car.position
	if absf(game.vehicle_speed)<2.0:
		return
	var scooter:bool=car.get_meta("scooter",false)
	var half:Vector3=car.get_meta("body_size",Vector3(0.55,1.2,1.8))*0.5
	var f:=_forward()*signf(game.vehicle_speed)
	for data in game.pedestrians:
		var npc:Node3D=data.node
		if not npc.visible or states.get(npc,{}).has("rag"):
			continue
		var d:=npc.position-car.position
		var front:=d.dot(f)
		if front < -0.15-start.distance_to(car.position) or front>half.z+0.19 or absf(d.dot(Vector3.UP.cross(f)))>half.x+0.19:
			continue
		_knock(data,f*minf(3.2,absf(game.vehicle_speed)*0.48),3.0)
		var slowdown:=0.86 if scooter else 0.68
		game.vehicle_speed*=slowdown
		game.car_velocity*=slowdown
		contact.emit("vehicle",npc)

func _physics_process(dt:float) -> void:
	if game==null:
		return
	if warning>0:
		warning=maxf(0,warning-dt)
		if warning==0:
			wanted=0
			wanted_changed.emit(0)
	if remaining>0:
		remaining=maxf(0,remaining-dt) if kick==game.active and _available() else 0.0
		if remaining>0 and not struck and remaining<=(0.26 if kick else 0.23):
			struck=true
			_hit()
		if remaining==0 and arm>=0:
			rig.set_bone_global_pose_override(arm,Transform3D.IDENTITY,0,false)
			arm=-1
	_vehicles()
	for person in states.keys():
		var s:Dictionary=states[person]
		if not is_instance_valid(person) or person.position.distance_squared_to(s.anchor)>144:
			_recover(person,s)
			continue
		s.time-=dt
		if s.has("rag"):
			if s.time<=0:
				_recover(person,s)
				continue
			s.acc+=minf(dt,0.067)
			while s.acc>=STEP:
				_step(s)
				s.acc-=STEP
			_apply(s)
		elif s.time>0:
			person.rotation.x=-0.24*sin(PI*s.time/0.48)
		else:
			person.rotation.x=0
			s.route.speed=s.speed*(1.6 if s.time> -1.5 else 1.0)
			if s.time< -8:
				_recover(person,s)
