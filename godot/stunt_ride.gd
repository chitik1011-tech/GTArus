extends Node3D

signal landed(kind:int, points:int)
const TRICKS := ["Bunny hop", "Tailwhip", "180°", "Barspin", "360°"]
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
var tilt_speed:=0.0
var weight:=0.0
var anchor_y:=0.0
var balance_id:=-2
var nose:=false
var front:Vector3
var impact:=0.0
var falling:=0.0
var cam_height:=0.0
var cam_range:=3.8
var last_move:=""
var banner:=Label.new()
var manual_time:=0.0
var pedal:=0.0
var rig:Node3D
var frame:Node3D
var steering:Node3D
var grips:Array[Node3D]=[]
var rests:Array[Vector3]=[]
var rear:Vector3
var crank:Node3D
var push:=0.0
var brake:=0.0
var bar:=0.0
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
	for i in 5:
		var b:=Button.new()
		layer.add_child(b)
		b.focus_mode=Control.FOCUS_NONE
		b.mouse_filter=Control.MOUSE_FILTER_IGNORE
		b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		b.size=Vector2(124,48)
		b.position=game.hud.size-Vector2(365-(i%2)*132,78+floori(i/2.0)*55)
		buttons.append(b)
	layer.add_child(banner)
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position=Vector2(game.hud.size.x/2-205,10)
	banner.size=Vector2(410,54)
	banner.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	banner.mouse_filter=Control.MOUSE_FILTER_IGNORE
	banner.add_theme_constant_override("outline_size",6)
	banner.add_theme_color_override("font_outline_color",Color("101723"))
	_refresh()

func _refresh() -> void:
	buttons[0].text="Сойти" if is_riding else "Самокат"
	buttons[1].text=TRICKS[selected]+" ›" if is_riding else "Велосипед"
	buttons[2].text="Wheelie ↕"
	buttons[4].text="Nose ↕"
	banner.visible=is_riding
	buttons[3].text="Трюк ×%d" % maxi(1,combo)
	for i in 5:
		buttons[i].visible=not game.active and (i<2 or is_riding)

func _process(_dt:float) -> void:
	if game and buttons[0].visible==game.active:
		_refresh()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_PAUSED:
		fingers.clear()
		balance_id=-2

func _input(e:InputEvent) -> void:
	if not game or game.active or game.hud.settings_dialog.visible or game.hud.credits_dialog.visible:
		return
	if e is InputEventKey and is_riding and e.keycode==KEY_E:
		get_viewport().set_input_as_handled()
		if e.pressed and not e.echo:
			dismount()
		return
	if e is InputEventScreenDrag:
		if e.index==balance_id:
			weight=clampf((e.position.y-anchor_y)/65.0,-1,1)
		if fingers.has(e.index):
			get_viewport().set_input_as_handled()
		return
	if not (e is InputEventScreenTouch or (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT)):
		return
	var id:int=e.index if e is InputEventScreenTouch else -1
	if not e.pressed:
		if id==balance_id:
			balance_id=-2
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
		selected=(selected+1)%TRICKS.size()
		_refresh()
	elif action in [2,4] and balance_id==-2:
		balance_id=id
		anchor_y=e.position.y
		weight=0
		nose=action==4
	elif action==3:
		jump()

func mount(bike:bool) -> bool:
	if is_riding or game.active or get_tree().paused or (game.get("driver") and (game.driver.busy() or game.driver.jumping)):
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
	# Curl the distal joints around the bar in Sam's rest coordinate system.
	for side in ["_l","_r"]:
		for finger in ["index","middle","ring","pinky"]:
			for joint in ["_02","_03"]:
				var idx:=skeleton.find_bone(finger+joint+side)
				var axis:=skeleton.get_bone_global_rest(idx).basis.inverse()*Vector3.RIGHT
				skeleton.set_bone_pose_rotation(idx,skeleton.get_bone_pose_rotation(idx)*Quaternion(axis.normalized(),0.77))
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
	grips.clear()
	rests.clear()
	bar=0
	push=0
	brake=0
	fingers.clear()
	balance_id=-2
	weight=0
	tilt_speed=0
	falling=0
	impact=0
	cam_height=0
	cam_range=3.8
	last_move=""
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
	if not is_riding or falling>0 or airborne!=-1 or not game.player.is_on_floor():
		return false
	airborne=selected
	age=0
	return true

