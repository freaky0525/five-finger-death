extends CanvasLayer

signal dismissed

const MAIN_MENU_PATH := "res://scenes/menu/main_menu.tscn"
const BURST_PATHS := [
	"res://asset/ui/pause/frame_01.png",
	"res://asset/ui/pause/frame_02.png",
	"res://asset/ui/pause/frame_03.png",
	"res://asset/ui/pause/frame_04.png",
	"res://asset/ui/pause/frame_05.png",
]
const GRIP_PATHS := [
	"res://asset/ui/pause/frame_04.png",
	"res://asset/ui/pause/frame_05.png",
]
const BURST_HOLD := [0.07, 0.05, 0.05, 0.05, 0.06]
const RETRACT_HOLD := [0.04, 0.04, 0.04, 0.05, 0.06]
const GRIP_HOLD := 0.12
const HAND_DROP := 1250.0
const HAND_DROP_DEG := 12.0
const SKIP_SPEED := 4.0

enum Page { MAIN, VOLUME, DISPLAY, CONTROLS }

@export_group("Hand")
@export var grab_zoom := 1.50 ## 手撲向鏡頭後的放大倍率（越大手越貼近鏡頭、指縫越少）
@export var palm_pivot := Vector2(0.5, 0.62) ## 手放大時的中心點（畫面比例，約在掌心）
@export var grab_time := 0.14 ## 手撲向鏡頭所花的秒數
@export var release_time := 0.24 ## 轉完後手放開、掉出畫面的秒數
@export_group("Grip Shake")
@export var grip_shake_strength := 0.032 ## 抓住鏡頭時背景晃動幅度（畫面比例）
@export var grip_shake_jerk := 70.0 ## 晃動加速度（越大越碎、越抖）
@export var grip_shake_damp := 8.0 ## 晃動阻尼（越大越快停下來）
@export var grip_shake_return := 5.0 ## 拉回畫面中心的力道
@export var grip_blur_scale := 0.85 ## 晃動造成的背景動態模糊強度
@export_group("Camera Turn")
@export var turn_time := 0.75 ## 鏡頭轉 180 度所花的秒數
@export_range(-1, 1, 2) var turn_direction := 1 ## 1 = 往右轉，-1 = 往左轉
@export var fov_deg := 60.0 ## 鏡頭垂直視角（越大轉動時透視感越強）
@export var fov_kick_deg := 10.0 ## 轉到一半時額外拉寬的視角
@export var roll_deg := 6.0 ## 轉動時鏡頭的傾斜角度
@export var anticipation := 0.9 ## 起手反向轉與結尾回彈的力道（0 = 沒有）
@export var motion_blur := 0.01 ## 轉動時的動態模糊強度（0 = 關閉）
@export var paused_desaturate := 0.35 ## 被抓住後遊戲畫面的去飽和程度
@export_group("Sound")
@export var sfx_volume_db := -6.0 ## 抓住與轉動音效的音量（-80 = 靜音）

var _page := Page.MAIN
var _return_focus: Control
var _focus_before: Control
var _from_main_menu := false
var _player_was_locked := false
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE
var _busy := false
var _interactive := false
var _speed := 1.0
var _burst_frames: Array[Texture2D] = []
var _grip_frames: Array[Texture2D] = []
var _gripping := false
var _grip_i := 0
var _grip_dir := 1
var _grip_t := 0.0
var _yaw := 0.0
var _roll := 0.0
var _fov := 60.0
var _blur := 0.0
var _desat := 0.0
var _shake := 0.0
var _grip_shake_pos := Vector2.ZERO
var _grip_shake_vel := Vector2.ZERO
var _grip_blur := 0.0
var _hand_home := Vector2.ZERO
var _hand_offset := Vector2.ZERO
var _world_mat: ShaderMaterial
var _thud_player: AudioStreamPlayer
var _whoosh_player: AudioStreamPlayer

