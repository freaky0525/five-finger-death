@tool
extends "res://Enemy/Gym/gym_fighter.gd"

## Pull-palm master. Art faces left. Idle 1.75s.
## Charge 0.67s, suction 0.67s with the airflow, recover 0.5s. One shot, 1.83s.
## The airflow and the hand share one canvas, so they use the same origin and scale.

const CHARGE_TIME := 0.666667
const PULL_TIME := 0.666667
const RECOVER_TIME := 0.5
const COOLDOWN := 0.75
const PULL_SPEED := 540.0
const IDLE_OPAQUE_H := 417.0
const PALM_OFFSET := Vector2(152, 58)
const WIND_NEAR := 28.0
const WIND_FAR := 1520.0
const HAND_MIN := Vector2(390, 60)
const HAND_SIZE := Vector2(339, 417)

var _state := "idle"
var _state_time := 0.0
var _attack_cd := 0.35
var _sprite: AnimatedSprite2D
var _fx: AnimatedSprite2D


func _ready() -> void:
	_sprite = get_node_or_null("Sprite2D") as AnimatedSprite2D
	_fx = get_node_or_null("PullFx") as AnimatedSprite2D
	super._ready()
	process_priority = -1
	if Engine.is_editor_hint():
		return
	if _sprite != null and not _sprite.animation_finished.is_connected(_on_animation_finished):
		_sprite.animation_finished.connect(_on_animation_finished)
	_hide_fx()
	_play("idle")


func _fit_sprite() -> void:
	var body := get_node_or_null("Sprite2D") as AnimatedSprite2D
	if body == null or body.sprite_frames == null:
		return
	var fitted := BODY_HEIGHT / IDLE_OPAQUE_H
	body.scale = Vector2(fitted, fitted)
	body.position = Vector2.ZERO
	var fx := get_node_or_null("PullFx") as AnimatedSprite2D
	if fx != null:
		fx.scale = body.scale
		fx.position = Vector2.ZERO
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
	var flip = player.global_position.x > global_position.x
	body.flip_h = flip
	var fx := get_node_or_null("PullFx") as CanvasItem
	if fx != null:
		fx.flip_h = flip
	_place_body_boxes()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	var player = _player()

	if tick_hurt(delta):
		_cancel_attack()
		return
	if player == null:
		_cancel_attack()
		velocity = Vector2.ZERO
		return

	if _state != "idle":
		_advance_attack(delta, player)
		return

	face_player(player)
	if not sees(player):
		_release_pull(player)
		if global_position.distance_to(_home) > 16.0:
			_play("idle")
			hold_home()
		else:
			_play("idle")
			velocity = Vector2.ZERO
		return

	var along := _along(player)
	var far := WIND_FAR * _hand_scale()
	if along <= far and along > -40.0:
		if not _depth_ok(player):
			_play("idle")
			walk_toward(Vector2(global_position.x, player.global_position.y), speed)
			return
		velocity = Vector2.ZERO
		_play("idle")
		if _attack_cd <= 0.0:
			_start_charge()
		return

	_play("idle")
	walk_toward(_anchor_for(player), speed)


func _advance_attack(delta: float, player) -> void:
	_state_time += delta
	velocity = Vector2.ZERO
	match _state:
		"charge":
			if _state_time >= CHARGE_TIME:
				_start_pull()
		"pull":
			_apply_pull(player)
			if _state_time >= PULL_TIME:
				_start_recover()
		"recover":
			_release_pull(player)
			if _state_time >= RECOVER_TIME:
				_finish_attack()


func _start_charge() -> void:
	_state = "charge"
	_state_time = 0.0
	velocity = Vector2.ZERO
	_hide_fx()
	_play("charge")


func _start_pull() -> void:
	if _state == "pull":
		return
	_state = "pull"
	_state_time = 0.0
	velocity = Vector2.ZERO
	_play("pull")
	_show_fx()


func _start_recover() -> void:
	if _state == "recover" or _state == "idle":
		return
	_state = "recover"
	_state_time = 0.0
	velocity = Vector2.ZERO
	_hide_fx()
	var player = _player()
	if player != null:
		_release_pull(player)
	_play("recover")


