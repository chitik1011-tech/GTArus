extends Node3D

signal landed(kind:int, points:int)
const TRICKS := ["Прыжок", "Tailwhip", "180°"]
const FLIGHT := 11.0/12.0
var game
var is_riding:bool=false
var bicycle:=false
var speed:=0.0
var heading:=0.0
var combo:=0
var combo_time:=0.0
var score:=0
var money:=0
var tricks:=0
var selected:=0
var airborne:=-1
var age:=0.0
var manual:=0.0
var balance:=0.0
var manual_time:=0.0
var pedal:=0.0
var rig:Node3D
var frame:Node3D
var skeleton:Skeleton3D
var wheels:Array[Node3D]=[]
var pedals:Array[Node3D]=[]
var buttons:Array[Button]=[]
var fingers:={}
var saved:={}
var palette:={}
var contacts:={}

func setup(city) -> void:
	game=city
	add_to_group("stunt_ride")
	var layer:=CanvasLayer.new()
	layer.layer=49
	add_child(layer)
	for i in 4:
		var b:=Button.new()
		layer.add_child(b)
		b.focus_mode=Control.FOCUS_NONE
		b.mouse_filter=Control.MOUSE_FILTER_IGNORE
		b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		b.size=Vector2(124,48)
		b.position=game.hud.size-Vector2(365-(i%2)*132,78+floori(i/2.0)*55)
		buttons.append(b)
	_refresh()

func _refresh() -> void:
	buttons[0].text="Сойти" if is_riding else "Самокат"
	buttons[1].text=TRICKS[selected]+" ›" if is_riding else "Велосипед"
	buttons[2].text="Вилли"
	buttons[3].text="Трюк ×%d" % maxi(1,combo)
	for i in 4:
		buttons[i].visible=not game.active and (i<2 or is_riding)

func _process(_dt:float) -> void:
	if game and buttons[0].visible==game.active:
		_refresh()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_PAUSED:
		fingers.clear()

func _input(e:InputEvent) -> void:
	if not game or game.active or game.hud.settings_dialog.visible:
		return
	if e is InputEventKey and is_riding and e.keycode==KEY_E:
		get_viewport().set_input_as_handled()
		if e.pressed and not e.echo:
			dismount()
		return
	if e is InputEventScreenDrag:
		if fingers.has(e.index):
			get_viewport().set_input_as_handled()
		return
	if not (e is InputEventScreenTouch or (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT)):
		return
	var id:int=e.index if e is InputEventScreenTouch else -1
	if not e.pressed:
		if fingers.erase(id):
			get_viewport().set_input_as_handled()
		return
	var action:=-1
	for i in buttons.size():
		if buttons[i].visible and buttons[i].get_global_rect().has_point(e.position):
			action=i
	if is_riding and e.position.distance_to(game.hud._buttons()[0])<35:
		action=0
	if action<0:
		return
	get_viewport().set_input_as_handled()
	fingers[id]=action
	if not is_riding:
		mount(action==1)
	elif action==0:
		dismount()
	elif action==1:
		selected=(selected+1)%3
		_refresh()
	elif action==3:
		jump()

func mount(bike:bool) -> bool:
	if is_riding or game.active or get_tree().paused:
		return false
	saved={"physics":game.is_physics_processing(),"pose":game.actor.transform,"fov":game.camera.fov,"playing":game.actor_anim.active,"brake":game.handbrake}
	game.set_physics_process(false)
	game.actor_anim.active=false
	skeleton=game.actor.find_child("*Skeleton*",true,false) as Skeleton3D
	if not skeleton:
		skeleton=game.actor.find_children("*","Skeleton3D",true,false)[0]
	saved.bones=[]
	for i in skeleton.get_bone_count():
		saved.bones.append([skeleton.get_bone_pose_position(i),skeleton.get_bone_pose_rotation(i),skeleton.get_bone_pose_scale(i)])
	skeleton.reset_bone_poses()
	bicycle=bike
	heading=game.yaw+PI
	is_riding=true
	game.player.velocity=Vector3.ZERO
	_build()
	_pose(0,0)
	_refresh()
	return true

func dismount() -> void:
	if not is_riding:
		return
	is_riding=false
	game.actor.transform=saved.pose
	for i in skeleton.get_bone_count():
		skeleton.set_bone_pose_position(i,saved.bones[i][0])
		skeleton.set_bone_pose_rotation(i,saved.bones[i][1])
		skeleton.set_bone_pose_scale(i,saved.bones[i][2])
	game.actor_anim.active=saved.playing
	game.camera.fov=saved.fov
	game.player.velocity=Vector3.ZERO
	game.hud.move=Vector2.ZERO
	game.handbrake=saved.brake
	game.set_physics_process(saved.physics)
	rig.queue_free()
	wheels.clear()
	pedals.clear()
	fingers.clear()
	manual=0
	manual_time=0
	balance=0
	speed=0
	pedal=0
	airborne=-1
	combo=0
	combo_time=0
	_refresh()