func _physics_process(dt:float) -> void:
	if not is_riding:
		return
	if falling>0:
		falling+=dt
		var roll:=smoothstep(0,0.52,falling)
		rig.rotation.z=roll*1.45
		rig.position.y=lerpf(rig.position.y,-0.73,roll)
		game.actor.transform=Transform3D(Basis(Vector3.UP,heading)*Basis(Vector3.BACK,-roll*1.41),Vector3(-sin(roll)*0.44,-0.88+0.13*roll,0))
		game._update_camera(dt)
		if falling>0.92:
			dismount()
		return
	var input:Vector2=game.hud.move
	var throttle:=maxf(-input.y,0)
	speed=move_toward(speed,throttle*(6.5 if bicycle else 8.5),dt*(9 if input.y>0.2 else (4 if throttle>0 else 1.6)))
	if manual< -8 and input.y>0.2:
		speed=move_toward(speed,0,dt*1.8)
	var turn:=-input.x*minf(1,speed/2.0)*1.95*dt
	heading+=turn
	game.yaw+=turn
	var forward:=Vector3(sin(heading),0,cos(heading))
	var body:CharacterBody3D=game.player
	body.velocity=forward*speed+Vector3.UP*(body.velocity.y-12*dt)
	body.move_and_slide()
	speed=clampf(body.velocity.dot(forward),0,speed)
	bar=lerpf(bar,-input.x*lerpf(0.48,0.22,speed/8.5),1-exp(-12*dt))
	brake=move_toward(brake,clampf(input.y,0,1),dt*6)
	push=move_toward(push,1.0 if throttle>0.15 and speed<8 and manual<1 and airborne<0 else 0.0,dt*6)
	if airborne<0:
		pedal=fmod(pedal+dt*(speed*1.5*throttle if bicycle else 6+speed*0.55),TAU)
	for wheel in wheels:
		wheel.rotate_object_local(Vector3.RIGHT,-speed*dt/rear.y)
	_update_balance(dt,throttle,input.x)
	if not is_riding or falling>0:
		return
	combo_time=maxf(0,combo_time-dt)
	if combo_time==0 and combo>0:
		combo=0
		last_move=""
		_refresh()
	if airborne>=0:
		age+=dt
		if age>=FLIGHT and body.is_on_floor():
			if airborne==2:
				heading+=PI
				game.yaw+=PI
				speed=0
			var kind:=airborne
			airborne=-1
			impact=1
			_award(kind,TRICKS[kind],150 if kind>=3 else 100)
			if not is_riding:
				return
	var title:String=TRICKS[airborne] if airborne>=0 else last_move
	var hint:="Удерживай ↕ и смещай вес"
	if absf(manual)>5 and airborne<0:
		title=_ground_name(throttle)
		var marker:=clampi(roundi(8+balance*8),0,16)
		hint="Вперёд  ["+"·".repeat(marker)+"◆"+"·".repeat(16-marker)+"]  Назад"
	banner.text="%s   ×%d    %d очк.\n%s"%[title,maxi(1,combo),score,hint]
	var phase:=minf(1,age/FLIGHT) if airborne>=0 else 0.0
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
	cam_height=lerpf(cam_height,0.52*speed/8.5+0.62*sin(PI*phase)+absf(manual)*0.006-impact*0.12,1-exp(-dt*9))
	cam_range=lerpf(cam_range,(3.3 if bicycle else 3.05)+0.13*speed+0.48*sin(PI*phase),1-exp(-dt*6))
	game._update_camera(dt)

func _ground_name(throttle:float) -> String:
	if manual<0:
		return "Stoppie" if brake>0.15 else "Nose manual"
	return "Wheelie" if throttle>0.15 else "Manual"

func _award(kind:int,title:String,base:int) -> void:
	combo=mini(combo+1,5)
	combo_time=4
	var points:=base*combo
	score+=points
	money+=10*combo
	tricks+=1
	last_move=title+" +"+str(points)
	_refresh()
	if game.get("life"):
		game.life.record_trick(points)
	landed.emit(kind,points)

