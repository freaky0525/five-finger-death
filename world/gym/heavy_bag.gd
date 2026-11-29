@tool
extends Node2D

## Origin is the bottom of the bag at rest. Drag this node to move the bag.
## The chain ends rope_length pixels above the origin.

const HIT_SPEED := 1.4
const MAX_ANGLE := 1.02

@export var bag_texture: Texture2D:
	set(value):
		bag_texture = value
		if is_node_ready():
			_layout()

@export var rope_length := 520.0:
	set(value):
		rope_length = maxf(value, 40.0)
		if is_node_ready():
			_layout()

@export var phase := 0.0

var _angle := 0.0
var _vel := 0.0
var _time := 0.0
var _hit_cd := 0.0
var _clack_cd := 0.0
var _radius := 80.0
var _rest_scale := Vector2.ONE

var _swing: Node2D
var _sprite: Sprite2D
var _blocker: AnimatableBody2D
var _push: Area2D
var _strike: Area2D
var _thud: AudioStreamPlayer
var _flash_tween: Tween


func _ready() -> void:
	_layout()
	if Engine.is_editor_hint():
		return
	add_to_group("heavy_bag")
	if _sprite == null:
		return
	_leather_area(_sprite, 16, 0, false)
	_strike = _leather_area(_sprite, 32, 24, true)

	_blocker = AnimatableBody2D.new()
	_blocker.collision_layer = 1
	_blocker.collision_mask = 0
	_blocker.sync_to_physics = false
	var block_shape := CollisionShape2D.new()
	var block_rect := RectangleShape2D.new()
	block_rect.size = Vector2(maxf(120.0, _radius * 1.7), 120.0)
	block_shape.shape = block_rect
	_blocker.add_child(block_shape)
	add_child(_blocker)

	_push = Area2D.new()
	_push.collision_layer = 0
	_push.collision_mask = 2
	_push.monitoring = true
	_push.monitorable = false
	var push_shape := CollisionShape2D.new()
	var push_rect := RectangleShape2D.new()
	push_rect.size = block_rect.size + Vector2(36, 20)
	push_shape.shape = push_rect
	_push.add_child(push_shape)
	add_child(_push)

	_thud = AudioStreamPlayer.new()
	_thud.stream = _make_thud()
	_thud.volume_db = -5.0
	add_child(_thud)


func foot_global() -> Vector2:
	return global_position + Vector2(
		sin(_angle) * rope_length,
		-rope_length * (1.0 - cos(_angle))
	)


func take_damage(attacker) -> void:
	var dir := 1.0
	if attacker is Node2D:
		dir = signf(global_position.x - (attacker as Node2D).global_position.x)
		if dir == 0.0:
			dir = 1.0
	_vel = clampf(_vel + dir * 2.7, -4.2, 4.2)
	_hit_cd = maxf(_hit_cd, 0.2)
	_flash()
	_play_thud(randf_range(0.94, 1.14))


func _layout() -> void:
	if bag_texture == null:
		return
	var pivot := get_node_or_null("Pivot") as Node2D
	if pivot == null:
		pivot = Node2D.new()
		pivot.name = "Pivot"
		add_child(pivot)
	_swing = pivot.get_node_or_null("Swing") as Node2D
	if _swing == null:
		_swing = Node2D.new()
		_swing.name = "Swing"
		pivot.add_child(_swing)
	_sprite = _swing.get_node_or_null("Sprite2D") as Sprite2D
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "Sprite2D"
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_swing.add_child(_sprite)
	var fit := rope_length / bag_texture.get_height()
	_rest_scale = Vector2(fit, fit)
	_radius = bag_texture.get_width() * fit * 0.48
	pivot.position = Vector2(0, -rope_length)
	_sprite.texture = bag_texture
	_sprite.scale = _rest_scale
	_sprite.position = Vector2(0, rope_length * 0.5)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or _sprite == null or _blocker == null:
		return
	_time += delta
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	_clack_cd = maxf(_clack_cd - delta, 0.0)
	var accel := -sin(_angle) * 8.2 - _vel * 1.02
	accel += sin(_time * 0.75 + phase) * 0.28
	_vel = clampf(_vel + accel * delta, -4.2, 4.2)
	_angle += _vel * delta
	if absf(_angle) > MAX_ANGLE:
		_angle = clampf(_angle, -MAX_ANGLE, MAX_ANGLE)
		_vel *= 0.35
	_swing.rotation = _angle
	_swing.force_update_transform()
	var foot := foot_global()
	_blocker.global_position = foot
	_blocker.global_rotation = 0.0
	_push.global_position = foot
	_push.global_rotation = 0.0
	_blocker.force_update_transform()
	_shove_player(delta)
	_bounce_neighbors()
	_strike_player()
	queue_redraw()


