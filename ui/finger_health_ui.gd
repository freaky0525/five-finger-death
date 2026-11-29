extends Control

const TRANSITION_FPS := 12.0
const ART_MAX_HP := 5

const _LEGACY_NODES := ["Palm", "Thumb", "Index", "Middle", "Ring", "Pinky"]

@export var player: Node

var _hand: TextureRect
var _shown_hp := -1
var _target_hp := -1
var _animating := false
var _textures := {}


func _ready() -> void:
	add_to_group("finger_health_ui")
	mouse_filter = MOUSE_FILTER_IGNORE
	_remove_legacy_nodes()
	_hand = _ensure_hand()
	call_deferred("_setup_player")


func _remove_legacy_nodes() -> void:
	for node_name in _LEGACY_NODES:
		var legacy := get_node_or_null(NodePath(node_name))
		if legacy:
			legacy.queue_free()


func _ensure_hand() -> TextureRect:
	var hand := get_node_or_null("Hand") as TextureRect
	if hand == null:
		hand = TextureRect.new()
		hand.name = "Hand"
		add_child(hand)
	hand.mouse_filter = MOUSE_FILTER_IGNORE
	hand.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hand.grow_horizontal = GROW_DIRECTION_BOTH
	hand.grow_vertical = GROW_DIRECTION_BOTH
	hand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hand.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return hand


func _setup_player() -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player")

	if player == null:
		push_warning("FingerHealthUI: Player is not assigned.")
		_shown_hp = ART_MAX_HP
		_target_hp = ART_MAX_HP
		_show_state(ART_MAX_HP)
		return

	if not player.health_changed.is_connected(update_finger_ui):
		player.health_changed.connect(update_finger_ui)

	update_finger_ui(player.current_health, player.max_health)


func update_finger_ui(current_health: int, max_health: int) -> void:
	var hp := _to_art_hp(current_health, max_health)
	_target_hp = hp
	if _shown_hp < 0:
		_shown_hp = hp
		_show_state(hp)
		return
	if not _animating and _shown_hp != _target_hp:
		_animate()


func _to_art_hp(current_health: int, max_health: int) -> int:
	if max_health <= ART_MAX_HP:
		return clampi(current_health, 0, ART_MAX_HP)
	if current_health <= 0:
		return 0
	if current_health >= max_health:
		return ART_MAX_HP
	return clampi(int(round(float(current_health) / float(max_health) * float(ART_MAX_HP))), 0, ART_MAX_HP)


func _show_state(hp: int) -> void:
	var texture := _load_texture("res://asset/ui/health/hand/states/hp_%d.png" % hp)
	if texture:
		_hand.texture = texture


func _transition_frames(from_hp: int, to_hp: int) -> Array[Texture2D]:
	var frames: Array[Texture2D] = []
	var high := maxi(from_hp, to_hp)
	var low := mini(from_hp, to_hp)
	if high - low != 1 or high < 1 or high > ART_MAX_HP:
		return frames

	var order: Array[int] = [0, 1, 2, 3]
	if from_hp < to_hp:
		order = [3, 2, 1, 0]
	for index in order:
		var path := "res://asset/ui/health/hand/transitions/hp_%d_to_%d/%02d.png" % [high, low, index]
		var texture := _load_texture(path)
		if texture:
			frames.append(texture)
	return frames


func _load_texture(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path]
	var texture := load(path) as Texture2D
	if texture == null:
		push_warning("FingerHealthUI missing %s" % path)
		return null
	_textures[path] = texture
	return texture


func _animate() -> void:
	if _animating:
		return
	_animating = true
	var interval := 1.0 / TRANSITION_FPS
	while is_inside_tree() and _shown_hp != _target_hp:
		var step := -1 if _target_hp < _shown_hp else 1
		var next_hp := _shown_hp + step
		var frames := _transition_frames(_shown_hp, next_hp)
		if frames.is_empty():
			_shown_hp = _target_hp
			_show_state(_shown_hp)
			break
		for i in frames.size():
			if not is_inside_tree():
				return
			_hand.texture = frames[i]
			if i < frames.size() - 1:
				await get_tree().create_timer(interval).timeout
		_shown_hp = next_hp
	_animating = false