func _update_balance(dt:float,throttle:float,turn:float) -> void:
	impact=move_toward(impact,0,dt*3.8)
	if balance_id==-2:
		weight=move_toward(weight,0,dt*5)
	var lifting:bool=balance_id!=-2 and speed>0.75 and airborne<0 and game.player.is_on_floor()
	var target:=0.0
	if lifting:
		var direction:=-1.0 if nose else 1.0
		if manual*direction>14:
			manual_time+=dt
			var drive:float=-brake if nose else throttle
			balance+=dt*(balance*0.85+weight*1.95+drive*0.26+direction*(0.08+absf(turn)*0.3)+0.12*sin(pedal))
			if absf(balance)>=1:
				falling=dt
				combo=0
				banner.text="Падение"
				return
		target=direction*(24 if nose else 31)+balance*19+weight*5
	else:
		if manual_time>0.45:
			var title:=_ground_name(throttle)
			_award(5+["Wheelie","Manual","Nose manual","Stoppie"].find(title),title,int(120*manual_time))
		manual_time=0
		balance=0
	# Damped pitch response in degrees, with a small compression at contact.
	var previous:=manual
	var rate:=11.0 if lifting else 16.0
	tilt_speed+=dt*(rate*rate*(target-manual)-1.72*rate*tilt_speed)
	manual+=tilt_speed*dt
	if not lifting and (manual*previous<=0 or absf(manual)<0.3):
		if absf(tilt_speed)>2:
			impact=maxf(impact,0.42)
		manual=0
		tilt_speed=0

func _pose(phase:float,steer:float) -> void:
	# GLBs face -Z. Movement heading and Sam's rest pose face +Z.
	var arc:=sin(PI*phase)
	var lift:=6*FLIGHT*FLIGHT*phase*(1-phase)
	var spin:=PI if airborne==2 else (TAU if airborne==4 else 0.0)
	var yaw:=heading+PI+spin*smoothstep(0,1,phase)
	var pitch:=deg_to_rad(manual+arc*(22*cos(PI*phase)+7))
	var facing:=Basis(Vector3.UP,yaw)
	rig.basis=facing*Basis(Vector3.BACK,-steer*speed*0.034)*Basis(Vector3.RIGHT,pitch)
	var pivot:=front if pitch<0 else rear
	rig.position=Vector3.UP*(lift-0.88)+facing*pivot-rig.basis*pivot
	steering.rotation.y=bar+(TAU*smoothstep(0.14,0.86,phase) if airborne==3 else 0.0)
	frame.rotation.y=TAU*smoothstep(0.16,0.84,phase) if airborne==1 else 0.0
	if bicycle:
		crank.rotation.x=-pedal
		for p in pedals:
			p.rotation.x=pedal
	var tuck:=maxf(absf(manual)/43,arc)+impact*0.75
	var hip:=Vector3(0,0.885-0.105*tuck-0.05*brake-0.06*push,0.066+0.055*tuck)
	if bicycle:
		hip=Vector3(0,0.987-0.038*tuck,0.20-0.08*tuck)
	hip.z+=weight*0.11+manual*0.002
	hip.y-=impact*0.065
	var lean:=-weight*0.24+pitch*0.42+(1.04 if bicycle else 0.48)+0.17*brake+0.13*tuck
	var torso:=Basis(Vector3.UP,PI+0.22*sin(TAU*phase)*minf(spin,1))*Basis(Vector3.RIGHT,lean)
	game.actor.transform=rig.transform*Transform3D(torso,hip-torso*Vector3(0,0.884,-0.1244))
	var neck:=skeleton.find_bone("neck_01")
	var head:=skeleton.get_bone_global_rest(neck)
	head.basis=Basis(Vector3.RIGHT,-lean*0.78)*head.basis
	skeleton.set_bone_global_pose(neck,head)
	var local:=skeleton.global_transform.affine_inverse()*rig.global_transform
	for i in 2:
		var side:=-1.0 if i==0 else 1.0
		var suffix:="_l" if i==0 else "_r"
		var foot:=rests[i]
		if bicycle:
			foot=crank.position+crank.basis*pedals[i].position+frame.position
		elif i==1:
			var stroke:=Vector3(0.155,0.065*maxf(0,-sin(pedal))-0.075*smoothstep(-0.25,0.25,sin(pedal)),0.24-0.27*cos(pedal))
			foot+=stroke*push*(1-arc)
			foot.z+=0.075*brake
		if airborne==1:
			foot+=Vector3(side*0.145,0.32,0)*arc
		foot+=Vector3(0,0.075 if bicycle else 0.067,0.07)
		var flat:=local.basis.orthonormalized()*Basis(Vector3.UP,PI)
		solve_limb(skeleton,"thigh","calf","foot",suffix,local*foot,local*Vector3(0.2*side,0.56,-0.48),flat)
		var grip:=rig.to_local(grips[i].global_position)
		var wrist:=grip+steering.basis*Vector3(0,0.067,0.086)
		var hand_basis:=steering.basis
		if airborne==3:
			var release:=smoothstep(0.08,0.28,phase)*(1-smoothstep(0.72,0.94,phase))
			wrist=wrist.lerp(steering.position+grips[i].position+Vector3(side*0.09,0.18,0.16+side*0.075*sin(TAU*phase)),release)
			hand_basis=hand_basis.slerp(Basis(Vector3.UP,bar),release)
		var palm:=local.basis.orthonormalized()*hand_basis*Basis(Vector3.UP,PI)*Basis(Vector3.UP,side*0.48)
		solve_limb(skeleton,"upperarm","lowerarm","hand",suffix,local*wrist,local*Vector3(0.43*side,0.87,0.23),palm)

