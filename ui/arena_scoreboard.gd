extends CanvasLayer

signal finished(action: String)

const MAIN_MENU_PATH := "res://scenes/menu/main_menu.tscn"
const TITLE_FONT := preload("res://asset/fonts/BlackCasper.ttf")
const BODY_FONT := preload("res://asset/fonts/MonsterRockerDEMO.otf")
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ "

enum Phase { INTRO, ENTER_NAME, BOARD, DONE }

var _phase := Phase.INTRO
var _time_ms := 0
var _is_high_score := false
var _rank := -1
var _initials := ["A", "A", "A"]
var _slot := 0
var _blink_on := true
var _blink_t := 0.0
var _action_index := 0
var _submitted := false

@onready var dim: ColorRect = $Dim
@onready var title_label: Label = $Center/Panel/VBox/Title
@onready var subtitle_label: Label = $Center/Panel/VBox/Subtitle
@onready var time_label: Label = $Center/Panel/VBox/TimeLabel
@onready var prompt_label: Label = $Center/Panel/VBox/Prompt
@onready var name_row: HBoxContainer = $Center/Panel/VBox/NameRow
@onready var letter_0: Label = $Center/Panel/VBox/NameRow/Letter0
@onready var letter_1: Label = $Center/Panel/VBox/NameRow/Letter1
@onready var letter_2: Label = $Center/Panel/VBox/NameRow/Letter2
@onready var board_label: Label = $Center/Panel/VBox/Board
@onready var hint_label: Label = $Center/Panel/VBox/Hint
@onready var actions: HBoxContainer = $Center/Panel/VBox/Actions
@onready var retry_button: Button = $Center/Panel/VBox/Actions/Retry
@onready var menu_button: Button = $Center/Panel/VBox/Actions/Menu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	layer = 120
	visible = false
	add_to_group("arena_scoreboard")
	_style_ui()
	retry_button.set_meta("base_text", "RETRY")
	menu_button.set_meta("base_text", "MENU")
	retry_button.pressed.connect(_choose.bind("retry"))
	menu_button.pressed.connect(_choose.bind("menu"))
	retry_button.focus_mode = Control.FOCUS_ALL
	menu_button.focus_mode = Control.FOCUS_ALL


func open(survival_seconds: float) -> void:
	_time_ms = ArenaScores.time_to_ms(survival_seconds)
	_is_high_score = ArenaScores.qualifies(_time_ms)
	_rank = -1
	_submitted = false
	_slot = 0
	_initials = ["A", "A", "A"]
	_action_index = 0
	_blink_on = true
	_blink_t = 0.0
	visible = true
	time_label.text = ArenaScores.format_time(survival_seconds)
	actions.visible = false
	name_row.visible = false
	board_label.visible = false
	prompt_label.visible = true
	if _is_high_score:
		_phase = Phase.ENTER_NAME
		title_label.text = "HIGH SCORE"
		subtitle_label.text = "SURVIVED"
		prompt_label.text = "ENTER YOUR NAME"
		hint_label.text = "UP / DOWN  CHANGE   LEFT / RIGHT  MOVE   ENTER  CONFIRM"
		name_row.visible = true
		_refresh_letters()
	else:
		_phase = Phase.BOARD
		title_label.text = "GAME OVER"
		subtitle_label.text = "SURVIVED"
		prompt_label.text = "NO HIGH SCORE"
		hint_label.text = "LEFT / RIGHT  SELECT   ENTER  CONFIRM"
		_show_board()


func _style_ui() -> void:
	for label in [title_label, subtitle_label, time_label, prompt_label, board_label, hint_label, letter_0, letter_1, letter_2]:
		label.add_theme_font_override("font", BODY_FONT if label != title_label else TITLE_FONT)
	title_label.add_theme_font_override("font", TITLE_FONT)
	retry_button.add_theme_font_override("font", BODY_FONT)
	menu_button.add_theme_font_override("font", BODY_FONT)


func _process(delta: float) -> void:
	if not visible:
		return
	_blink_t += delta
	if _blink_t >= 0.35:
		_blink_t = 0.0
		_blink_on = not _blink_on
		if _phase == Phase.ENTER_NAME:
			_refresh_letters()
		elif _phase == Phase.BOARD:
			_refresh_actions()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _phase == Phase.DONE:
		return
	if _phase == Phase.ENTER_NAME:
		_handle_name_input(event)
	elif _phase == Phase.BOARD:
		_handle_board_input(event)