func _finish_attack() -> void:
	if _state == "idle":
		return
	_state = "idle"
	_state_time = 0.0
	_attack_cd = COOLDOWN
	_hide_fx()
	var player = _player()
	if player != null:
		_release_pull(player)
	_play("idle")


func _cancel_attack() -> void:
	var casting := _state != "idle"
	_state = "idle"
	_state_time = 0.0
	_hide_fx()
	var player = _player()
	if player != null:
		_release_pull(player)
	if casting:
		_attack_cd = 0.45
		_play("idle")


func _apply_pull(player) -> void:
	if not _can_pull(player):
		_release_pull(player)
		return
	var palm := _palm_global()
	var to_palm = palm - player.global_position
	var arrive := 36.0 * _hand_scale()
	if to_palm.length() <= arrive:
		player.pull_velocity = Vector2.ZERO
	else:
		player.pull_velocity = to_palm.normalized() * PULL_SPEED
	player.pull_active = true


func _release_pull(player) -> void:
	player.pull_active = false
	player.pull_velocity = Vector2.ZERO


func _can_pull(player) -> bool:
	if player == null or player.is_dead or player.is_grabbed or player.menu_locked:
		return false
	var dash = player.get_node_or_null("DashComponent")
	if dash != null and dash.is_dashing:
		return false
	var shield = player.get_node_or_null("ShieldComponent")
	if shield != null and shield.is_defending:
		return false
	return _in_wind(player)


func _along(player) -> float:
	var palm := _palm_global()
	return (player.global_position.x - palm.x) * facing()


func _depth_ok(player) -> bool:
	return absf(player.global_position.y - global_position.y) < 150.0


func _in_wind(player) -> bool:
	var along := _along(player)
	var s := _hand_scale()
	if along < WIND_NEAR * s or along > WIND_FAR * s:
		return false
	return _depth_ok(player)


func _anchor_for(player) -> Vector2:
	var s := _hand_scale()
	var face := facing()
	var palm_x := -face * PALM_OFFSET.x * s
	var desired_x := palm_x + face * (WIND_FAR - 40.0) * s
	var px = player.global_position.x
	var py = player.global_position.y
	return Vector2(px - desired_x, py)


func _palm_global() -> Vector2:
	var local := PALM_OFFSET * _hand_scale()
	var body := get_node_or_null("Sprite2D") as CanvasItem
	if body != null and body.flip_h:
		local.x = -local.x
	return global_position + local


func _hand_scale() -> float:
	if _sprite == null:
		return 1.0
	return _sprite.scale.x


func _play(anim_name: String) -> void:
	if _sprite == null:
		return
	if _sprite.animation == anim_name and _sprite.is_playing():
		return
	_sprite.play(anim_name)


func _show_fx() -> void:
	if _fx == null or _sprite == null:
		return
	_fx.flip_h = _sprite.flip_h
	_fx.visible = true
	_fx.play("pull")


func _hide_fx() -> void:
	if _fx == null:
		return
	_fx.visible = false
	_fx.stop()


func _on_animation_finished() -> void:
	if _sprite == null:
		return
	if _sprite.animation == "charge" and _state == "charge":
		_start_pull()
	elif _sprite.animation == "recover" and _state == "recover":
		_finish_attack()


func _place_body_boxes() -> void:
	var body := get_node_or_null("Sprite2D") as AnimatedSprite2D
	if body == null:
		return
	var scale := body.scale.x
	if scale <= 0.0:
		return
	var center := (HAND_MIN + HAND_SIZE * 0.5 - Vector2(384, 256)) * scale
	center.x *= -facing()
	var hurt := get_node_or_null("Hurtbox/CollisionShape2D") as CollisionShape2D
	if hurt != null and hurt.shape is RectangleShape2D:
		var hurt_rect := hurt.shape as RectangleShape2D
		hurt_rect.size = HAND_SIZE * scale
		hurt.position = center
	var foot := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if foot != null:
		var bottom := (HAND_MIN.y + HAND_SIZE.y - 256.0) * scale
		foot.position = Vector2(center.x, bottom - 16.0)


func _on_defeated() -> void:
	_hide_fx()
	var player = _player()
	if player != null:
		_release_pull(player)
	if _sprite != null:
		_sprite.pause()
	if _fx != null:
		_fx.pause()
