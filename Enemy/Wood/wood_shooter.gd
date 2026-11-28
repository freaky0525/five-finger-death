extends "res://Enemy/Shooter/enemy_shooter.gd"

const LAWN_TOP := 520.0
const LAWN_BOTTOM := 700.0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if health <= 0 or is_stationary:
		return
	global_position.y = clampf(global_position.y, LAWN_TOP, LAWN_BOTTOM)
