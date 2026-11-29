extends Node2D

## Same frame as test: camera locked at y=540, player walks y 500–700.
## The 1080px view is three equal 360px bands. Drag the sprites; nothing here repositions them.
##   ZoneBack    y   0–360
##   ZoneGround  y 360–720
##   ZoneFront   y 720–1080
## A bag's position is the bottom of the bag. Its chain ends rope_length pixels above that.

const ROOM_W := 7680.0
const CAM_Y := 540.0
const VIEW_HALF := 960.0

@onready var player: CharacterBody2D = $Player
@onready var camera: Camera2D = $Camera2D


func _ready() -> void:
	GameState.reset()
	GameState.apply_to_player(player)
	var player_cam := player.get_node("Camera2D") as Camera2D
	player_cam.enabled = false
	player_cam.set_process(false)
	camera.make_current()
	_keep_player_in_front()
	_build_bounds()
	for zone_name in ["Wave1Zone", "Wave2Zone", "Wave3Zone"]:
		var zone := get_node_or_null(zone_name)
		if zone != null and zone.has_method("reset"):
			zone.reset()


func _keep_player_in_front() -> void:
	# Lower sprites are drawn in front of the hand. Keep the body above the mat.
	player.y_sort_enabled = false
	player.z_as_relative = false
	player.z_index = 20
	var hand := player.get_node("Sprite2D") as CanvasItem
	hand.y_sort_enabled = false
	hand.z_as_relative = false
	hand.z_index = 20
	var mat := $ZoneGround/Mat as CanvasItem
	mat.y_sort_enabled = false
	mat.z_as_relative = false
	mat.z_index = -20


func _process(delta: float) -> void:
	player.global_position.x = clampf(player.global_position.x, 180.0, ROOM_W - 140.0)
	player.global_position.y = clampf(player.global_position.y, 500.0, 700.0)
	var target_x := clampf(player.global_position.x, VIEW_HALF, ROOM_W - VIEW_HALF)
	var blend := 1.0 - exp(-7.0 * delta)
	camera.position.x = lerpf(camera.position.x, target_x, blend)
	camera.position.y = CAM_Y


func _build_bounds() -> void:
	_add_wall(Vector2(ROOM_W * 0.5, 470), Vector2(ROOM_W + 200.0, 70))
	_add_wall(Vector2(ROOM_W * 0.5, 860), Vector2(ROOM_W + 200.0, 70))
	_add_wall(Vector2(60, 660), Vector2(80, 460))
	_add_wall(Vector2(ROOM_W - 60.0, 660), Vector2(80, 460))


func _add_wall(center: Vector2, size: Vector2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape_node := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape_node.shape = rect
	shape_node.position = center
	body.add_child(shape_node)
	add_child(body)
