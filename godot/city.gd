extends Node3D
## Novograd: real GLB assets, shared materials, batched static scenery and mobile controls.
const HUD_SCRIPT = preload("res://hud.gd")
const ROOT := "res://assets/"
const CAR_NAMES := ["sedan", "coupe", "saloon", "compact", "suv", "offroader", "fastback", "tourer", "supercar", "muscle", "retro", "limousine"]
# Metres, Godot 4.4.1 AABBs of the pinned hero imports (see tests/fleet.gd).
const CAR_SIZE := {
	"sedan":Vector3(2.165,1.498,5.009), "coupe":Vector3(1.994,1.259,4.335),
	"saloon":Vector3(2.103,1.453,4.810), "compact":Vector3(2.098,1.502,4.222),
	"suv":Vector3(2.354,1.848,4.963), "offroader":Vector3(2.293,2.205,4.854),
	"fastback":Vector3(2.096,1.400,4.600), "tourer":Vector3(2.074,1.327,4.782),
	"supercar":Vector3(2.143,1.160,4.456), "muscle":Vector3(2.110,1.368,4.870),
	"retro":Vector3(1.922,1.636,3.593), "limousine":Vector3(2.304,1.640,5.485)
}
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
var life
var stunts
var encounters
var driver
var campaign
const CrashSystem=preload("res://destruction.gd")
var crashes:CrashSystem
var motor
var personal_car: Node3D
var steering_wheel: Node3D
var steering_rest: Basis
const GARAGE = preload("res://garage/catalog.gd").MODELS
var sky: Environment
var occluders: Array[OccluderInstance3D] = []
var sun: DirectionalLight3D
var vehicle: Node3D
var vehicle_speed := 0.0
var vehicle_heading := 0.0
var active := false
var yaw := 0.0
var first_person := false
var camera_orbit := 0.0
var camera_pitch := 0.0
var quality := 1
var quality_names := ["Low","Medium","High","Ultra"]
var quality_scales := [0.65,0.82,1.0,1.0]
var wheel_angle := 0.0
var wheel_radii: Array[float] = []
var wheel_spin: Array[Node3D] = []
var steering := 0.0
var car_velocity := Vector3.ZERO
var chase_heading := 0.0
var chase_target := Vector3.ZERO
var chase_distance := 5.2
var chase_speed := 0.0
var chase_initialized := false
var camera_sensitivity := 1.0
var camera_manual_timer := 0.0
var handbrake := false
var body_shape := BoxShape3D.new()
var camera_shape := SphereShape3D.new()
var traffic_colliders: Dictionary = {}
var traffic_wait := 0.0
var vehicle_body_visual: Node3D
var vehicle_body_rest:=Vector3.ZERO
var visual_roll:=0.0
var visual_pitch:=0.0
var active_wheels: Array[Node3D] = []
var parked_colliders: Dictionary = {}
var wheel_base: Array[Vector3] = []
var hero_visual: Node3D
var rider_attached := false
var puddles: Array[Node3D] = []
var hdr_sky: Sky
var day_sky: Sky
var pitch := -0.055
const DriveEffects=preload("res://drive_effects.gd")
var effects:DriveEffects
var ride := preload("res://ride_stats.gd").new()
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
	print("GTARUS_BOOT phase=ready_begin")
	rng.seed = 7319
	camera_shape.radius=0.25
	map = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "district.json"))
	assert(map.has("roads") and map.has("buildings"))
	roads = map["roads"]
	footprints = map["buildings"]
	print("GTARUS_BOOT phase=map_loaded roads=", roads.size(), " buildings=", footprints.size())
	effects=DriveEffects.new()
	add_child(effects)
	crashes=CrashSystem.new()
	add_child(crashes)
	_setup_environment()
	print("GTARUS_BOOT phase=district_begin")
	_build_district()
	print("GTARUS_BOOT phase=district_done batches=", batches.size(), " imported=", imported_buildings)
	_flush_batches()
	_create_player()
	print("GTARUS_BOOT phase=player_done")
	print("GTARUS_BOOT phase=city_life_begin")
	_create_city_life()
	print("GTARUS_BOOT phase=city_life_done traffic=", moving_cars.size(), " parked=", parked.size(), " pedestrians=", pedestrians.size())
	var config := ConfigFile.new()
	if config.load("user://quality.cfg")==OK:
		quality=clampi(int(config.get_value("graphics","preset",1)),0,3)
		camera_sensitivity=clampf(float(config.get_value("camera","sensitivity",1.0)),0.4,2.0)
	apply_quality(quality,false)
	var layer := CanvasLayer.new()
	layer.layer=50
	add_child(layer)
	hud = HUD_SCRIPT.new()
	hud.game = self
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stunts=preload("res://stunt_ride.gd").new()
	add_child(stunts)
	stunts.setup(self)
	life=preload("res://street_life.gd").new()
	add_child(life)
	life.setup(self)
	encounters=preload("res://street_encounters.gd").new()
	add_child(encounters)
	encounters.setup(self)
	driver=preload("res://driver.gd").new()
	add_child(driver)
	driver.setup(self)
	campaign=preload("res://campaign.gd").new()
	add_child(campaign)
	campaign.setup(self)
	motor=preload("res://motor_audio.gd").new()
	add_child(motor)
	motor.setup(self)
	screenshot_mode = OS.has_environment("GTARUS_CAPTURE_DIR")
	print("GTARUS_CITY_READY buildings=", footprints.size(), " imported=", imported_buildings, " roads=", roads.size(), " batches=", batches.size())
	if OS.has_environment("GTARUS_SELFTEST"):
		call_deferred("_selftest")

func _selftest() -> void:
	# Desktop simulation regression, independent of graphical driver and Android input.
	for i in range(10):
		await get_tree().physics_frame
	interact()
	while driver and driver.busy():
		await get_tree().physics_frame
	assert(active and str(vehicle.get_meta("model_name"))=="sedan","Starting sedan mount")
	assert(_obb_overlap(Vector2.ZERO,0.0,Vector2(0.9,2.2),Vector2(1.7,1.0),PI/2,Vector2(0.9,2.2),0.0),"Crossing collision")
	assert(not _obb_overlap(Vector2.ZERO,0.0,Vector2(0.9,2.2),Vector2(3.0,0.0),0.0,Vector2(0.9,2.2),0.0),"Adjacent lane clearance")
	assert(active_wheels.size()==4 and wheel_spin.size()==4,"Four independent wheel pivots")
	var start:=vehicle.position
	var drive_frames:=0
	Input.action_press("ui_up")
	for i in range(100):
		await get_tree().physics_frame
		drive_frames=i+1
		# Stop the acceleration phase as soon as motion is established: the
		# live city can legitimately put another vehicle further down the road.
		if vehicle.position.distance_to(start)>1.0 and absf(vehicle_speed)>1.0:
			break
	Input.action_release("ui_up")
	print("GTARUS_SELFTEST_DRIVE start=",start," end=",vehicle.position," distance=",vehicle.position.distance_to(start)," speed=",vehicle_speed," heading=",vehicle_heading," frames=",drive_frames)
	if vehicle.position.distance_to(start)<=0.75 or absf(vehicle_speed)<=0.1:
		push_error("Vehicle drive self-test failed; see GTARUS_SELFTEST_DRIVE and GTARUS_SELFTEST_COLLISION")
		get_tree().quit(1)
		return
	assert(vehicle.position.distance_to(start)>0.75,"Vehicle must move")
	assert(absf(vehicle_speed)>0.1,"Vehicle must accelerate")
	var speed_before:=absf(vehicle_speed)
	# Use opposite input to brake, not rely on touch-only handbrake.
	Input.action_press("ui_down")
	for i in range(30):
		await get_tree().physics_frame
	Input.action_release("ui_down")
	assert(absf(vehicle_speed)<speed_before+0.5,"Brake must slow vehicle")
	toggle_view()
	assert(first_person,"First-person mode")
	toggle_view()
	interact()
	while driver and driver.busy():
		await get_tree().physics_frame
	assert(not active and player.visible,"Dismount restores pedestrian")
	for parked_car in parked:
		if bool(parked_car.get_meta("scooter",false)):
			player.position=parked_car.position+Vector3(0,1.0,1.1)
			break
	for i in range(3):
		await get_tree().physics_frame
	interact()
	assert(active and bool(vehicle.get_meta("scooter",false)) and rider_attached,"Scooter mount")
	interact()
	assert(not active and actor.get_parent()==player,"Scooter dismount")
	for i in range(4):
		apply_quality(i,false)
		assert(quality==i,"Graphics preset")
	print("GTARUS_SELFTEST_OK mount wheels drive brake crossing_collision first_person dismount scooter presets")
	get_tree().quit()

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
	day_sky=atmosphere
	var hdr_path := "res://nature6/sky.hdr"
	if not ResourceLoader.exists(hdr_path):
		hdr_path=ROOT+"materials/sky.hdr"
	if ResourceLoader.exists(hdr_path):
		hdr_sky=Sky.new()
		var panorama := PanoramaSkyMaterial.new()
		panorama.panorama=load(hdr_path) as Texture2D
		hdr_sky.sky_material=panorama
		hdr_sky.radiance_size=Sky.RADIANCE_SIZE_128
	sky.background_mode = Environment.BG_SKY
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("#c4d2e4")
	sky.ambient_light_energy = 0.70
	sky.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	sky.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	sky.tonemap_exposure=1.0
	sky.tonemap_white=4.0
	sky.adjustment_enabled = true
	sky.adjustment_saturation = 0.93
	sky.adjustment_contrast = 1.02
	world.environment = sky
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_color = Color("#fff1d8")
	sun.light_energy = 0.62
	sun.shadow_blur=1.7
	sun.shadow_opacity=0.74
	sun.shadow_bias=0.035
	sun.shadow_normal_bias=1.1
	sun.directional_shadow_blend_splits=true
	sun.directional_shadow_split_1=0.22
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
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.albedo_color = color
	mat.albedo_texture = _texture(name)
	mat.roughness = rough
	mat.roughness_texture = _texture(name + "_rough")
	var ao := _texture(name+"_ao")
	if ao!=null:
		mat.ao_enabled=true
		mat.ao_texture=ao
	var metal := _texture(name+"_metal")
	if metal!=null:
		mat.metallic=1.0
		mat.metallic_texture=metal
	var normal := _texture(name + "_normal")
	if normal != null:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = 0.8
	mat.uv1_scale = Vector3(scale_uv, scale_uv, 1)
	materials[name] = mat
	return mat

