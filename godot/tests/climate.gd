extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var city = load("res://main.tscn").instantiate()
	root.add_child(city)
	var climate = city.climate
	climate.set_process(false)
	climate.set_physics_process(false)
	city.apply_quality(2,false)
	assert(not city.wet and not city.night and not climate.rain.visible)
	assert(not climate.roads.is_empty() and not city.walk_materials.is_empty())
	var asphalt: StandardMaterial3D = city.materials.asphalt
	for road: ShaderMaterial in climate.roads:
		assert(road.get_shader_parameter("normal_map")==asphalt.normal_texture)
		assert(road.get_shader_parameter("rough_map")==asphalt.roughness_texture)
	var dry_fog: float = city.sky.fog_density
	var day: float = city.sun.light_energy
	city.toggle_weather()
	climate._process(1.0)
	assert(climate.storm>0 and climate.storm<1.0 and climate.moisture<1.0)
	assert(city.wet and climate.rain.visible and city.puddles[0].visible)
	assert(city.sky.fog_density>dry_fog and city.sun.light_energy<day)
	climate.advance(3.0)
	assert(climate.storm==1.0 and climate.moisture==1.0)
	assert(climate.roads[0].get_shader_parameter("water")==1.0)
	assert(city.walk_materials[0].roughness<0.6)
	city.toggle_night()
	climate.advance(1.33)
	assert(city.night and climate.darkness>0.1 and climate.darkness<0.9)
	climate.advance(1.0)
	assert(climate.darkness==1.0 and climate.hour==22.0)
	assert(climate.bulb.emission_energy_multiplier>1.0 and climate.lamps.size()>0)
	var lamp: OmniLight3D = climate.lamps[0]
	var pole: StaticBody3D = lamp.get_parent()
	assert(pole.is_in_group("street_lamps"))
	assert(city.crashes.break_prop(pole,15.0,Vector3.RIGHT*12.0))
	await process_frame
	await process_frame
	climate.advance(1.0)
	assert(not is_instance_valid(lamp))
	for quality in 4:
		city.apply_quality(quality,false)
		assert(climate.rain.multimesh.visible_instance_count==climate.DROP_BUDGET[quality])
		assert(climate.lamps.size()<=climate.LAMP_BUDGET[quality])
		assert(city.puddles[0].visible==(quality!=0))
		assert(city.sky.glow_enabled==(quality>=2))
		assert(city.sky.sky.sky_material==climate.dome)
	city.apply_quality(1,false)
	city.set_physics_process(false)
	city.camera.global_position = Vector3(-4.5,2.0,10.0)
	city._solid(Vector3(-4.5,5.0,10.0),Vector3(8.0,0.5,8.0))
	await physics_frame
	await physics_frame
	climate._physics_process(0.2)
	climate._process(0.01)
	assert(climate.sheltered and not climate.rain.visible)
	city.camera.global_position = Vector3(-8.0,2.0,0.0)
	climate._physics_process(0.2)
	climate._process(0.01)
	assert(not climate.sheltered and climate.rain.visible)
	city.toggle_weather()
	climate._process(3.0)
	assert(not city.wet and not climate.rain.visible and climate.moisture>0.5)
	climate.advance(18.0)
	assert(climate.moisture==0.0 and not city.puddles[0].visible)
	city.toggle_night()
	climate.advance(3.0)
	assert(not city.night and climate.hour==10.0 and climate.lamps.is_empty())
	climate.forecast=0.5
	climate.advance(1.0)
	assert(city.wet and climate.forecast>0.0)
	climate.advance(climate.DAY_SECONDS*0.5)
	assert(city.night)
	climate.advance(climate.DAY_SECONDS*0.5)
	assert(not city.night)
	print("GTARUS_CLIMATE_OK day dusk night rain shelter drainage PBR broken_lamp quality forecast")
	quit()
