extends Node3D

## Огромная шишка на верёвке. Логики боя нет: босс сам зовёт swing, drop и reset и слушает сигналы.
## Начало координат — пол под шишкой (DropPoint). HoverPoint — низ Королевы, когда она зависла под шишкой.

signal hit_latch ## По креплению ударили, шишка на месте
signal landed ## Шишка упала

const HANG := -4.4 # Верх шишки от точки подвеса
const CONE_HEIGHT := 3.7

@export var swing_degrees := 8.0
@export var swing_period := 1.6
@export var fall_gravity := 32.0
@export var reset_time := 2.2
@export var land_sound: AudioStream = preload("res://assets/audio/sfx/combat/slam_impact_01.wav")

var is_dropped := false

var _swinging := false
var _amount := 0.0 # 0 — висит спокойно, 1 — качается и светится
var _time := 0.0
var _tween: Tween
var _highlight: StandardMaterial3D

@onready var hover_point: Marker3D = $HoverPoint
@onready var drop_point: Marker3D = $DropPoint
@onready var _pivot: Node3D = $Pivot
@onready var _rope: MeshInstance3D = $Pivot/Rope
@onready var _cone: MeshInstance3D = $Pivot/Cone
@onready var _glow: OmniLight3D = $Pivot/Cone/Glow
@onready var _latch_mesh: Node3D = $Latch/Mesh
@onready var _shadow: MeshInstance3D = $Shadow


func _ready() -> void:
	_highlight = StandardMaterial3D.new()
	_highlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight.albedo_color = Color(1.0, 0.78, 0.3, 0.0)
	$Latch.hit.connect(_on_latch_hit)
	_set_drop(HANG)
	set_process(false)


func _process(delta: float) -> void:
	_time += delta
	_amount = move_toward(_amount, 1.0 if _swinging and not is_dropped else 0.0, delta / 0.5)
	_pivot.rotation.z = deg_to_rad(swing_degrees) * _amount * sin(_time * TAU / swing_period)
	var pulse := _amount * (0.7 + 0.3 * sin(_time * 7.0))
	_glow.visible = _amount > 0.0
	_glow.light_energy = 3.0 * pulse
	_highlight.albedo_color.a = 0.32 * pulse
	_cone.material_overlay = _highlight if _amount > 0.0 else null
	_shadow.visible = _amount > 0.0 or is_dropped
	_shadow.transparency = 0.0 if is_dropped else 1.0 - _amount
	if _amount == 0.0 and not _swinging:
		set_process(false)


## Шишка качается и светится, на полу под ней тень: сюда летит Королева
func swing(on: bool) -> void:
	_swinging = on
	set_process(true)


## Упасть. stop_height — на какой высоте над полом остановиться: на панцире или на полу
func drop(stop_height: float = 0.0) -> void:
	if is_dropped:
		return
	is_dropped = true
	set_process(true)
	var from := _cone.position.y
	var bottom := stop_height - _pivot.position.y + CONE_HEIGHT
	var time := sqrt(2.0 * maxf(from - bottom, 0.1) / fall_gravity)
	_restart()
	_tween.tween_method(func(t: float) -> void: _set_drop(from + (bottom - from) * t * t), 0.0, 1.0, time)
	_tween.tween_callback(_land)
	_tween.tween_method(func(t: float) -> void: _set_drop(bottom + 0.5 * sin(PI * t)), 0.0, 1.0, 0.28)


## Подтянуть обратно
func reset() -> void:
	if not is_dropped:
		return
	_restart()
	_tween.tween_method(_set_drop, _cone.position.y, HANG, reset_time).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(func() -> void:
		is_dropped = false
		set_process(true))


func _land() -> void:
	AudioManager.play_sfx_3d(land_sound, drop_point.global_position)
	GameEvents.camera_shake_requested.emit(0.6, 0.25)
	VfxPool.spawn_effect(5, _cone.global_position + Vector3.DOWN * CONE_HEIGHT)
	landed.emit()


func _on_latch_hit() -> void:
	var shake := create_tween()
	for angle: float in [0.16, -0.12, 0.06, 0.0]:
		shake.tween_property(_latch_mesh, "rotation:x", angle, 0.05)
	if not is_dropped:
		hit_latch.emit()


func _restart() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()


func _set_drop(height: float) -> void:
	_cone.position.y = height
	_rope.scale.y = -height