func _breakable(kind:String,base:Vector3,size:Vector3,turn:float,chunk:Node3D) -> StaticBody3D:
	return crashes.prop(self,kind,base,size,turn,chunk)

func _solid(center: Vector3, size: Vector3, angle: float = 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.rotation.y = angle
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	(district_chunk if district_chunk != null else self).add_child(body)

func _instance(mesh: Mesh, material: Material, t: Transform3D, group: String, range_end: float = 0.0, range_begin: float = 0.0) -> void:
	# Batches are spatially split so the engine culls by block, not by entire city.
	var cell := Vector2i(floori(t.origin.x / 64), floori(t.origin.z / 64))
	var mid := material.get_instance_id() if material != null else 0
	var key := "%s:%s:%s:%s:%s:%s" % [group, cell, mesh.get_instance_id(), mid, range_end, range_begin]
	if not batches.has(key):
		batches[key] = {"mesh":mesh,"material":material,"transforms":[],"end":range_end,"begin":range_begin,"group":group,"cell":cell}
	batches[key]["transforms"].append(t)

func _box(center: Vector3, dimensions: Vector3, mat: Material, angle: float = 0.0, solid: bool = false, group: String = "solid") -> void:
	var t := Transform3D(Basis(Vector3.UP, angle) * Basis.from_scale(dimensions), center)
	_instance(unit_box, mat, t, group)
	if solid:
		_solid(center, dimensions, angle)

func _surface(center: Vector3, size: Vector2, mat: StandardMaterial3D, angle: float, tile_m: float) -> void:
	# All dimensions share one unit mesh; world-space UV preserves texel density.
	var key := "%s:%s" % [mat.get_instance_id(),tile_m]
	if not surface_meshes.has("unit"):
		var mesh := QuadMesh.new()
		mesh.size = Vector2.ONE
		mesh.orientation = PlaneMesh.FACE_Y
		surface_meshes["unit"] = mesh
	if not surface_materials.has(key):
		var copy := mat.duplicate() as StandardMaterial3D
		copy.uv1_triplanar=true
		copy.uv1_world_triplanar=true
		copy.uv1_scale=Vector3.ONE/tile_m
		surface_materials[key] = copy
		if mat == materials.get("asphalt"):
			road_materials.append(copy)
	var basis := Basis(Vector3.UP,angle)*Basis.from_scale(Vector3(size.x,1.0,size.y))
	_instance(surface_meshes["unit"],surface_materials[key],Transform3D(basis,center),"ground")

func _get_scene(name: String) -> PackedScene:
	var path := ROOT + "models/" + name + ".glb"
	var id := name.trim_suffix("_hero")
	if id=="sedan" or id in GARAGE:
		path="res://garage/"+("executive-sedan" if id=="sedan" else id)+".glb"
	elif name=="parked_sedan":
		path=ROOT+"models/sedan.glb"
	elif name.begins_with("street7/") or name.begins_with("urban8/") or name.begins_with("canopy/"):
		path="res://"+name+".glb"
	elif name.trim_suffix("_hero") in ["saloon", "suv", "compact", "muscle"]:
		path="res://urban8/"+name+".glb"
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
	if name in ["district_tree_near", "boulevard_tree"]:
		var variant := posmod(floori(position.x/64.0) + floori(position.z/64.0)*2, 3)
		if variant != 0:
			name = "canopy/crown" + str(variant)
	if name=="district_tree_far" and posmod(roundi(position.x+position.z),3)==0:
		var fir_basis:=Basis(Vector3.UP,angle).scaled(Vector3.ONE*(height/14.0))
		_instance(preload("res://nature6/fir.obj"),preload("res://nature6/fir_material.tres"),Transform3D(fir_basis,position),name+"_fir",range_end,range_begin)
		return true
	var asset := _parts("parked_sedan" if name=="sedan" else name)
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
	item.set_meta("base_end",float(b["end"]))
	item.set_meta("base_begin",float(b["begin"]))
	item.set_meta("kind",str(b["group"]))
	_apply_batch_quality(item)
	if b["group"] in ["ground","grass_clump","district_tree_far","shrub","aircon","wires","manhole","litter_bin","parking_meter","road_marks"] or float(b["begin"])>0:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(district_chunk if district_chunk != null else self).add_child(item)
	if district_chunk == null and float(b["end"])>0:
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
	suburbs.stream(self,here,initial)
	if not initial:
		suburbs.recycle(self,here)
	var budget := 10000 if initial else 16
	var pending: Array[Dictionary] = []
	for key: String in batches:
		var b: Dictionary = batches[key]
		var reach := float(b["end"])*float([0.65,0.85,1.0,1.18][quality])
		if reach<=0:
			continue
		var cell: Vector2i = b["cell"]
		var center := Vector2(cell.x*64+32,cell.y*64+32)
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
	for r: Array in suburbs.near_roads(p):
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
	(district_chunk if district_chunk != null else self).add_child(item)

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

func _whole_building(name: String, center: Vector2, dimensions: Vector2, height: float, front: float = 0.0) -> bool:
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
	var angle := deg_to_rad(front)
	if rotated and absf(sin(angle))<0.5:
		angle=PI/2
	elif not rotated and absf(cos(angle))<0.5:
		angle=0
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
	if height>7 and size.x>8 and size.y>8:
		var occluder:=OccluderInstance3D.new()
		var volume:=BoxOccluder3D.new()
		volume.size=Vector3(size.x*0.56,height*0.62,size.y*0.56)
		occluder.occluder=volume
		occluder.position=Vector3(c.x,height*0.38,c.y)
		(district_chunk if district_chunk != null else self).add_child(occluder)
		if district_chunk == null:
			occluders.append(occluder)
	var imported_name := "panel_building" if kind=="panel" else "brick_building" if height>7 else "private_house" if kind=="house" or kind=="detached" else "garage_building" if kind=="garage" else ""
	if height>7 and kind=="stalinka" and index%3==0 and _get_scene("walkup_building")!=null:
		imported_name="walkup_building"
	if height>7 and b.has("shop") and _get_scene("corner_building")!=null:
		imported_name="corner_building"
	if height>=12 and not b.has("shop"):
		if kind=="panel" and index%2==1:
			imported_name="urban8/terrace"
		elif kind=="residential" and index%2==0:
			imported_name="urban8/loft"
		elif kind=="stalinka" and index%3==1:
			imported_name="urban8/office"
	if height>7:
		if b.has("shop"):
			_shopfront(b,c,size)
		else:
			var turn := deg_to_rad(float(b.get("front",0)))
			var axis := Vector3(cos(turn),0,-sin(turn))
			var normal := Vector3(sin(turn),0,cos(turn))
			var span := size.x if absf(normal.z)>0.5 else size.y
			var depth_m := size.y if absf(normal.z)>0.5 else size.x
			var sections := maxi(1,roundi(span/16.0))
			var steel := _material("yard_steel",Color("#365859"),0.56)
			var trim := _material("entry_trim",Color("#d7c6a8")) if kind=="stalinka" else _material("entry_stone",Color("#92948e"))
			var face := Vector3(c.x,0,c.y)+normal*(depth_m/2+0.06)
			for n in range(sections):
				var door := face+axis*((n+0.5)*span/sections-span/2)
				_detail_box(door+Vector3.UP*1.18,Vector3(1.9,2.36,0.38),trim,turn)
				_detail_box(door+Vector3.UP*1.15+normal*0.22,Vector3(1.55,2.27,0.12),steel,turn)
				_detail_box(door+Vector3.UP*1.19+normal*0.30+axis*0.21,Vector3(0.05,0.48,0.08),trim,turn)
				_detail_box(door+Vector3.UP*2.46+normal*0.42,Vector3(2.7,0.17,1.15),trim,turn)
				_detail_box(door+Vector3.UP*0.09+normal*0.44,Vector3(2.42,0.18,0.98),trim,turn)
				_detail_box(door+Vector3.UP*2.32+normal*0.55,Vector3(0.56,0.10,0.18),_material("porch_light",Color("#ffe8b8")),turn)
			if kind=="stalinka":
				_detail_box(face+Vector3.UP*3.14,Vector3(span,0.19,0.34),trim,turn)
			elif kind=="panel":
				for edge in [-1.0,1.0]:
					_detail_box(face+axis*edge*(span/2-0.3)+Vector3.UP*height*0.48,Vector3(0.14,height*0.95,0.15),steel,turn)
	if imported_name!="" and _whole_building(imported_name,c,size,height,float(b.get("front",0.0))):
		if district_chunk == null or not b.has("counted"):
			imported_buildings+=1
			b["counted"]=true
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

func _shopfront(b: Dictionary, center: Vector2, size: Vector2) -> void:
	var turn:=deg_to_rad(float(b.get("front",0)))
	var forward:=Vector3(sin(turn),0,cos(turn))
	var tangent:=Vector3(cos(turn),0,-sin(turn))
	var depth:=size.x if absf(sin(turn))>0.5 else size.y
	var pos:=Vector3(center.x,0,center.y)+forward*(depth/2+0.32)
	var brick:=_material("brick",Color("#bba399"))
	_box(pos+Vector3.UP*0.13,Vector3(6.7,0.26,1.4),brick,turn,false,"shop_step")
	for i in [-1,1]:
		_prop("shutter",pos+tangent*float(i)*1.6+Vector3.UP*0.26,2.4,turn,45.0)
	var title := str(b["shop"])
	var hue := Color("#247555") if title=="АПТЕКА" else Color("#803934") if title=="КОФЕ" else Color("#385575")
	var signmat:=_material("shop_sign_"+title,hue,0.55)
	var cream := _material("canopy_cream",Color("#e8dabe"))
	for strip in range(-6,7):
		var shade := signmat if strip%2==0 else cream
		var canopy := pos+Vector3.UP*2.62+forward*0.42+tangent*strip*0.48
		_detail_box(canopy,Vector3(0.48,0.08,1.08),shade,turn)
		_detail_box(canopy+forward*0.51-Vector3.UP*0.09,Vector3(0.48,0.18,0.06),shade,turn)
	_box(pos+Vector3.UP*2.99,Vector3(6.3,0.68,0.35),signmat,turn,false,"shop_sign")
	var label:=Label3D.new()
	label.text=str(b["shop"])
	label.font_size=42
	label.pixel_size=0.012
	label.modulate=Color("#f5ead0")
	label.outline_size=3
	label.rotation.y=turn
	label.position=pos+Vector3.UP*2.99+forward*0.20
	(district_chunk if district_chunk != null else self).add_child(label)

func _junction_trim(point: Vector2, axis: Vector2, junctions: Dictionary) -> float:
	var trim := 0.0
	for edge: Dictionary in junctions.get(point,[]):
		var other: Vector2 = edge["direction"]
		if absf(axis.dot(other))<0.7:
			trim=maxf(trim,float(edge["width"])*0.5+2.35)
	return trim

var suburbs := preload("res://outer_city.gd").new()
var district_chunk: Node3D

# Extend the tangent planes through the outside of each curved joint.
func _joint_overlap(a:Vector2,b:Vector2) -> float:
	if a.x!=b.x and a.y!=b.y and maxf(absf(a.x),absf(a.y))>200:
		return 0.85
	return 0.06

func _draw_roads(segments: Array, junctions: Dictionary, outer := false) -> void:
	var asphalt := _material("asphalt")
	var paving := _material("pavement")
	var paint := _material("paint")
	for r: Array in segments:
		var a := Vector2(float(r[0]),float(r[1]))
		var b := Vector2(float(r[2]),float(r[3]))
		var d := b-a
		var c := (a+b)*0.5
		var angle := atan2(d.x,d.y)
		var width := float(r[4])
		var drive := int(r[5])==1
		var right := Vector2(cos(angle),-sin(angle))
		if drive:
			_surface(Vector3(c.x,0.016,c.y),Vector2(width,d.length()+2*_joint_overlap(a,b)),asphalt,angle,4.0)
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
				if width>=8:
					var dashes := maxi(1,roundi(clear_len/7.0))
					for i in dashes:
						var dash := a+axis*(trim_a+clear_len*(i+0.5)/dashes)
						_box(Vector3(dash.x,0.023,dash.y),Vector3(0.12,0.009,minf(3.2,clear_len-0.4)),paint,angle,false,"markings")
				for side in [-1,1]:
					var edge_mark := walk_center+right*float(side)*(width/2-0.16)
					if width>=10:
						_box(Vector3(edge_mark.x,0.024,edge_mark.y),Vector3(0.09,0.007,clear_len),paint,angle,false,"markings")
				if width>=10 and trim_a>0:
					for strip in range(-4,5):
						var cross := a+axis*(trim_a-0.9)+right*float(strip)*0.95
						_box(Vector3(cross.x,0.025,cross.y),Vector3(0.55,0.008,2.4),paint,angle,false,"markings")
			if not outer and rng.randf()<0.26:
				var p := c+right*(width/2+2.55)
				if _is_clear(p,0.2):
					_prop("street_lamp_02",Vector3(p.x,0,p.y),5.5,angle)
		else:
			_surface(Vector3(c.x,0.035,c.y),Vector2(width,d.length()),paving,angle,2.0)

func _build_district() -> void:
	# Reserve starting vehicles before any random parking or traffic is created.
	_spawn_car("sedan",Vector3(-4.4,0.03,6.5),PI)
	_spawn_car("scooter",Vector3(-0.2,0.03,10.0),PI)
	var grass := _material("grass",Color("#9fae80"))
	var asphalt := _material("asphalt",Color("#d2d0ca"),0.88)
	var paving := _material("pavement",Color("#d3d0c8"))
	var paint := _material("paint",Color("#dedcd0"))
	suburbs.region.ground(self,grass)
	var inner_roads := roads.duplicate()
	suburbs.layout(roads)
	var junctions: Dictionary = suburbs.junctions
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
	_draw_roads(inner_roads,junctions)
	for i in range(footprints.size()):
		_building(footprints[i],i)
	for yard: Array in map.get("courtyards",[]):
		for item: Array in yard:
			_yard_item(str(item[0]),Vector3(float(item[1]),0,float(item[2])),float(item[3]),float(item[4]))
	for g: Dictionary in ([] if map.has("courtyards") else map["green"]):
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
	for r: Array in inner_roads:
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
	# Authored boulevard dressing, close to the camera rather than random empty lots.
	for p: Dictionary in map.get("props",[]):
		var pos := Vector3(float(p["x"]),0.12,float(p["z"]))
		var h := float(p["height"])
		var angle := float(p["angle"])
		var name := str(p["name"])
		if name=="tree":
			_breakable("tree",pos,Vector3(0.42,h,0.42),angle,self)
			for i in range(5):
				_prop("grass_clump",pos+Vector3(sin(i*1.3)*0.7,0,cos(i*1.3)*0.7),0.24,angle+i,32.0)
		elif name=="street_lamp_02":
			_breakable("lamp",pos,Vector3(0.20,h,0.20),angle,self)
		else:
			if name=="manhole":
				pos.y=0.024
			_prop(name,pos,h,angle,85.0)
	for lot: Dictionary in map.get("parking",[]):
		var center := Vector3(float(lot["x"]),0.045,float(lot["z"]))
		_surface(center,Vector2(float(lot["w"]),float(lot["d"])),asphalt,0,2.0)
		for i in range(6):
			var p := center+Vector3(0,0.015,-8+i*3.1)
			_box(p,Vector3(8,0.009,0.10),paint,0,false,"parking_lines")
			if i%2==0:
				_spawn_car(CAR_NAMES[i%CAR_NAMES.size()],p+Vector3(0,0.03,1.3),PI/2)
	_detail_boulevard()
	var cable_mat := _material("wire",Color("#343637"),0.55)
	for n in range(3):
		var points: Array[Vector3]=[]
		for i in range(13):
			var t:=float(i)/12
			points.append(Vector3(1.6+float(n-1)*0.48,7.0-1.0*sin(t*PI),lerpf(-25,28,t)))
		for i in range(points.size()-1):
			var a:Vector3=points[i]
			var b:Vector3=points[i+1]
			var cable:=CylinderMesh.new()
			cable.top_radius=0.013
			cable.bottom_radius=0.013
			cable.height=a.distance_to(b)
			cable.radial_segments=5
			var axis:Vector3=(b-a).normalized()
			var basis:=Basis.looking_at(axis,Vector3.UP)*Basis(Vector3.RIGHT,PI/2)
			_instance(cable,cable_mat,Transform3D(basis,(a+b)*0.5),"wires",65.0)
	_make_puddles()
	footprints.append_array(suburbs.lots)

func _detail_box(pos: Vector3, size: Vector3, mat: Material, turn: float = 0.0) -> void:
	var basis := Basis(Vector3.UP,turn)*Basis.from_scale(size)
	_instance(unit_box,mat,Transform3D(basis,pos),"district_detail",65.0)

func _yard_item(kind: String, pos: Vector3, h: float, turn: float) -> void:
	if kind=="tree":
		_prop("district_tree_near",pos,h,turn,55.0)
		_prop("district_tree_far",pos,h,turn,150.0,55.0)
		return
	if kind=="path":
		_surface(pos+Vector3.UP*0.03,Vector2(1.8,h),_material("pavement"),0,2.0)
		return
	if kind in ["grass_clump","shrub","street_lamp_02","bike_rack"]:
		_prop(kind,pos,h,turn,38.0 if kind in ["grass_clump","shrub"] else 75.0)
		return
	var timber := _material("yard_timber",Color("#a87348"))
	var steel := _material("yard_steel",Color("#365859"),0.56)
	var paint := _material("yard_ochre",Color("#da913d"))
	if kind=="seat":
		_surface(pos+Vector3.UP*0.025,Vector2(3.4,1.65),_material("pavement"),0,2.0)
		if not _prop("bench",pos+Vector3.UP*0.03,h,turn,65.0):
			_detail_box(pos+Vector3.UP*0.44,Vector3(1.9,0.09,0.48),timber)
			for side in [-0.73,0.73]:
				_detail_box(pos+Vector3(side,0.21,0),Vector3(0.09,0.42,0.4),steel)
		_prop("litter_bin",pos+Vector3(1.4,0.03,0),0.8,turn,50.0)
	elif kind=="garden" or kind=="sandbox":
		var flowers := kind=="garden"
		var depth := 1.1 if flowers else 2.4
		var fill := _material("bed_soil",Color("#563f32")) if flowers else _material("sand",Color("#ddbd84"))
		_detail_box(pos+Vector3.UP*0.09,Vector3(2.2,0.18,depth),fill)
		for side in [-1.0,1.0]:
			_detail_box(pos+Vector3(side*1.15,0.14,0),Vector3(0.13,0.28,depth+0.26),timber)
			_detail_box(pos+Vector3(0,0.14,side*(depth/2+0.06)),Vector3(2.2,0.28,0.13),steel if flowers else paint)
		if flowers:
			for i in range(5):
				var plant := pos+Vector3((i-2)*0.42,0.18,0.16 if i%2 else -0.16)
				_prop("grass_clump",plant,0.36,i,38.0)
				_detail_box(plant+Vector3.UP*0.25,Vector3(0.16,0.11,0.16),paint if i%2 else _material("petal",Color("#bf5262")),i)
	elif kind=="pergola":
		_surface(pos+Vector3.UP*0.025,Vector2(4.2,3.6),_material("pavement"),0,2.0)
		for x in [-1.7,1.7]:
			for z in [-1.35,1.35]:
				_detail_box(pos+Vector3(x,1.2,z),Vector3(0.14,2.4,0.14),steel)
			_detail_box(pos+Vector3(x,2.44,0),Vector3(0.16,0.16,3.3),timber)
		for i in range(-5,6):
			_detail_box(pos+Vector3(0,2.56,i*0.31),Vector3(4,0.12,0.18),timber)
		_prop("bench",pos+Vector3(0,0.03,-1),0.85,0,65.0)
	elif kind=="bars":
		_surface(pos+Vector3.UP*0.025,Vector2(4.2,3.6),_material("rubber",Color("#944f40")),0,2.0)
		for i in range(3):
			var height := 1.65 if i==0 else 2.25
			_detail_box(pos+Vector3((i-1)*1.55,height/2,0),Vector3(0.09,height,0.09),steel)
			if i<2:
				_detail_box(pos+Vector3((i-0.5)*1.55,height,0),Vector3(1.6,0.055,0.055),paint)

func _detail_boulevard() -> void:
	# Bounded, deterministic ground cover outside road and building footprints.
	var count:=0
	for z in range(-84,85,3):
		if abs(z+36)<7 or abs(z-38)<7:
			continue
		for side in [-1,1]:
			var x:float=-8.0+float(side)*9.1
			for i in range(3):
				var point:=Vector2(x+rng.randf_range(-0.45,0.45),float(z)+rng.randf_range(-0.8,0.8))
				if _is_clear(point,0.4):
					if _prop("shrub",Vector3(point.x,0.03,point.y),rng.randf_range(0.35,0.67),rng.randf_range(0,TAU),42.0):
						count+=1
					_prop("grass_clump",Vector3(point.x,0.02,point.y),0.21,rng.randf_range(0,TAU),30.0)
			if posmod(z,12)==0:
				_prop("litter_bin",Vector3(x,0.03,z),0.88,0.0,65.0)
			if posmod(z,15)==0:
				_prop("parking_meter",Vector3(-8.0+float(side)*7.0,0.12,z),1.25,0.0,60.0)
	for b:Dictionary in footprints:
		var poly:Array=b["p"]
		var lo:=Vector2(float(poly[0][0]),float(poly[0][1]))
		var hi:=Vector2(float(poly[2][0]),float(poly[2][1]))
		var mid:Vector2=(lo+hi)*0.5
		if absf(mid.x+8)>40 or absf(mid.y)>90 or float(b["h"])<8:
			continue
		var angle:=deg_to_rad(float(b.get("front",0)))
		var front:=Vector3(sin(angle),0,cos(angle))
		var tangent:=Vector3(cos(angle),0,-sin(angle))
		var depth:=hi.x-lo.x if absf(sin(angle))>0.5 else hi.y-lo.y
		var width:=hi.y-lo.y if absf(sin(angle))>0.5 else hi.x-lo.x
		for n in range(3):
			var pos:=Vector3(mid.x,3.8+float(n%2)*3.0,mid.y)+front*(depth*0.5+0.12)+tangent*((float(n)-1.0)*width*0.24)
			_prop("aircon",pos,0.53,angle,52.0)
	print("GTARUS_DETAIL_READY shrubs=",count)

func _make_puddles() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color(0.18,0.22,0.24,0.54)
	mat.metallic=0.62
	mat.roughness=0.11
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture=load(ROOT+"materials/puddle.png") as Texture2D
	for i in range(16):
		var z:float=-78.0+float(i)*10.0
		if absf(z+36)<6 or absf(z-38)<6:
			continue
		var m:=MeshInstance3D.new()
		var plane:=QuadMesh.new()
		plane.orientation=PlaneMesh.FACE_Y
		plane.size=Vector2(0.75+rng.randf()*1.25,1.4+rng.randf()*2.9)
		m.mesh=plane
		m.material_override=mat
		m.position=Vector3(-8.0+float(-1 if i%2==0 else 1)*4.7,0.036,z)
		m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible=false
		add_child(m)
		puddles.append(m)

func _apply_batch_quality(item: MultiMeshInstance3D) -> void:
	var end:float=item.get_meta("base_end",0.0)
	var begin:float=item.get_meta("base_begin",0.0)
	var factor:float=[0.65,0.85,1.0,1.18][quality]
	item.visibility_range_end=end*factor
	item.visibility_range_begin=begin*factor
	item.visible=not (item.get_meta("kind","")=="grass_clump" and quality==0)

var street_probe:ReflectionProbe
var probe_age:=0.0

func _refresh_probe(force:=false) -> void:
	if quality!=3 or player==null:
		if street_probe:
			street_probe.queue_free()
			street_probe=null
		return
	var focus:Vector3=(vehicle.position if active else player.position)
	focus.y=2.8
	if not street_probe:
		street_probe=ReflectionProbe.new()
		street_probe.size=Vector3(85,35,85)
		street_probe.max_distance=72
		street_probe.box_projection=true
		street_probe.enable_shadows=false
		street_probe.update_mode=ReflectionProbe.UPDATE_ONCE
		street_probe.intensity=0.82 if wet else 0.66
		street_probe.position=focus
		add_child(street_probe)
	elif force or (probe_age>1.8 and focus.distance_to(street_probe.position)>18):
		street_probe.position=focus
		street_probe.intensity=0.82 if wet else 0.66
		street_probe.update_mode=ReflectionProbe.UPDATE_ONCE
		probe_age=0

func apply_quality(level: int, save: bool = true) -> void:
	quality=clampi(level,0,3)
	var viewport:=get_viewport()
	viewport.scaling_3d_scale=quality_scales[quality]
	viewport.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][quality]
	var ultra:=quality==3
	sky.tonemap_mode=Environment.TONE_MAPPER_ACES if ultra else Environment.TONE_MAPPER_FILMIC
	sky.tonemap_exposure=0.94 if ultra else 1.0
	sky.background_energy_multiplier=0.63 if ultra and hdr_sky else 1.0
	sky.ambient_light_sky_contribution=0.62 if ultra else 1.0
	# Screen-space indirect light and reflections require Forward+.
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		sky.ssil_enabled=ultra
		sky.ssil_radius=2.8
		sky.ssil_intensity=0.8
		sky.ssr_enabled=ultra
		sky.ssr_max_steps=40
		sky.ssao_enabled=ultra
		sky.ssao_radius=1.15
	sky.glow_enabled=quality>=2
	sky.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	sky.glow_intensity=0.38 if ultra else 0.22
	sky.glow_strength=0.84
	sky.glow_hdr_threshold=1.08 if night else 1.36
	sky.glow_hdr_scale=1.35
	sky.glow_bloom=0.022 if night else 0.009
	sky.fog_sun_scatter=[0.0,0.0,0.18,0.32][quality]
	sky.fog_aerial_perspective=0.45 if ultra else 0.0
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_SKY if ultra and not night else Environment.AMBIENT_SOURCE_COLOR
	_refresh_probe(true)
	viewport.use_occlusion_culling=RenderingServer.get_current_rendering_method()!="gl_compatibility" and quality>=1
	sun.shadow_enabled=quality>0
	sun.directional_shadow_max_distance=[30.0,55.0,85.0,115.0][quality]
	camera.far=[125.0,165.0,210.0,260.0][quality]
	sun.shadow_blur=[1.0,1.15,1.3,1.5][quality]
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality>=2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1=0.095 if quality>=2 else 0.28
	sun.directional_shadow_split_2=0.30
	sun.directional_shadow_split_3=0.60
	RenderingServer.directional_shadow_atlas_set_size([1024,2048,2048,2048][quality],true)
	RenderingServer.directional_soft_shadow_filter_set_quality([0,2,3,4][quality])
	sky.fog_enabled=quality>0
	sky.fog_light_color=Color("#becdd9")
	sky.fog_density=0.00165
	sky.fog_sky_affect=0.08
	sky.sky=hdr_sky if hdr_sky!=null else day_sky
	Engine.max_fps=60
	for node in get_children():
		if node is MultiMeshInstance3D and node.has_meta("base_end"):
			_apply_batch_quality(node)
	for puddle in puddles:
		puddle.visible=wet and quality>0
	if save:
		save_settings()
	print("GTARUS_QUALITY ",quality_names[quality])