@onready var world: ColorRect = $World
@onready var paper_input: SubViewportContainer = $PaperInput
@onready var paper_viewport: SubViewport = $PaperInput/PaperViewport
@onready var hand: TextureRect = $Hand
@onready var flash: ColorRect = $Flash
@onready var sheet: ColorRect = %Sheet
@onready var title: Label = %Title
@onready var footer: Label = %Footer
@onready var main_page: Control = %Main
@onready var volume_page: Control = %VolumePage
@onready var display_page: Control = %DisplayPage
@onready var controls_page: Control = %ControlsPage
@onready var resume_button: Button = %Resume
@onready var volume_button: Button = %Volume
@onready var display_button: Button = %Display
@onready var controls_button: Button = %Controls
@onready var exit_button: Button = %Exit
@onready var back_button: Button = %Back
@onready var volume_slider: HSlider = %VolumeSlider
@onready var volume_value: Label = %VolumeValue
@onready var fullscreen_button: Button = %FullscreenButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 128
	visible = false
	_burst_frames = _load_textures(BURST_PATHS)
	_grip_frames = _load_textures(GRIP_PATHS)
	_world_mat = world.material as ShaderMaterial
	_world_mat.set_shader_parameter("paper_tex", paper_viewport.get_texture())
	_hand_home = hand.position
	hand.material = null
	# The World shader draws the paper (also in perspective while turning),
	# so the container stays visible only to keep the SubViewport rendering and to forward input.
	paper_input.self_modulate.a = 0.0
	_set_interactive(false)
	_build_audio()
	_connect_paper()
	volume_slider.set_value_no_signal(50.0)
	_on_volume_changed(50.0)
	_update_fullscreen_label()
	_show_page(Page.MAIN)


