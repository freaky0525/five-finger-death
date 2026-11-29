@tool
extends "res://Enemy/Gym/gym_fighter.gd"

## Palm-up hand. Art faces left.
## idle 1.75s loop, crawl 1s loop in place, grab 1s once.
## The grab connects on frames 4–5, about 0.54–0.71s.

const GRAB_HOLD := 1.5
const GRAB_LENGTH := 1.0
const GRAB_WINDOW_START := 0.541667
const GRAB_WINDOW_END := 0.708333
const CANVAS_CENTER := Vector2(256, 192)
const IDLE_MIN := Vector2(72, 70)
const IDLE_SIZE := Vector2(415, 275)
const IDLE_OPAQUE_H := 275.0
const FINGERTIP_PX := 208.0
const HOLD_DISTANCE := 200.0

var _state := "idle"
var _grab_cd := 0.0
var _grab_time := 0.0
var _grab_landed := false
var _sprite: AnimatedSprite2D


func _ready() -> void:
	_sprite = get_node_or_null("Sprite2D") as AnimatedSprite2D
	super._ready()
	if Engine.is_editor_hint():
		return
	if _sprite == null:
		return
	if not _sprite.animation_finished.is_connected(_on_animation_finished):
		_sprite.animation_finished.connect(_on_animation_finished)
	_play("idle")


func _fit_sprite() -> void:
	var body := get_node_or_null("Sprite2D") as AnimatedSprite2D
	if body == null or body.sprite_frames == null:
		return
	var fitted := BODY_HEIGHT / IDLE_OPAQUE_H
	body.scale = Vector2(fitted, fitted)
	body.position = Vector2.ZERO
	_place_body_boxes()


func facing() -> float:
	var body := get_node_or_null("Sprite2D") as CanvasItem
	if body == null:
		return -1.0
	return 1.0 if body.flip_h else -1.0


func face_player(player) -> void:
	var body := get_node_or_null("Sprite2D") as CanvasItem
	if body == null:
		return
	body.flip_h = player.global_position.x > global_position.x
	_place_body_boxes()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_grab_cd = maxf(_grab_cd - delta, 0.0)
	var player = _player()

	if tick_hurt(delta):
		if player != null and player.is_grabbed:
			player.release_movement_lock()
		if _state == "grab":
			_state = "idle"
			_grab_landed = false
			_play("idle")
		return
	if player == null:
		if _state == "grab":
			_finish_grab()
		_play("idle")
		velocity = Vector2.ZERO
		return

	if _state == "grab":
		_advance_grab(delta, player)
		return

	face_player(player)

	if player.is_grabbed and _grab_cd > 0.4:
		_play("idle")
		_hold(player, delta)
		return

	if not sees(player):
		if global_position.distance_to(_home) > 16.0:
			_play("crawl")
			hold_home()
		else:
			_play("idle")
			velocity = Vector2.ZERO
		return

	if _in_reach(player) and _grab_cd <= 0.0:
		_start_grab()
		return

	walk_toward(player.global_position, speed)
	if velocity.length() > 20.0:
		_play("crawl")
	else:
		_play("idle")


func _in_reach(player) -> bool:
	var offset = player.global_position - global_position
	var reach := FINGERTIP_PX * _hand_scale() + 70.0
	return absf(offset.x) < reach and absf(offset.y) < 130.0


func _hand_scale() -> float:
	if _sprite == null:
		return 1.0
	return _sprite.scale.x


func _start_grab() -> void:
	_state = "grab"
	_grab_time = 0.0
	_grab_landed = false
	velocity = Vector2.ZERO
	_play("grab")


func _advance_grab(delta: float, player) -> void:
	_grab_time += delta
	if not _grab_landed and _in_grab_window():
		_connect_grab(player)
	if _grab_landed and not player.is_dead:
		_hold(player, delta)
	else:
		velocity = Vector2.ZERO
	if _grab_time >= GRAB_LENGTH:
		_finish_grab()


func _in_grab_window() -> bool:
	if _sprite != null and _sprite.animation == "grab":
		var frame := _sprite.frame
		if frame == 4 or frame == 5:
			return true
	return _grab_time >= GRAB_WINDOW_START and _grab_time < GRAB_WINDOW_END


func _connect_grab(player) -> void:
	if _grab_landed or player.is_dead:
		return
	if not _in_reach(player) or not can_hit(player):
		return
	player.take_damage(self, 1)
	if player.is_dead:
		_grab_landed = true
		return
	player.lock_movement(GRAB_HOLD)
	_grab_landed = true
	_grab_cd = GRAB_HOLD + 0.85
	_hold(player, 0.0)


func _finish_grab() -> void:
	if _state != "grab":
		return
	_state = "idle"
	if not _grab_landed:
		_grab_cd = 0.55
	velocity = Vector2.ZERO
	_play("idle")


func _hold(player, delta: float) -> void:
	face_player(player)
	var face = 1.0 if not player.sprite.flip_h else -1.0
	var hold_at = player.global_position + Vector2(face * HOLD_DISTANCE, 12.0)
	if delta <= 0.0:
		global_position = hold_at
	else:
		var blend := 1.0 - exp(-10.0 * delta)
		global_position = global_position.lerp(hold_at, blend)
	_clamp_lane()
	velocity = Vector2.ZERO


func _play(anim_name: String) -> void:
	if _sprite == null:
		return
	if _sprite.animation == anim_name and _sprite.is_playing():
		return
	_sprite.play(anim_name)


func _on_animation_finished() -> void:
	if _state == "grab" and _sprite != null and _sprite.animation == "grab":
		_finish_grab()


func _place_body_boxes() -> void:
	var body := get_node_or_null("Sprite2D") as AnimatedSprite2D
	if body == null:
		return
	var scale := body.scale.x
	if scale <= 0.0:
		return
	var center := (IDLE_MIN + IDLE_SIZE * 0.5 - CANVAS_CENTER) * scale
	center.x *= -facing()
	var hurt := get_node_or_null("Hurtbox/CollisionShape2D") as CollisionShape2D
	if hurt != null and hurt.shape is RectangleShape2D:
		var hurt_rect := hurt.shape as RectangleShape2D
		hurt_rect.size = IDLE_SIZE * scale
		hurt.position = center
	var foot := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if foot != null:
		var bottom := (IDLE_MIN.y + IDLE_SIZE.y - CANVAS_CENTER.y) * scale
		foot.position = Vector2(center.x, bottom - 16.0)


func _on_defeated() -> void:
	var player = _player()
	if player != null and player.has_method("release_movement_lock"):
		player.release_movement_lock()
	if _sprite != null:
		_sprite.pause()
