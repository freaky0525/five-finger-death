extends Node2D

## One-room boxing gym. The backdrop is a scaled photo of the empty hall.
## Bags hang in the middle of the floor and can be punched, pushed, and swung into you.

const BACK := preload("res://asset/gym/back.jpg")
const BAG_BLACK := preload("res://asset/gym/bag_black.png")
const BAG_RED := preload("res://asset/gym/bag_red.png")
const RING := preload("res://asset/gym/ring.png")
const BENCH := preload("res://asset/gym/bench.png")
const RACK := preload("res://asset/gym/rack.png")
const BAG_SCENE := preload("res://world/gym/heavy_bag.tscn")

const ROOM_SCALE := 3.0
const ROOM_SIZE := Vector2(1280.0, 720.0) * ROOM_SCALE
const RAIL_Y := 700.0
const BAG_LENGTH := 540.0
const HOOK_X: Array[float] = [1240.0, 1660.0, 2080.0]

@onready var player: CharacterBody2D = $Player


func _ready() -> void:
	_build_backdrop()
	_build_rail()
	_build_bags()
	_build_prop(RING, Vector2(3140, 1480), 1400.0, Vector2(1160, 220))
	_build_prop(BENCH, Vector2(520, 1630), 620.0, Vector2(500, 78))
	_build_prop(RACK, Vector2(3520, 1610), 0.0, Vector2(170, 80), 330.0)
	_build_bounds()
	player.z_index = 0
	player.position = Vector2(760, 1360)
	var cam := player.get_node("Camera2D") as Camera2D
	cam.gameplay_y_offset_factor = 0.62
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(ROOM_SIZE.x)
	cam.limit_bottom = int(ROOM_SIZE.y)
	GameState.reset()
	GameState.apply_to_player(player)


func _build_backdrop() -> void:
	var wall := Sprite2D.new()
	wall.texture = BACK
	wall.centered = false
	wall.position = Vector2.ZERO
	wall.scale = Vector2(ROOM_SCALE, ROOM_SCALE)
	wall.z_index = -30
	wall.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(wall)


func _build_rail() -> void:
	var rail := Line2D.new()
	rail.width = 18.0
	rail.default_color = Color(0.06, 0.06, 0.07)
	rail.joint_mode = Line2D.LINE_JOINT_ROUND
	rail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	rail.end_cap_mode = Line2D.LINE_CAP_ROUND
	rail.points = PackedVector2Array([
		Vector2(HOOK_X[0] - 110.0, RAIL_Y),
		Vector2(HOOK_X[HOOK_X.size() - 1] + 110.0, RAIL_Y),
	])
	add_child(rail)
	for x in HOOK_X:
		var bracket := Line2D.new()
		bracket.width = 10.0
		bracket.default_color = Color(0.12, 0.12, 0.13)
		bracket.points = PackedVector2Array([
			Vector2(x, RAIL_Y - 8.0),
			Vector2(x, RAIL_Y + 42.0),
		])
		add_child(bracket)


func _build_bags() -> void:
	var textures: Array[Texture2D] = [BAG_BLACK, BAG_RED, BAG_BLACK]
	for i in HOOK_X.size():
		var anchor := Node2D.new()
		anchor.position = Vector2(HOOK_X[i], RAIL_Y + BAG_LENGTH - 131.0)
		var bag := BAG_SCENE.instantiate()
		bag.bag_texture = textures[i]
		bag.rope_length = BAG_LENGTH
		bag.phase = float(i) * 1.7
		bag.position = Vector2(0, 131)
		anchor.add_child(bag)
		add_child(anchor)


func _build_prop(tex: Texture2D, base: Vector2, width: float, block: Vector2, height := 0.0) -> void:
	# Sort key sits a hand's-length above the visual base, matching the player's origin.
	var root := Node2D.new()
	root.position = base - Vector2(0, 131)
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var fit := width / tex.get_width() if width > 0.0 else height / tex.get_height()
	sprite.scale = Vector2(fit, fit)
	sprite.position = Vector2(0, -tex.get_height() * fit * 0.5 + 131.0)
	root.add_child(sprite)
	add_child(root)
	if block.x > 0.0:
		_solid(base + Vector2(0, -block.y * 0.2), block)


func _build_bounds() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	_bound(body, Vector2(0, 1210), PI)
	_bound(body, Vector2(0, 1760), 0.0)
	_bound(body, Vector2(40, 0), PI * 0.5)
	_bound(body, Vector2(ROOM_SIZE.x - 50.0, 0), -PI * 0.5)


func _bound(body: StaticBody2D, pos: Vector2, rot: float) -> void:
	var shape_node := CollisionShape2D.new()
	shape_node.position = pos
	shape_node.rotation = rot
	shape_node.shape = WorldBoundaryShape2D.new()
	body.add_child(shape_node)


func _solid(center: Vector2, size: Vector2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var shape_node := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape_node.shape = rect
	body.add_child(shape_node)
	add_child(body)
