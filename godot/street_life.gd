extends Node

const ITEMS := ["Сигареты", "Пиво", "Вейп", "Самокрутка", "Жетон", "Кириешки", "Газировка"]
const PRICES := [50,40,120,60,100,25,35]
const TABS := ["Телефон","Магазин","Рюкзак","Задания"]
const GOALS := [3,2,3,20]
const TASKS := ["Сбить 3 прохожих на самокате","Привезти два самоката","Выиграть три драки","Собрать 20 жетонов","Все поручения выполнены"]
const PIN := Vector2(40,140)
const PICKUP := Vector2(-8,38)
const STATE := ["money","bag","debt","due","ring","visit","order","completed","mission","tricks","score","deliveries","stage","progress","started","counted","party_time","boost_time"]
var save_path := "user://street_life.cfg"
var game
var money := 500
# Ownership and rewards share an atomic save with the wallet.
var campaign_state := {}
var bag := [12,0,1,0,0,0,0]
var debt := 0
var due := 0.0
var ring := 0.0
var visit := 0.0
var order := 0
var completed := 0
var mission := -1
var tricks := 0
var score := 0
var deliveries := 0
var stage := 0
var progress := 0
var started := false
var counted := []
var party_time := 0.0
var boost_time := 0.0
var page := -1
var ui := Control.new()
var finger := -1
var pressed := -1
var notice := ""
var notice_time := 0.0
var checkpoint := 0.0
var item := -1
var remaining := 0.0
var duration := 0.0
var prop := Node3D.new()
var ik: SkeletonIK3D
var skeleton: Skeleton3D
var smoke := CPUParticles3D.new()
var valera: Node3D
var collector: Node3D
var markers: Array[Label3D] = []

func setup(city) -> void:
	game=city
	process_mode=Node.PROCESS_MODE_ALWAYS
	var layer:=CanvasLayer.new()
	layer.layer=65
	add_child(layer)
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(_draw)
	_restore()
	for npc in game.pedestrians:
		if valera==null or npc.node.position.distance_to(game.player.position)<valera.position.distance_to(game.player.position):
			valera=npc.node
	for color in [Color.GOLD,Color.ORANGE,Color.CYAN,Color.SALMON]:
		var label:=Label3D.new()
		label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test=true
		label.modulate=color
		label.hide()
		add_child(label)
		markers.append(label)
	_prepare_prop()
	_ensure_deliveries()

func save() -> void:
	var cfg:=ConfigFile.new()
	cfg.set_value("life","version",1)
	cfg.set_value("campaign","state",campaign_state)
	for key in STATE:
		cfg.set_value("life",key,get(key))
	var temp:=save_path+".tmp"
	if cfg.save(temp)!=OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(save_path))!=OK:
		_say("Ошибка записи сохранения")

func _restore() -> void:
	var cfg:=ConfigFile.new()
	if cfg.load(save_path)!=OK or cfg.get_value("life","version",0)!=1:
		return
	for key in STATE:
		var value=cfg.get_value("life",key,null)
		if typeof(value)!=typeof(get(key)):
			return
		if value is Array:
			if key=="bag" and value.size()!=7:
				return
			for n in value:
				if not n is int or n<0:
					return
		elif value is float and not is_finite(value):
			return
	for key in STATE:
		set(key,cfg.get_value("life",key))
	var saved=cfg.get_value("campaign","state",{})
	campaign_state=saved if saved is Dictionary else {}
	stage=clampi(stage,0,4)
	mission=clampi(mission,-1,3)
	order=clampi(order,0,2)
	money=maxi(money,0)
	progress=clampi(progress,0,GOALS[stage] if stage<4 else 0)

