extends Node

# Segments auto-split from asset/audio/sfx.ogg (x = start sec, y = duration sec).
const ATTACK_CLIPS: Array[Vector2] = [
	Vector2(0.0000, 0.20),
	Vector2(0.5061, 0.17),
	Vector2(1.0144, 0.18),
	Vector2(1.3182, 0.18),
	Vector2(2.4682, 0.20),
	Vector2(3.5903, 0.20),
	Vector2(4.7608, 0.19),
	Vector2(5.8035, 0.18),
	Vector2(6.8566, 0.23),
	Vector2(7.9450, 0.20),
	Vector2(8.9822, 0.19),
	Vector2(9.9938, 0.17),
	Vector2(11.0570, 0.18),
	Vector2(12.0198, 0.21),
	Vector2(13.0171, 0.22),
	Vector2(13.9394, 0.18),
	Vector2(14.9821, 0.19),
	Vector2(15.9850, 0.20),
	Vector2(16.9175, 0.19),
	Vector2(17.8682, 0.18),
	Vector2(18.9105, 0.20),
]

@onready var player = get_parent()
@onready var hitbox_area = $"../PunchHitbox"
@onready var hitbox_shape = $"../PunchHitbox/CollisionShape2D"
@onready var sprite = $"../Sprite2D"
@onready var attack_sfx: AudioStreamPlayer = $"../AttackSfx"

@export var randomize_attack_sfx := true ## 每次攻擊從 sfx.ogg 隨機抽一段
@export_range(0.0, 0.2, 0.01) var attack_sfx_pitch_jitter := 0.04 ## 額外一點音高隨機（0 = 關閉）

var is_attacking = false
var _sfx_token := 0
var _last_clip := -1

func _process(_delta):
	if player.menu_locked:
		return

	if Input.is_action_just_pressed("punch") and not is_attacking:
		punch()

func punch():
	is_attacking = true
	_play_attack_sfx()

	# Flip the hitbox based on where the player is looking
	if sprite.flip_h:
		hitbox_area.position.x = -abs(hitbox_area.position.x)
	else:
		hitbox_area.position.x = abs(hitbox_area.position.x)

	# Enable the hitbox
	hitbox_shape.disabled = false

	# Wait for a short duration (the length of the punch)
	await get_tree().create_timer(0.2).timeout

	# Disable the hitbox
	hitbox_shape.disabled = true
	is_attacking = false


func _play_attack_sfx() -> void:
	if attack_sfx == null or attack_sfx.stream == null:
		return

	var clip := _pick_attack_clip()
	_sfx_token += 1
	var token := _sfx_token
	attack_sfx.stop()
	if attack_sfx_pitch_jitter > 0.0:
		attack_sfx.pitch_scale = randf_range(1.0 - attack_sfx_pitch_jitter, 1.0 + attack_sfx_pitch_jitter)
	else:
		attack_sfx.pitch_scale = 1.0
	attack_sfx.play(clip.x)
	await get_tree().create_timer(clip.y).timeout
	if token == _sfx_token and attack_sfx.playing:
		attack_sfx.stop()


func _pick_attack_clip() -> Vector2:
	if not randomize_attack_sfx or ATTACK_CLIPS.is_empty():
		return Vector2(0.0, 0.22)
	if ATTACK_CLIPS.size() == 1:
		_last_clip = 0
		return ATTACK_CLIPS[0]

	var index := randi() % ATTACK_CLIPS.size()
	# Avoid playing the exact same Vital take twice in a row.
	if index == _last_clip:
		index = (index + 1 + randi() % (ATTACK_CLIPS.size() - 1)) % ATTACK_CLIPS.size()
	_last_clip = index
	return ATTACK_CLIPS[index]

# THIS IS THE KEY: 
# Go to your PunchHitbox in the Editor -> Node Tab -> Signals 
# Connect 'area_entered' to this function below:
func _on_punch_hitbox_area_entered(area):
	
	var current_node = area
	while current_node != null:
		if current_node.has_method("take_damage"):
			current_node.take_damage(player)
			return # Stop searching once we hit the enemy
		current_node = current_node.get_parent()
