extends AnimatableBody3D

## Гигантская кувшинка: проседает под весом на одну и ту же глубину и медленно всплывает.
## Обычная не тонет, стоять можно сколько угодно. Ложная (is_false) — жёлтая: через stand_time
## мигает, уходит под воду с «бульком» и через return_time выныривает.

const BULK_DOWN := preload("res://assets/audio/sfx/water/bulk_down.wav")
const BULK_UP := preload("res://assets/audio/sfx/water/bulk_up.wav")
const SPLASH_VFX := 13
const BLINKS := 3

@export var dip_depth: float = 0.2 ## Насколько лист проседает, м
@export var dip_time: float = 0.35 ## За сколько секунд проседает
@export var rise_time: float = 1.6 ## За сколько секунд всплывает
@export_range(0.0, 6.0) var tilt_degrees: float = 2.5 ## Наклон листа к стоящему, только вид
@export var pad_radius: float = 1.6

@export_group("False Pad")
@export var is_false := false
@export var stand_time := 1.0 ## Сколько можно простоять до предупреждения
@export var warning_time := 0.6 ## Сколько мигает перед тем, как утонуть
@export var return_time := 4.0 ## Через сколько выныривает
@export var false_tint := Color(1.0, 0.7, 0.28)
@export var blink_color := Color(1.0, 0.95, 0.7)

@onready var _visual: Node3D = $Visual
@onready var _sensor: Area3D = $Sensor
@onready var _ripple: GeometryInstance3D = $Ripple
@onready var _collision: CollisionShape3D = $CollisionShape3D

var _rest_y: float = 0.0
var _dip: float = 0.0 # 0 — покой, 1 — просел полностью
var _bodies: Array[Node3D] = []
var _tilt: Vector2 = Vector2.ZERO
var _ripple_tween: Tween
var _stood := 0.0
var _sinking := false
var _blink: StandardMaterial3D


func _ready() -> void:
	_rest_y = position.y
	_ripple.visible = false
	_sensor.body_entered.connect(_on_body_entered)
	_sensor.body_exited.connect(_on_body_exited)
	if is_false:
		_make_false_look()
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

	if is_false and not _sinking:
		_stood = maxf(_stood + (delta if loaded else -delta), 0.0)
		if _stood >= stand_time:
			_sink()

	if not loaded and _dip <= 0.0 and _stood <= 0.0 and _tilt.length() < 0.001:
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


func _sink() -> void:
	_sinking = true
	var blink := create_tween()
	for i in BLINKS:
		blink.tween_property(_blink, "albedo_color:a", 0.75, warning_time / BLINKS * 0.4)
		blink.tween_property(_blink, "albedo_color:a", 0.0, warning_time / BLINKS * 0.6)
	await blink.finished

	_collision.set_deferred("disabled", true)
	AudioManager.play_sfx_3d(BULK_DOWN, global_position)
	VfxPool.spawn_effect(SPLASH_VFX, global_position)
	_play_ripple()
	var sink := create_tween()
	sink.tween_property(_visual, "scale", Vector3(1.12, 0.6, 1.12), 0.09).set_ease(Tween.EASE_OUT)
	sink.tween_property(_visual, "scale", Vector3.ONE * 0.01, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	sink.parallel().tween_property(_visual, "position:y", -0.6, 0.24).set_ease(Tween.EASE_IN)
	sink.tween_callback(_visual.hide)
	sink.tween_interval(return_time)
	sink.tween_callback(_pop_up)


func _pop_up() -> void:
	_visual.show()
	AudioManager.play_sfx_3d(BULK_UP, global_position)
	VfxPool.spawn_effect(SPLASH_VFX, global_position)
	_play_ripple()
	_collision.set_deferred("disabled", false)
	var pop := create_tween().set_parallel()
	pop.tween_property(_visual, "position:y", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_visual, "scale", Vector3.ONE, 0.55).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_stood = 0.0
	_sinking = false


func _make_false_look() -> void:
	_blink = StandardMaterial3D.new()
	_blink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blink.albedo_color = Color(blink_color, 0.0)
	var mesh: MeshInstance3D = $Visual/Mesh
	var tinted: BaseMaterial3D = mesh.mesh.surface_get_material(0).duplicate()
	tinted.albedo_color = false_tint
	mesh.material_override = tinted
	mesh.material_overlay = _blink


func _play_ripple() -> void:
	if _ripple_tween:
		_ripple_tween.kill()
	_ripple.visible = true
	_ripple_tween = create_tween()
	_ripple_tween.tween_method(_set_ripple, 0.0, 1.0, 1.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_ripple_tween.tween_callback(_ripple.hide)


func _set_ripple(value: float) -> void:
	_ripple.set_instance_shader_parameter("progress", value)
