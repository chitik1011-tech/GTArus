extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _geometry(city) -> String:
	var kinds := {}
	var details := 0
	var curves := 0
	var amenities := {"skate":0,"parking":0,"wire":0}
	var peak_details := 0
	var parking_masks := {}
	var local_shops := 0
	for key in city.cells:
		var cell: Dictionary = city.cells[key]
		details += cell.props.size()
		peak_details = maxi(peak_details,cell.props.size())
		var nearby: Array[Rect2] = []
		for dx in range(-1,2):
			for dz in range(-1,2):
				var other: Vector2i = key+Vector2i(dx,dz)
				if not city.cells.has(other):
					continue
				for lot in city.cells[other].buildings:
					var lo := Vector2(lot.p[0][0],lot.p[0][1])
					var hi := Vector2(lot.p[2][0],lot.p[2][1])
					if not lo.is_finite() or not hi.is_finite() or hi.x<=lo.x or hi.y<=lo.y:
						return "Invalid footprint at %s" % lo
					nearby.append(Rect2(lo,hi-lo))
					kinds[lot.k] = true
					if lot.has("shop"):
						kinds.shop = true
		for lot in cell.buildings:
			if lot.get("shop","") in ["ПРОДУКТЫ","ЦВЕТЫ"]:
				local_shops+=1
		for i in nearby.size():
			var rect := nearby[i].grow(1)
			for j in i:
				if rect.intersects(nearby[j]):
					return "Building overlap at %s" % rect
		for road in cell.roads:
			var start := Vector2(road[0],road[1])
			var end := Vector2(road[2],road[3])
			if absf(start.x-end.x)>0.1 and absf(start.y-end.y)>0.1:
				curves+=1
			var street := Rect2(start,end-start).abs().grow(road[4]*0.5+2)
			for rect in nearby:
				if street.intersects(rect):
					return "Building on street at %s" % rect
		for prop in cell.props:
			kinds[prop[0]] = true
			var pos := Vector2(prop[1].x,prop[1].z)
			var half := Vector2(0.9,prop[2]*0.5) if prop[0]=="path" else Vector2.ONE*0.6
			if prop[0] in ["bars","pergola","seat","sandbox"]:
				half = Vector2(2.1,1.8)
			if amenities.has(prop[0]):
				amenities[prop[0]]+=1
			if prop[0]=="skate":
				half=Vector2(9,9)
			elif prop[0]=="parking":
				half=Vector2(8.5,6.5)
				var mask: int = city._parking_mask(prop[1])
				if mask<1 or mask>31:
					return "Invalid bay assignment"
				parking_masks[mask]=true
			var area := Rect2(pos-half,half*2)
			for rect in nearby:
				if area.intersects(rect):
					return "%s intersects building at %s" % [prop[0],pos]
	for kind in ["garage","house","panel","stalinka","shop","sandbox","bars","pergola","path"]:
		if not kinds.has(kind):
			return "Missing district feature: "+kind
	print("GTARUS_GEOMETRY lots=",city.lots.size()," details=",details," peak_details=",peak_details)
	print("CURVED_SEGMENTS ",curves)
	print("AMENITIES ",amenities," parking_patterns=",parking_masks.size()," corner_shops=",local_shops)
	if parking_masks.size()<5 or local_shops<8:
		return "Missing parking or storefront variation"
	if amenities.skate<8 or amenities.parking<24 or amenities.wire<40:
		return "Missing amenities"
	if curves<100:
		return "Missing curved streets"
	if peak_details>160 or details>16000:
		return "Detail budget exceeded"
	return ""

