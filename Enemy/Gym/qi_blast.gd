extends Area2D

const SPEED := 620.0
const MAX_DIST := 1500.0

var direction := Vector2.RIGHT
var _travel := 0.0
var _spent := false


func _ready() -> void:
	var body := $Sprite2D as Sprite2D
	if body.texture != null:
		var fitted := 120.0 / float(body.texture.get_height())
		body.scale = Vector2(fitted, fitted)


func _physics_process(delta: float) -> void:
	if _spent:
		return
	position += direction * SPEED * delta
	_travel += SPEED * delta
	if _travel >= MAX_DIST:
		queue_free()


func _on_area_entered(area: Area2D) -> void:
	if _spent:
		return
	var target: Node = area
	while target != null:
		if target.has_method("take_damage"):
			_spent = true
			target.take_damage(self)
			queue_free()
			return
		target = target.get_parent()
