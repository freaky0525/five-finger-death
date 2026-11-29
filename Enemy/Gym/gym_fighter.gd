@tool
extends CharacterBody2D

const BODY_HEIGHT := 270.0
const LANE_MIN_Y := 520.0
const LANE_MAX_Y := 680.0
const ROOM_MIN_X := 180.0
const ROOM_MAX_X := 7500.0

@export var health := 3
@export var speed := 200.0
@export var aggro_range := 800.0

var is_hit := false
var _home := Vector2.ZERO


func _ready() -> void:
	_fit_sprite()
	if Engine.is_editor_hint():
		return
	add_to_group("level_entity")
	_home = global_position


func _fit_sprite() -> void:
	var body := get_node_or_null("Sprite2D") as Sprite2D
	if body == null or body.texture == null:
		return
	var tex_h := float(body.texture.get_height())
	if tex_h < 1.0:
		return
	var fitted := BODY_HEIGHT / tex_h
	body.scale = Vector2(fitted, fitted)
	body.position = Vector2.ZERO


func _player():
	return get_tree().get_first_node_in_group("player")


func facing() -> float:
	return -1.0 if $Sprite2D.flip_h else 1.0


func face_player(player) -> void:
	$Sprite2D.flip_h = player.global_position.x < global_position.x


func sees(player) -> bool:
	return global_position.distance_to(player.global_position) <= aggro_range


func can_hit(player) -> bool:
	if player == null:
		return false
	if player.is_dead or player.is_invincible or player.is_grabbed:
		return false
	var dash = player.get_node_or_null("DashComponent")
	if dash != null and dash.is_dashing:
		return false
	var shield = player.get_node_or_null("ShieldComponent")
	if shield != null and shield.is_defending:
		return false
	return true


func tick_hurt(delta: float) -> bool:
	if not is_hit:
		return false
	velocity = velocity.move_toward(Vector2.ZERO, 1400.0 * delta)
	move_and_slide()
	_clamp_lane()
	return true


func walk_toward(target: Vector2, move_speed: float) -> void:
	var offset := target - global_position
	if offset.length() < 10.0:
		velocity = Vector2.ZERO
	else:
		velocity = offset.normalized() * move_speed
	move_and_slide()
	_clamp_lane()


func hold_home() -> void:
	walk_toward(_home, speed * 0.65)


func _clamp_lane() -> void:
	global_position.x = clampf(global_position.x, ROOM_MIN_X, ROOM_MAX_X)
	global_position.y = clampf(global_position.y, LANE_MIN_Y, LANE_MAX_Y)


func take_damage(attacker) -> void:
	if Engine.is_editor_hint() or is_hit or health <= 0:
		return
	health -= 1
	if health <= 0:
		die()
		return
	is_hit = true
	modulate = Color(1.0, 0.45, 0.45)
	var knock := 1.0
	if attacker is Node2D:
		knock = signf(global_position.x - attacker.global_position.x)
		if knock == 0.0:
			knock = facing()
	velocity = Vector2(knock * 720.0, 0.0)
	await get_tree().create_timer(0.34).timeout
	if health > 0 and is_instance_valid(self):
		is_hit = false
		modulate = Color.WHITE


func die() -> void:
	health = 0
	is_hit = true
	set_physics_process(false)
	_on_defeated()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.35)
	tween.finished.connect(queue_free)


func _on_defeated() -> void:
	pass