func _run() -> void:
	var layout = preload("res://outer_city.gd").new()
	var start := Time.get_ticks_usec()
	layout.layout([])
	print("GTARUS_LAYOUT_US ",Time.get_ticks_usec()-start)
	var issue := _geometry(layout)
	if not issue.is_empty():
		push_error(issue)
		quit(1)
		return
	var game = preload("res://city.gd").new()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game._index_wheel_surfaces()
	var gaps:=0
	for road in game.roads:
		var a:=Vector2(road[0],road[1])
		var b:=Vector2(road[2],road[3])
		if a.x==b.x or a.y==b.y or maxf(absf(b.x),absf(b.y))<200:
			continue
		for side in [-1,1]:
			var point:=b+(b-a).normalized().orthogonal()*float(side)*2.0
			if game._wheel_surface(point).y<0.99:
				gaps+=1
	print("WHEEL_JOINT_GAPS ",gaps)
	if gaps>0:
		quit(1)
		return
	var graph: Dictionary = game.traffic_graph
	var seen := {}
	var stack := [Vector2(-8,-150)]
	while not stack.is_empty():
		var key: Vector2 = stack.pop_back()
		if seen.has(key):
			continue
		seen[key] = true
		for edge in graph[key]:
			stack.append(edge.to)
	if game.moving_cars.is_empty() or game.pedestrians.is_empty() or seen.size()!=graph.size() or not seen.has(Vector2(975,975)):
		push_error("Disconnected roads")
		quit(1)
		return
	for x in [-4975,4975]:
		for z in [-4975,4975]:
			if not seen.has(Vector2(x,z)):
				push_error("Perimeter road is unreachable")
				quit(1)
				return
	for x in range(1000,4975,10):
		var point:=Vector2(x,38)
		if game._wheel_surface(point).y<0.99 or game.suburbs.near_roads(point).is_empty():
			push_error("Missing track or map tile at %s" % point)
			quit(1)
			return
	var peak := 0
	var old_body: WeakRef
	var rendered := {}
	game.suburbs.lane_rng.seed = 314
	for point in [Vector2(-975,-975),Vector2(-835,465),Vector2(-8,-675),Vector2(705,590),Vector2(835,-380),Vector2(975,975),Vector2(-4975,-4975),Vector2(4975,4975),Vector2(-2048,38),Vector2(1536,38),Vector2(3328,38),Vector2(1968,38),Vector2.ZERO]:
		game.player.position = Vector3(point.x,1,point.y)
		game._update_static_stream(game.player.position)
		for i in 45:
			game._tick_city_life(0.05)
		await process_frame
		if old_body!=null and old_body.get_ref()!=null:
			push_error("Old district body not unloaded")
			quit(1)
			return
		if point==Vector2(1968,38):
			var region=game.suburbs.region
			if region.visit_shop(game):
				push_error("Cash register activated from another street")
				quit(1)
				return
			game.player.position=Vector3(1968,1,80.5)
			if not region.visit_shop(game) or game.life.page!=1:
				push_error("Cannot open shop from register")
				quit(1)
				return
			game.life.close()
			game.player.position=Vector3(point.x,1,point.y)
		old_body = null
		for chunk in game.suburbs.live.values():
			for child in chunk.get_children():
				if child is MultiMeshInstance3D:
					rendered[child.get_meta("kind")]=true
				if child is StaticBody3D and child.position.distance_to(game.player.position)<150:
					old_body = weakref(child)
		peak = maxi(peak,game.suburbs.live.size())
		if game.suburbs.live.is_empty() or peak>44 or not game.suburbs.queue.is_empty():
			push_error("Stream bounds or pending cells at %s" % point)
			quit(1)
			return
		for data in game.moving_cars+game.pedestrians:
			if data.node.position.distance_to(game.player.position)>175:
				push_error("Distant actor after recycling at %s" % point)
				quit(1)
				return
	for kind in ["tower","bridge","stays","tunnel_wall","tunnel_roof","shop_counter","private_house","wire","skate","aircon","parking_meter","sedan","compact","hydrant","wheelie_bin","vending","bench","bike_rack","concrete_road_barrier_02"]:
		if not rendered.has(kind):
			push_error("Missing rendered batch: "+kind)
			quit(1)
			return
	print("GTARUS_OUTER_OK nodes=",seen.size()," peak=",peak," actors=",game.moving_cars.size()+game.pedestrians.size())
	quit()
