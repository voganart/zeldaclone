extends Node3D

## Дом Вабиты. Герой внутри — крыша тает, снаружи — снова на месте. Тень на пол кладёт отдельная сплошная
## крыша ShadowRoof: внутри всегда ровный полумрак, без полос от щелей. Barrier не пускает через крышу и ограду.
## Kitchen — стол, табурет и камин, каждый сам по себе. Верх трубы (Hearth/Top) тает вместе с крышей.

@export var fade_time := 0.45
@export var flicker := 0.18 ## Насколько дрожит призрачный огонь

var _opacity := 1.0
var _tween: Tween
var _time := 0.0
var _fire_energy := 0.0

@onready var _fading: Array = $Roof.get_children() + [$Kitchen/Hearth/Top]
@onready var _fire: OmniLight3D = $Kitchen/Hearth/Fire/Light


func _ready() -> void:
	_fire_energy = _fire.light_energy
	$Inside.body_entered.connect(func(body: Node3D) -> void: if body is Player: _fade(0.0))
	$Inside.body_exited.connect(func(body: Node3D) -> void: if body is Player: _fade(1.0))


func _process(delta: float) -> void:
	_time += delta
	_fire.light_energy = _fire_energy * (1.0 + flicker * sin(_time * 7.3) * sin(_time * 3.1 + 1.0))


func _fade(to: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_set_opacity, _opacity, to, fade_time * absf(to - _opacity) + 0.01)


func _set_opacity(value: float) -> void:
	_opacity = value
	for part: GeometryInstance3D in _fading:
		part.visible = value > 0.06
		part.set_instance_shader_parameter(&"dither_opacity", value)
