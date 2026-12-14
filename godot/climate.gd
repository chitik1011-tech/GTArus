extends Node3D
## One accelerated clock drives the sun, reflected sky, windows and street lighting.
const DAY_SECONDS := 1440.0
const DROP_BUDGET := [240,520,940,1440]
const LAMP_BUDGET := [0,3,5,7]
const SKY_SOURCE := """
shader_type sky;
uniform sampler2D panorama : source_color, filter_linear, hint_default_white;
uniform float daylight = 1.0;
uniform float dusk = 0.0;
uniform float clouds = 0.0;
uniform vec3 orb = vec3(0.0,1.0,0.0);
void sky() {
	vec3 source = min(texture(panorama,SKY_COORDS).rgb,vec3(2.8));
	float horizon = pow(1.0-abs(EYEDIR.y),4.0);
	float density = dot(source,vec3(0.3,0.55,0.15));
	vec3 overcast = vec3(0.43,0.53,0.65)*(0.24+0.50*density+0.34*horizon);
	vec3 day = mix(source*1.25+vec3(0.19,0.28,0.36)*horizon,overcast,clouds);
	vec3 night = vec3(0.015,0.027,0.063)+vec3(0.048,0.065,0.105)*(horizon+0.23*density);
	vec3 sky = mix(night,day,daylight);
	float sun = max(dot(EYEDIR,orb),0.0);
	vec3 glow = mix(vec3(0.61,0.79,1.0),vec3(1.0,0.91,0.65),daylight);
	glow = mix(glow,vec3(1.0,0.35,0.11),dusk);
	sky += glow*(1.0-clouds)*(pow(sun,32.0)*0.28+4.0*smoothstep(0.99986,0.99994,sun));
	sky += vec3(0.79,0.25,0.061)*dusk*horizon*(1.0-0.87*clouds);
	COLOR = sky;
}
"""

# World-space UVs keep separate road meshes aligned. The same imported normal,
# AO and roughness maps are used wet and dry, with water filling local hollows.
const ROAD_SOURCE := """
shader_type spatial;
render_mode world_vertex_coords;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D occlusion : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float meters;
uniform float water = 0.0;
uniform float rain = 0.0;
varying vec2 world;
void vertex() { world = VERTEX.xz; }
void fragment() {
	vec2 uv = world/meters;
	float rough = texture(rough_map,uv).r;
	vec2 slope = texture(normal_map,uv).rg*2.0-1.0;
	vec3 tint = vec3(0.645,0.631,0.59);
	float film = 0.0;
	if (water>0.0) {
		float low = texture(rough_map,world*0.057).r;
		film = water*smoothstep(0.38,0.80,1.0-low+water*0.3+rough*0.08);
		tint *= mix(vec3(1.0),vec3(0.49,0.54,0.63),water);
		slope *= 1.0-film*0.95;
		if (rain>0.0) {
			vec2 splash = texture(normal_map,world*0.63+TIME*vec2(0.22,0.18)).rg-0.5;
			slope += splash*rain*film*0.12;
		}
	}
	NORMAL = normalize((VIEW_MATRIX*vec4(slope.x*0.78,1.0,slope.y*0.78,0.0)).xyz);
	ALBEDO = texture(asphalt,uv).rgb*tint;
	ROUGHNESS = mix(rough*mix(0.88,0.42,water),0.085,film);
	AO = texture(occlusion,uv).r;
	SPECULAR = 0.48+0.27*film;
}
"""

