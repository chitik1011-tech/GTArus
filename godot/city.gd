extends Node3D
## Novograd: real GLB assets, shared materials, batched static scenery and mobile controls.
const HUD_SCRIPT = preload("res://hud.gd")
const ROOT := "res://assets/"
const CAR_NAMES := ["sedan", "coupe", "saloon", "compact"]
var map: Dictionary
var materials: Dictionary = {}
var model_cache: Dictionary = {}
var batches: Dictionary = {}
var streamed_nodes: Dictionary = {}
var stream_clock := 0.0
var imported_buildings := 0
var module_candidates: Array = []
var modules_checked := false
var metric_clock := 0.0
var surface_materials: Dictionary = {}
var surface_meshes: Dictionary = {}
var road_materials: Array[StandardMaterial3D] = []
var roads: Array = []
var footprints: Array = []
var parked: Array[Node3D] = []
var moving_cars: Array[Dictionary] = []
var pedestrians: Array[Dictionary] = []
var traffic_graph: Dictionary = {}
var sidewalk_paths: Array[Dictionary] = []
var ai_time := 0.0
var player: CharacterBody3D
var actor: Node3D
var actor_anim: AnimationPlayer
var camera: Camera3D
var hud
var sky: Environment
var sun: DirectionalLight3D
var vehicle: Node3D
var vehicle_speed := 0.0
var vehicle_heading := 0.0
var active := false
var yaw := 0.0
var pitch := -0.055
var wet := false
var night := false
var stats_timer := 0.0
var elapsed := 0.0
var average_dt := 1.0 / 30.0
var screenshot_mode := false
var capture_done := false
var rng := RandomNumberGenerator.new()
var unit_box := BoxMesh.new()
var actor_walk := ""
var actor_idle := ""
var spawn := Vector3(-4.5, 1.0, 10.0)

func _ready() -> void:
	rng.seed = 7319
	map = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "district.json"))
	assert(map.has("roads") and map.has("buildings"))
	roads = map["roads"]
	footprints = map["buildings"]
	_setup_environment()
	_build_district()
	_flush_batches()
	_create_player()
	_create_city_life()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HUD_SCRIPT.new()
	hud.game = self
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screenshot_mode = OS.has_environment("GTARUS_CAPTURE_DIR")
	print("GTARUS_CITY_READY buildings=", footprints.size(), " imported=", imported_buildings, " roads=", roads.size(), " batches=", batches.size())

func _setup_environment() -> void:
	var world := WorldEnvironment.new()
	sky = Environment.new()
	var atmosphere := Sky.new()
	var shader := ProceduralSkyMaterial.new()
	shader.sky_top_color = Color("#4776a0")
	shader.sky_horizon_color = Color("#c3d0db")
	shader.ground_bottom_color = Color("#555e55")
	shader.ground_horizon_color = Color("#b6b9b1")
	shader.sun_angle_max = 18.0
	atmosphere.sky_material = shader
	atmosphere.radiance_size = Sky.RADIANCE_SIZE_128
	sky.sky = atmosphere
	sky.background_mode = Environment.BG_SKY
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("#c4d2e4")
	sky.ambient_light_energy = 0.42
	sky.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	sky.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	sky.adjustment_enabled = true
	sky.adjustment_saturation = 0.93
	sky.adjustment_contrast = 1.04
	world.environment = sky
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_color = Color("#fff1d8")
	sun.light_energy = 0.92
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 85.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)

func _texture(name: String) -> Texture2D:
	var path := ROOT + "materials/" + name + ".jpg"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

func _material(name: String, color: Color = Color.WHITE, rough: float = 0.85, scale_uv: float = 1.0) -> StandardMaterial3D:
	if materials.has(name):
		return materials[name]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _texture(name)
	mat.roughness = rough
	mat.roughness_texture = _texture(name + "_rough")
	var normal := _texture(name + "_normal")
	if normal != null:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = 0.8
	mat.uv1_scale = Vector3(scale_uv, scale_uv, 1)
	materials[name] = mat
	return mat

func _solid(center: Vector3, size: Vector3, angle: float = 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.rotation.y = angle
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)

func _instance(mesh: Mesh, material: Material, t: Transform3D, group: String, range_end: float = 0.0, range_begin: float = 0.0) -> void:
	# Batches are spatially split so the engine culls by block, not by entire city.
	var cell := Vector2i(floori(t.origin.x / 48), floori(t.origin.z / 48))
	var mid := material.get_instance_id() if material != null else 0
	var key := "%s:%s:%s:%s" % [group, cell, mesh.get_instance_id(), mid]
	if not batches.has(key):
		batches[key] = {"mesh":mesh,"material":material,"transforms":[],"end":range_end,"begin":range_begin,"group":group,"cell":cell}
	batches[key]["transforms"].append(t)

func _box(center: Vector3, dimensions: Vector3, mat: Material, angle: float = 0.0, solid: bool = false, group: String = "solid") -> void:
	var t := Transform3D(Basis(Vector3.UP, angle) * Basis.from_scale(dimensions), center)
	_instance(unit_box, mat, t, group)
	if solid:
		_solid(center, dimensions, angle)

func _surface(center: Vector3, size: Vector2, mat: StandardMaterial3D, angle: float, tile_m: float) -> void:
	# Cache road meshes and UV-scaled materials by physical dimensions; batch each chunk.
	var dimensions := Vector2(snappedf(size.x,0.01),snappedf(size.y,0.01))
	var key := "%s:%s:%s" % [mat.get_instance_id(),dimensions,tile_m]
	if not surface_meshes.has(dimensions):
		var mesh := QuadMesh.new()
		mesh.size = dimensions
		mesh.orientation = PlaneMesh.FACE_Y
		surface_meshes[dimensions] = mesh
	if not surface_materials.has(key):
		var copy := mat.duplicate() as StandardMaterial3D
		copy.uv1_scale = Vector3(dimensions.x/tile_m,dimensions.y/tile_m,1)
		surface_materials[key] = copy
		if mat == materials.get("asphalt"):
			road_materials.append(copy)
	_instance(surface_meshes[dimensions],surface_materials[key],Transform3D(Basis(Vector3.UP,angle),center),"ground")

func _get_scene(name: String) -> PackedScene:
	var path := ROOT + "models/" + name + ".glb"
	if not model_cache.has(name):
		model_cache[name] = load(path) as PackedScene if ResourceLoader.exists(path) else null
	return model_cache[name]

func _collect(node: Node, transform: Transform3D, result: Array) -> void:
	var current := transform
	if node is Node3D:
		current = transform * (node as Node3D).transform
	if node is MeshInstance3D:
		var obj := node as MeshInstance3D
		if obj.mesh != null:
			result.append({"mesh":obj.mesh, "material":obj.material_override, "transform":current, "bounds":current * obj.get_aabb()})
	for child in node.get_children():
		_collect(child, current, result)

func _parts(name: String) -> Dictionary:
	var key := name + "_parts"
	if model_cache.has(key):
		return model_cache[key]
	var scene := _get_scene(name)
	if scene == null:
		return {}
	var root := scene.instantiate()
	var data: Array = []
	_collect(root, Transform3D.IDENTITY, data)
	root.free()
	if data.is_empty():
		return {}
	var bounds: AABB = data[0]["bounds"]
	for piece: Dictionary in data:
		bounds = bounds.merge(piece["bounds"])
	var value := {"parts":data, "bounds":bounds}
	model_cache[key] = value
	return value

func _prop(name: String, position: Vector3, height: float, angle: float, range_end: float = 0.0, range_begin: float = 0.0) -> bool:
	var asset := _parts(name)
	if asset.is_empty():
		return false
	var bounds: AABB = asset["bounds"]
	if bounds.size.y < 0.01:
		return false
	var s := height / bounds.size.y
	var center := bounds.get_center()
	var origin := Vector3(center.x, bounds.position.y, center.z)
	var t := Transform3D(Basis(Vector3.UP, angle) * Basis.from_scale(Vector3.ONE * s),position)
	t = t.translated_local(-origin)
	for part: Dictionary in asset["parts"]:
		_instance(part["mesh"],part["material"],t * part["transform"],name,range_end,range_begin)
	return true

func _make_batch(key: String) -> void:
	var b: Dictionary = batches[key]
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = b["mesh"]
	mesh.instance_count = b["transforms"].size()
	for i in range(mesh.instance_count):
		mesh.set_instance_transform(i,b["transforms"][i])
	var item := MultiMeshInstance3D.new()
	item.multimesh = mesh
	item.material_override = b["material"]
	item.visibility_range_end = b["end"]
	item.visibility_range_begin = b["begin"]
	if b["group"] in ["ground","grass_clump","district_tree_far"] or float(b["begin"])>0:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	if float(b["end"])>0:
		streamed_nodes[key]=item

func _flush_batches() -> void:
	for key: String in batches:
		if float(batches[key]["end"])<=0:
			_make_batch(key)
			batches[key]["transforms"].clear()
	_update_static_stream(spawn,true)

func _update_static_stream(observer: Vector3, initial: bool = false) -> void:
	# Bounded GPU instance buffers; the shared source mesh cache stays resident.
	# Distant batches are released; a 30m hysteresis prevents repeated rebuilds.
	var here := Vector2(observer.x,observer.z)
	var budget := 10000 if initial else 16
	var pending: Array[Dictionary] = []
	for key: String in batches:
		var b: Dictionary = batches[key]
		var reach := float(b["end"])
		if reach<=0:
			continue
		var cell: Vector2i = b["cell"]
		var center := Vector2(cell.x*48+24,cell.y*48+24)
		var distance := center.distance_to(here)
		if streamed_nodes.has(key):
			if distance>reach+60:
				var node: Node3D=streamed_nodes[key]
				node.queue_free()
				streamed_nodes.erase(key)
		elif distance<=reach+35:
			pending.append({"key":key,"distance":distance})
	pending.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return float(a["distance"])<float(b["distance"]))
	for i in range(mini(budget,pending.size())):
		_make_batch(str(pending[i]["key"]))

func _is_clear(p: Vector2, margin: float = 1.0) -> bool:
	for b: Dictionary in footprints:
		var poly: Array = b["p"]
		var lo := Vector2(float(poly[0][0]),float(poly[0][1]))
		var hi := Vector2(float(poly[2][0]),float(poly[2][1]))
		if Rect2(lo, hi-lo).grow(margin).has_point(p):
			return false
	for r: Array in roads:
		var a := Vector2(float(r[0]),float(r[1]))
		var b := Vector2(float(r[2]),float(r[3]))
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)) < float(r[4])*0.5 + margin:
			return false
	return true

func _wall(center: Vector3, width: float, height: float, angle: float, material: StandardMaterial3D, tile: Vector2) -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(width,height)
	var mat := material.duplicate() as StandardMaterial3D
	mat.uv1_scale = Vector3(width/tile.x,height/tile.y,1)
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = mat
	item.position = center
	item.rotation.y = angle
	add_child(item)

func _apartment_module(position: Vector3, angle: float, width: float, height: float, variant: int) -> bool:
	# Source is a modular facade kit, not a finished building. Pick individual
	# plausible facade modules from the imported mesh nodes, never the whole kit.
	if not modules_checked:
		modules_checked=true
		var source := _parts("apartment_modules")
		if not source.is_empty():
			for part: Dictionary in source["parts"]:
				var b: AABB = part["bounds"]
				if b.size.y<1.8 or b.size.y>8.0 or b.size.x<1.8 or b.size.x>12.0 or b.size.z>b.size.x*0.65:
					continue
				var mesh: Mesh = part["mesh"]
				var triangles := 0
				for surface in range(mesh.get_surface_count()):
					var arrays := mesh.surface_get_arrays(surface)
					if arrays[Mesh.ARRAY_INDEX]!=null:
						triangles+=int(arrays[Mesh.ARRAY_INDEX].size()/3)
					elif arrays[Mesh.ARRAY_VERTEX]!=null:
						triangles+=int(arrays[Mesh.ARRAY_VERTEX].size()/3)
				if triangles<=2400:
					module_candidates.append(part)
		print("GTARUS_FACADE_MODULES ",module_candidates.size())
	if module_candidates.is_empty():
		return false
	var chosen: Dictionary = module_candidates[posmod(variant,module_candidates.size())]
	var bounds: AABB = chosen["bounds"]
	var center := bounds.get_center()
	var t := Transform3D(Basis(Vector3.UP,angle) * Basis.from_scale(Vector3(width/bounds.size.x,height/bounds.size.y,0.65)),position)
	t = t.translated_local(-Vector3(center.x,center.y,bounds.position.z))
	_instance(chosen["mesh"],chosen["material"],t * chosen["transform"],"facade_module",70.0)
	return true

func _whole_building(name: String, center: Vector2, dimensions: Vector2, height: float) -> bool:
	var near := _parts(name)
	var far := _parts(name+"_far")
	if near.is_empty() or far.is_empty():
		return false
	var bounds: AABB=near["bounds"]
	if minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<0.01:
		return false
	var rotated := dimensions.y>dimensions.x
	var width := dimensions.y if rotated else dimensions.x
	var depth := dimensions.x if rotated else dimensions.y
	var natural_width := height*bounds.size.x/bounds.size.y
	var count := clampi(roundi(width/maxf(natural_width,1)),1,5)
	if name=="private_house":
		count=1
	var angle := PI/2 if rotated else 0.0
	var tangent := Vector3(cos(angle),0,-sin(angle))
	for i in range(count):
		var pos := Vector3(center.x,0,center.y)+tangent*((float(i)+0.5)*width/count-width/2)
		for lod in [0,1]:
			var data: Dictionary=near if lod==0 else far
			var b: AABB=data["bounds"]
			var mid:=b.get_center()
			var scale3:=Vector3(width/count/b.size.x,height/b.size.y,depth/b.size.z)
			var t:=Transform3D(Basis(Vector3.UP,angle)*Basis.from_scale(scale3),pos)
			t=t.translated_local(-Vector3(mid.x,b.position.y,mid.z))
			for part: Dictionary in data["parts"]:
				_instance(part["mesh"],part["material"],t*part["transform"],name,78.0 if lod==0 else 210.0,0.0 if lod==0 else 78.0)
	return true

