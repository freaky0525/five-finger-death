extends AudioStreamPlayer

func _ready() -> void:
	finished.connect(func(): print("MenuBGM 是自己播完停止的 (finished)"))
	call_deferred("play")