func save_settings() -> void:
	var cfg:=ConfigFile.new()
	cfg.set_value("graphics","preset",quality)
	cfg.set_value("camera","sensitivity",camera_sensitivity)
	cfg.save("user://quality.cfg")

func cycle_quality() -> void:
	apply_quality((quality+1)%4)

func look_drag(relative: Vector2) -> void:
	# Screen Y grows downward; negative drag must raise the view.
	var dy:=relative.y*camera_sensitivity
	if active:
		camera_orbit=wrapf(camera_orbit-relative.x*0.006*camera_sensitivity,-PI,PI)
		camera_pitch=clampf(camera_pitch-dy*0.004,-0.65 if first_person else -0.35,0.65 if first_person else 0.30)
		camera_manual_timer=1.5
	else:
		yaw-=relative.x*0.006*camera_sensitivity
		pitch=clampf(pitch-dy*0.004,-0.8,0.65)

func toggle_view() -> void:
	if driver and driver.busy():
		return
	first_person=not first_person
	chase_initialized=false
	actor.visible=not first_person
	camera_orbit=0.0
	camera_pitch=0.0
	camera_manual_timer=0.0
	print("GTARUS_VIEW first=",first_person)

func _finish_vehicle(model:Node3D) -> void:
	# Keep imported maps and shared meshes intact. Overrides live with this car.
	var finishes:={}
	for node in model.find_children("*","MeshInstance3D",true,false):
		var part:=node as MeshInstance3D
		for i in part.mesh.get_surface_count():
			var source:=part.get_active_material(i) as StandardMaterial3D
			if source==null:
				continue
			if finishes.has(source):
				part.set_surface_override_material(i,finishes[source])
				continue
			var label:=source.resource_name.get_slice("_",0).to_lower()
			if label not in ["paint","glass","lens","chrome","steel","rubber","tread","led"]:
				continue
			var mat:=source.duplicate() as StandardMaterial3D
			match label:
				"paint":
					mat.metallic=0.36
					mat.roughness=0.39
					mat.clearcoat_enabled=true
					mat.clearcoat=0.42
					mat.clearcoat_roughness=0.24
				"glass","lens":
					mat.metallic=0.0
					mat.roughness=0.055
					mat.metallic_specular=0.68
				"chrome","steel":
					mat.metallic=1.0
					mat.roughness=0.14 if label=="chrome" else 0.34
				"rubber","tread":
					mat.metallic=0.0
					mat.roughness=0.82
				"led":
					mat.emission_enabled=true
					mat.emission=mat.albedo_color
					mat.emission_energy_multiplier=1.35
			finishes[source]=mat
			part.set_surface_override_material(i,mat)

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
		var id:=name.trim_suffix("_hero")
		var is_car := CAR_NAMES.has(id) or GARAGE.has(id)
		var scale_factor := 1.0 if is_car else height/maxf(0.01,bounds.size.y)
		if is_car:
			_finish_vehicle(model)
			root.set_meta("body_size",bounds.size if id in GARAGE or id=="sedan" else CAR_SIZE[id])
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
	if not _traffic_clear(location,heading,car,0.35):
		car.free()
		return
	_park(car,name)

