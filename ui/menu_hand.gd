extends Control

@export var frames: Array[Texture2D] = []
@export var normal_fps: float = 6.0   # 平常選單待機的速度
@export var fast_fps: float = 20.0    # 按下選項後加速的速度
@export var ping_pong: bool = true    # 勾選會 1→12→1 來回播，取消則 1→12 循環
@export var fast_jitter: float = 3.0  # 加速時附帶的微震像素（填 0 則不震動）

@onready var hand_tex: TextureRect = $HandTexture

var _current_fps: float = 6.0
var _frame_idx: int = 0
var _direction: int = 1
var _accum: float = 0.0
var _base_pos: Vector2
var _is_fast: bool = false

func _ready() -> void:
	_current_fps = normal_fps
	_base_pos = hand_tex.position
	if not frames.is_empty():
		hand_tex.texture = frames[0]

func _process(delta: float) -> void:
	if frames.is_empty():
		return

	_accum += delta
	var frame_time := 1.0 / maxf(_current_fps, 0.1)
	if _accum >= frame_time:
		_accum = 0.0
		_advance_frame()

		if _is_fast and fast_jitter > 0.0:
			hand_tex.position = _base_pos + Vector2(
				randf_range(-fast_jitter, fast_jitter),
				randf_range(-fast_jitter, fast_jitter)
			)
		else:
			hand_tex.position = _base_pos

func _advance_frame() -> void:
	if frames.size() == 1:
		hand_tex.texture = frames[0]
		return

	if ping_pong:
		_frame_idx += _direction
		if _frame_idx >= frames.size() - 1:
			_frame_idx = frames.size() - 1
			_direction = -1
		elif _frame_idx <= 0:
			_frame_idx = 0
			_direction = 1
	else:
		_frame_idx = (_frame_idx + 1) % frames.size()

	hand_tex.texture = frames[_frame_idx]

# 主選單按下選項時呼叫這個函式來切換速度
func set_fast_mode(enabled: bool) -> void:
	_is_fast = enabled
	_current_fps = fast_fps if enabled else normal_fps
	if not enabled:
		hand_tex.position = _base_pos