func _building(b: Dictionary, index: int) -> void:
	var p: Array = b["p"]
	var lo := Vector2(float(p[0][0]),float(p[0][1]))
	var hi := Vector2(float(p[2][0]),float(p[2][1]))
	var size := hi-lo
	var c := (lo+hi)*0.5
	var height := float(b["h"])
	var kind := str(b["k"])
	_solid(Vector3(c.x,height/2,c.y),Vector3(size.x,height,size.y))
	var imported_name := "panel_building" if kind=="panel" else "brick_building" if height>7 else "private_house" if kind=="house" or kind=="detached" else "garage_building" if kind=="garage" else ""
	if imported_name!="" and _whole_building(imported_name,c,size,height):
		imported_buildings+=1
		return
	var brick := _material("brick", Color("#d4c2b5"))
	var concrete := _material("concrete", Color("#c7c4b8"))
	var facade := _material("facade_stone" if kind=="stalinka" else "facade_residential",Color("#dedbd2"))
	if facade.albedo_texture == null:
		facade = concrete
	var roof := _material("roof",Color("#6b6b65"))
	var base := brick if str(b["material"])=="brick" else concrete
	for side in range(4):
		var angle := side * PI/2.0
		var forward := Vector3(sin(angle),0,cos(angle))
		var tangent := Vector3(cos(angle),0,-sin(angle))
		var depth := size.y if side%2==0 else size.x
		var width := size.x if side%2==0 else size.y
		var center := Vector3(c.x,height/2,c.y)+forward*(depth/2)
		_wall(center,width,height,angle,facade if height>7 else base,Vector2(7.5,9.0) if height>7 else Vector2(2.5,2.5))
		if height>7:
			var columns := maxi(2,floori(width/4.5))
			var floors := maxi(2,floori(height/3.0))
			for floor_index in range(floors):
				for col in range(columns):
					var pos := center + tangent*((float(col)+0.5)*width/columns-width/2)
					pos.y = (floor_index+0.5)*height/floors
					pos += forward*0.055
					if not _apartment_module(pos,angle,width/columns,height/floors,index+col+floor_index):
						# Dimensional window frames, used only if a real module cannot be selected.
						var frame := _material("window_frame",Color("#716e65"))
						var glass := _material("window_glass",Color("#52636c"),0.25)
						_box(pos,Vector3(1.48,1.58,0.14),frame,angle,false,"window")
						_box(pos+forward*0.09,Vector3(1.30,1.40,0.06),glass,angle,false,"window")
					if (index+col+floor_index)%9==0 and floor_index>0:
						_prop("aircon",pos+tangent*1.35+forward*0.22-Vector3.UP*0.7,0.48,angle,55.0)
		elif side==0:
			_prop("shutter",center+forward*0.08-Vector3.UP*(height/2),minf(height-0.4,2.5),angle,80.0)
	_box(Vector3(c.x,height+0.12,c.y),Vector3(size.x+0.35,0.24,size.y+0.35),roof,0,false,"roofs")
	_box(Vector3(c.x,0.35,c.y),Vector3(size.x+0.1,0.7,size.y+0.1),concrete,0,false,"plinth")

func _junction_trim(point: Vector2, axis: Vector2, junctions: Dictionary) -> float:
	var trim := 0.0
	for edge: Dictionary in junctions.get(point,[]):
		var other: Vector2 = edge["direction"]
		if absf(axis.dot(other))<0.7:
			trim=maxf(trim,float(edge["width"])*0.5+2.35)
	return trim