# Solve both segments in skeleton space. Feet are roots, hands inherit forearm motion.
static func solve_limb(skeleton:Skeleton3D,a:String,b:String,c:String,suffix:String,target:Vector3,pole:Vector3,orientation:Basis) -> void:
	var i:=skeleton.find_bone(a+suffix)
	var j:=skeleton.find_bone(b+suffix)
	var k:=skeleton.find_bone(c+suffix)
	var upper:=skeleton.get_bone_global_rest(i)
	var lower:=skeleton.get_bone_global_rest(j)
	var end:=skeleton.get_bone_global_rest(k)
	var u:=lower.origin-upper.origin
	var v:=end.origin-lower.origin
	var line:=target-upper.origin
	var d:=clampf(line.length(),absf(u.length()-v.length())+0.001,u.length()+v.length()-0.001)
	var axis:=line.normalized()
	var length_a:=(d*d+u.length_squared()-v.length_squared())/(2*d)
	var bend:=(pole-upper.origin).slide(axis).normalized()
	var elbow:=axis*length_a+bend*sqrt(maxf(0,u.length_squared()-length_a*length_a))
	upper.basis=Basis(Quaternion(u.normalized(),elbow.normalized()))*upper.basis
	lower.basis=Basis(Quaternion(v.normalized(),(axis*d-elbow).normalized()))*lower.basis
	lower.origin=upper.origin+elbow
	end.origin=upper.origin+axis*d
	end.basis=orientation*end.basis
	skeleton.set_bone_global_pose(i,upper)
	skeleton.set_bone_global_pose(j,lower)
	skeleton.set_bone_global_pose(k,end)

func _build() -> void:
	var scene:=preload("res://micromobility/bicycle.glb") if bicycle else preload("res://micromobility/scooter.glb")
	rig=scene.instantiate() as Node3D
	game.player.add_child(rig)
	frame=rig.get_node("Deck")
	steering=rig.get_node("Steering")
	wheels.append(steering.get_node("FrontWheel"))
	wheels.append(frame.get_node("RearWheel"))
	front=rig.to_local(wheels[0].global_position)
	rear=rig.to_local(wheels[1].global_position)
	for side in ["L","R"]:
		grips.append(steering.get_node("Grip"+side))
		if bicycle:
			crank=frame.get_node("Crank")
			pedals.append(crank.get_node("Pedal"+side))
			rests.append(Vector3.ZERO)
		else:
			rests.append(rig.to_local(frame.get_node("Foot"+side).global_position))