func _park(car: Node3D, name: String) -> void:
	car.set_meta("model_name",name)
	add_child(car)
	parked.append(car)
	var collider:=StaticBody3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(0.52,1.05,1.15) if name=="scooter" else car.get_meta("body_size",Vector3(1.72,1.34,4.35))
	var collision:=CollisionShape3D.new()
	collision.shape=shape
	collision.position.y=shape.size.y/2
	collider.add_child(collision)
	car.add_child(collider)
	parked_colliders[car]=collider

func deliver_car(id: String) -> Node3D:
	if active or (driver and driver.busy()) or id not in GARAGE:
		return null
	var car:=_visual(id,1.5)
	# Instances own their meshes. Do not keep every previously delivered scene.
	model_cache.erase(id)
	model_cache.erase(id+"_parts")
	if not car:
		return null
	var space:=get_world_3d().direct_space_state
	var size:Vector3=car.get_meta("body_size")
	var clearance:=BoxShape3D.new()
	clearance.size=size+Vector3(0.55,0.0,0.6)
	for i in 16:
		var heading:=yaw+float(i%8)*PI/4
		var side:=Vector3(cos(heading),0,-sin(heading))
		var at:=player.position-side*(size.x*0.5+(1.15 if i<8 else 2.45))
		var floor_ray:=PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*1.4)
		var floor_hit:=space.intersect_ray(floor_ray)
		if floor_hit.is_empty() or absf(floor_hit.position.y)>0.2:
			continue
		at.y=floor_hit.position.y+0.03
		var query:=_vehicle_query(car,at,heading,Vector3.ZERO)
		query.shape=clearance
		if not space.intersect_shape(query,1).is_empty() or not _traffic_clear(at,heading,car,0.4):
			continue
		car.position=at
		car.rotation.y=heading
		if is_instance_valid(personal_car):
			parked.erase(personal_car)
			parked_colliders.erase(personal_car)
			personal_car.queue_free()
		personal_car=car
		_park(car,id)
		return car
	car.free()
	return null