func _process(delta: float) -> void:
	if not visible:
		return
	if _gripping:
		_update_grip_shake(delta)
	else:
		_grip_shake_vel = Vector2.ZERO
		_grip_shake_pos = _grip_shake_pos.lerp(Vector2.ZERO, minf(1.0, delta * 10.0))
		_grip_blur = lerpf(_grip_blur, 0.0, minf(1.0, delta * 12.0))
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 4.0)
	if flash.color.a > 0.0:
		flash.color.a = maxf(0.0, flash.color.a - delta * 3.0)
	_apply_view()


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("pause") or (visible and event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		if _busy:
			_speed = SKIP_SPEED
		elif visible:
			if _page != Page.MAIN:
				_show_page(Page.MAIN)
			else:
				close()
		elif _can_pause():
			open()
		return
	if _busy and event is InputEventMouseButton and event.pressed:
		_speed = SKIP_SPEED
		return
	if not _interactive or _page != Page.MAIN:
		return
	if event is InputEventKey and event.pressed:
		match event.physical_keycode:
			KEY_1:
				close()
			KEY_2:
				_open_page(Page.VOLUME, volume_button)
			KEY_3:
				_open_page(Page.DISPLAY, display_button)
			KEY_4:
				_open_page(Page.CONTROLS, controls_button)
			KEY_5:
				if exit_button.visible:
					_exit_to_menu()


func open() -> void:
	if visible or _busy or not _can_pause():
		return
	var player := get_tree().get_first_node_in_group("player")
	_player_was_locked = player != null and ("menu_locked" in player) and player.menu_locked
	_from_main_menu = false
	get_tree().paused = true
	_lock_player(true)
	_set_health_hud_visible(false)
	_play_open()


func open_from_main_menu() -> void:
	if visible or _busy:
		return
	_from_main_menu = true
	_player_was_locked = false
	get_tree().paused = true
	_play_open()


func close() -> void:
	if not visible or _busy:
		return
	_play_close()


func _play_open() -> void:
	_busy = true
	_speed = 1.0
	_mouse_mode_before = Input.mouse_mode
	_focus_before = get_viewport().gui_get_focus_owner()
	get_viewport().gui_release_focus()
	resume_button.text = "1  BACK" if _from_main_menu else "1  RESUME"
	exit_button.visible = not _from_main_menu
	_return_focus = null
	_show_page(Page.MAIN)
	# Wait for a frame without the HUD, then freeze it as the world the hand grabs.
	await RenderingServer.frame_post_draw
	_capture_game()
	_fit_world()
	_reset_view()
	visible = true
	await _burst()
	await _grab()
	await _turn_to(-PI * turn_direction, turn_time)
	await _release()
	_busy = false
	_set_interactive(true)


func _play_close() -> void:
	_busy = true
	_speed = 1.0
	_set_interactive(false)
	await _regrab()
	await _turn_to(0.0, turn_time * 0.85)
	await _retreat()
	_finish_close()


func _exit_to_menu() -> void:
	if _from_main_menu:
		close()
		return
	if _busy or not visible:
		return
	_busy = true
	_speed = 1.0
	_set_interactive(false)
	await _regrab()
	await _turn_to(-PI * 1.5 * turn_direction, turn_time * 0.6)
	Input.mouse_mode = _mouse_mode_before
	get_tree().paused = false
	_lock_player(_player_was_locked)
	GameState.reset()
	SceneTransition.change_scene(MAIN_MENU_PATH)
	_hide_overlay()
	_busy = false


func _finish_close() -> void:
	_hide_overlay()
	_busy = false
	_set_health_hud_visible(true)
	get_tree().paused = false
	_lock_player(_player_was_locked)
	Input.mouse_mode = _mouse_mode_before
	if is_instance_valid(_focus_before) and _focus_before.is_visible_in_tree():
		_focus_before.grab_focus()
	_focus_before = null
	var from_menu := _from_main_menu
	_from_main_menu = false
	if from_menu:
		dismissed.emit()


func _hide_overlay() -> void:
	visible = false
	_gripping = false
	_show_page(Page.MAIN)


func _burst() -> void:
	for i in _burst_frames.size():
		hand.texture = _burst_frames[i]
		hand.scale = Vector2.ONE * _burst_scale(i)
		if i == 1:
			_kick(0.35, Color(1.0, 0.96, 0.9, 0.3))
		await _wait(BURST_HOLD[mini(i, BURST_HOLD.size() - 1)])


func _grab() -> void:
	_grip_i = maxi(_grip_frames.size() - 1, 0)
	_grip_dir = -1
	_grip_t = 0.0
	if not _grip_frames.is_empty():
		hand.texture = _grip_frames[_grip_i]
	var from_scale := hand.scale.x
	await _animate(grab_time, func(u: float) -> void:
		hand.scale = Vector2.ONE * lerpf(from_scale, grab_zoom, u * u)
		_desat = paused_desaturate * u
	)
	_gripping = true
	_kick(1.0, Color(0, 0, 0, 0.45))
	_play_sfx(_thud_player)
	await _wait(0.1)


func _release() -> void:
	_gripping = false
	await _animate(release_time, func(u: float) -> void:
		_hand_offset = Vector2(0.0, HAND_DROP * u * u)
		hand.rotation = deg_to_rad(HAND_DROP_DEG) * u * u * turn_direction
	)
	hand.visible = false


func _regrab() -> void:
	hand.visible = true
	hand.scale = Vector2.ONE * grab_zoom
	_grip_i = maxi(_grip_frames.size() - 1, 0)
	if not _grip_frames.is_empty():
		hand.texture = _grip_frames[_grip_i]
	await _animate(grab_time * 1.2, func(u: float) -> void:
		var rest := (1.0 - u) * (1.0 - u)
		_hand_offset = Vector2(0.0, HAND_DROP * rest)
		hand.rotation = deg_to_rad(HAND_DROP_DEG) * rest * turn_direction
	)
	_hand_offset = Vector2.ZERO
	hand.rotation = 0.0
	_gripping = true
	_kick(0.8, Color(0, 0, 0, 0.4))
	_play_sfx(_thud_player)
	await _wait(0.08)


func _retreat() -> void:
	_gripping = false
	if not _burst_frames.is_empty():
		hand.texture = _burst_frames[_burst_frames.size() - 1]
	await _animate(grab_time, func(u: float) -> void:
		var e := 1.0 - (1.0 - u) * (1.0 - u)
		hand.scale = Vector2.ONE * lerpf(grab_zoom, 1.0, e)
		_desat = paused_desaturate * (1.0 - u)
	)
	for i in range(_burst_frames.size() - 1, -1, -1):
		hand.texture = _burst_frames[i]
		await _wait(RETRACT_HOLD[mini(_burst_frames.size() - 1 - i, RETRACT_HOLD.size() - 1)])


func _turn_to(target: float, duration: float) -> void:
	var from := _yaw
	var span := target - from
	if is_zero_approx(span):
		return
	_play_sfx(_whoosh_player, 0.75 / maxf(duration, 0.05))
	await _animate(duration, func(u: float) -> void:
		var e := _turn_curve(u)
		_yaw = from + span * e
		var rate := (_turn_curve(minf(u + 0.02, 1.0)) - _turn_curve(maxf(u - 0.02, 0.0))) / 0.04
		_blur = absf(span * rate) / duration * motion_blur / 60.0
		var swing := sin(clampf(e, 0.0, 1.0) * PI)
		_roll = deg_to_rad(roll_deg) * swing * signf(span)
		_fov = fov_deg + fov_kick_deg * swing
	)
	_yaw = target
	_blur = 0.0
	_roll = 0.0
	_fov = fov_deg


func _turn_curve(u: float) -> float:
	var c := anticipation * 1.525
	if u < 0.5:
		var a := 2.0 * u
		return a * a * ((c + 1.0) * a - c) * 0.5
	var b := 2.0 * u - 2.0
	return (b * b * ((c + 1.0) * b + c) + 2.0) * 0.5


func _animate(duration: float, step: Callable) -> void:
	var t := 0.0
	while t < duration:
		await get_tree().process_frame
		t += get_process_delta_time() * _speed
		step.call(clampf(t / duration, 0.0, 1.0))


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time() * _speed


func _kick(strength: float, flash_color: Color) -> void:
	_shake = maxf(_shake, strength)
	flash.color = flash_color
	if _gripping:
		_grip_shake_vel += Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * strength * 2.4


func _burst_scale(frame_i: int) -> float:
	var last := maxi(_burst_frames.size() - 1, 1)
	var u := float(frame_i) / float(last)
	# Keep early frames near 1x, then ramp hard on the last two so it feels like a grab.
	u = clampf((u - 0.45) / 0.55, 0.0, 1.0)
	u = u * u
	return lerpf(1.0, grab_zoom * 0.92, u)


func _update_grip_shake(delta: float) -> void:
	var jerk := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * grip_shake_jerk
	# Bias a little along the previous velocity so the shake feels continuous instead of pure noise.
	if _grip_shake_vel.length_squared() > 0.0001:
		jerk += _grip_shake_vel.normalized() * grip_shake_jerk * 0.35
	_grip_shake_vel += jerk * delta
	_grip_shake_vel *= exp(-grip_shake_damp * delta)
	_grip_shake_vel = _grip_shake_vel.limit_length(grip_shake_strength * 18.0)
	_grip_shake_pos += _grip_shake_vel * delta
	_grip_shake_pos *= exp(-grip_shake_return * delta)
	_grip_shake_pos = _grip_shake_pos.limit_length(grip_shake_strength)
	_grip_blur = lerpf(_grip_blur, _grip_shake_vel.length() * grip_blur_scale, minf(1.0, delta * 18.0))


func _apply_view() -> void:
	var cam_shake := _grip_shake_pos
	if _shake > 0.0:
		cam_shake += Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake * 0.012
	_world_mat.set_shader_parameter("yaw", _yaw)
	_world_mat.set_shader_parameter("roll", _roll)
	_world_mat.set_shader_parameter("fov_y", deg_to_rad(_fov))
	_world_mat.set_shader_parameter("blur", maxf(_blur, _grip_blur))
	_world_mat.set_shader_parameter("game_desaturate", _desat)
	_world_mat.set_shader_parameter("shake", cam_shake)
	# Hand stays glued to the lens: only intentional offsets (drop / regrab) move it.
	hand.position = _hand_home + _hand_offset
	hand.rotation = 0.0


func _reset_view() -> void:
	_yaw = 0.0
	_roll = 0.0
	_fov = fov_deg
	_blur = 0.0
	_desat = 0.0
	_shake = 0.0
	_grip_shake_pos = Vector2.ZERO
	_grip_shake_vel = Vector2.ZERO
	_grip_blur = 0.0
	_hand_offset = Vector2.ZERO
	_gripping = false
	hand.visible = true
	hand.scale = Vector2.ONE
	hand.rotation = 0.0
	hand.texture = null if _burst_frames.is_empty() else _burst_frames[0]
	flash.color = Color(1, 1, 1, 0)
	_apply_view()


func _capture_game() -> void:
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return
	_world_mat.set_shader_parameter("game_tex", ImageTexture.create_from_image(image))


func _fit_world() -> void:
	var view := world.size
	if view.x < 1.0 or view.y < 1.0:
		return
	var aspect := view.x / view.y
	var half_h := tan(deg_to_rad(fov_deg) * 0.5)
	var half := Vector2(half_h * aspect, half_h)
	var rect := paper_input.get_rect()
	var center := rect.get_center() / view * 2.0 - Vector2.ONE
	_world_mat.set_shader_parameter("aspect", aspect)
	_world_mat.set_shader_parameter("plane_half", half)
	_world_mat.set_shader_parameter("paper_size", rect.size / view * half * 2.0)
	_world_mat.set_shader_parameter("paper_center", -center * half)
	(sheet.material as ShaderMaterial).set_shader_parameter("size_px", Vector2(paper_viewport.size))
	hand.pivot_offset = hand.size * palm_pivot


func _set_interactive(on: bool) -> void:
	_interactive = on
	paper_viewport.gui_disable_input = not on
	paper_input.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_focus_page()
	else:
		paper_viewport.gui_release_focus()


func _connect_paper() -> void:
	resume_button.pressed.connect(close)
	volume_button.pressed.connect(_open_page.bind(Page.VOLUME, volume_button))
	display_button.pressed.connect(_open_page.bind(Page.DISPLAY, display_button))
	controls_button.pressed.connect(_open_page.bind(Page.CONTROLS, controls_button))
	exit_button.pressed.connect(_exit_to_menu)
	back_button.pressed.connect(_show_page.bind(Page.MAIN))
	fullscreen_button.pressed.connect(_toggle_fullscreen)
	volume_slider.value_changed.connect(_on_volume_changed)
	for item: Control in [resume_button, volume_button, display_button, controls_button, exit_button, back_button, fullscreen_button, volume_slider]:
		item.mouse_entered.connect(item.grab_focus)


func _open_page(page: Page, from_button: Control) -> void:
	_return_focus = from_button
	_show_page(page)


func _show_page(page: Page) -> void:
	_page = page
	main_page.visible = page == Page.MAIN
	volume_page.visible = page == Page.VOLUME
	display_page.visible = page == Page.DISPLAY
	controls_page.visible = page == Page.CONTROLS
	back_button.visible = page != Page.MAIN
	footer.text = "ESC  BACK" if page != Page.MAIN or _from_main_menu else "ESC  RESUME"
	match page:
		Page.MAIN:
			title.text = "OPTIONS" if _from_main_menu else "PAUSED"
		Page.VOLUME:
			title.text = "VOLUME"
		Page.DISPLAY:
			title.text = "DISPLAY"
			_update_fullscreen_label()
		Page.CONTROLS:
			title.text = "CONTROLS"
	if _interactive:
		_focus_page()


func _focus_page() -> void:
	match _page:
		Page.MAIN:
			if _return_focus != null and _return_focus.visible:
				_return_focus.grab_focus()
			else:
				resume_button.grab_focus()
		Page.VOLUME:
			volume_slider.grab_focus()
		Page.DISPLAY:
			fullscreen_button.grab_focus()
		Page.CONTROLS:
			back_button.grab_focus()


func _can_pause() -> bool:
	var scene := get_tree().current_scene
	if scene == null:
		return false
	var path := String(scene.scene_file_path)
	if path.ends_with("main_menu.tscn") or path.ends_with("MainMenu.tscn"):
		return false
	if get_tree().get_first_node_in_group("arena_scoreboard") != null:
		return false
	return get_tree().get_first_node_in_group("player") != null


func _lock_player(locked: bool) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and "menu_locked" in player:
		player.menu_locked = locked


func _set_health_hud_visible(show_hud: bool) -> void:
	for hud in get_tree().get_nodes_in_group("finger_health_ui"):
		if hud is CanvasItem:
			hud.visible = show_hud


func _on_volume_changed(value: float) -> void:
	var linear := clampf(value / 100.0, 0.0, 1.0)
	var silent := linear <= 0.0
	var db := -80.0 if silent else linear_to_db(linear)
	for i in AudioServer.bus_count:
		AudioServer.set_bus_mute(i, silent)
		AudioServer.set_bus_volume_db(i, db)
	volume_value.text = "%d%%" % int(value)


func _toggle_fullscreen() -> void:
	var win := get_window()
	if win.mode == Window.MODE_FULLSCREEN:
		win.mode = Window.MODE_WINDOWED
	else:
		win.mode = Window.MODE_FULLSCREEN
	_update_fullscreen_label()


func _update_fullscreen_label() -> void:
	if get_window().mode == Window.MODE_FULLSCREEN:
		fullscreen_button.text = "FULLSCREEN  ON"
	else:
		fullscreen_button.text = "FULLSCREEN  OFF"


func _load_textures(paths: Array) -> Array[Texture2D]:
	var loaded: Array[Texture2D] = []
	for path in paths:
		var tex := load(path) as Texture2D
		if tex != null:
			loaded.append(tex)
	return loaded


func _build_audio() -> void:
	_thud_player = AudioStreamPlayer.new()
	_thud_player.stream = _make_thud()
	add_child(_thud_player)
	_whoosh_player = AudioStreamPlayer.new()
	_whoosh_player.stream = _make_whoosh()
	add_child(_whoosh_player)


func _play_sfx(player: AudioStreamPlayer, pitch := 1.0) -> void:
	player.volume_db = sfx_volume_db
	player.pitch_scale = pitch
	player.play()


func _make_thud() -> AudioStreamWAV:
	var rate := 22050
	var samples := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var phase := 0.0
	for i in int(rate * 0.32):
		var t := float(i) / float(rate)
		phase += TAU * lerpf(95.0, 42.0, minf(t / 0.25, 1.0)) / float(rate)
		var body := sin(phase) * exp(-t * 11.0)
		var slap := rng.randf_range(-1.0, 1.0) * exp(-t * 60.0)
		samples.append(body * 0.85 + slap * 0.45)
	return _to_wav(samples, rate)


func _make_whoosh() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.75)
	var samples := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var low := 0.0
	for i in count:
		var swell := sin(float(i) / float(count) * PI)
		swell *= swell
		low += (rng.randf_range(-1.0, 1.0) - low) * lerpf(0.02, 0.22, swell)
		samples.append(low * swell * 2.2)
	return _to_wav(samples, rate)


func _to_wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var s16 := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data[i * 2] = s16 & 255
		data[i * 2 + 1] = (s16 >> 8) & 255
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream
