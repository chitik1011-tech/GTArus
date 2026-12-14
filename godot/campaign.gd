extends Node3D
## «Частота 38». The notebook, garage and cutscenes share one modal input owner.
const MODELS = preload("res://garage/catalog.gd").MODELS
const STORY := [
	["Утренний эфир", "Поговорите с Кирой у остановки", Vector2(-1.5,12)],
	["Плёнка", "Сделайте трюк и отвезите запись на двух колёсах", Vector2(-8,-66)],
	["Секундомер", "Найдите механика Эмиля", Vector2(-1.5,-68)],
	["Заезд без номера", "Пройдите круг на автомобиле за 95 секунд", Vector2(-8,-94)],
	["На хвосте", "Поговорите с Эмилем у старта трассы", Vector2(126,43)],
	["Чёрный седан", "Оторвитесь на 80 м и пересеките мост", Vector2(150,38)],
	["По ту сторону", "Встретьте Киру за мостом", Vector2(2310,46)],
	["Последний перегон", "Доставьте запись через тоннель за 90 секунд", Vector2(2340,38)],
	["В прямом эфире", "Поговорите с Кирой у передатчика", Vector2(3810,46)],
	["Частота 38", "Эфир спасён. Новоград слышит вас!", Vector2.ZERO]
]
const LINES := {
	0:[
		["Кира", "Слышишь гудок? В шесть закроют последнее городское радио."],
		["Вы", "А зачем ты принесла сюда старую кассету?"],
		["Кира", "Здесь голоса водителей. Отвези Эмилю, он оцифрует запись."],
		["Кира", "И покажи свой лучший трюк. Обещала слушателям прямой репортаж!"]],
	2:[
		["Эмиль", "Узнал голос на первой минуте? Моя мама. Вела ночной маршрут."],
		["Вы", "Тогда ты понимаешь, зачем нам нужен эфир."],
		["Эмиль", "Приз за круг покроет аренду передатчика. Уложишься в 95 секунд?"],
		["Эмиль", "Возьми любую машину. Старт севернее по бульвару."]],
	4:[
		["Эмиль", "Передатчик наш до рассвета! Оригинал в сейфе, вот копия."],
		["Вы", "Этот тёмный седан уже третий раз проезжает мимо."],
		["Эмиль", "Конкуренты решили забрать запись. Стряхни их до встречи с Кирой!"],
		["Эмиль", "Выезжай на восточную трассу. Не подпускай их к бамперу."]],
	6:[
		["Кира", "Чисто. Теперь слышно, как река шумит под мостом."],
		["Вы", "Ты обещала городу репортаж. Что с эфиром?"],
		["Кира", "За тоннелем ждёт наш техник. На дорогу полторы минуты!"],
		["Кира", "Давай наперегонки. Я поеду в объезд, через перевал."]],
	8:[
		["Кира", "Три, два, один… Доброе утро, Новоград! Сегодня у нас в гостях весь город."],
		["Запись", "Это последний ночной автобус. Кому до дома далеко? Подвезу!"],
		["Вы", "Кира, у тебя горят все линии."],
		["Кира", "Тогда остаёмся в эфире. Кто там первый? Эмиль, ты? Заходи!"]]
}
const ROUTES := {
	3:[Vector2(-8,-150), Vector2(-150,-150), Vector2(-150,38), Vector2(-8,38), Vector2(110,38)],
	5:[Vector2(425,38), Vector2(975,38), Vector2(1536,38), Vector2(1900,38), Vector2(2290,38)],
	7:[Vector2(2670,38), Vector2(3020,38), Vector2(3328,38), Vector2(3780,38)]
}
const REWARD := [0,600,0,1250,0,1800,0,2600,900,0]
const PIN := Rect2(59,63,110,44)
const TEAL := Color("64efd2")
const LIGHT := Color("dbeaf5")
const DIM := Color("9abbce")
const GOLD := Color("ffcf76")
const INK := Color("102135")
const PAINT := [Color("d63e3a"), Color("0d96c4"), Color("e6c259"), Color("308d70"), Color("e5e7e8"), Color("333948")]
enum Page { PLAY, JOURNAL, SCENE, GARAGE }
var game
var ui := Control.new()
var page := Page.PLAY
var chapter := 0
var stunt := false
var fleet := {}
var selected := 0
var message := ""
var finger := -1
var button := ""
var actions := {}
var contact: Node3D
var lens: Camera3D
var line := 0
var scene_time := 0.0
var checkpoint := -1
var remaining := 0.0
var tail: Node3D
var trail := PackedVector2Array()
var danger := 0.0
var escape := 0.0
var gap := 0.0
var caught := false
var light_tick := 0.0
var preview: SubViewport
var display_model: Node3D

func setup(city) -> void:
	game = city
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 73
	add_child(layer)
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(_draw)
	game.stunts.landed.connect(_trick)
	_restore()
	_update_contact()

func _restore() -> void:
	var data: Dictionary = game.life.campaign_state
	var saved = data.get("chapter",0)
	chapter = clampi(saved,0,STORY.size()-1) if saved is int else 0
	stunt = chapter==1 and data.get("stunt") is bool and data.stunt
	fleet.clear()
	var garage = data.get("cars",{})
	if garage is Dictionary:
		for id in MODELS:
			var car = garage.get(id)
			if car is Array and car.size()==2 and car[0] is int and car[1] is int:
				fleet[id] = [clampi(car[0],0,3), clampi(car[1],-1,PAINT.size()-1)]

func _save() -> void:
	game.life.campaign_state = {"chapter":chapter,"stunt":stunt,"cars":fleet.duplicate(true)}
	game.life.save()

func _here() -> Vector2:
	return game.life._position()

func _goal() -> Vector2:
	return ROUTES[chapter][checkpoint] if checkpoint>=0 else STORY[chapter][2]

func _trick(_kind:int, points:int) -> void:
	if chapter==1 and not stunt and points>0:
		stunt = true
		game.life._say("Кира  •  Отлично! Теперь к Эмилю")
		_save()

func _advance() -> void:
	var reward: int = REWARD[chapter]
	game.life.money += reward
	chapter += 1
	_reset_event()
	if is_instance_valid(contact):
		contact.queue_free()
		contact = null
	_save()
	if reward:
		game.life._say("%s  •  +$%d"%[STORY[chapter-1][0],reward])

func _update_contact() -> void:
	if not LINES.has(chapter):
		return
	var p := _goal()
	if _here().distance_to(p)>52:
		if is_instance_valid(contact):
			contact.queue_free()
			contact = null
		return
	if not is_instance_valid(contact):
		var kira := chapter not in [2,4]
		contact = game._visual("canopy/harper" if kira else "canopy/jordan",1.68 if kira else 1.79)
		if not contact:
			return
		contact.position = Vector3(p.x,0.12,p.y)
		add_child(contact)
		for part in contact.find_children("*","MeshInstance3D",true,false):
			if part.name in ["Phone","Briefcase"]:
				part.hide()
		for anim: AnimationPlayer in contact.find_children("*","AnimationPlayer",true,false):
			if anim.has_animation("Idle_Standing"):
				anim.get_animation("Idle_Standing").loop_mode = Animation.LOOP_LINEAR
				anim.play("Idle_Standing")
	var to_player := _here()-p
	if to_player.length_squared()>0.01:
		contact.rotation.y = atan2(to_player.x,to_player.y)

func _reset_event() -> void:
	checkpoint = -1
	remaining = 0
	danger = 0
	escape = 0
	gap = 0
	caught = false
	trail.clear()
	if is_instance_valid(tail):
		tail.queue_free()
		tail = null

func _start_chase() -> void:
	# Follow the driver's own path through turns. The pursuer is a cinematic
	# car outside the recycling traffic pool and never displaces another car.
	tail = game._visual("saloon",1.5)
	if tail==null:
		_reset_event()
		game.life._say("Не удалось загрузить машину погони")
		return
	add_child(tail)
	tail.position = Vector3(_here().x-26,0.035,_here().y)
	tail.rotation.y = PI/2
	trail.append(_here())
	for part: MeshInstance3D in tail.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var mat := part.get_active_material(i) as StandardMaterial3D
			if mat and mat.resource_name.to_lower().trim_prefix("traffic_").begins_with("paint"):
				var coat := mat.duplicate() as StandardMaterial3D
				coat.albedo_color = Color("101010")
				part.set_surface_override_material(i,coat)

func _chase(dt:float) -> void:
	if not tail:
		return
	var point := _here()
	if trail.is_empty() or trail[-1].distance_to(point)>1.5:
		trail.append(point)
	var pos := Vector2(tail.position.x,tail.position.z)
	gap = pos.distance_to(point)
	# The player must sustain a lead. Brief traffic stops remain recoverable.
	danger = clampf(danger+(dt if gap<6 else -dt*1.5),0,3)
	if danger>=3:
		caught = true
		return
	escape = escape+dt if gap>80 else 0.0
	if escape>=2:
		tail.queue_free()
		tail = null
		trail.clear()
		game.life._say("Эмиль  •  Оторвались. Встреть Киру за мостом")
		return
	# Storage is bounded even for a player circling indefinitely.
	if trail.size()>90:
		trail.remove_at(0)
	var speed := minf(22,4+(130-remaining)*2.2)
	var step := minf(speed*dt,maxf(0,gap-4.75))
	while step>0 and not trail.is_empty():
		var target := trail[0]
		var length := pos.distance_to(target)
		if length>0.001:
			tail.rotation.y = lerp_angle(tail.rotation.y,atan2(target.x-pos.x,target.y-pos.y),minf(1,dt*5))
		pos = pos.move_toward(target,step)
		if length<=step:
			trail.remove_at(0)
		step -= length
	tail.position = Vector3(pos.x,0.035,pos.y)

func _tick_route(dt:float) -> void:
	var driving: bool = game.active and not game.vehicle.get_meta("scooter",false)
	var distance := _here().distance_to(_goal())
	if checkpoint<0:
		if driving and distance<10 and absf(game.vehicle_speed)>1:
			checkpoint = 0
			remaining = {3:95.0,5:130.0,7:90.0}[chapter]
			if chapter==5:
				_start_chase()
		return
	remaining -= dt
	if chapter==5:
		_chase(dt)
	if not driving or remaining<=0 or caught:
		game.life._say("Догнали! Вернитесь к старту" if caught else "Заезд прерван. Вернитесь к старту")
		_reset_event()
	elif distance<12:
		if checkpoint+1<ROUTES[chapter].size():
			checkpoint += 1
		elif tail:
			game.life._say("Хвост! Оторвитесь и вернитесь к финишу")
		else:
			_advance()

func _process(dt:float) -> void:
	if not game:
		return
	if page==Page.SCENE:
		_scene_frame(dt)
	elif page==Page.GARAGE and display_model:
		display_model.rotate_y(dt*0.32)
	elif not get_tree().paused:
		if ROUTES.has(chapter):
			_tick_route(dt)
		elif chapter==1 and stunt and game.life._riding() and _here().distance_to(_goal())<6:
			_advance()
		else:
			_update_contact()
	light_tick += dt
	if light_tick>0.066:
		light_tick = 0.0
		ui.queue_redraw()

func _available() -> bool:
	return not get_tree().paused and not game.hud.credits_dialog.visible and not (game.driver and game.driver.busy())

func _can_talk() -> bool:
	return LINES.has(chapter) and _here().distance_to(_goal())<5.5 and not game.active and not game.stunts.is_riding

