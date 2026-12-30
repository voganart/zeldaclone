extends Node3D

## Большой бутон. Лепестки на петлях: закрытые прячут сундук, раскрытые ложатся,
## а спереди (+Z) расступаются, чтобы к сундуку можно было подойти.

const SOUND_STIR := preload("res://assets/audio/sfx/vabita/memory_appear.wav")
const SOUND_OPEN := preload("res://assets/audio/sfx/vabita/light_fly.wav")

@export var open_time := 2.2

var _pose := 0.0
var _tween: Tween

@onready var _petals: Array[Node] = $Petals.get_children()
@onready var _shape: CollisionShape3D = $Body/Shape
@onready var _burst: GPUParticles3D = $Burst
@onready var _light: OmniLight3D = $Light


func _ready() -> void:
	_set_pose(0.0)


## Свет дошёл ещё до одного зеркала: бутон вздрагивает и чуть приоткрывается
func stir(steps: int) -> void:
	_move(0.05 * steps, 0.8)


func open(instant := false) -> void:
	_shape.set_deferred("disabled", true)
	if instant:
		_set_pose(1.0)
		return
	_burst.restart()
	AudioManager.play_sfx_3d(SOUND_STIR, global_position, false)
	AudioManager.play_sfx_3d(SOUND_OPEN, global_position, false)
	GameEvents.camera_shake_requested.emit(0.2, 0.5)
	_light.light_energy = 6.0
	create_tween().tween_property(_light, "light_energy", 0.8, open_time * 1.5)
	_move(1.0, open_time)


func _move(to: float, time: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_set_pose, _pose, to, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _set_pose(value: float) -> void:
	_pose = value
	for petal: Node3D in _petals:
		var way := cos(petal.rotation.y) # 1 — лепесток прямо перед сундуком
		var front := smoothstep(0.35, 0.8, way)
		var outer: bool = petal.get_meta("outer")
		petal.rotation.x = deg_to_rad(lerpf(64.0, 87.0, front) if outer else lerpf(30.0, 86.0, front)) * value
		# Передние ложатся ковриком: мельче и почти плоские
		petal.scale = Vector3.ONE.lerp(Vector3(0.9, 0.9, 0.9).lerp(Vector3(0.62, 0.62, 0.16), front), maxf(value, 0.0))