func paint_car(car:Node3D, color:Color) -> void:
	car.set_meta("paint",color)
	# _finish_vehicle has already isolated each car's paint materials.
	for part:MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var paint:=part.get_surface_override_material(i) as StandardMaterial3D
			if paint and paint.resource_name.to_lower().begins_with("paint"):
				paint.albedo_color=color

func _link(a: Vector2, b: Vector2, width: float) -> void:
	if not traffic_graph.has(a):
		traffic_graph[a]=[]
	traffic_graph[a].append({"from":a,"to":b,"width":width})
	suburbs.index_lane(traffic_graph[a].back())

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
					var trim := minf(0.4,maxf(0.15,8.4/a.distance_to(b)))
					var path := {"from":a.lerp(b,trim)+offset,"to":a.lerp(b,1-trim)+offset}
					if (a+b).length()<250:
						sidewalk_paths.append(path)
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
		var data := {"node":car,"edge":edge,"t":0.25+float(i%3)*0.20,"speed":rng.randf_range(4.0,7.0),"actual_speed":0.0}
		_place_traffic(data)
		if not _traffic_clear(car.position,car.rotation.y,car,0.6):
			car.queue_free()
			continue
		moving_cars.append(data)
		var collider:=StaticBody3D.new()
		var shape:=BoxShape3D.new()
		shape.size=car.get_meta("body_size",Vector3(1.7,1.2,4.3))
		var col:=CollisionShape3D.new()
		col.shape=shape
		col.position.y=shape.size.y*0.5
		collider.add_child(col)
		car.add_child(collider)
		traffic_colliders[car]=collider
	for i in range(14):
		if sidewalk_paths.is_empty():
			break
		var path: Dictionary = sidewalk_paths[(i*3 if i<6 else i*29+23)%sidewalk_paths.size()]
		var a: Vector2 = path["from"]
		var b: Vector2 = path["to"]
		var model: String = ["canopy/harper", "canopy/jordan", "human", "woman", "canopy/jordan", "canopy/harper", "human", "woman"][i%8]
		var person := _visual(model,(1.65 if model in ["woman", "canopy/harper"] else 1.78)+0.028*(i%5-2))
		if person==null:
			continue
		add_child(person)
		person.position=Vector3(a.x,0.12,a.y)
		var pace:=rng.randf_range(0.9,1.4)
		var walk:="Walk_Carry" if i%4==1 else ("Walk_Brisk" if pace>1.2 else "Walk_Relaxed")
		var tops:=["#b3c8dc","#deac86","#929e81","#e3ded2","#9c7488"]
		for mesh in person.find_children("*","MeshInstance3D",true,false):
			if mesh.name in ["Phone", "Briefcase"]:
				mesh.visible=walk=="Walk_Carry"
			if not str(mesh.name).contains("casualsuit"):
				continue
			for surface in mesh.mesh.get_surface_count():
				var source:=mesh.get_active_material(surface) as StandardMaterial3D
				if source:
					var fabric:=source.duplicate() as StandardMaterial3D
					fabric.albedo_color*=Color(tops[i%5]) if surface==0 else Color(tops[(i+2)%5])
					mesh.set_surface_override_material(surface,fabric)
		var anims := person.find_children("*","AnimationPlayer",true,false)
		if not anims.is_empty():
			var animation := anims[0] as AnimationPlayer
			if animation.has_animation(walk):
				var clip:=animation.get_animation(walk)
				clip.loop_mode=Animation.LOOP_LINEAR
				animation.play(walk,-1,pace/(1.32 if walk=="Walk_Brisk" else 1.08))
				animation.seek(clip.length*fmod(i*0.381966,1.0),true)
		pedestrians.append({"node":person,"a":a,"b":b,"t":float(i%5)/5,"sign":1.0,"speed":pace})
	print("GTARUS_LIFE_READY traffic=",moving_cars.size()," pedestrians=",pedestrians.size())

func _place_traffic(data: Dictionary) -> void:
	var edge: Dictionary = data["edge"]
	var a: Vector2 = edge["from"]
	var b: Vector2 = edge["to"]
	var direction := (b-a).normalized()
	var p := a.lerp(b,float(data["t"]))+Vector2(direction.y,-direction.x)*suburbs.lane_offset(edge)
	var car: Node3D = data["node"]
	car.position=Vector3(p.x,0.03,p.y)
	car.rotation.y=atan2(direction.x,direction.y)

func _vehicle_half_extents(car: Node3D) -> Vector2:
	var size:Vector3=car.get_meta("body_size",Vector3(1.82,1.34,4.5))
	return Vector2(0.30,0.65) if bool(car.get_meta("scooter",false)) else Vector2(size.x,size.z)*0.5

func _obb_overlap(a:Vector2, angle_a:float, size_a:Vector2, b:Vector2, angle_b:float, size_b:Vector2, gap:float) -> bool:
	var fa:=Vector2(sin(angle_a),cos(angle_a))
	var ra:=Vector2(fa.y,-fa.x)
	var fb:=Vector2(sin(angle_b),cos(angle_b))
	var rb:=Vector2(fb.y,-fb.x)
	var offset:=b-a
	for axis:Vector2 in [fa,ra,fb,rb]:
		var radius_a:=absf(axis.dot(ra))*size_a.x+absf(axis.dot(fa))*size_a.y
		var radius_b:=absf(axis.dot(rb))*size_b.x+absf(axis.dot(fb))*size_b.y
		if absf(offset.dot(axis))>=radius_a+radius_b+gap:
			return false
	return true

func _traffic_clear(pos: Vector3, heading: float, self_car: Node3D, gap: float) -> bool:
	var origin:=Vector2(pos.x,pos.z)
	var half_size:=_vehicle_half_extents(self_car)
	for other in parked:
		if other==self_car:
			continue
		var p:=Vector2(other.position.x,other.position.z)
		if origin.distance_squared_to(p)<64.0 and _obb_overlap(origin,heading,half_size,p,other.rotation.y,_vehicle_half_extents(other),gap):
			return false
	for data:Dictionary in moving_cars:
		var other:Node3D=data["node"]
		if other==self_car:
			continue
		var p:=Vector2(other.position.x,other.position.z)
		if origin.distance_squared_to(p)<64.0 and _obb_overlap(origin,heading,half_size,p,other.rotation.y,_vehicle_half_extents(other),gap):
			return false
	return true

