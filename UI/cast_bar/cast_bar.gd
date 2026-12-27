extends TextureProgressBar

## Шкала действия, которое требует времени: мазок закрашивается по мере работы.

var _tween: Tween


func _ready() -> void:
	modulate.a = 0.0


func start(text_key: String) -> void:
	value = 0.0
	$Label.text = tr(text_key)
	_fade(1.0, 0.12)


func stop() -> void:
	_fade(0.0, 0.25)


func _fade(alpha: float, time: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", alpha, time)
