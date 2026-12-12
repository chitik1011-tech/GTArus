extends Node3D
## Procedural low-poly district; no external assets needed.

const SPEED := 7.0
const ROAD := Color(0.16, 0.19, 0.23)
const PAVEMENT := Color(0.48, 0.50, 0.51)
const WALLS := [Color(0.73, 0.62, 0.50), Color(0.49, 0.60, 0.66), Color(0.69, 0.72, 0.72), Color(0.57, 0.45, 0.40)]
var player: CharacterBody3D
var camera: Camera3D
var held: Dictionary = {}
var materials: Dictionary = {}

func _ready() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.60, 0.76, 0.89)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.89, 1.0)
	env.ambient_light_energy = 0.65
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.1
	add_child(sun)
	_build_city()
	_create_player()
	_create_controls()
	print("GTARUS_CITY_READY")

func _material(color: Color) -> StandardMaterial3D:
	if not materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.9
		materials[color] = mat
	return materials[color]

func _box(center: Vector3, dimensions: Vector3, color: Color, solid: bool = false) -> void:
	var parent: Node3D = self
	if solid:
		var body := StaticBody3D.new()
		body.position = center
		add_child(body)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = dimensions
		collision.shape = shape
		body.add_child(collision)
		parent = body
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.material_override = _material(color)
	if not solid:
		instance.position = center
	parent.add_child(instance)

func _build_city() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(136, 1, 136), ROAD, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 420
	for x in [-48, -16, 16, 48]:
		for z in [-48, -16, 16, 48]:
			_box(Vector3(x, 0.05, z), Vector3(24, 0.1, 24), PAVEMENT, true)
			for ox in [-6, 6]:
				for oz in [-6, 6]:
					var h: float = rng.randf_range(5.0, 15.0)
					var bx: float = x + ox
					var bz: float = z + oz
					var color: Color = WALLS[rng.randi_range(0, WALLS.size() - 1)]
					_box(Vector3(bx, h / 2.0 + 0.1, bz), Vector3(9, h, 9), color, true)
					_box(Vector3(bx, h + 0.2, bz), Vector3(9.3, 0.25, 9.3), Color(0.28, 0.32, 0.36))
					for floor_index in range(1, int(h / 2.5)):
						var y: float = floor_index * 2.5
						for offset in [-2.5, 0.0, 2.5]:
							_box(Vector3(bx + offset, y, bz + 4.52), Vector3(1.3, 1.1, 0.08), Color(0.19, 0.31, 0.40))
							_box(Vector3(bx + offset, y, bz - 4.52), Vector3(1.3, 1.1, 0.08), Color(0.19, 0.31, 0.40))
	for road in [-64, -32, 0, 32, 64]:
		for segment in range(-60, 61, 8):
			if absi(segment) % 32 >= 8 and absi(segment) % 32 <= 24:
				_box(Vector3(road, 0.015, segment), Vector3(0.15, 0.025, 3), Color(0.87, 0.79, 0.52))
				_box(Vector3(segment, 0.015, road), Vector3(3, 0.025, 0.15), Color(0.87, 0.79, 0.52))
	# Invisible boundary keeps the player inside the district.
	for side in [-1, 1]:
		var edge := StaticBody3D.new()
		edge.position = Vector3(side * 67, 2, 0)
		add_child(edge)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(1, 5, 136)
		collision.shape = shape
		edge.add_child(collision)
		var other := StaticBody3D.new()
		other.position = Vector3(0, 2, side * 67)
		add_child(other)
		var other_collision := CollisionShape3D.new()
		other_collision.shape = shape
		other_collision.rotation_degrees.y = 90
		other.add_child(other_collision)

func _create_player() -> void:
	player = CharacterBody3D.new()
	player.position = Vector3(0, 1.0, 7)
	player.floor_snap_length = 0.3
	add_child(player)
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.8
	collider.shape = shape
	player.add_child(collider)
	var avatar := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.36
	mesh.height = 1.8
	avatar.mesh = mesh
	avatar.material_override = _material(Color(0.14, 0.72, 0.67))
	player.add_child(avatar)
	camera = Camera3D.new()
	camera.fov = 65
	camera.current = true
	add_child(camera)
	_update_camera(1.0)

func _create_controls() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var hud := Control.new()
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := Label.new()
	title.text = "GTARUS / CITY PROTOTYPE"
	title.position = Vector2(18, 12)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.12, 0.15))
	title.add_theme_constant_override("outline_size", 5)
	hud.add_child(title)
	var hint := Label.new()
	hint.text = "Touch arrows / keyboard arrows"
	hint.position = Vector2(18, 43)
	hint.add_theme_constant_override("outline_size", 4)
	hud.add_child(hint)
	_add_button(hud, "UP", Vector2(88, -154), Vector2(0, -1))
	_add_button(hud, "LEFT", Vector2(12, -78), Vector2(-1, 0))
	_add_button(hud, "DOWN", Vector2(88, -78), Vector2(0, 1))
	_add_button(hud, "RIGHT", Vector2(164, -78), Vector2(1, 0))

func _add_button(hud: Control, label: String, offset: Vector2, direction: Vector2) -> void:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	hud.add_child(button)
	button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	button.position = Vector2(offset.x, hud.size.y + offset.y)
	button.offset_left = offset.x
	button.offset_top = offset.y
	button.offset_right = offset.x + 72
	button.offset_bottom = offset.y + 68
	button.modulate = Color(1, 1, 1, 0.78)
	button.button_down.connect(func() -> void: held[label] = direction)
	button.button_up.connect(func() -> void: held.erase(label))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		held.clear()

func _physics_process(delta: float) -> void:
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	for value in held.values():
		direction += value
	direction = direction.limit_length(1.0)
	player.velocity.x = direction.x * SPEED
	player.velocity.z = direction.y * SPEED
	if not player.is_on_floor():
		player.velocity.y -= 9.8 * delta
	player.move_and_slide()
	_update_camera(1.0 - exp(-10.0 * delta))

func _update_camera(weight: float) -> void:
	var target := player.position + Vector3(0, 11, 13)
	camera.position = camera.position.lerp(target, weight)
	camera.look_at(player.position + Vector3(0, 0.5, 0))
