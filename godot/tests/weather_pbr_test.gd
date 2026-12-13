extends SceneTree

const TestCity = preload("res://tests/camera_test_city.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = TestCity.new()
	root.add_child(game)
	var image := Image.create(4, 4, false, Image.FORMAT_R8)
	image.fill(Color(0.5, 0.5, 0.5, 1.0))
	var roughness_map := ImageTexture.create_from_image(image)
	var asphalt := StandardMaterial3D.new()
	asphalt.roughness = 0.88
	asphalt.roughness_texture = roughness_map
	game.materials["asphalt"] = asphalt
	var road_surface := asphalt.duplicate() as StandardMaterial3D
	game.road_materials.append(road_surface)

	game.toggle_weather()
	assert(game.wet, "Weather toggle should enable rain")
	assert(is_equal_approx(asphalt.roughness, 0.42), "Wet asphalt should use moderate base roughness")
	assert(is_equal_approx(road_surface.roughness, 0.42), "Batched road should use moderate base roughness")
	assert(asphalt.roughness_texture == roughness_map, "Shared asphalt should retain its roughness map")
	assert(road_surface.roughness_texture == roughness_map, "Batched road should retain its roughness map in rain")

	game.toggle_weather()
	assert(not game.wet, "Second toggle should restore dry weather")
	assert(is_equal_approx(asphalt.roughness, 0.88), "Dry asphalt roughness should be restored")
	assert(is_equal_approx(road_surface.roughness, 0.88), "Dry batched road roughness should be restored")
	assert(road_surface.roughness_texture == roughness_map, "Weather changes should preserve the PBR map")
	print("WEATHER_PBR_TEST_PASS wet_roughness=0.42 map_preserved=true")
	game.queue_free()
	quit()