func _build_district() -> void:
	_solid(Vector3(0,-0.5,0),Vector3(308,1,308))
	var grass := _material("grass",Color("#afbb9a"))
	var asphalt := _material("asphalt",Color("#b0b0b0"),0.88)
	var paving := _material("pavement",Color("#d3d0c8"))
	var paint := _material("paint",Color("#dedcd0"))
	_surface(Vector3(0,-0.015,0),Vector2(310,310),grass,0,3.0)
	var junctions: Dictionary = {}
	for road: Array in roads:
		if int(road[5])!=1:
			continue
		var start := Vector2(float(road[0]),float(road[1]))
		var finish := Vector2(float(road[2]),float(road[3]))
		var axis := (finish-start).normalized()
		for endpoint: Vector2 in [start,finish]:
			if not junctions.has(endpoint):
				junctions[endpoint]=[]
			junctions[endpoint].append({"direction":axis,"width":float(road[4])})
	for r: Array in roads:
		var a := Vector2(float(r[0]),float(r[1]))
		var b := Vector2(float(r[2]),float(r[3]))
		var d := b-a
		var c := (a+b)*0.5
		var angle := atan2(d.x,d.y)
		var width := float(r[4])
		var drive := int(r[5])==1
		var right := Vector2(cos(angle),-sin(angle))
		if drive:
			_surface(Vector3(c.x,0.016,c.y),Vector2(width,d.length()+0.12),asphalt,angle,4.0)
			var axis := d.normalized()
			var trim_a := _junction_trim(a,axis,junctions)
			var trim_b := _junction_trim(b,axis,junctions)
			var clear_len := d.length()-trim_a-trim_b
			var walk_center := a+axis*(trim_a+clear_len*0.5)
			if clear_len>0.5:
				for side in [-1,1]:
					var p := walk_center+right*float(side)*(width/2+1.15)
					_surface(Vector3(p.x,0.12,p.y),Vector2(2.3,clear_len),paving,angle,2.0)
					var edge := walk_center+right*float(side)*(width/2+0.09)
					_box(Vector3(edge.x,0.07,edge.y),Vector3(0.18,0.14,clear_len),paving,angle,false,"curbs")
			if clear_len>3.5:
				_box(Vector3(walk_center.x,0.023,walk_center.y),Vector3(0.12,0.009,minf(3.2,clear_len-0.4)),paint,angle,false,"markings")
			if rng.randf()<0.26:
				var p := c+right*(width/2+2.55)
				if _is_clear(p,0.2):
					_prop("street_lamp_02",Vector3(p.x,0,p.y),5.5,angle)
		else:
			_surface(Vector3(c.x,0.035,c.y),Vector2(width,d.length()),paving,angle,2.0)
	for i in range(footprints.size()):
		_building(footprints[i],i)
	for g: Dictionary in map["green"]:
		var poly: Array = g["p"]
		var lo := Vector2(float(poly[0][0]),float(poly[0][1]))
		var hi := Vector2(float(poly[2][0]),float(poly[2][1]))
		for i in range(22):
			var p := Vector2(rng.randf_range(lo.x,hi.x),rng.randf_range(lo.y,hi.y))
			if not _is_clear(p,0.75):
				continue
			if i<8:
				var h := rng.randf_range(4.5,8.0)
				var a := rng.randf_range(0,TAU)
				_prop("district_tree_near",Vector3(p.x,0,p.y),h,a,55.0)
				_prop("district_tree_far",Vector3(p.x,0,p.y),h,a,150.0,55.0)
			elif i<11:
				_prop("bench" if i%2==0 else "trash_can",Vector3(p.x,0,p.y),0.9,0,65.0)
			else:
				_prop("grass_clump",Vector3(p.x,0,p.y),rng.randf_range(0.16,0.42),rng.randf_range(0,TAU),38.0)
	# Tree-lined roads, parked cars and urban props.
	for r: Array in roads:
		if int(r[5])!=1:
			continue
		var boulevard := absf(float(r[0]))<35 and absf(float(r[2]))<35
		if not boulevard and rng.randf()>0.42:
			continue
		var a := Vector2(float(r[0]),float(r[1]))
		var b := Vector2(float(r[2]),float(r[3]))
		var d := (b-a).normalized()
		var right := Vector2(d.y,-d.x)
		var p := (a+b)*0.5+right*(float(r[4])/2+3.1)
		if a.distance_to(b)>9:
			for side in ([-1,1] if boulevard else [1]):
				var tree_pos := (a+b)*0.5+right*float(side)*(float(r[4])/2+3.1)
				if _is_clear(tree_pos,0.9):
					var h := rng.randf_range(5.2,7.6)
					var turn := rng.randf_range(0,TAU)
					_prop("district_tree_near",Vector3(tree_pos.x,0,tree_pos.y),h,turn,45.0)
					_prop("district_tree_far",Vector3(tree_pos.x,0,tree_pos.y),h,turn,135.0,45.0)
					_prop("grass_clump",Vector3(tree_pos.x,0,tree_pos.y),0.3,turn,30.0)
		if parked.size()<24 and rng.randf()<0.48 and absf(p.x)>10:
			var cp := (a+b)*0.5+right*(float(r[4])/2-1.1)
			_spawn_car(CAR_NAMES[parked.size()%CAR_NAMES.size()],Vector3(cp.x,0.03,cp.y),atan2(d.x,d.y))
	_spawn_car("sedan",Vector3(-3.2,0.03,-18),0)
	_spawn_car("scooter",Vector3(-2.2,0.03,7),0)
	for side in [-1,1]:
		_solid(Vector3(side*152,2,0),Vector3(1,5,306))
		_solid(Vector3(0,2,side*152),Vector3(306,5,1))