# A single depth-tested draw. Every drop has a stable world trajectory even at
# motorway speeds. The volume wraps about the camera solely at the outer edges.
const RAIN_SOURCE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float intensity;
uniform float exclusion;
uniform float brightness;
varying float opacity;
void vertex() {
	vec3 seed = INSTANCE_CUSTOM.xyz;
	float r = INSTANCE_CUSTOM.w;
	vec3 drift = vec3(1.8+r, -12.0-4.0*r, 0.63);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 span = vec3(25.0,10.0,25.0);
	vec3 offset = mod(seed*span+drift*TIME-eye,span);
	offset.xz -= 12.5;
	float dist = length(offset.xz);
	opacity = smoothstep(exclusion,exclusion+1.2,dist)*(1.0-smoothstep(8.0,12.5,dist));
	offset.y = mod(offset.y+eye.y,10.0)-eye.y;
	vec3 local = eye+offset + drift*VERTEX.y*0.014 + INV_VIEW_MATRIX[0].xyz*VERTEX.x*(0.009+dist*0.0017);
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(local,1.0);
}
void fragment() {
	ALBEDO = vec3(0.65,0.81,0.96)*brightness;
	ALPHA = intensity*opacity*(1.0-abs(UV.y*2.0-1.0))*0.57;
}
"""
var game
var hour := 10.0
var skip_to := -1.0
var forecast := 150.0
var storm := 0.0
var moisture := 0.0
var darkness := 0.0
var sheltered := false
var rain := MultiMeshInstance3D.new()
var streaks := ShaderMaterial.new()
var dome := ShaderMaterial.new()
var asphalt := Shader.new()
var roads: Array[ShaderMaterial] = []
var lamps: Array[OmniLight3D] = []
var bulb: StandardMaterial3D
var pane: StandardMaterial3D
var rng := RandomNumberGenerator.new()
var cloud_tick := 0.0
var lamp_tick := 0.0
var roof_tick := 0.0
var last_orb := Vector3.INF
var last_sky := Vector3.INF
var last_probe := Vector2.INF

func setup(city) -> void:
	game = city
	rng.seed = 4073
	var atlas := "res://nature6/sky.hdr"
	if not ResourceLoader.exists(atlas):
		atlas = "res://assets/materials/sky.hdr"
	dome.shader = Shader.new()
	dome.shader.code = SKY_SOURCE
	if ResourceLoader.exists(atlas):
		dome.set_shader_parameter("panorama",load(atlas))
	var sky := Sky.new()
	sky.sky_material = dome
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	game.sky.sky = sky
	asphalt.code = ROAD_SOURCE
	_setup_rain()

func road(mat: StandardMaterial3D,tile_m: float) -> Material:
	if not mat.albedo_texture:
		return mat
	var road_mat := ShaderMaterial.new()
	road_mat.shader = asphalt
	road_mat.set_shader_parameter("meters",tile_m)
	road_mat.set_shader_parameter("asphalt",mat.albedo_texture)
	road_mat.set_shader_parameter("normal_map",mat.normal_texture)
	road_mat.set_shader_parameter("rough_map",mat.roughness_texture)
	road_mat.set_shader_parameter("occlusion",mat.ao_texture)
	road_mat.set_shader_parameter("water",moisture)
	road_mat.set_shader_parameter("rain",storm if game.quality>0 else 0.0)
	roads.append(road_mat)
	return road_mat

func _setup_rain() -> void:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = QuadMesh.new()
	mesh.use_custom_data = true
	mesh.instance_count = DROP_BUDGET[-1]
	for i in mesh.instance_count:
		mesh.set_instance_transform(i,Transform3D.IDENTITY)
		mesh.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	streaks.shader = Shader.new()
	streaks.shader.code = RAIN_SOURCE
	rain.multimesh = mesh
	rain.material_override = streaks
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.custom_aabb = AABB(Vector3(-14,-12,-14),Vector3(28,24,28))
	rain.visible = false
	add_child(rain)

func _physics_process(dt: float) -> void:
	if storm<=0.0:
		return
	roof_tick -= dt
	if roof_tick<=0:
		roof_tick = 0.10
		var eye: Vector3 = game.camera.global_position
		# Skip the roof of the player's car. Test the real streamed colliders.
		var query := PhysicsRayQueryParameters3D.create(eye+Vector3.UP*0.95,eye+Vector3.UP*9)
		sheltered = not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _process(dt: float) -> void:
	advance(dt)
	if storm>0.0:
		rain.global_position = game.camera.global_position
		rain.visible = not sheltered
		streaks.set_shader_parameter("exclusion",2.55 if game.active and game.first_person else 0.55)
	else:
		rain.visible = false

func skip_time() -> void:
	game.night = not game.night
	skip_to = 22.0 if game.night else 10.0
	if skip_to<hour:
		skip_to += 24.0

func change_weather() -> void:
	game.wet = not game.wet
	forecast = rng.randf_range(80,155) if game.wet else rng.randf_range(145,265)

func advance(dt: float) -> void:
	if skip_to>=0.0:
		hour = move_toward(hour,skip_to,dt*6.0)
		if hour==skip_to:
			skip_to = -1.0
			hour = fposmod(hour,24.0)
	else:
		hour = fposmod(hour+dt*24.0/DAY_SECONDS,24.0)
		game.night = hour>=18.1 or hour<5.9
	forecast -= dt
	if forecast<=0:
		game.toggle_weather()
	var before := storm
	storm = move_toward(storm,1.0 if game.wet else 0.0,dt*0.44)
	var previous := moisture
	moisture = move_toward(moisture,storm,dt*(0.38 if game.wet else 0.064))
	cloud_tick += dt
	lamp_tick += dt
	if cloud_tick>=(0.05 if skip_to>=0 or before!=storm else 0.25):
		cloud_tick = 0
		_lighting()
	if lamp_tick>=0.35:
		lamp_tick = 0
		_lamps()
	if before!=storm or previous!=moisture:
		_water()

func refresh() -> void:
	_lighting()
	_lamps()
	_water()

func _lighting() -> void:
	var sun: DirectionalLight3D = game.sun
	var env: Environment = game.sky
	var angle := (hour-6.0)*TAU/24.0
	var altitude := sin(angle)
	darkness = 1.0-smoothstep(-0.20,0.22,altitude)
	var dusk := (1.0-smoothstep(0.0,0.43,absf(altitude)))*(1.0-storm)
	var direct := smoothstep(-0.06,0.6,altitude)
	sun.rotation_degrees = Vector3(-8.0-40.0*absf(altitude),hour*15.0-185.0,0)
	sun.light_color = Color("fff1d8").lerp(Color("90adff"),darkness).lerp(Color("ff9145"),dusk)
	sun.light_energy = (0.15+0.60*direct+0.20*dusk)*(1.0-storm*0.67)
	sun.shadow_opacity = (0.76-0.37*darkness)*(1.0-0.78*storm)
	env.ambient_light_color = Color("c4d2e4").lerp(Color("a4bde3"),darkness).lerp(Color("ffd5bd"),dusk*0.65)
	env.ambient_light_energy = lerpf(0.64,0.38,darkness)*(1.0-storm*0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if game.quality>=2 else Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = lerpf(0.42,0.14,darkness)
	env.background_energy_multiplier = 0.85 if game.quality==3 else 1.0
	env.tonemap_exposure = (0.94 if game.quality==3 else 1.0)+darkness*0.17
	env.glow_hdr_threshold = lerpf(1.36,1.06,darkness)
	env.glow_bloom = lerpf(0.009,0.025,darkness)
	env.fog_light_color = Color("becdd9").lerp(Color("243655"),darkness).lerp(Color("df967a"),dusk*0.6)
	env.fog_density = 0.00165+0.00525*storm+0.00115*dusk
	env.fog_sky_affect = 0.08+0.31*storm
	env.adjustment_saturation = 0.98-0.20*storm
	# Avoid rebuilding the radiance cubemap for sub-pixel changes to the sky.
	var state := Vector3(darkness,dusk,storm).snapped(Vector3.ONE*0.035)
	if state!=last_sky or sun.basis.z.distance_squared_to(last_orb)>0.0012:
		last_sky = state
		last_orb = sun.basis.z
		dome.set_shader_parameter("daylight",1.0-darkness)
		dome.set_shader_parameter("dusk",dusk)
		dome.set_shader_parameter("clouds",storm)
		dome.set_shader_parameter("orb",sun.basis.z)
	var windows: ShaderMaterial = game.suburbs.region.office_glass
	if windows:
		windows.set_shader_parameter("darkness",darkness)
	streaks.set_shader_parameter("brightness",1.0-0.44*darkness)
	var illumination := Vector2(darkness,storm)
	if game.quality==3 and illumination.distance_squared_to(last_probe)>0.08 and game.probe_age>1.8:
		last_probe = illumination
		game._refresh_probe(true)

func _water() -> void:
	streaks.set_shader_parameter("intensity",storm)
	rain.multimesh.visible_instance_count = DROP_BUDGET[game.quality]
	for road_mat in roads:
		road_mat.set_shader_parameter("water",moisture)
		road_mat.set_shader_parameter("rain",storm if game.quality>0 else 0.0)
	for puddle: MeshInstance3D in game.puddles:
		puddle.visible = moisture>0.02 and game.quality>0
	if not game.puddles.is_empty():
		var puddle_mat: StandardMaterial3D = game.puddles[0].material_override
		puddle_mat.albedo_color.a = moisture*0.54
	for mat: StandardMaterial3D in game.walk_materials:
		mat.albedo_color = Color("d3d0c8").lerp(Color("949395"),moisture)
		mat.roughness = lerpf(0.85,0.51,moisture)
	var paint: StandardMaterial3D = game.materials.get("paint")
	if paint:
		paint.roughness = lerpf(0.85,0.29,moisture)

func _lamps() -> void:
	# Emissive glass costs no extra draw calls for the batched lampposts.
	if not bulb and game.model_cache.has("street_lamp_02_parts"):
		for part in game.model_cache["street_lamp_02_parts"].parts:
			var mesh: Mesh = part.mesh
			for i in mesh.get_surface_count():
				var mat := mesh.surface_get_material(i) as StandardMaterial3D
				if mat and mat.resource_name in ["street_lamp_02_bulb","street_lamp_02_glass"]:
					mat.emission_enabled = true
					mat.emission = Color("ffca86")
					if mat.resource_name.ends_with("bulb"):
						bulb = mat
					else:
						pane = mat
	if bulb:
		bulb.emission_energy_multiplier = darkness*5.0
	if pane:
		pane.emission_energy_multiplier = darkness*1.85
	var limit: int = LAMP_BUDGET[game.quality] if darkness>0.02 else 0
	if limit==0 and lamps.is_empty():
		return
	# Live lights belong to the destructible pole, so streamed or broken
	# lamps cannot leave floating pools of light behind.
	var where: Vector3 = game.camera.global_position
	var close: Array[Node3D] = []
	if limit>0:
		for pole: Node3D in get_tree().get_nodes_in_group("street_lamps"):
			if not pole.is_queued_for_deletion() and where.distance_squared_to(pole.global_position)<2500.0:
				close.append(pole)
		close.sort_custom(func(a,b):return where.distance_squared_to(a.global_position)<where.distance_squared_to(b.global_position))
		if close.size()>limit:
			close.resize(limit)
	for i in range(lamps.size()-1,-1,-1):
		var lamp = lamps[i]
		if not is_instance_valid(lamp):
			lamps.remove_at(i)
		elif lamp.get_parent() in close:
			close.erase(lamp.get_parent())
		else:
			lamp.queue_free()
			lamps.remove_at(i)
	for pole in close:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0,0.634,0.123)*pole.get_meta("size").y
		lamp.omni_range = 12.0
		lamp.light_color = Color("ffca86")
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 29
		lamp.distance_fade_length = 20
		pole.add_child(lamp)
		lamps.append(lamp)
	for lamp in lamps:
		lamp.light_energy = darkness*3.6