func _exit_tree() -> void:
	if is_riding and is_instance_valid(game.actor):
		dismount()

func jump() -> bool:
	if not is_riding or airborne!=-1 or not game.player.is_on_floor():
		return false
	airborne=selected
	age=0
	return true

func _physics_process(dt:float) -> void:
	if not is_riding:
		return
	var input:Vector2=game.hud.move
	var throttle:=maxf(-input.y,0)
	speed=move_toward(speed,throttle*(6.5 if bicycle else 8.5),dt*(9 if input.y>0.2 else (4 if throttle>0 else 1.6)))
	var turn:=-input.x*minf(1,speed/2.0)*1.95*dt
	heading+=turn
	game.yaw+=turn
	var forward:=Vector3(sin(heading),0,cos(heading))
	var body:CharacterBody3D=game.player
	body.velocity=forward*speed+Vector3.UP*(body.velocity.y-12*dt)
	body.move_and_slide()
	speed=clampf(body.velocity.dot(forward),0,speed)
	pedal+=speed*dt*1.5
	for wheel in wheels:
		wheel.rotate_x(speed*dt/(0.335 if bicycle else 0.13))
	var lifting:=fingers.values().has(2) and speed>0.75 and airborne==-1
	manual=move_toward(manual,lerpf(23,43,throttle) if lifting else 0.0,dt*(70 if lifting else 100))
	if lifting and manual>16:
		manual_time+=dt
	else:
		if manual_time>0.5:
			score+=int(120*manual_time)
		manual_time=0
	balance=balance+dt if lifting and manual>38 and throttle>0.92 else maxf(0,balance-dt*2)
	if balance>2.6:
		dismount()
		return
	combo_time=maxf(0,combo_time-dt)
	if combo_time==0 and combo>0:
		combo=0
		_refresh()
	if airborne>=0:
		age+=dt
		if age>=FLIGHT:
			if airborne==2:
				heading+=PI
				game.yaw+=PI
				speed=0
			combo=mini(combo+1,5)
			combo_time=4
			score+=100*combo
			money+=10*combo
			tricks+=1
			var kind:=airborne
			airborne=-1
			_refresh()
			if game.get("life"):
				game.life.record_trick(100*combo)
			landed.emit(kind,100*combo)
			if not is_riding:
				return
	var phase:=age/FLIGHT if airborne>=0 else 0.0
	_pose(phase,input.x)
	game.ai_time+=dt
	if game.ai_time>=0.05:
		game._tick_city_life(game.ai_time)
		game.ai_time=0
		for data in game.pedestrians:
			var npc:Node3D=data.node
			var distance:=Vector2(npc.position.x-body.position.x,npc.position.z-body.position.z).length()
			if distance>1.5:
				contacts.erase(npc)
			elif distance<0.68 and speed>2.0 and airborne<0 and not contacts.has(npc):
				contacts[npc]=true
				speed*=0.68
				if game.get("life"):
					game.life.record_npc(0,npc)
	game._update_camera(dt)
	var arm:=game.camera.get_parent() as SpringArm3D
	if arm:
		arm.position.y+=rig.position.y+0.88+(0.1 if not bicycle else -0.12)
	game.camera.fov+=speed*0.45*(1-exp(-dt/0.1))

func _pose(phase:float,steer:float) -> void:
	var lift:=5.5*phase*FLIGHT-6*phase*phase*FLIGHT*FLIGHT
	var pitch:=-deg_to_rad(manual+22*sin(phase*PI))
	var rotation_y:=heading+(PI*phase if airborne==2 else 0.0)
	var rear:=Vector3(0,0.335 if bicycle else 0.13,-0.52)
	rig.basis=Basis(Vector3.UP,rotation_y)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,steer*speed*0.034)
	rig.position=Vector3.UP*(lift-0.88)+rear.rotated(Vector3.UP,rotation_y)-rig.basis*rear
	frame.rotation.y=TAU*phase if airborne==1 else 0.0
	var crouch:=maxf(manual/43,sin(phase*PI))
	game.actor.transform=rig.transform.translated_local(Vector3(0,-0.11 if bicycle else 0.09-crouch*0.12,-0.1))
	for i in 2:
		var sign_x:=1.0 if i==0 else -1.0
		var foot:=Vector3(0.045*sign_x,0.245,0.11 if i==0 else -0.17)
		if bicycle:
			foot=Vector3(0.15*sign_x,0.36+sign_x*0.13*sin(pedal),0.10+sign_x*0.13*cos(pedal))
			pedals[i].position=foot-Vector3.UP*0.065
		foot.y+=sin(phase*PI)*0.16
		var suffix:="_l" if i==0 else "_r"
		_limb("thigh","calf","foot",suffix,foot,Vector3(0.22*sign_x,0.62,0.4))
		_limb("upperarm","lowerarm","hand",suffix,Vector3(0.25*sign_x,1.02 if bicycle else 1.19,0.46),Vector3(0.38*sign_x,0.9,0.2))