func _traffic_pose_clear(car: Node3D, destination: Vector3, heading: float) -> bool:
	# Bound every point of the body between samples, including rotating corners.
	var distance := car.position.distance_to(destination)
	var angle := angle_difference(car.rotation.y, heading)
	var sweep := distance + absf(angle) * _vehicle_half_extents(car).length()
	var count := maxi(1, ceili(sweep / 0.3))
	var margin := sweep / (2.0 * count) + 0.04
	for i in count:
		var t := (float(i) + 0.5) / float(count)
		if not _traffic_clear(car.position.lerp(destination,t), car.rotation.y + angle*t,car,margin):
			return false
	return true

func _traffic_yields(car: Node3D, forward: Vector2, horizon: float) -> bool:
	# Reserve the crossing before two perpendicular noses can block each other.
	for data: Dictionary in moving_cars:
		var other: Node3D = data["node"]
		if other == car or car.position.distance_squared_to(other.position) > 400.0:
			continue
		var across := Vector2(sin(other.rotation.y),cos(other.rotation.y))
		var cross := forward.cross(across)
		if absf(cross) < 0.65:
			continue
		var offset := Vector2(other.position.x-car.position.x,other.position.z-car.position.z)
		var ours := offset.cross(across) / cross
		var theirs := offset.cross(forward) / cross
		if ours <= 0.0 or ours > horizon or theirs < -4.0:
			continue
		# Closest goes first. Keep priority stable across sequential updates.
		if theirs < ours - 0.8 or (absf(theirs-ours) <= 0.8 and other.get_instance_id() < car.get_instance_id()):
			return true
	return false

func _advance_traffic(data: Dictionary, delta: float, observer: Vector3) -> void:
	# Bound work and avoid a large jump after a paused or stalled frame.
	delta=clampf(delta,0.0,0.1)
	var car: Node3D = data["node"]
	var edge: Dictionary = data["edge"]
	var a: Vector2 = edge["from"]
	var b: Vector2 = edge["to"]
	var direction := (b-a).normalized()
	var speed := float(data["speed"])
	var forward := Vector2(sin(car.rotation.y),cos(car.rotation.y))
	var braking := speed * speed / 10.0 # v² / (2a), with a = 5 m/s²
	var lookahead := car.position + Vector3(forward.x,0,forward.y)*(1.0+braking)
	if _traffic_yields(car,forward,5.0+braking) or not _traffic_clear(lookahead,car.rotation.y,car,0.45):
		speed=0.0
	var offset := Vector2(observer.x-car.position.x,observer.z-car.position.z)
	var ahead := offset.dot(forward)
	if ahead>0 and ahead<3.5+braking and absf(offset.cross(forward))<1.6:
		speed=0.0
		if ahead <= 2.8 + float(data["actual_speed"])*delta:
			if driver and not active:
				driver.traffic_hit(car,float(data["actual_speed"]))
			data["actual_speed"]=0.0
			return
	data["actual_speed"] = move_toward(float(data["actual_speed"]),speed,delta*5.0)
	var travel := float(data["actual_speed"])*delta
	if travel <= 0.0:
		return
	if data.has("transition"):
		var turn: Dictionary = data["transition"]
		var progress := minf(1.0, float(turn["progress"]) + travel / maxf(float(turn["length"]),0.01))
		var destination: Vector3 = (turn["start"] as Vector3).lerp(turn["end"],progress)
		var heading := lerp_angle(float(turn["heading_start"]),float(turn["heading_end"]),progress)
		if not _traffic_pose_clear(car,destination,heading):
			data["actual_speed"]=0.0
			return
		car.position=destination
		car.rotation.y=heading
		turn["progress"]=progress
		if progress>=1.0:
			data["edge"]=turn["edge"]
			data["t"]=0.0
			data.erase("transition")
		return
	var next_t := minf(1.0,float(data["t"])+travel/maxf(a.distance_to(b),0.1))
	var p := a.lerp(b,next_t)+Vector2(direction.y,-direction.x)*suburbs.lane_offset(edge)
	var destination := Vector3(p.x,0.03,p.y)
	var heading := atan2(direction.x,direction.y)
	if not _traffic_pose_clear(car,destination,heading):
		data["actual_speed"]=0.0
		return
	car.position=destination
	car.rotation.y=heading
	data["t"]=next_t
	if next_t>=1.0:
		var options: Array = traffic_graph.get(b,[])
		var choices: Array = []
		for candidate: Dictionary in options:
			if candidate["to"]!=a:
				choices.append(candidate)
		var next_edge: Dictionary = {"from":b,"to":a,"width":edge["width"]} if choices.is_empty() else choices[rng.randi_range(0,choices.size()-1)]
		var next_direction := (Vector2(next_edge["to"])-b).normalized()
		var next_pos := b+Vector2(next_direction.y,-next_direction.x)*suburbs.lane_offset(next_edge)
		var end := Vector3(next_pos.x,0.03,next_pos.y)
		data["transition"]={"start":car.position,"end":end,"heading_start":car.rotation.y,"heading_end":atan2(next_direction.x,next_direction.y),"length":maxf(car.position.distance_to(end),0.01),"progress":0.0,"edge":next_edge}

func _tick_city_life(delta: float) -> void:
	suburbs.load_next(self)
	# Bounded ambient simulation: distant actors are hidden and their animations paused.
	var observer := vehicle.position if active else player.position
	var parked_reach: float = [32.0,48.0,65.0,90.0][quality]
	var traffic_reach: float = [45.0,60.0,85.0,110.0][quality]
	for candidate in parked:
		candidate.visible=candidate==vehicle or candidate.position.distance_squared_to(observer)<parked_reach*parked_reach
	for data: Dictionary in moving_cars:
		var car: Node3D = data["node"]
		car.visible=car.position.distance_squared_to(observer)<traffic_reach*traffic_reach
		_advance_traffic(data,delta,observer)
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
	_update_camera(0.016)

func interact() -> void:
	if (stunts and stunts.is_riding) or (driver and (driver.busy() or driver.jumping)):
		return
	if active:
		var exit_pos:Vector3
		if driver and not rider_attached:
			if not driver.prepare(vehicle,false):
				return
			exit_pos=driver.stand_point
		else:
			var side := vehicle.global_transform.basis.x
			exit_pos=vehicle.position+side*1.65+Vector3.UP
			var ray:=PhysicsRayQueryParameters3D.create(vehicle.position+Vector3.UP,exit_pos)
			var excluded: Array[RID]=[player.get_rid()]
			if parked_colliders.has(vehicle):
				excluded.append((parked_colliders[vehicle] as StaticBody3D).get_rid())
			ray.exclude=excluded
			if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				exit_pos=vehicle.position-side*1.65+Vector3.UP
		if rider_attached:
			actor.reparent(player,false)
			actor.position=Vector3(0,-0.88,0)
			actor.rotation.y=0
			rider_attached=false
		player.position=exit_pos
		player.visible=true
		actor.visible=not first_person
		if steering_wheel:
			steering_wheel.basis=steering_rest
			steering_wheel=null
		if vehicle_body_visual and dynamics:
			vehicle_body_visual.position=dynamics.body_rest
			vehicle_body_visual.rotation=vehicle_body_rest
		if hero_visual!=null:
			hero_visual.queue_free()
			hero_visual=null
			var key:=str(vehicle.get_meta("model_name","sedan"))+"_hero"
			model_cache.erase(key)
			model_cache.erase(key+"_parts")
			for child in vehicle.get_children():
				if child is Node3D and not child.is_queued_for_deletion():
					child.visible=true
		if effects:
			effects.detach()
		active_wheels.clear()
		wheel_base.clear()
		wheel_spin.clear()
		wheel_radii.clear()
		car_velocity=Vector3.ZERO
		chase_initialized=false
		active=false
		vehicle_body_visual=null
		player.collision_layer=1
		player.collision_mask=1
		vehicle_speed=0.0
		if driver and not vehicle.get_meta("scooter",false):
			driver.transition(vehicle,false)
		vehicle=null
		ride.report(true)
		print("GTARUS_DISMOUNT")
		return
	if suburbs.region.visit_shop(self):
		return
	var nearest:Node3D=null
	var distance:=4.5
	for candidate in parked:
		var d:=player.position.distance_to(candidate.position)
		if d<distance:
			distance=d
			nearest=candidate
	if nearest!=null:
		if driver and not nearest.get_meta("scooter",false) and not driver.prepare(nearest,true):
			return
		vehicle=nearest
		vehicle_heading=nearest.rotation.y
		yaw=wrapf(vehicle_heading+PI,-PI,PI)
		camera_orbit=0.0
		camera_pitch=0.0
		chase_initialized=false
		car_velocity=Vector3.ZERO
		steering=0.0
		active=true
		player.visible=false
		player.collision_layer=0
		player.collision_mask=0
		player.velocity=Vector3.ZERO
		var name:=str(vehicle.get_meta("model_name","sedan"))
		if bool(vehicle.get_meta("scooter",false)):
			actor.reparent(vehicle,false)
			actor.position=Vector3(0,0.16,-0.18)
			actor.rotation.y=0
			actor.visible=not first_person
			rider_attached=true
		elif name!="sedan" and name not in GARAGE:
			hero_visual=_visual(name+"_hero",1.5)
			if hero_visual!=null:
				for child in vehicle.get_children():
					if child is Node3D:
						child.visible=false
				vehicle.add_child(hero_visual)
		var search_root:=hero_visual if hero_visual!=null else vehicle
		vehicle_body_visual=null
		if not rider_attached and search_root.get_child_count()>0:
			steering_wheel=search_root.find_child("Steering*",true,false) as Node3D
			if steering_wheel:
				steering_rest=steering_wheel.basis
			vehicle_body_visual=search_root.get_child(0) as Node3D
			vehicle_body_rest=vehicle_body_visual.rotation
		visual_roll=0.0
		visual_pitch=0.0
		_prepare_wheels(search_root)
		if effects:
			effects.attach(vehicle,active_wheels)
		wheel_angle=0.0
		ride.reset()
		if driver and not rider_attached:
			driver.transition(vehicle,true)
		print("GTARUS_MOUNT model=",name," wheels=",active_wheels.size())