func _notification(what:int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		finger=-1
		if game!=null:
			save()

func _say(text:String) -> void:
	notice=text
	notice_time=3.0
	ui.queue_redraw()

func _open() -> void:
	page=0
	game.hud.move=Vector2.ZERO
	game.hud.look_id=-1
	game.hud.joystick_id=-1
	game.hud.mouse_look=false
	game.handbrake=false
	game.hud.set_process_input(false)
	game.hud.set_process(false)
	get_tree().paused=true
	ui.queue_redraw()

func close() -> void:
	if page<0:
		return
	page=-1
	finger=-1
	game.hud.set_process_input(true)
	game.hud.set_process(true)
	get_tree().paused=false
	ui.queue_redraw()

func _origin() -> Vector2:
	return (ui.size-Vector2(550,468))*0.5

func _hit(p:Vector2) -> int:
	if page<0:
		return 20 if p.distance_to(PIN)<=30 else -1
	var q:=p-_origin()
	if q.x<0 or q.x>=550 or q.y<0 or q.y>=468 or (q.x>475 and q.y<54):
		return 21
	if q.y>=54 and q.y<105:
		return 10+int(q.x/137.5)
	if q.y>=106 and q.y<428:
		return int((q.y-106)/46)
	return -1

func _input(event:InputEvent) -> void:
	if game==null or (page<0 and (get_tree().paused or game.hud.credits_dialog.visible)):
		return
	if page>=0:
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("ui_cancel"):
			close()
			return
	var id:=0
	if event is InputEventScreenTouch:
		id=event.index
	elif not (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		return
	var hit:=_hit(event.position)
	if event.pressed and finger==-1 and hit>=0:
		pressed=hit
		finger=id
		get_viewport().set_input_as_handled()
	elif not event.pressed and id==finger:
		finger=-1
		get_viewport().set_input_as_handled()
		if hit!=pressed or event.canceled:
			return
		if hit==20:
			_open()
		elif hit==21:
			close()
		elif hit>=10:
			page=hit-10
		elif hit>=0:
			_action(hit)
		ui.queue_redraw()

func _text(pos:Vector2,text:String,color:=Color.WHITE) -> void:
	ui.draw_string(ThemeDB.fallback_font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,17,color)

func _draw() -> void:
	if page<0:
		if get_tree().paused:
			return
		ui.draw_circle(PIN,29,Color("142638ef"))
		_text(PIN+Vector2(-17,6),"ЗОВ" if ring>0 else "  $",Color.GOLD)
		if notice_time>0:
			ui.draw_rect(Rect2(79,119,405,37),Color("112334dc"))
			_text(Vector2(90,144),notice)
		return
	var o:=_origin()
	ui.draw_rect(Rect2(Vector2.ZERO,ui.size),Color("030914ac"))
	ui.draw_rect(Rect2(o,Vector2(550,468)),Color("101d2c"))
	_text(o+Vector2(19,34),"НОВОГРАД     •     $%d"%money,Color.AQUAMARINE)
	_text(o+Vector2(482,34),"Назад")
	for i in 4:
		ui.draw_rect(Rect2(o+Vector2(i*137.5,54),Vector2(136,48)),Color("236058") if i==page else Color("26394c"))
		_text(o+Vector2(i*137.5+17,85),TABS[i])
	var rows:=[]
	match page:
		0: rows=["Взять $1000  •  вернуть $1200 за 180 с" if debt==0 else "Долг $1200  •  осталось %d с"%ceili(due),"Погасить долг","Ответить на звонок" if ring>0 else "Нет входящих","Достать телефон","Оплата ожидается" if debt>0 else "Долгов нет"]
		1,2:
			for i in 7:
				rows.append(ITEMS[i]+((" ×10" if i==0 else "")+"     $%d"%PRICES[i] if page==1 else "     ×%d"%bag[i]))
		3:
			rows=["Курьер  •  $180" if order==0 else ("Забрать заказ на самокате" if order==1 else "Отвезти заказ"),"Валера  •  поговорить рядом",TASKS[stage]+"   %d"%progress,"Начать маршрут  •  $250 за этап" if mission<0 else ["Доехать до метки","Трюки  %d / 3"%tricks,"Заехать на авто","Финиш"][mission],"Доставлено %d   •   Этапов %d   •   Очки %d"%[completed,deliveries,score]]
			if stage==4:
				rows.append("Активировать усилитель")
	for i in rows.size():
		ui.draw_rect(Rect2(o+Vector2(10,107+46*i),Vector2(530,43)),Color("203146"))
		_text(o+Vector2(24,135+46*i),rows[i])
	if notice_time>0:
		_text(o+Vector2(18,453),notice,Color.GOLD)

func _action(row:int) -> void:
	match page:
		0:
			if row==0 and debt==0:
				money+=1000
				debt=1200
				due=180
			elif row==1 and debt>0:
				if money<debt:
					_say("Недостаточно денег")
					return
				money-=debt
				debt=0
				due=0
				ring=0
				visit=0
				collector=null
			elif row==3 or (row==2 and ring>0):
				if row==2:
					ring=0
					_say("Коллектор • Платёж просрочен")
				_show_item(7,6 if row==2 else 5)
				close()
		1:
			if money<PRICES[row]:
				_say("Недостаточно денег")
				return
			money-=PRICES[row]
			bag[row]+=10 if row==0 else 1
			_say("В рюкзаке • "+ITEMS[row])
		2:
			if game.active and not _riding():
				_say("Сначала выйдите из машины")
				return
			if item==0 and row==0:
				_stop_item()
			elif bag[row]>0:
				if row!=2:
					bag[row]-=1
				_show_item(row,[18,3,6,8,3,3.6,3][row])
				if row==4:
					party_time=20
			else:
				_say("Предмет закончился")
				return
			close()
		3:
			if row==0 and order==0:
				order=1
			elif row==1:
				_talk()
			elif row==3 and mission<0:
				mission=0
			elif row==5 and stage==4:
				boost_time=30
				_show_item(4,2.4)
				close()
	save()

func _riding() -> bool:
	if game.stunts!=null and game.stunts.is_riding:
		return true
	return game.active and game.vehicle.get_meta("scooter",false)

func _position() -> Vector2:
	var p:Vector3=game.vehicle.position if game.active else game.player.position
	return Vector2(p.x,p.z)

func record_trick(points:int) -> void:
	if points<=0:
		return
	score+=points
	money+=int(points/10.0)
	if mission==1:
		tricks+=1
	save()

func record_npc(kind:int,npc:Node3D) -> void:
	if not started or stage!=kind or kind not in [0,2] or progress>=3:
		return
	for i in game.pedestrians.size():
		if game.pedestrians[i].node==npc and npc!=valera and i not in counted:
			counted.append(i)
			progress+=1
			_say("Валера • %d / 3"%progress)
			save()
			return

func _talk() -> void:
	if not is_instance_valid(valera) or _position().distance_to(Vector2(valera.position.x,valera.position.z))>6:
		_say("Подойдите к Валере • жёлтая метка")
		return
	if stage>=4:
		return
	if not started:
		started=true
	elif stage==1 and game.active and progress<2:
		var scooter:Node3D=game.vehicle
		if not scooter.get_meta("delivery",false):
			_say("Нужен отмеченный самокат")
			return
		game.interact()
		if not game.active:
			game.parked.erase(scooter)
			game.parked_colliders.erase(scooter)
			scooter.queue_free()
			progress+=1
	if progress>=GOALS[stage]:
		money+=250
		stage+=1
		progress=0
		counted.clear()
		started=stage<4
		_say("Валера • +$250")
	else:
		_say(TASKS[stage])
	_ensure_deliveries()

func _ensure_deliveries() -> void:
	if stage==1 and started:
		var required:int=2-progress
		for car in game.parked:
			if car.get_meta("delivery",false):
				required-=1
		for i in 12:
			if required<=0:
				break
			var before:int=game.parked.size()
			game._spawn_car("scooter",Vector3(-5,0.03,20-i*6),PI)
			if game.parked.size()>before:
				game.parked.back().set_meta("delivery",true)
				required-=1

func _marker(index:int,p:Vector2,text:String) -> void:
	var label:=markers[index]
	var distance:=_position().distance_to(p)
	label.position=Vector3(p.x,2.35,p.y)
	label.pixel_size=clampf(distance*0.0012,0.006,2.5)
	label.text="%s  %d м"%[text,roundi(distance)]
	label.show()

func _jobs() -> void:
	for marker in markers:
		marker.hide()
	var here:=_position()
	if is_instance_valid(valera) and stage<4:
		_marker(0,Vector2(valera.position.x,valera.position.z),"Валера")
	if is_instance_valid(collector):
		_marker(3,Vector2(collector.position.x,collector.position.z),"Коллектор")
	if order>0:
		var dest:=PICKUP if order==1 else Vector2(-8,-55-completed%3*15)
		_marker(1,dest,"Заказ" if order==1 else "Доставка")
		if here.distance_to(dest)<4:
			if order==1 and _riding():
				order=2
				_say("Заказ получен")
				save()
			elif order==2:
				order=0
				completed+=1
				money+=180
				_say("Доставлено • +$180")
				save()
	if started and stage==1 and not game.active:
		for car in game.parked:
			if car.get_meta("delivery",false):
				_marker(0,Vector2(car.position.x,car.position.z),"Самокат")
				break
	if started and stage==3 and progress<20:
		var token:=Vector2(-8,-90+progress*9)
		_marker(0,token,"Жетон %d / 20"%(progress+1))
		if here.distance_to(token)<1.7:
			progress+=1
			save()
	if mission>=0:
		var goal:Vector2=[Vector2(-8,24),Vector2.ZERO,Vector2(-8,-36),Vector2(109,38)][mission]
		if mission!=1:
			_marker(2,goal,"Маршрут")
		var done:=tricks>=3 if mission==1 else here.distance_to(goal)<10
		if done and (mission!=2 or (game.active and not _riding())):
			mission=(mission+1)%4
			tricks=0
			deliveries+=1
			money+=250
			_say("Этап пройден • +$250")
			save()

func _process(dt:float) -> void:
	if game==null or get_tree().paused:
		return
	if notice_time>0:
		notice_time-=dt
		if notice_time<=0:
			ui.queue_redraw()
	party_time=maxf(0,party_time-dt)
	boost_time=maxf(0,boost_time-dt)
	if item>=0:
		_animate(dt)
	if debt>0:
		if due>0:
			due=maxf(0,due-dt)
			if due==0:
				ring=12
				visit=18
				_say("Звонок коллектора")
				save()
		else:
			ring=maxf(0,ring-dt)
			visit-=dt
			if visit<=0:
				visit=45
				for npc in game.pedestrians:
					if npc.node!=valera:
						collector=npc.node
						break
				_say("Коллектор в городе • откройте телефон")
	checkpoint+=dt
	if checkpoint>=5:
		checkpoint=0
		if debt>0 or party_time>0 or boost_time>0:
			save()
	_jobs()

func _prepare_prop() -> void:
	add_child(prop)
	prop.hide()
	var rigs:Array=game.actor.find_children("*","Skeleton3D",true,false)
	if not rigs.is_empty():
		skeleton=rigs[0]
		if skeleton.find_bone("hand_r")>=0 and skeleton.find_bone("upperarm_r")>=0:
			ik=SkeletonIK3D.new()
			ik.root_bone="upperarm_r"
			ik.tip_bone="hand_r"
			ik.override_tip_basis=false
			skeleton.add_child(ik)
	add_child(smoke)
	smoke.emitting=false
	smoke.amount=18
	smoke.lifetime=1.4
	smoke.gravity=Vector3(0.03,0.21,0)
	smoke.direction=Vector3(0,0.5,1)
	smoke.initial_velocity_min=0.14
	smoke.initial_velocity_max=0.35
	smoke.local_coords=false
	var sphere:=SphereMesh.new()
	sphere.radius=0.055
	sphere.height=0.11
	sphere.radial_segments=8
	sphere.rings=4
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color=Color(0.83,0.89,0.95,0.16)
	sphere.material=mat
	smoke.mesh=sphere

func _piece(size:Vector3,color:Color,y:float,round_shape:=false) -> void:
	var node:=MeshInstance3D.new()
	if round_shape:
		var mesh:=CylinderMesh.new()
		mesh.top_radius=size.x*0.5
		mesh.bottom_radius=mesh.top_radius
		mesh.height=size.y
		node.mesh=mesh
	else:
		var mesh:=BoxMesh.new()
		mesh.size=size
		node.mesh=mesh
	var material:=StandardMaterial3D.new()
	material.albedo_color=color
	node.material_override=material
	node.position.y=y
	prop.add_child(node)

func _show_item(index:int,seconds:float) -> void:
	_stop_item()
	item=index
	remaining=seconds
	duration=seconds
	match item:
		0,3:
			_piece(Vector3(0.01,0.09,0.01),Color.IVORY,0,true)
			_piece(Vector3(0.011,0.01,0.011),Color.ORANGE_RED,0.045,true)
		1,6:
			if ResourceLoader.exists("res://props/bottle.glb"):
				prop.add_child(load("res://props/bottle.glb").instantiate())
			else:
				_piece(Vector3(0.065,0.16,0.065),Color.DARK_GREEN if item==1 else Color.CRIMSON,0,true)
				_piece(Vector3(0.03,0.055,0.03),Color.SILVER,0.1,true)
		2: _piece(Vector3(0.024,0.115,0.024),Color.TEAL,0)
		4: _piece(Vector3(0.055,0.018,0.055),Color.GOLD,0,true)
		5: _piece(Vector3(0.11,0.145,0.055),Color.ORANGE,0)
		7:
			_piece(Vector3(0.078,0.15,0.013),Color.BLACK,0)
			_piece(Vector3(0.065,0.13,0.015),Color.STEEL_BLUE,0)
	if ik:
		ik.start()
	_animate(0)

func _stop_item() -> void:
	if ik:
		ik.stop()
	for node in prop.get_children():
		node.queue_free()
	item=-1
	prop.hide()
	smoke.emitting=false

func _animate(dt:float) -> void:
	remaining-=dt
	if remaining<=0 or (game.active and not _riding()):
		_stop_item()
		return
	var t:=duration-remaining
	var lift:=smoothstep(0.0,0.55,minf(t,remaining))
	if item in [0,2,3,5]:
		lift*=0.5-0.5*cos(t*(5.0 if item==5 else 2.5))
	var actor:Node3D=game.actor
	var mouth:=Vector3(-0.03,1.61,0.17)
	var hand:=Vector3(-0.32,1.03,0.26).lerp(Vector3(-0.17,1.61,0.04) if item==7 else mouth-Vector3(0.04,0.06,-0.04),lift)
	if ik:
		ik.target=Transform3D(Basis.IDENTITY,actor.to_global(hand))
		ik.influence=smoothstep(0.0,0.2,minf(t,remaining))
	prop.visible=actor.is_visible_in_tree()
	prop.global_transform=Transform3D(actor.global_basis*Basis(Vector3.RIGHT,-lift*0.95 if item!=7 else 0.0),actor.to_global(hand))
	smoke.position=actor.to_global(mouth)
	smoke.emitting=prop.visible and item in [0,2,3] and lift>0.7
