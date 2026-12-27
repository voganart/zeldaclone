extends AnimatableBody3D

## Гигантская кувшинка: проседает под весом на одну и ту же глубину и медленно всплывает.
## Не тонет и не проваливается: стоять можно сколько угодно.

@export var dip_depth: float = 0.2 ## Насколько лист проседает, м
@export var dip_time: float = 0.35 ## За сколько секунд проседает
@export var rise_time: float = 1.6 ## За сколько секунд всплывает
@export_range(0.0, 6.0) var tilt_degrees: float = 2.5 ## Наклон листа к стоящему, только вид
@export var pad_radius: float = 1.6

@onready var _visual: Node3D = $Visual
@onready var _sensor: Area3D = $Sensor
@onready var _ripple: GeometryInstance3D = $Ripple

var _rest_y: float = 0.0
var _dip: float = 0.0 # 0 — покой, 1 — просел полностью
var _bodies: Array[Node3D] = []
var _tilt: Vector2 = Vector2.ZERO
var _ripple_tween: Tween


func _ready() -> void:
	_rest_y = position.y
	_ripple.visible = false
	_sensor.body_entered.connect(_on_body_entered)
	_sensor.body_exited.connect(_on_body_exited)
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	var loaded := not _bodies.is_empty()
	_dip = move_toward(_dip, 1.0 if loaded else 0.0, delta / (dip_time if loaded else rise_time))
	position.y = _rest_y - dip_depth * smoothstep(0.0, 1.0, _dip)

	var target := Vector2.ZERO
	for body in _bodies:
		var local := to_local(body.global_position)
		target += Vector2(local.x, local.z) / pad_radius
	target = target.limit_length(1.0) * deg_to_rad(tilt_degrees)
	_tilt = _tilt.lerp(target, 1.0 - exp(-5.0 * delta))
	_visual.rotation = Vector3(_tilt.y, 0.0, -_tilt.x)

	if not loaded and _dip <= 0.0 and _tilt.length() < 0.001:
		_visual.rotation = Vector3.ZERO
		set_physics_process(false)


func _on_body_entered(body: Node3D) -> void:
	if not body is CharacterBody3D or _bodies.has(body):
		return
	_bodies.append(body)
	set_physics_process(true)
	_play_ripple()


func _on_body_exited(body: Node3D) -> void:
	_bodies.erase(body)


func _play_ripple() -> void:
	if _ripple_tween:
		_ripple_tween.kill()
	_ripple.visible = true
	_ripple_tween = create_tween()
	_ripple_tween.tween_method(_set_ripple, 0.0, 1.0, 1.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_ripple_tween.tween_callback(_ripple.hide)


func _set_ripple(value: float) -> void:
	_ripple.set_instance_shader_parameter("progress", value)