func _visual(name: String, height: float) -> Node3D:
	var scene := _get_scene(name)
	if scene==null:
		return null
	var root := Node3D.new()
	var model := scene.instantiate() as Node3D
	root.add_child(model)
	var data := _parts(name)
	if not data.is_empty():
		var bounds: AABB = data["bounds"]
		var scale_factor := height/maxf(0.01,bounds.size.y)
		model.scale *= scale_factor
		var center := bounds.get_center()
		model.position -= Vector3(center.x,bounds.position.y,center.z)*scale_factor
	return root

func _spawn_car(name: String, location: Vector3, heading: float) -> void:
	var car := _visual(name,1.2 if name=="scooter" else 1.5)
	if car==null:
		return
	car.position = location
	car.rotation.y = heading
	car.set_meta("scooter",name=="scooter")
	add_child(car)
	parked.append(car)

func _link(a: Vector2, b: Vector2, width: float) -> void:
	if not traffic_graph.has(a):
		traffic_graph[a]=[]
	traffic_graph[a].append({"from":a,"to":b,"width":width})

func _create_city_life() -> void:
	var traffic_roads: Array[Dictionary] = []
	for r: Array in roads:
		var a := Vector2(float(r[0]),float(r[1]))
		var b := Vector2(float(r[2]),float(r[3]))
		var width := float(r[4])
		if int(r[5])==1:
			_link(a,b,width)
			_link(b,a,width)
			if a.distance_to(b)>10 and (a+b).length()<250:
				traffic_roads.append({"from":a,"to":b,"width":width})
			var right := (b-a).normalized().orthogonal()
			for side in [-1,1]:
				var offset := right * float(side) * (width/2+1.15)
				if a.distance_to(b)>8:
					sidewalk_paths.append({"from":a.lerp(b,0.15)+offset,"to":a.lerp(b,0.85)+offset})
		else:
			sidewalk_paths.append({"from":a,"to":b})
	traffic_roads.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return (Vector2(a["from"])+Vector2(a["to"])).length_squared()<(Vector2(b["from"])+Vector2(b["to"])).length_squared())
	sidewalk_paths.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return (Vector2(a["from"])+Vector2(a["to"])).length_squared()<(Vector2(b["from"])+Vector2(b["to"])).length_squared())
	for i in range(12):
		if traffic_roads.is_empty():
			break
		var edge: Dictionary = traffic_roads[(i*3 if i<4 else i*19+37)%traffic_roads.size()]
		var car := _visual(CAR_NAMES[i%CAR_NAMES.size()],1.48)
		if car==null:
			continue
		add_child(car)
		var data := {"node":car,"edge":edge,"t":0.25+float(i%3)*0.20,"speed":rng.randf_range(4.0,7.0)}
		moving_cars.append(data)
		_place_traffic(data)
	for i in range(14):
		if sidewalk_paths.is_empty():
			break
		var path: Dictionary = sidewalk_paths[(i*3 if i<6 else i*29+23)%sidewalk_paths.size()]
		var a: Vector2 = path["from"]
		var b: Vector2 = path["to"]
		var person := _visual("woman" if i%3==0 else "human",1.65 if i%3==0 else 1.78)
		if person==null:
			continue
		add_child(person)
		person.position=Vector3(a.x,0.12,a.y)
		var anims := person.find_children("*","AnimationPlayer",true,false)
		if not anims.is_empty():
			var animation := anims[0] as AnimationPlayer
			for clip in animation.get_animation_list():
				if str(clip).to_lower().contains("walk"):
					animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
					animation.play(clip)
					break
		pedestrians.append({"node":person,"a":a,"b":b,"t":float(i%5)/5,"sign":1.0,"speed":rng.randf_range(0.9,1.4)})
	print("GTARUS_LIFE_READY traffic=",moving_cars.size()," pedestrians=",pedestrians.size())

func _place_traffic(data: Dictionary) -> void:
	var edge: Dictionary = data["edge"]
	var a: Vector2 = edge["from"]
	var b: Vector2 = edge["to"]
	var direction := (b-a).normalized()
	var p := a.lerp(b,float(data["t"]))+Vector2(direction.y,-direction.x)*float(edge["width"])*0.24
	var car: Node3D = data["node"]
	car.position=Vector3(p.x,0.03,p.y)
	car.rotation.y=atan2(direction.x,direction.y)