const VehicleDynamics = preload("res://vehicle_dynamics.gd")
var dynamics: VehicleDynamics
var contact_surfaces: Dictionary = {}

func _prepare_wheels(root: Node3D) -> void:
	# Unscaled vehicle-space axle pivots: keep authored mesh transforms and centers.
	if root.has_meta("pivots"):
		for pivot:Node3D in root.get_meta("pivots"):
			active_wheels.append(pivot)
			wheel_spin.append(pivot.get_child(0))
			wheel_radii.append(pivot.get_meta("radius"))
			wheel_base.append(pivot.get_meta("rest"))
		_reset_dynamics()
		return
	var candidates:=root.find_children("Wheel_*","Node3D",true,false)
	for wheel_node in candidates:
		var wheel:=wheel_node as Node3D
		var ancestor:=wheel.get_parent()
		var nested:=false
		while ancestor!=null and ancestor!=root:
			if str(ancestor.name).begins_with("Wheel_"):
				nested=true
				break
			ancestor=ancestor.get_parent()
		if nested:
			continue
		var pieces:Array=[]
		_collect(wheel,Transform3D.IDENTITY,pieces)
		if pieces.is_empty():
			continue
		# Compute wheel bounds in vehicle coordinates from actual mesh transforms.
		var bounds:=AABB()
		var found:=false
		for mesh_node in wheel.find_children("*","MeshInstance3D",true,false):
			var mi:=mesh_node as MeshInstance3D
			var b: AABB=(vehicle.global_transform.affine_inverse()*mi.global_transform)*mi.get_aabb()
			bounds=b if not found else bounds.merge(b)
			found=true
		if wheel is MeshInstance3D:
			var mi:=wheel as MeshInstance3D
			var b: AABB=(vehicle.global_transform.affine_inverse()*mi.global_transform)*mi.get_aabb()
			bounds=b if not found else bounds.merge(b)
			found=true
		if not found:
			continue
		var pivot:=Node3D.new()
		pivot.name="Steer_"+str(wheel.name)
		# Parent to hero root (unscaled) so removing hero also frees pivots.
		root.add_child(pivot)
		pivot.global_position=vehicle.to_global(bounds.get_center())
		var spin:=Node3D.new()
		pivot.add_child(spin)
		wheel.reparent(spin,true)
		active_wheels.append(pivot)
		wheel_spin.append(spin)
		wheel_radii.append(clampf(maxf(bounds.size.y,bounds.size.z)*0.5,0.17,0.55))
		wheel_base.append(bounds.get_center())
		pivot.set_meta("radius",wheel_radii.back())
		pivot.set_meta("rest",bounds.get_center())
	if root==vehicle and not active_wheels.is_empty():
		root.set_meta("pivots",active_wheels.duplicate())
	_reset_dynamics()

func _reset_dynamics() -> void:
	dynamics=VehicleDynamics.new(str(vehicle.get_meta("model_name","sedan")),wheel_base,wheel_radii,int(vehicle.get_meta("tune",0)))
	if vehicle_body_visual:
		dynamics.body_rest=vehicle_body_visual.position
	if contact_surfaces.is_empty() and not roads.is_empty():
		_index_wheel_surfaces()

func _wheel_junctions() -> Dictionary:
	var junctions:Dictionary={}
	for r: Array in roads:
		if int(r[5])!=1:
			continue
		var a:=Vector2(r[0],r[1])
		var b:=Vector2(r[2],r[3])
		for point in [a,b]:
			if not junctions.has(point):
				junctions[point]=[]
			junctions[point].append({"direction":(b-a).normalized(),"width":float(r[4])})
	return junctions

func _index_wheel_surfaces() -> void:
	# The pavement is batched geometry, so a ray hits only flat ground.
	# Match the district's junction trimming and cache by 48 m cell.
	var junctions: Dictionary = suburbs.junctions
	if junctions.is_empty():
		junctions=_wheel_junctions()
	for r: Array in roads:
		var a:=Vector2(r[0],r[1])
		var b:=Vector2(r[2],r[3])
		var axis:=(b-a).normalized()
		var half:=float(r[4])*0.5
		var length:=a.distance_to(b)
		var segment:=[a,axis,length,half,int(r[5])==1,_junction_trim(a,axis,junctions),length-_junction_trim(b,axis,junctions),_joint_overlap(a,b)]
		var pad:=Vector2.ONE*(half+2.5)
		var low:=((a.min(b)-pad)/48.0).floor()
		var high:=((a.max(b)+pad)/48.0).floor()
		for x in range(int(low.x),int(high.x)+1):
			for y in range(int(low.y),int(high.y)+1):
				var cell:=Vector2(x,y)
				if not contact_surfaces.has(cell):
					contact_surfaces[cell]=[]
				contact_surfaces[cell].append(segment)

func _wheel_surface(point: Vector2) -> Vector2:
	# Height relative to asphalt, and friction multiplier.
	var surface:=Vector2(-0.031+0.013*sin(point.x*3.1)*sin(point.y*2.3),0.58)
	for segment: Array in contact_surfaces.get((point/48.0).floor(),[]):
		var offset:Vector2=point-segment[0]
		var along:=offset.dot(segment[1])
		if along < -segment[7] or along>segment[2]+segment[7]:
			continue
		var edge:float=absf(offset.cross(segment[1]))-segment[3]
		if not segment[4]:
			if edge<=0.0 and surface.x<0.019:
				surface=Vector2(0.019,0.88)
		elif edge<=0.0:
			return Vector2(0.003*sin(point.x*2.3+point.y*1.8),1.0)
		elif edge<2.3 and along>=segment[5] and along<=segment[6]:
			surface=Vector2(0.124 if edge<0.18 else 0.104,0.84)
	return surface

func _vehicle_query(car: Node3D, at: Vector3, heading: float, movement: Vector3) -> PhysicsShapeQueryParameters3D:
	var q:=PhysicsShapeQueryParameters3D.new()
	var scooter:=bool(car.get_meta("scooter",false))
	body_shape.size=Vector3(0.48,0.85,1.08) if scooter else car.get_meta("body_size",Vector3(1.70,1.12,4.35))
	q.shape=body_shape
	q.transform=Transform3D(Basis(Vector3.UP,heading),at+Vector3.UP*(0.62 if scooter else body_shape.size.y*0.5+0.12))
	q.motion=movement
	q.margin=0.025
	var excluded: Array[RID]=[player.get_rid()]
	if parked_colliders.has(car):
		excluded.append((parked_colliders[car] as StaticBody3D).get_rid())
	if traffic_colliders.has(car):
		excluded.append((traffic_colliders[car] as StaticBody3D).get_rid())
	q.exclude=excluded
	return q

func _drive(delta: float, direction: Vector2) -> void:
	if dynamics==null or (dynamics.last_position.is_finite() and dynamics.last_position!=vehicle.position):
		_reset_dynamics()
	if not contact_surfaces.is_empty():
		for tire in dynamics.tires:
			var point:=vehicle.to_global(tire.center)
			var surface:=_wheel_surface(Vector2(point.x,point.z))
			tire.ground=surface.x
			tire.grip=surface.y
	dynamics.velocity=car_velocity
	dynamics.heading=vehicle_heading
	dynamics.steering=steering
	dynamics.step(delta,direction,wet,handbrake)
	steering=dynamics.steering
	if steering_wheel:
		steering_wheel.basis=steering_rest*Basis(Vector3.FORWARD,steering*3.6)
	car_velocity=dynamics.velocity
	var space:=get_world_3d().direct_space_state
	if space.intersect_shape(_vehicle_query(vehicle,vehicle.position,dynamics.heading,Vector3.ZERO),1).is_empty():
		vehicle_heading=dynamics.heading
	else:
		dynamics.yaw_rate=0.0
	var forward:=Vector3(sin(vehicle_heading),0,cos(vehicle_heading))
	var displacement:=dynamics.distance
	var fraction:=space.cast_motion(_vehicle_query(vehicle,vehicle.position,vehicle_heading,displacement))
	var safe:=1.0 if fraction.is_empty() else clampf(fraction[0],0.0,1.0)
	vehicle.position+=displacement*safe
	vehicle.rotation.y=vehicle_heading
	if safe<1.0:
		var probe:=_vehicle_query(vehicle,vehicle.position+displacement*maxf(0.01,fraction[1]-safe),vehicle_heading,Vector3.ZERO)
		var contact:=space.get_rest_info(probe)
		var normal:Vector3=contact.get("normal",-displacement.normalized())
		normal.y=0.0
		normal=normal.normalized()
		if normal.dot(car_velocity)>=0:
			normal=-car_velocity.normalized()
		# Discard only the incoming normal component on glancing hits.
		if crashes and crashes.impact(vehicle,contact,normal,car_velocity):
			car_velocity*=0.72
		else:
			car_velocity=car_velocity.slide(normal)*0.93
		dynamics.yaw_rate*=0.3
		if OS.has_environment("GTARUS_SELFTEST") and not vehicle.has_meta("selftest_collision_logged"):
			vehicle.set_meta("selftest_collision_logged",true)
			print("GTARUS_SELFTEST_COLLISION position=",vehicle.position," motion=",displacement," fraction=",fraction," contact=",contact)
	vehicle_speed=car_velocity.dot(forward)
	dynamics.last_position=vehicle.position
	for index in range(active_wheels.size()):
		var tire:=dynamics.tires[index]
		var pivot:=active_wheels[index]
		pivot.rotation.y=tire.steer
		pivot.position.y=wheel_base[index].y+tire.ground
		wheel_spin[index].rotate_x(tire.angular_speed*delta*safe)
	if vehicle_body_visual!=null:
		visual_pitch=clampf(dynamics.pitch,-0.10,0.10)
		visual_roll=clampf(dynamics.roll,-0.15,0.15)
		vehicle_body_visual.position=dynamics.body_rest+Vector3.UP*dynamics.heave
		vehicle_body_visual.rotation=vehicle_body_rest+Vector3(visual_pitch,0,visual_roll)
	yaw=wrapf(vehicle_heading+PI,-PI,PI)
	camera_manual_timer=maxf(0.0,camera_manual_timer-delta)
	if not first_person and camera_manual_timer<=0.0 and absf(vehicle_speed)>2.0:
		camera_orbit=lerp_angle(camera_orbit,0.0,1.0-exp(-delta/1.2))