func _draw() -> void:
	var foot := Vector2(sin(_angle) * rope_length * 0.95, 10.0)
	var pts := PackedVector2Array()
	for i in 14:
		var a := TAU * float(i) / 14.0
		pts.append(foot + Vector2(cos(a) * _radius * 0.9, sin(a) * 16.0))
	draw_colored_polygon(pts, Color(0, 0, 0, 0.24))


func _shove_player(delta: float) -> void:
	var foot := foot_global()
	for body in _push.get_overlapping_bodies():
		if not body.is_in_group("player"):
			continue
		var dx: float = body.global_position.x - foot.x
		var side := signf(dx)
		if side == 0.0:
			side = 1.0
		var pressing: bool = body.velocity.x * side < -30.0 or absf(dx) < _radius
		if pressing:
			_vel = clampf(_vel - side * 5.4 * delta, -4.2, 4.2)


func _bounce_neighbors() -> void:
	var mine := foot_global()
	for node in get_tree().get_nodes_in_group("heavy_bag"):
		if node == self or node.get_instance_id() < get_instance_id():
			continue
		if not node.has_method("foot_global"):
			continue
		var other: Vector2 = node.foot_global()
		if absf(other.y - mine.y) > 170.0:
			continue
		var dx := other.x - mine.x
		var min_d: float = _radius + node._radius
		var gap := min_d - absf(dx)
		if gap <= 0.0:
			continue
		var side := signf(dx) if dx != 0.0 else 1.0
		var push := gap / min_d * 7.0 * get_physics_process_delta_time()
		_vel = clampf(_vel - side * push, -4.2, 4.2)
		node._vel = clampf(node._vel + side * push, -4.2, 4.2)
		if _clack_cd <= 0.0 and absf(_vel - node._vel) > 1.8:
			_play_thud(0.82)
			_clack_cd = 0.18


func _strike_player() -> void:
	if _hit_cd > 0.0 or absf(_vel) < HIT_SPEED:
		return
	var foot := foot_global()
	var moving_right := _vel > 0.0
	for area in _strike.get_overlapping_areas():
		var node: Node = area
		while node != null and node != self:
			if node is CharacterBody2D and node.has_method("take_damage"):
				var dx: float = node.global_position.x - foot.x
				var in_front := (moving_right and dx > -30.0) or (not moving_right and dx < 30.0)
				var victim := node.is_in_group("player") or node.is_in_group("level_entity")
				if in_front and victim:
					if node.is_in_group("player"):
						node.take_damage(self, 1)
					else:
						node.take_damage(self)
					_vel *= 0.5
					_hit_cd = 0.85
					return
				break
			node = node.get_parent()


func _leather_area(parent: Node2D, layer: int, mask: int, watch: bool) -> Area2D:
	var area := Area2D.new()
	area.collision_layer = layer
	area.collision_mask = mask
	area.monitoring = watch
	area.monitorable = layer == 16
	var shape_node := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	var tex := bag_texture.get_size()
	rect.size = Vector2(tex.x * 0.82, tex.y * 0.58)
	shape_node.position = Vector2(0, tex.y * 0.2)
	shape_node.shape = rect
	area.add_child(shape_node)
	parent.add_child(area)
	return area


func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_sprite.scale = _rest_scale * Vector2(1.08, 0.93)
	_sprite.modulate = Color(1.4, 1.4, 1.4)
	_flash_tween = create_tween()
	_flash_tween.set_parallel(true)
	_flash_tween.tween_property(_sprite, "scale", _rest_scale, 0.16)
	_flash_tween.tween_property(_sprite, "modulate", Color.WHITE, 0.12)


func _play_thud(pitch: float) -> void:
	if _thud == null:
		return
	_thud.pitch_scale = pitch
	_thud.play()


func _make_thud() -> AudioStreamWAV:
	var mix := 22050
	var count := int(0.15 * float(mix))
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / float(mix)
		var env := exp(-t * 26.0)
		var sample := sin(t * TAU * 46.0) * env
		sample += sin(t * TAU * 91.0) * env * 0.35
		sample += (randf() * 2.0 - 1.0) * env * 0.16
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 28000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix
	stream.stereo = false
	stream.data = data
	return stream