func _tick_city_life(delta: float) -> void:
	# Bounded ambient simulation: distant actors are hidden and their animations paused.
	var observer := vehicle.position if active else player.position
	for data: Dictionary in moving_cars:
		var car: Node3D = data["node"]
		car.visible=car.position.distance_squared_to(observer)<140.0*140.0
		var edge: Dictionary = data["edge"]
		var a: Vector2 = edge["from"]
		var b: Vector2 = edge["to"]
		var direction := (b-a).normalized()
		var speed := float(data["speed"])
		var offset := Vector2(observer.x-car.position.x,observer.z-car.position.z)
		if offset.length()<5 and offset.dot(direction)>0 and absf(offset.cross(direction))<2.1:
			speed=0
		data["t"]=float(data["t"])+speed*delta/maxf(a.distance_to(b),0.1)
		if float(data["t"])>=1.0:
			var options: Array=traffic_graph.get(b,[])
			var choices: Array=[]
			for candidate: Dictionary in options:
				if candidate["to"]!=a:
					choices.append(candidate)
			if choices.is_empty():
				data["edge"]={"from":b,"to":a,"width":edge["width"]}
			else:
				data["edge"]=choices[rng.randi_range(0,choices.size()-1)]
			data["t"]=0.0
		_place_traffic(data)
	for data: Dictionary in pedestrians:
		var person: Node3D=data["node"]
		var a: Vector2=data["a"]
		var b: Vector2=data["b"]
		var nearby := person.position.distance_squared_to(observer)<65.0*65.0
		if person.visible!=nearby:
			person.visible=nearby
			for anim in person.find_children("*","AnimationPlayer",true,false):
				(anim as AnimationPlayer).active=nearby
		data["t"]=float(data["t"])+float(data["sign"])*float(data["speed"])*delta/maxf(a.distance_to(b),0.1)
		if float(data["t"])>=1:
			data["t"]=1.0
			data["sign"]=-1.0
		elif float(data["t"])<=0:
			data["t"]=0.0
			data["sign"]=1.0
		var p := a.lerp(b,float(data["t"]))
		person.position=Vector3(p.x,0.12,p.y)
		var d := (b-a)*float(data["sign"])
		person.rotation.y=atan2(d.x,d.y)

func _create_player() -> void:
	player = CharacterBody3D.new()
	player.position = spawn
	player.floor_snap_length = 0.3
	add_child(player)
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.76
	collider.shape = capsule
	player.add_child(collider)
	actor = _visual("human",1.78)
	assert(actor!=null)
	actor.position.y = -0.88
	actor.rotation.y = PI
	player.add_child(actor)
	var players := actor.find_children("*","AnimationPlayer",true,false)
	if not players.is_empty():
		actor_anim = players[0] as AnimationPlayer
		for clip in actor_anim.get_animation_list():
			var lower := str(clip).to_lower()
			if actor_idle=="" and lower.contains("idle"):
				actor_idle = clip
			if actor_walk=="" and lower.contains("walk"):
				actor_walk = clip
		if actor_idle!="":
			actor_anim.get_animation(actor_idle).loop_mode=Animation.LOOP_LINEAR
			actor_anim.play(actor_idle)
		if actor_walk!="":
			actor_anim.get_animation(actor_walk).loop_mode=Animation.LOOP_LINEAR
	camera = Camera3D.new()
	camera.fov = 70
	camera.near = 0.08
	camera.far = 200
	add_child(camera)
	camera.current = true
	_update_camera(1.0)

func interact() -> void:
	if active:
		player.position = vehicle.position + Vector3(2,1.0,0)
		player.visible = true
		print("GTARUS_DISMOUNT")
		active = false
		vehicle_speed = 0.0
		vehicle = null
		return
	var nearest: Node3D = null
	var distance := 4.5
	for candidate in parked:
		var d := player.position.distance_to(candidate.position)
		if d<distance:
			distance = d
			nearest = candidate
	if nearest!=null:
		vehicle = nearest
		vehicle_heading = nearest.rotation.y
		active = true
		print("GTARUS_MOUNT")
		player.visible = false
		player.velocity = Vector3.ZERO

func toggle_weather() -> void:
	wet = not wet
	var mat: StandardMaterial3D = materials["asphalt"]
	mat.roughness = 0.25 if wet else 0.88
	mat.albedo_color = Color("#767c83") if wet else Color("#b0b0b0")
	for road_mat in road_materials:
		road_mat.roughness = mat.roughness
		road_mat.albedo_color = mat.albedo_color

func toggle_night() -> void:
	night = not night
	sun.light_energy = 0.12 if night else 0.92
	sun.light_color = Color("#92a9dc") if night else Color("#fff1d8")
	sky.ambient_light_energy = 0.24 if night else 0.42
	sky.background_mode = Environment.BG_COLOR if night else Environment.BG_SKY
	sky.background_color = Color("#0d1729")

func _physics_process(delta: float) -> void:
	if player==null:
		return
	var direction := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	if hud!=null:
		direction = (direction+hud.move).limit_length()
	var forward := Vector3(-sin(yaw),0,-cos(yaw))
	var right := Vector3(cos(yaw),0,-sin(yaw))
	if active:
		vehicle_speed = move_toward(vehicle_speed,-direction.y*18.0,delta*8.0)
		vehicle_heading -= direction.x*delta*1.6*clampf(absf(vehicle_speed)/3,0,1)
		vehicle.rotation.y = vehicle_heading
		var next := vehicle.position+Vector3(sin(vehicle_heading),0,cos(vehicle_heading))*vehicle_speed*delta
		var query := PhysicsRayQueryParameters3D.create(vehicle.position+Vector3.UP*0.65,next+Vector3.UP*0.65)
		query.exclude = [player.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			vehicle_speed = 0
		else:
			vehicle.position = next
	else:
		var move := right*direction.x-forward*direction.y
		player.velocity.x = move.x*5.2
		player.velocity.z = move.z*5.2
		if not player.is_on_floor():
			player.velocity.y -= 9.8*delta
		player.move_and_slide()
		if move.length_squared()>0.01:
			actor.rotation.y = lerp_angle(actor.rotation.y,atan2(move.x,move.z),minf(1,delta*12))
		if actor_anim!=null:
			var clip := actor_walk if move.length_squared()>0.01 else actor_idle
			if clip!="" and actor_anim.current_animation!=clip:
				actor_anim.play(clip,0.18)
	ai_time += delta
	if ai_time>=0.05:
		_tick_city_life(ai_time)
		ai_time=0.0
	_update_camera(1.0-exp(-9*delta))

func _update_camera(weight: float) -> void:
	var target := (vehicle.position+Vector3.UP*1.3) if active else (player.position+Vector3.UP*0.55)
	var distance := 6.6 if active else 4.8
	var offset := Vector3(sin(yaw)*cos(pitch),-sin(pitch)+0.17,cos(yaw)*cos(pitch))*distance
	var desired := target+offset
	var q := PhysicsRayQueryParameters3D.create(target,desired)
	q.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		desired = hit.position + hit.normal*0.2
	camera.position = camera.position.lerp(desired,weight)
	if camera.position.distance_squared_to(target)>0.01:
		camera.look_at(target)

func _process(delta: float) -> void:
	elapsed += delta
	stream_clock += delta
	metric_clock += delta
	if stream_clock>=0.5 and player!=null:
		stream_clock=0.0
		_update_static_stream(vehicle.position if active else player.position)
	if metric_clock>=5.0:
		metric_clock=0.0
		print("GTARUS_SAMPLE fps=",Engine.get_frames_per_second()," draw=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," static_bytes=",Performance.get_monitor(Performance.MEMORY_STATIC)," live_batches=",streamed_nodes.size()," scale=",get_viewport().scaling_3d_scale)
	average_dt = lerpf(average_dt,clampf(delta,0.001,0.2),minf(1,delta*2))
	stats_timer += delta
	if stats_timer>2.5:
		stats_timer=0
		var viewport := get_viewport()
		var scale_factor := viewport.scaling_3d_scale
		if average_dt>0.041:
			viewport.scaling_3d_scale=maxf(0.6,scale_factor-0.1)
		elif average_dt<0.028:
			viewport.scaling_3d_scale=minf(1.0,scale_factor+0.05)
	if screenshot_mode and elapsed>8.0 and not capture_done:
		capture_done=true
		_capture()

func _capture() -> void:
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("GTARUS_CAPTURE_DIR")
	var image := get_viewport().get_texture().get_image()
	image.save_png(dir+"/godot-district-day.png")
	yaw=1.15
	toggle_weather()
	# Position the camera for another actual rendered view.
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir+"/godot-district-wet.png")
	var report := {"fps":Engine.get_frames_per_second(),"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,"static_memory_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"video_memory_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),"render_scale":get_viewport().scaling_3d_scale,"renderer":RenderingServer.get_current_rendering_method(),"note":"Desktop CI software-rendered sample, not Android device benchmark"}
	var file := FileAccess.open(dir+"/godot-performance.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("GTARUS_CAPTURE_OK ",JSON.stringify(report))
	get_tree().quit()
