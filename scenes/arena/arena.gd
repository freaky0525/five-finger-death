extends Node2D

## Survival arena on the Japan map. Two screens wide, no scripted waves.
## Enemies spawn at random; spawn rate and roster get harsher over time.

const ROOM_W := 3840.0
const SPAWN_MARGIN := 220.0
const FIRST_SPAWN_DELAY := 1.2
const START_HEALS := 3
const HEAL_CHARGE_INTERVAL := 5.0
const SCOREBOARD_SCENE := preload("res://ui/arena_scoreboard.tscn")

@export var melee_scene: PackedScene
@export var shooter_scene: PackedScene
@export var rocket_scene: PackedScene
@export var summoner_scene: PackedScene

@export var start_interval := 2.4
@export var min_interval := 0.75
@export var start_max_alive := 2
@export var cap_max_alive := 8

@onready var player: CharacterBody2D = $Player
@onready var timer_label: Label = $CanvasLayer/TimerLabel

var _elapsed := 0.0
var _spawn_cd := FIRST_SPAWN_DELAY
var _heal_cd := HEAL_CHARGE_INTERVAL
var _alive: Array[Node] = []
var _game_over := false
var _scoreboard: CanvasLayer


func _ready() -> void:
	GameState.reset()
	GameState.apply_to_player(player)
	player.cigarettes = START_HEALS
	GameState.cigarettes = START_HEALS
	player.reload_on_death = false
	if not player.died.is_connected(_on_player_died):
		player.died.connect(_on_player_died)
	player.cigarettes_changed.emit(player.cigarettes)
	var finger_ui: Control = $CanvasLayer/FingerHealthUI
	if finger_ui.has_method("update_finger_ui"):
		finger_ui.update_finger_ui(player.current_health, player.max_health)
	var cigarette_ui: Control = $CanvasLayer/CigaretteUI
	if cigarette_ui.has_method("update_ui"):
		cigarette_ui.update_ui(player.cigarettes)
	if timer_label:
		UIFonts.apply(timer_label)
		_refresh_timer()


func _process(delta: float) -> void:
	if _game_over:
		return
	_elapsed += delta
	_refresh_timer()
	_prune_dead()
	_tick_heal_charges(delta)
	_spawn_cd -= delta
	if _spawn_cd > 0.0:
		return
	if _alive.size() >= _max_alive():
		_spawn_cd = 0.35
		return
	_spawn_one()
	_spawn_cd = _current_interval()


func _refresh_timer() -> void:
	if timer_label == null:
		return
	timer_label.text = ArenaScores.format_time(_elapsed)


func _on_player_died() -> void:
	if _game_over:
		return
	_game_over = true
	set_process(false)
	_refresh_timer()
	_freeze_world()
	_scoreboard = SCOREBOARD_SCENE.instantiate()
	add_child(_scoreboard)
	_scoreboard.open(_elapsed)
	get_tree().paused = true


func _freeze_world() -> void:
	for enemy in _alive:
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("set_physics_process"):
			enemy.set_physics_process(false)
		if enemy.has_method("set_process"):
			enemy.set_process(false)
		if "velocity" in enemy:
			enemy.velocity = Vector2.ZERO


func _tick_heal_charges(delta: float) -> void:
	_heal_cd -= delta
	if _heal_cd > 0.0:
		return
	_heal_cd = HEAL_CHARGE_INTERVAL
	if player != null and is_instance_valid(player) and player.has_method("add_cigarettes"):
		player.add_cigarettes(1)


func _current_interval() -> float:
	var t := clampf(_elapsed / 160.0, 0.0, 1.0)
	return lerpf(start_interval, min_interval, t)


func _max_alive() -> int:
	return mini(cap_max_alive, start_max_alive + int(_elapsed / 22.0))


func _spawn_one() -> void:
	var scene := _pick_scene()
	if scene == null:
		return
	var enemy := scene.instantiate()
	if not (enemy is Node2D):
		enemy.queue_free()
		return
	var spawn_pos := _pick_spawn_position()
	(enemy as Node2D).position = spawn_pos
	add_child(enemy)
	(enemy as Node2D).global_position = spawn_pos
	_alive.append(enemy)
	if enemy.has_signal("defeated"):
		enemy.defeated.connect(_on_enemy_defeated.bind(enemy), CONNECT_ONE_SHOT)


func _pick_scene() -> PackedScene:
	var pool: Array[PackedScene] = []
	if melee_scene:
		pool.append(melee_scene)
		if _elapsed < 18.0:
			return melee_scene
	if shooter_scene and _elapsed >= 16.0:
		pool.append(shooter_scene)
	if rocket_scene and _elapsed >= 40.0:
		pool.append(rocket_scene)
		if _elapsed >= 70.0:
			pool.append(rocket_scene)
	if summoner_scene and _elapsed >= 75.0:
		pool.append(summoner_scene)
	if pool.is_empty():
		return melee_scene
	return pool[randi() % pool.size()]


func _pick_spawn_position() -> Vector2:
	var player_x := player.global_position.x
	var side := -1.0 if randf() < 0.5 else 1.0
	var x := player_x + side * randf_range(720.0, 1180.0)
	if x < SPAWN_MARGIN or x > ROOM_W - SPAWN_MARGIN:
		x = player_x - side * randf_range(720.0, 1100.0)
	x = clampf(x, SPAWN_MARGIN, ROOM_W - SPAWN_MARGIN)
	var y := randf_range(40.0, 260.0)
	return Vector2(x, y)


func _on_enemy_defeated(enemy: Node) -> void:
	_alive.erase(enemy)


func _prune_dead() -> void:
	for i in range(_alive.size() - 1, -1, -1):
		if not is_instance_valid(_alive[i]):
			_alive.remove_at(i)