func _handle_name_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_up") or _is_key(event, KEY_UP):
		_cycle_letter(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("move_down") or _is_key(event, KEY_DOWN):
		_cycle_letter(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("move_left") or _is_key(event, KEY_LEFT):
		_slot = posmod(_slot - 1, 3)
		_blink_on = true
		_refresh_letters()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("move_right") or _is_key(event, KEY_RIGHT):
		_slot = posmod(_slot + 1, 3)
		_blink_on = true
		_refresh_letters()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("punch") or _is_key(event, KEY_ENTER) or _is_key(event, KEY_KP_ENTER):
		_submit_name()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var typed := String.chr(event.unicode).to_upper() if event.unicode > 0 else ""
		if typed == " " or (typed.length() == 1 and typed >= "A" and typed <= "Z"):
			_initials[_slot] = typed
			_slot = mini(_slot + 1, 2)
			_blink_on = true
			_refresh_letters()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_BACKSPACE:
			if _slot > 0 and _initials[_slot] == "A":
				_slot -= 1
			_initials[_slot] = "A"
			_blink_on = true
			_refresh_letters()
			get_viewport().set_input_as_handled()


func _handle_board_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_left") or _is_key(event, KEY_LEFT):
		_action_index = 0
		_blink_on = true
		_refresh_actions()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("move_right") or _is_key(event, KEY_RIGHT):
		_action_index = 1
		_blink_on = true
		_refresh_actions()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("punch") or _is_key(event, KEY_ENTER) or _is_key(event, KEY_KP_ENTER) or _is_key(event, KEY_SPACE):
		_choose("retry" if _action_index == 0 else "menu")
		get_viewport().set_input_as_handled()
	elif _is_key(event, KEY_R):
		_choose("retry")
		get_viewport().set_input_as_handled()
	elif _is_key(event, KEY_ESCAPE):
		_choose("menu")
		get_viewport().set_input_as_handled()


func _is_key(event: InputEvent, keycode: Key) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	return event.keycode == keycode or event.physical_keycode == keycode


func _cycle_letter(step: int) -> void:
	var idx := LETTERS.find(_initials[_slot])
	if idx < 0:
		idx = 0
	idx = posmod(idx + step, LETTERS.length())
	_initials[_slot] = LETTERS[idx]
	_blink_on = true
	_refresh_letters()


func _refresh_letters() -> void:
	var labels := [letter_0, letter_1, letter_2]
	for i in 3:
		var label: Label = labels[i]
		var ch: String = _initials[i]
		if ch == " ":
			ch = "_"
		if i == _slot and not _blink_on:
			label.text = " "
		else:
			label.text = ch
		if i == _slot:
			label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.25, 1.0))
		else:
			label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.18, 1.0))


func _submit_name() -> void:
	if _submitted:
		return
	_submitted = true
	var name := "%s%s%s" % [_initials[0], _initials[1], _initials[2]]
	_rank = ArenaScores.submit(name, _time_ms)
	_phase = Phase.BOARD
	name_row.visible = false
	prompt_label.text = "RANK #%d" % _rank if _rank > 0 else "SAVED"
	hint_label.text = "LEFT / RIGHT  SELECT   ENTER  CONFIRM"
	_show_board()


func _show_board() -> void:
	board_label.visible = true
	actions.visible = true
	var scores := ArenaScores.load_scores()
	var lines: PackedStringArray = []
	lines.append("RANK  NAME   TIME")
	lines.append("--------------------")
	for i in ArenaScores.MAX_ENTRIES:
		if i < scores.size():
			var entry: Dictionary = scores[i]
			var mark := ">" if _rank == i + 1 else " "
			lines.append("%s%2d   %s   %s" % [
				mark,
				i + 1,
				str(entry.name),
				ArenaScores.format_time(float(entry.time_ms) / 1000.0),
			])
		else:
			lines.append(" %2d   ---   -:--.---" % (i + 1))
	board_label.text = "\n".join(lines)
	_refresh_actions()
	retry_button.grab_focus()


func _refresh_actions() -> void:
	_paint_action(retry_button, _action_index == 0)
	_paint_action(menu_button, _action_index == 1)


func _paint_action(button: Button, selected: bool) -> void:
	var base := str(button.get_meta("base_text", "OK"))
	if selected and _blink_on:
		button.add_theme_color_override("font_color", Color(1.0, 0.95, 0.35, 1.0))
		button.text = "> %s <" % base
	elif selected:
		button.add_theme_color_override("font_color", Color(1.0, 0.82, 0.2, 1.0))
		button.text = "  %s  " % base
	else:
		button.add_theme_color_override("font_color", Color(0.72, 0.62, 0.28, 1.0))
		button.text = "  %s  " % base


func _choose(action: String) -> void:
	if _phase == Phase.DONE:
		return
	if _phase == Phase.ENTER_NAME and not _submitted:
		_submit_name()
		return
	_phase = Phase.DONE
	visible = false
	finished.emit(action)
	if action == "retry":
		get_tree().paused = false
		SceneTransition.reload_current()
	elif action == "menu":
		get_tree().paused = false
		SceneTransition.change_scene(MAIN_MENU_PATH)