func _open() -> void:
	if not _available():
		return
	game.hud.move = Vector2.ZERO
	game.hud.joystick_id = -1
	game.hud.look_id = -1
	game.hud.mouse_look = false
	game.handbrake = false
	game.life.finger = -1
	game.hud.hide()
	game.hud.set_process_input(false)
	game.hud.set_process(false)
	game.life.ui.hide()
	for marker in game.life.markers:
		marker.hide()
	game.encounters.button.hide()
	if game.driver:
		game.driver.button.hide()
	game.stunts.banner.hide()
	for b in game.stunts.buttons:
		b.hide()
	get_tree().paused = true
	page = Page.JOURNAL
	message = ""
	actions.clear()
	ui.queue_redraw()

func _close() -> void:
	if page==Page.PLAY:
		return
	if lens:
		game.camera.make_current()
		lens.queue_free()
		lens = null
	_release_preview()
	page = Page.PLAY
	finger = -1
	actions.clear()
	game.hud.show()
	game.life.ui.show()
	game.hud.set_process_input(true)
	game.hud.set_process(true)
	game.stunts._refresh()
	get_tree().paused = false
	ui.queue_redraw()

func _talk() -> void:
	if not _can_talk():
		return
	_update_contact()
	if not contact:
		message = "Не удалось загрузить персонажа"
		return
	page = Page.SCENE
	line = 0
	scene_time = 0
	lens = Camera3D.new()
	lens.near = 0.06
	lens.far = game.camera.far
	add_child(lens)
	lens.make_current()
	_scene_frame(0)

func _scene_frame(dt:float) -> void:
	scene_time += dt
	var t := smoothstep(0.0,4.0,scene_time)
	var face := contact.position + Vector3.UP*1.37
	var front := contact.basis.z
	var side := contact.basis.x
	# Three-quarter establishing shot, then alternating close shots during dialogue.
	var dist := lerpf(3.15,2.48,t) if line==0 else lerpf(1.78,1.44,t)
	var shift := -0.86 if line%2 else 0.86
	lens.position = face+front*dist+side*(shift+t*0.21)+Vector3.UP*(0.25-0.18*t)
	lens.look_at(face-Vector3.UP*(0.18 if line==0 else 0.06))
	lens.fov = 44.0 if line==0 else 36.0

func _price() -> int:
	return 450+selected*105

func _garage_action(action:String) -> void:
	var id: String = MODELS[selected]
	var spec: Array = fleet.get(id,[])
	message = ""
	match action:
		"prev", "next":
			selected = posmod(selected+(-1 if action=="prev" else 1),MODELS.size())
			_show_preview()
			return
		"buy":
			if not spec.is_empty():
				return
			if game.life.money<_price():
				message = "Недостаточно денег. Заработайте на заданиях или трюках."
				return
			game.life.money -= _price()
			fleet[id] = [0,-1]
			message = "Ключи у вас. Вызовите автомобиль к себе."
		"tune":
			if spec.is_empty() or spec[0]>=3:
				return
			var cost: int = 200*(spec[0]+1)
			if game.life.money<cost:
				message = "На этот уровень нужно $%d"%cost
				return
			game.life.money -= cost
			spec[0] += 1
			message = "Тюнинг сохранён. Вызовите машину заново."
		"paint":
			if spec.is_empty():
				return
			spec[1] = (spec[1]+1)%PAINT.size()
			_show_preview()
			message = "Цвет сохранён. Вызовите машину заново."
		"deploy":
			if spec.is_empty():
				return
			if game.active or game.stunts.is_riding:
				message = "Сначала выйдите из транспорта"
				return
			var car: Node3D = game.deliver_car(id)
			if not car:
				message = "Нет места. Попробуйте выйти на широкую улицу."
				return
			car.set_meta("tune",spec[0])
			if spec[1]>=0:
				game.paint_car(car,PAINT[spec[1]])
			game.life._say("Ваша машина рядом  •  Тюнинг %d/3"%spec[0])
			_close()
			return
		_: return
	_save()

func _release_preview() -> void:
	if preview:
		preview.queue_free()
		preview = null
		display_model = null

