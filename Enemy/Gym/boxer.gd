@tool
extends "res://Enemy/Gym/gym_fighter.gd"

## Glove faces left in the art. Combo is 1.25s: jab, jab, hook, idle.
## Contact frames are 2, 5 and 9. Jab hitstun is short so the next punch can land.

const COMBO_LENGTH := 1.25
const RECOVER_TIME := 0.4
const CANVAS_CENTER := 192.0
const IDLE_OPAQUE_H := 276.0
const IDLE_MIN := Vector2(121, 78)
const IDLE_MAX := Vector2(364, 354)

const _HITS := {
	2: {"reach": 112.0, "y": 2.0, "w": 130.0, "h": 80.0, "knock": 0.32, "lock": 0.12},
	5: {"reach": 117.0, "y": 0.0, "w": 130.0, "h": 80.0, "knock": 0.32, "lock": 0.12},
	9: {"reach": 117.0, "y": 48.0, "w": 150.0, "h": 110.0, "knock": 1.0, "lock": 0.5},
}

var combo_knock_scale := 1.0
var hit_lock := 0.5

var _state := "chase"
var _timer := 0.0
var _combo_time := 0.0
var _window_frame := -1
var _hit_landed := false
var _sprite: AnimatedSprite2D


func _ready() -> void:
	_sprite = get_node_or_null("Sprite2D") as AnimatedSprite2D
	super._ready()
	if Engine.is_editor_hint():
		return
	if _sprite == null:
		return
	if not _sprite.frame_changed.is_connected(_on_frame_changed):
		_sprite.frame_changed.connect(_on_frame_changed)
	if not _sprite.animation_finished.is_connected(_on_animation_finished):
		_sprite.animation_finished.connect(_on_animation_finished)
	_play_idle()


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
	if tick_hurt(delta):
		if _state == "combo":
			_cancel_combo()
		_set_hitbox(false)
		return

	var player = _player()
	if player == null:
		if _state == "combo":
			_advance_combo(delta)
		return

	if _state != "combo":
		face_player(player)

	if not sees(player) and _state != "combo":
		_state = "chase"
		_set_hitbox(false)
		_play_idle()
		hold_home()
		return

	match _state:
		"chase":
			_play_idle()
			if _in_reach(player):
				_start_combo()
			else:
				walk_toward(player.global_position, speed)
		"combo":
			_advance_combo(delta)
		"recover":
			velocity = Vector2.ZERO
			_timer -= delta
			if _timer <= 0.0:
				_state = "chase"


func _in_reach(player) -> bool:
	var offset = player.global_position - global_position
	return absf(offset.x) < 210.0 and absf(offset.y) < 130.0


func _start_combo() -> void:
	_state = "combo"
	_combo_time = 0.0
	_window_frame = -1
	_hit_landed = false
	hit_lock = 0.5
	combo_knock_scale = 1.0
	velocity = Vector2.ZERO
	_set_hitbox(false)
	if _sprite == null:
		return
	_sprite.play("combo")


func _advance_combo(delta: float) -> void:
	_combo_time += delta
	_sync_hit_window()
	if not _hit_landed and _window_frame != -1:
		for area in $Hitbox.get_overlapping_areas():
			_try_hit(area)
	var lunge := 0.0
	if _window_frame == 2 or _window_frame == 5:
		lunge = 80.0
	elif _window_frame == 9 or (_sprite != null and _sprite.frame == 8):
		lunge = 140.0
	velocity = Vector2(facing() * lunge, 0.0)
	move_and_slide()
	_clamp_lane()
	if _combo_time >= COMBO_LENGTH:
		_finish_combo()


func _finish_combo() -> void:
	if _state != "combo":
		return
	_state = "recover"
	_timer = RECOVER_TIME
	_window_frame = -1
	hit_lock = 0.5
	combo_knock_scale = 1.0
	velocity = Vector2.ZERO
	_set_hitbox(false)
	_play_idle()


func _cancel_combo() -> void:
	_state = "chase"
	_window_frame = -1
	hit_lock = 0.5
	combo_knock_scale = 1.0
	_set_hitbox(false)
	_play_idle()


func _play_idle() -> void:
	if _sprite == null:
		return
	if _sprite.animation != "idle" or not _sprite.is_playing():
		_sprite.play("idle")


func _on_frame_changed() -> void:
	if _state == "combo":
		_sync_hit_window()


func _on_animation_finished() -> void:
	if _state == "combo" and _sprite != null and _sprite.animation == "combo":
		_finish_combo()


func _sync_hit_window() -> void:
	if _sprite == null or _sprite.animation != "combo":
		return
	var frame := _sprite.frame
	if not _HITS.has(frame):
		if _window_frame != -1:
			_window_frame = -1
			_set_hitbox(false)
		return
	if _window_frame == frame:
		return
	_window_frame = frame
	_hit_landed = false
	var spec: Dictionary = _HITS[frame]
	hit_lock = spec["lock"]
	combo_knock_scale = spec["knock"]
	var scale := _sprite.scale.x
	var shape := $Hitbox/CollisionShape2D as CollisionShape2D
	var rect := shape.shape as RectangleShape2D
	rect.size = Vector2(spec["w"], spec["h"]) * scale
	shape.position = Vector2(spec["reach"] * scale * facing(), spec["y"] * scale)
	shape.set_deferred("disabled", false)


func _set_hitbox(active: bool) -> void:
	if not active:
		_window_frame = -1
	var shape := get_node_or_null("Hitbox/CollisionShape2D") as CollisionShape2D
	if shape == null:
		return
	shape.set_deferred("disabled", not active)


func _place_body_boxes() -> void:
	var body := get_node_or_null("Sprite2D") as AnimatedSprite2D
	if body == null:
		return
	var scale := body.scale.x
	if scale <= 0.0:
		return
	var center := Vector2(
		((IDLE_MIN.x + IDLE_MAX.x) * 0.5 - CANVAS_CENTER) * scale,
		((IDLE_MIN.y + IDLE_MAX.y) * 0.5 - CANVAS_CENTER) * scale
	)
	center.x *= -facing()
	var hurt := get_node_or_null("Hurtbox/CollisionShape2D") as CollisionShape2D
	if hurt != null and hurt.shape is RectangleShape2D:
		var hurt_rect := hurt.shape as RectangleShape2D
		hurt_rect.size = Vector2(IDLE_MAX.x - IDLE_MIN.x, IDLE_MAX.y - IDLE_MIN.y) * scale * 0.9
		hurt.position = center
	var foot := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if foot != null:
		foot.position = Vector2(center.x, (IDLE_MAX.y - CANVAS_CENTER) * scale - 16.0)


func _on_hitbox_area_entered(area: Area2D) -> void:
	_try_hit(area)


func _try_hit(area: Area2D) -> void:
	if _hit_landed or _state != "combo" or _window_frame == -1:
		return
	var target: Node = area
	while target != null:
		if target.has_method("take_damage") and target != self:
			if target.get("is_dead") == true:
				_hit_landed = true
				return
			if target.get("is_invincible") == true:
				return
			target.take_damage(self, 1)
			_hit_landed = true
			return
		target = target.get_parent()


func _on_defeated() -> void:
	_set_hitbox(false)
	if _sprite != null:
		_sprite.pause()
