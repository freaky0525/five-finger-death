extends CharacterBody2D

signal defeated

@export var health := 2
@export var speed := 425.0
@export var attack_reach := 200.0
@export var idle_texture: Texture2D
@export var attack_texture: Texture2D

const PUNCH_X := 145.0
const LAWN_TOP := 520.0
const LAWN_BOTTOM := 700.0

@onready var player: CharacterBody2D = get_tree().get_first_node_in_group("player") as CharacterBody2D
@onready var sprite: Sprite2D = $Sprite2D
@onready var punch_area: Area2D = $PunchHitbox

var is_hit := false
var _slot := 0
var _punching := false
var _punch_ready := true
var _hit_landed := false


func _ready() -> void:
	add_to_group("level_entity")
	add_to_group("wood_melee")
	_slot = get_tree().get_nodes_in_group("wood_melee").size() - 1
	if idle_texture:
		sprite.texture = idle_texture
	punch_area.monitoring = false
	punch_area.area_entered.connect(_on_punch_area_entered)


func _physics_process(delta: float) -> void:
	if not is_inside_tree() or player == null or health <= 0:
		return

	var face_left := player.global_position.x < global_position.x
	sprite.flip_h = face_left
	if not _punching:
		punch_area.position.x = PUNCH_X * (-1.0 if face_left else 1.0)

	if is_hit:
		velocity = velocity.move_toward(Vector2.ZERO, speed * delta)
		move_and_slide()
		global_position.y = clampf(global_position.y, LAWN_TOP, LAWN_BOTTOM)
		return

	var dist := global_position.distance_to(player.global_position)
	if dist > attack_reach and not _punching:
		var goal := player.global_position
		goal.x += 150.0 if face_left else -150.0
		goal.y += float(_slot % 3 - 1) * 40.0
		goal.y = clampf(goal.y, 540.0, 680.0)
		velocity = global_position.direction_to(goal) * speed
		move_and_slide()
	else:
		velocity = Vector2.ZERO
		if _punch_ready and not _punching and dist <= attack_reach:
			_punch_ready = false
			_begin_punch()

	global_position.y = clampf(global_position.y, LAWN_TOP, LAWN_BOTTOM)


func _begin_punch() -> void:
	_punching = true
	_hit_landed = false
	if attack_texture:
		sprite.texture = attack_texture
	var face_left := player != null and player.global_position.x < global_position.x
	sprite.flip_h = face_left
	punch_area.position.x = PUNCH_X * (-1.0 if face_left else 1.0)
	punch_area.monitoring = true
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	for area in punch_area.get_overlapping_areas():
		_try_damage(area)
	await get_tree().create_timer(0.2).timeout
	if not is_inside_tree():
		return
	punch_area.monitoring = false
	if health > 0 and idle_texture:
		sprite.texture = idle_texture
	_punching = false
	await get_tree().create_timer(0.35).timeout
	if is_inside_tree() and health > 0:
		_punch_ready = true


func _on_punch_area_entered(area: Area2D) -> void:
	_try_damage(area)


func _try_damage(area: Area2D) -> void:
	if _hit_landed or not _punching:
		return
	var target: Node = area
	while target != null and target != self:
		if target.has_method("take_damage"):
			_hit_landed = true
			target.take_damage(self)
			return
		target = target.get_parent()


func take_damage(attacker) -> void:
	if is_hit or health <= 0:
		return
	health -= 1
	if health <= 0:
		die()
		return
	is_hit = true
	modulate = Color.RED
	var knock := 1.0
	if attacker is Node2D:
		knock = signf(global_position.x - (attacker as Node2D).global_position.x)
		if knock == 0.0:
			knock = 1.0
	velocity = Vector2(knock * 650.0, -80.0)
	await get_tree().create_timer(0.4).timeout
	if health > 0 and is_inside_tree():
		is_hit = false
		modulate = Color.WHITE


func die() -> void:
	defeated.emit()
	health = 0
	set_physics_process(false)
	punch_area.monitoring = false
	modulate = Color(10, 10, 10, 1)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.5)
	tween.finished.connect(queue_free)
