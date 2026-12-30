class_name HeroFace
extends MeshInstance3D

## Лицо Тико: моргает само, эмоции — ключи формы головы (см. EMOTIONS в tools/blender/gen_hero_face.py).

const BLINK_CLOSE := 0.06
const BLINK_OPEN := 0.10

@export var blink_every := Vector2(2.2, 5.0) ## Пауза между морганиями, от и до, с

var _emotion := &""
var _tween: Tween
var _next_blink := 1.5


func _process(delta: float) -> void:
	if _emotion != &"":
		return
	_next_blink -= delta
	if _next_blink <= 0.0:
		_next_blink = randf_range(blink_every.x, blink_every.y)
		_restart()
		_tween.tween_property(self, "blend_shapes/blink", 1.0, BLINK_CLOSE)
		_tween.tween_property(self, "blend_shapes/blink", 0.0, BLINK_OPEN)


## hold — сколько секунд держать, 0 — пока не позовут calm()
func show_emotion(emotion: StringName, hold := 0.0, time := 0.12) -> void:
	_emotion = emotion
	_restart()
	_blend_to(emotion, time)
	if hold > 0.0:
		_tween.chain().tween_interval(hold)
		_tween.chain().tween_callback(calm)


func calm(time := 0.25) -> void:
	_emotion = &""
	_next_blink = maxf(_next_blink, time + 0.8)
	_restart()
	_blend_to(&"", time)


func _restart() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()


func _blend_to(emotion: StringName, time: float) -> void:
	_tween.set_parallel()
	for i in mesh.get_blend_shape_count():
		var shape := StringName(mesh.get_blend_shape_name(i))
		_tween.tween_property(self, "blend_shapes/" + shape, 1.0 if shape == emotion else 0.0, time)