func _show_preview() -> void:
	_release_preview()
	if DisplayServer.get_name()=="headless":
		return
	var id: String = MODELS[selected]
	var path := "res://garage/"+id+".glb"
	if not ResourceLoader.exists(path):
		return
	var model := load(path) as PackedScene
	if not model:
		return
	# Only the visible candidate is resident. No import into the city's model cache.
	preview = SubViewport.new()
	preview.size = Vector2i(448,224)
	preview.own_world_3d = true
	preview.transparent_bg = true
	preview.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(preview)
	display_model = model.instantiate() as Node3D
	preview.add_child(display_model)
	display_model.rotation.y = 0.95
	var spec: Array = fleet.get(id,[0,-1])
	if spec[1]>=0:
		for part: MeshInstance3D in display_model.find_children("*","MeshInstance3D",true,false):
			for i in part.mesh.get_surface_count():
				var mat := part.get_active_material(i) as StandardMaterial3D
				if mat and mat.resource_name.to_lower().begins_with("paint"):
					var paint := mat.duplicate() as StandardMaterial3D
					paint.albedo_color = PAINT[spec[1]]
					part.set_surface_override_material(i,paint)
	var cam := Camera3D.new()
	preview.add_child(cam)
	cam.position = Vector3(0,3.05,7.2)
	cam.look_at(Vector3.UP*0.72)
	cam.fov = 26
	cam.make_current()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d2ebff")
	env.ambient_light_energy = 0.65
	cam.environment = env
	for side in [-1,1]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation = Vector3(-0.67,side*1.08,0)
		lamp.light_energy = 1.1 if side==1 else 0.75
		preview.add_child(lamp)

func _act(action:String) -> void:
	actions.clear()
	match action:
		"open": _open()
		"back", "resume": _close()
		"talk": _talk()
		"line", "skip":
			line += 1
			scene_time = 0
			if action=="skip" or line>=LINES[chapter].size():
				_close()
				_advance()
		"garage":
			page = Page.GARAGE
			_show_preview()
		"journal":
			page = Page.JOURNAL
			_release_preview()
			message = ""
		_: _garage_action(action)
	ui.queue_redraw()

func _hit(p:Vector2) -> String:
	if page==Page.PLAY:
		return "open" if PIN.has_point(p) else ""
	for key in actions:
		if actions[key].has_point(p):
			return key
	return ""

func _notification(what:int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		finger = -1

func _input(event:InputEvent) -> void:
	if not game or (page==Page.PLAY and not _available()):
		return
	if page!=Page.PLAY:
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("ui_cancel"):
			_close()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_B:
			get_viewport().set_input_as_handled()
			_act("open" if page==Page.PLAY else "back")
		elif event.keycode==KEY_ENTER and page==Page.SCENE:
			_act("line")
		return
	if event is InputEventScreenDrag and event.index==finger:
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT)):
		return
	var id: int = event.index if event is InputEventScreenTouch else -2
	var hit := _hit(event.position)
	if event.pressed and hit!="" and finger==-1:
		finger = id
		button = hit
		get_viewport().set_input_as_handled()
	elif not event.pressed and finger==id:
		finger = -1
		get_viewport().set_input_as_handled()
		if not event.canceled and button==hit:
			_act(hit)

func _text(at:Vector2, value:String, color:Color=LIGHT, px:int=17, width:float=-1, center:=false) -> void:
	var font := ThemeDB.fallback_font
	while width>0 and px>12 and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:
		px -= 1
	ui.draw_string(font,at,value,HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT,width,px,color)

func _button(rect:Rect2, caption:String, action:String, accent:=false) -> void:
	actions[action] = rect
	ui.draw_rect(rect,TEAL if accent else Color("29465c"))
	_text(rect.position+Vector2(4,rect.size.y/2+6),caption,INK if accent else LIGHT,17,rect.size.x-8,true)

func _navigation() -> void:
	var nearby := _can_talk()
	ui.draw_rect(PIN,TEAL if nearby else Color("102135ef"))
	_text(PIN.position+Vector2(0,28),"Говорить" if nearby else "Сюжет",INK if nearby else TEAL,17,PIN.size.x,true)
	if chapter==STORY.size()-1:
		return
	var distance := _here().distance_to(_goal())
	var objective: String = STORY[chapter][0]
	if LINES.has(chapter):
		objective = LINES[chapter][0][0]
		if distance<6 and not nearby:
			objective += "  /  выйдите"
	elif chapter==1:
		objective = "Сделайте трюк" if not stunt else "На двух колёсах"
	elif checkpoint<0:
		objective = "Старт на авто"
	else:
		objective = "%d/%d    %d с"%[checkpoint+1,ROUTES[chapter].size(),ceili(remaining)]
		if tail:
			objective += "    Хвост %d м"%roundi(gap)
	var status := "%s    •    %d м"%[objective,roundi(distance)]
	var color := Color("ff946a") if danger>0 or (checkpoint>=0 and remaining<10) else GOLD
	var width := minf(ui.size.x-410,ThemeDB.fallback_font.get_string_size(status,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+28)
	ui.draw_rect(Rect2(172,63,width,44),Color("102135d8"))
	_text(Vector2(178,91),status,color,16,width-12,true)
	if danger>0:
		ui.draw_rect(Rect2(172,104,width*danger/3,3),color)
	var map_center := Vector2(ui.size.x-140,94)
	var marker := map_center+((_goal()-_here())*0.63).limit_length(55)
	ui.draw_circle(marker,7,INK)
	ui.draw_circle(marker,5,TEAL)
	if tail:
		var chase := Vector2(tail.position.x,tail.position.z)
		ui.draw_circle(map_center+((chase-_here())*0.63).limit_length(55),4,Color("ff755f"))
	if distance>125 or distance<2 or not game.camera.is_current():
		return
	var world := Vector3(_goal().x,2.55,_goal().y)
	if game.camera.is_position_behind(world):
		return
	var at: Vector2 = game.camera.unproject_position(world)
	if at.y<113 or at.x<84 or at.x>ui.size.x-170 or at.y>ui.size.y-95:
		return
	var chevron := PackedVector2Array([at+Vector2(-13,-7),at,at+Vector2(13,-7)])
	ui.draw_polyline(chevron,INK,9,true)
	ui.draw_polyline(chevron,TEAL,5,true)

func _journal(o:Vector2) -> void:
	var done := chapter==STORY.size()-1
	_text(o+Vector2(25,99),"ЧАСТОТА 38   /   %02d ИЗ 09"%mini(9,chapter+1),TEAL,15)
	_text(o+Vector2(23,144),STORY[chapter][0],Color.WHITE,34)
	_text(o+Vector2(25,184),STORY[chapter][1],LIGHT,21,610)
	var hint := "Подойдите к метке пешком и откройте «Сюжет»."
	if chapter==1:
		hint = "Самокат или велосипед  /  Трюк: %s"%("готов" if stunt else "нажмите «Трюк» в движении")
	elif ROUTES.has(chapter):
		hint = "Ведите машину через метки по порядку. Первая запустит таймер."
		if chapter==5:
			hint = "Удерживайте отрыв 2 с. Седан догонит, если будет ближе 6 м три секунды."
	elif done:
		hint = "Можно вернуться к поручениям, доставкам и трюкам."
	_text(o+Vector2(25,226),hint,DIM,17,607)
	ui.draw_line(o+Vector2(25,251),o+Vector2(634,251),Color("324b60"))
	if not done:
		_text(o+Vector2(25,287),"До цели    %d м"%roundi(_here().distance_to(_goal())),LIGHT,18)
		if REWARD[chapter]>0:
			_text(o+Vector2(412,287),"Награда    $%d"%REWARD[chapter],GOLD,18)
	for i in 9:
		ui.draw_rect(Rect2(o+Vector2(25+68*i,315),Vector2(62,5)),TEAL if i<chapter else (GOLD if i==chapter else Color("324b60")))
	_button(Rect2(o+Vector2(25,342),Vector2(255,55)),"Гараж и тюнинг","garage")
	if _can_talk():
		_button(Rect2(o+Vector2(290,342),Vector2(345,55)),"Говорить  /  "+LINES[chapter][0][0],"talk",true)
	else:
		_button(Rect2(o+Vector2(290,342),Vector2(345,55)),"Вернуться в город","resume",true)

func _garage(o:Vector2) -> void:
	var id: String = MODELS[selected]
	var spec: Array = fleet.get(id,[])
	_text(o+Vector2(24,92),"%02d  /  %02d"%[selected+1,MODELS.size()],TEAL)
	_text(o+Vector2(120,93),id.replace("-"," ").capitalize(),Color.WHITE,22,432,true)
	_button(Rect2(o+Vector2(22,126),Vector2(62,138)),"‹","prev")
	_button(Rect2(o+Vector2(576,126),Vector2(62,138)),"›","next")
	if preview:
		ui.draw_texture_rect(preview.get_texture(),Rect2(o+Vector2(128,99),Vector2(404,202)),false)
	if spec.is_empty():
		_button(Rect2(o+Vector2(24,303),Vector2(612,52)),"Купить за $%d"%_price(),"buy",true)
	else:
		var title := "Тюнинг  %d/3"%spec[0]
		if spec[0]<3:
			title += "   $%d"%(200*(spec[0]+1))
		_button(Rect2(o+Vector2(24,303),Vector2(224,52)),title,"tune")
		_button(Rect2(o+Vector2(256,303),Vector2(145,52)),"Цвет","paint")
		if spec[1]>=0:
			ui.draw_circle(o+Vector2(380,329),11,PAINT[spec[1]])
		_button(Rect2(o+Vector2(409,303),Vector2(227,52)),"Вызвать машину","deploy",true)
	_text(o+Vector2(24,392),message if message!="" else "Покупка остаётся в гараже. Доставка доступна пешком.",GOLD if message!="" else DIM,16,612,true)

func _draw() -> void:
	actions.clear()
	if page==Page.PLAY:
		if not get_tree().paused and not game.hud.credits_dialog.visible:
			_navigation()
		return
	if page==Page.SCENE:
		var w := ui.size.x
		var h := ui.size.y
		ui.draw_rect(Rect2(0,0,w,54),Color("09111e"))
		ui.draw_rect(Rect2(0,h-119,w,119),Color("09111ef2"))
		_text(Vector2(24,34),"ЧАСТОТА 38   /   "+STORY[chapter][0],GOLD,18)
		_button(Rect2(w-169,4,160,46),"Пропустить","skip")
		var subtitle: Array = LINES[chapter][line]
		_text(Vector2(24,h-78),subtitle[0],TEAL,22)
		_text(Vector2(24,h-38),subtitle[1],Color.WHITE,19,w-210)
		_button(Rect2(w-156,h-82,132,54),"Далее  ›","line",true)
		return
	var o := (ui.size-Vector2(660,424))*0.5
	ui.draw_rect(Rect2(Vector2.ZERO,ui.size),Color("030a14b5"))
	ui.draw_rect(Rect2(o,Vector2(660,424)),INK)
	ui.draw_rect(Rect2(o,Vector2(660,58)),Color("19334b"))
	_text(o+Vector2(24,36),"ГАРАЖ" if page==Page.GARAGE else "ЖУРНАЛ",Color.WHITE,19)
	_text(o+Vector2(366,36),"$%d"%game.life.money,GOLD,19)
	_button(Rect2(o+Vector2(520,5),Vector2(132,48)),"Назад","journal" if page==Page.GARAGE else "back")
	if page==Page.GARAGE:
		_garage(o)
	else:
		_journal(o)