func toggle_weather() -> void:
	wet = not wet
	var mat: StandardMaterial3D = materials["asphalt"]
	mat.roughness = 0.42 if wet else 0.88
	mat.albedo_color = Color("#92979a") if wet else Color("#d2d0ca")
	for puddle in puddles:
		puddle.visible=wet and quality>0
	for road_mat in road_materials:
		road_mat.roughness = mat.roughness
		road_mat.albedo_color = mat.albedo_color
	_refresh_probe(true)

func toggle_night() -> void:
	night = not night
	sky.glow_hdr_threshold=1.08 if night else 1.36
	sky.glow_bloom=0.022 if night else 0.009
	sun.light_energy = 0.12 if night else 0.62
	sun.light_color = Color("#92a9dc") if night else Color("#fff1d8")
	sky.ambient_light_energy = 0.24 if night else 0.70
	sky.background_mode = Environment.BG_COLOR if night else Environment.BG_SKY
	sky.background_color = Color("#0d1729")
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_SKY if quality==3 and not night else Environment.AMBIENT_SOURCE_COLOR
	_refresh_probe(true)

func _physics_process(delta: float) -> void:
	if player==null:
		return
	var direction := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	if hud!=null:
		direction = (direction+hud.move).limit_length()
	var forward := Vector3(-sin(yaw),0,-cos(yaw))
	var right := Vector3(cos(yaw),0,-sin(yaw))
	if driver and driver.busy():
		driver.advance(delta)
	elif active:
		_drive(delta,direction)
		if driver and not rider_attached:
			driver.follow_car()
		if effects:
			var slip:=absf(car_velocity.dot(vehicle.basis.x))
			effects.update_car(vehicle,absf(vehicle_speed)>4.0 and (slip>2.5 or handbrake),wet,night,quality)
	elif driver:
		driver.walk(delta,right*direction.x-forward*direction.y)
	ai_time += delta
	if ai_time>=0.05:
		_tick_city_life(ai_time)
		ai_time=0.0
	_update_camera(delta)

func _update_camera(delta: float) -> void:
	var target:Vector3
	var desired:Vector3
	var weight:=1.0-exp(-delta/0.10)
	if driver and driver.busy():
		target=driver.focus()
		desired=driver.eye()
		camera.fov=lerpf(camera.fov,61.0,weight)
	elif active:
		var f:=Vector3(sin(vehicle_heading),0,cos(vehicle_heading))
		var side:=Vector3(cos(vehicle_heading),0,-sin(vehicle_heading))
		var speed:=absf(vehicle_speed)
		var dimensions:Vector3=vehicle.get_meta("body_size",Vector3.ZERO)
		var extra:=maxf(0,dimensions.z-3.85)*0.70+maxf(0,dimensions.y-1.5)*0.78
		var roof:=maxf(0,dimensions.y-1.5)
		var focus:=vehicle.position+f*0.55+Vector3.UP*(0.86+roof*0.56)
		if not chase_initialized:
			chase_heading=vehicle_heading
			chase_target=focus
			chase_distance=4.55+extra
			chase_speed=speed
			chase_initialized=true
		var acceleration:=clampf((speed-chase_speed)/0.25,-10,8)
		chase_speed=lerpf(chase_speed,speed,1.0-exp(-delta/0.25))
		var extension:=smoothstep(0.0,34.0,speed)*1.25+acceleration*0.042
		chase_distance=lerpf(chase_distance,4.70+extra+extension,1.0-exp(-delta/0.23))
		chase_heading=lerp_angle(chase_heading,vehicle_heading,1.0-exp(-delta/0.085))
		# Bound displacement in metres so the car stays framed at motorway speeds.
		chase_target=focus+(chase_target-focus).limit_length(0.65)*exp(-delta/0.075)
		if first_person:
			desired=vehicle.position+Vector3.UP*(1.46 if bool(vehicle.get_meta("scooter",false)) else 1.20)-side*0.32+f*0.32
			if steering_wheel:
				desired=steering_wheel.global_position+Vector3.UP*0.34-f*0.39
			var view_angle:=vehicle_heading+camera_orbit
			var view_forward:=Vector3(sin(view_angle)*cos(camera_pitch),sin(camera_pitch),cos(view_angle)*cos(camera_pitch))
			target=desired+view_forward*12
		else:
			var angle:=chase_heading+camera_orbit
			var back:=Vector3(-sin(angle),0,-cos(angle))
			var slip:=0.75*tanh(car_velocity.dot(side)*0.22)*smoothstep(0.0,3.0,car_velocity.length())
			target=chase_target
			desired=chase_target+back*chase_distance+Vector3.UP*(0.88+extra*0.43+roof*0.48-tan(camera_pitch)*chase_distance)+side*slip
			var vibration:=smoothstep(20.0,45.0,speed)*0.012
			desired+=vibration*(side*sin(elapsed*37.0)+Vector3.UP*sin(elapsed*53.0))
		camera.fov=lerpf(camera.fov,74.0 if first_person else 65.0+clampf(speed/34,0,1)*12.0+maxf(acceleration,0)*0.22,weight)
	else:
		var forward:=Vector3(-sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
		if stunts and stunts.is_riding:
			target=player.position+Vector3.UP*(0.35+stunts.cam_height)
			desired=target-forward*stunts.cam_range+Vector3.UP*0.58
			if first_person:
				desired=target+Vector3.UP*0.34+forward*0.24
				target=desired+forward*10
		elif first_person:
			desired=player.position+Vector3.UP*0.72
			target=desired+forward*10
		else:
			target=player.position+Vector3.UP*0.55
			desired=target-forward*3.8+Vector3.UP*0.65
		camera.fov=lerpf(camera.fov,75.0 if first_person else (65.0+stunts.speed*1.1 if stunts and stunts.is_riding else 68.0),weight)
	var arm:=camera.get_parent() as SpringArm3D
	if arm==null:
		arm=SpringArm3D.new()
		arm.shape=camera_shape
		arm.margin=0.06
		add_child(arm)
		camera.reparent(arm,false)
		camera.transform=Transform3D.IDENTITY
	var mode:=4 if driver and driver.busy() else int(active)*2+int(first_person)
	var reset:=int(camera.get_meta("mode",-1))!=mode or not camera.has_meta("initialized")
	if reset:
		camera.set_meta("mode",mode)
		camera.set_meta("initialized",true)
		arm.clear_excluded_objects()
		arm.add_excluded_object(player.get_rid())
		var ignored_car:Node3D=driver.car if mode==4 else vehicle
		if parked_colliders.has(ignored_car):
			arm.add_excluded_object((parked_colliders[ignored_car] as StaticBody3D).get_rid())
		arm.process_mode=Node.PROCESS_MODE_DISABLED if first_person else Node.PROCESS_MODE_INHERIT
	if first_person:
		arm.transform=Transform3D(Basis.looking_at(target-desired,Vector3.UP),desired)
		camera.position=Vector3.ZERO
		return
	var direction:=target-desired
	var rotation_goal:=Basis.looking_at(direction,Vector3.UP).get_rotation_quaternion()
	arm.position=target
	arm.quaternion=rotation_goal if reset else arm.quaternion.slerp(rotation_goal,1.0-exp(-delta/0.12)).normalized()
	# SpringArm3D retracts before rendering. Only ease the return after a hit.
	var length_goal:=direction.length()
	var previous:=arm.get_hit_length()
	arm.spring_length=length_goal if reset else minf(length_goal,lerpf(maxf(previous,0.0),length_goal,weight))

func _process(delta: float) -> void:
	if active:
		ride.tick(Time.get_ticks_usec())
	elapsed += delta
	probe_age+=delta
	stream_clock += delta
	metric_clock += delta
	if stream_clock>=0.5 and player!=null:
		stream_clock=0.0
		_refresh_probe()
		_update_static_stream(vehicle.position if active else player.position)
	if metric_clock>=5.0:
		metric_clock=0.0
		if active:
			ride.report(false)
		print("GTARUS_SAMPLE fps=",Engine.get_frames_per_second()," draw=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," static_bytes=",Performance.get_monitor(Performance.MEMORY_STATIC)," live_batches=",streamed_nodes.size()," scale=",get_viewport().scaling_3d_scale)
	average_dt = lerpf(average_dt,clampf(delta,0.001,0.2),minf(1,delta*2))
	stats_timer += delta
	if stats_timer>2.5:
		stats_timer=0
		var viewport := get_viewport()
		var scale_factor := viewport.scaling_3d_scale
		if average_dt>0.019:
			viewport.scaling_3d_scale=maxf(0.76 if quality==3 else 0.55,scale_factor-0.05)
		elif average_dt<0.0169:
			viewport.scaling_3d_scale=minf(float(quality_scales[quality]),scale_factor+0.05)
	if screenshot_mode and elapsed>8.0 and not capture_done:
		capture_done=true
		_capture()

func _capture() -> void:
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("GTARUS_CAPTURE_DIR")
	var image := get_viewport().get_texture().get_image()
	image.save_png(dir+"/godot-district-day.png")
	interact()
	if active:
		camera_orbit=0.28
	apply_quality(2,false)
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