# Two-bone solve in skeleton metres. Sam's feet are separate root bones.
func _limb(a:String,b:String,c:String,suffix:String,target:Vector3,pole:Vector3) -> void:
	var to_local_rig:=skeleton.global_transform.affine_inverse()*rig.global_transform
	var i:=skeleton.find_bone(a+suffix)
	var j:=skeleton.find_bone(b+suffix)
	var k:=skeleton.find_bone(c+suffix)
	var upper:=skeleton.get_bone_global_rest(i)
	var lower:=skeleton.get_bone_global_rest(j)
	var end:=skeleton.get_bone_global_rest(k)
	var u:=lower.origin-upper.origin
	var v:=end.origin-lower.origin
	var line:=to_local_rig*target-upper.origin
	var d:=clampf(line.length(),absf(u.length()-v.length())+0.001,u.length()+v.length()-0.001)
	var axis:=line.normalized()
	var length_a:=(d*d+u.length_squared()-v.length_squared())/(2*d)
	var bend:=(to_local_rig*pole-upper.origin).slide(axis).normalized()
	var elbow:=axis*length_a+bend*sqrt(maxf(0,u.length_squared()-length_a*length_a))
	upper.basis=Basis(Quaternion(u.normalized(),elbow.normalized()))*upper.basis
	lower.basis=Basis(Quaternion(v.normalized(),(axis*d-elbow).normalized()))*lower.basis
	lower.origin=upper.origin+elbow
	skeleton.set_bone_global_pose(i,upper)
	skeleton.set_bone_global_pose(j,lower)
	if skeleton.get_bone_parent(k)==-1:
		end.origin=upper.origin+axis*d
		skeleton.set_bone_global_pose(k,end)

func _part(parent:Node3D,mesh:Mesh,p:Vector3,color:String) -> MeshInstance3D:
	if not palette.has(color):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(color)
		mat.metallic=0.1 if color=="202329" else 0.72
		mat.roughness=0.76 if color=="202329" else 0.3
		palette[color]=mat
	var part:=MeshInstance3D.new()
	part.mesh=mesh
	part.material_override=palette[color]
	parent.add_child(part)
	part.position=p
	return part

func _tube(parent:Node3D,a:Vector3,b:Vector3,r:float,color:String) -> void:
	var cylinder:=CylinderMesh.new()
	cylinder.top_radius=r
	cylinder.bottom_radius=r
	cylinder.radial_segments=14
	cylinder.height=a.distance_to(b)
	_part(parent,cylinder,(a+b)*0.5,color).quaternion=Quaternion(Vector3.UP,(b-a).normalized())

func _build() -> void:
	rig=Node3D.new()
	game.player.add_child(rig)
	frame=Node3D.new()
	rig.add_child(frame)
	var radius:=0.335 if bicycle else 0.13
	var back:=Vector3(0,radius,-0.52)
	var front:=Vector3(0,radius,0.54)
	var handle:=Vector3(0,1.02 if bicycle else 1.19,0.46)
	for point in [front,back]:
		var wheel:=Node3D.new()
		frame.add_child(wheel)
		wheel.position=point
		wheels.append(wheel)
		var tire:=TorusMesh.new()
		tire.inner_radius=radius-0.06
		tire.outer_radius=radius
		_part(wheel,tire,Vector3.ZERO,"202329").rotation.z=PI/2
		_tube(wheel,Vector3.LEFT*0.05,Vector3.RIGHT*0.05,0.032,"8896a2")
		for i in (10 if bicycle else 3):
			var spoke:=Vector3.UP.rotated(Vector3.RIGHT,PI*i/(10 if bicycle else 3))*(radius-0.04)
			_tube(wheel,-spoke,spoke,0.003 if bicycle else 0.016,"8896a2")
	_tube(frame,front,handle,0.025,"50b9cd")
	_tube(frame,handle+Vector3.LEFT*0.3,handle+Vector3.RIGHT*0.3,0.019,"202329")
	if bicycle:
		var seat:=Vector3(0,0.71,-0.14)
		var crank:=Vector3(0,0.295,0.1)
		var neck:=front.lerp(handle,0.73)
		for pair in [[back,seat],[seat,crank],[back,crank],[crank,neck],[neck,seat]]:
			_tube(frame,pair[0],pair[1],0.022,"f07833")
		_tube(frame,seat+Vector3.BACK*0.09,seat-Vector3.BACK*0.12,0.065,"202329")
		for i in 2:
			var pad:=BoxMesh.new()
			pad.size=Vector3(0.13,0.025,0.087)
			pedals.append(_part(frame,pad,crank,"202329"))
	else:
		var deck:=BoxMesh.new()
		deck.size=Vector3(0.2,0.078,0.81)
		_part(frame,deck,Vector3(0,0.14,0),"202329")
		_tube(frame,back,front,0.043,"50b9cd")
