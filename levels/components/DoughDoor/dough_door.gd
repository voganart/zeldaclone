class_name DoughDoor
extends StaticBody3D

## Ком теста из воспоминания о кухне: закрывает проход. Обычные удары его только мнут, и он поднимается
## обратно, третий удар серии разрывает. Без приёма или после него прохода не держит.

const FINISHER := 2 ## Номер третьего удара в состоянии атаки
const SOUND_PRESS := preload("res://assets/audio/sfx/vabita/dough_press.wav")
const SOUND_BURST := preload("res://assets/audio/sfx/vabita/dough_heart.wav")

@export var ability: StringName = &"3_hit_combo"
@export var rise_time := 0.9 ## За сколько вмятина затягивается

var _tween: Tween
var _open := false

@onready var _mesh: MeshInstance3D = $Mesh
@onready var _splash: GPUParticles3D = $Splash


func _ready() -> void:
	if PlayerData.is_ability_unlocked(ability):
		queue_free()


func is_burst() -> bool:
	return _open


func take_damage(_amount: float, _force: Vector3, _is_heavy: bool = false) -> void:
	if _open:
		return
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player:
		return
	var point := _mesh.to_local(player.global_position + Vector3.UP)
	_mesh.set_instance_shader_parameter(&"dent_point", point)
	if player.is_attacking and player.state_machine.current_state.get(&"step") == FINISHER:
		_burst()
		return
	AudioManager.play_sfx_3d(SOUND_PRESS, global_position + Vector3.UP, true, 2.0)
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_set_dent, 0.3, 1.0, 0.07)
	_tween.tween_method(_set_dent, 1.0, 0.0, rise_time).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _set_dent(value: float) -> void:
	_mesh.set_instance_shader_parameter(&"dent", value)


func _burst() -> void:
	_open = true
	if _tween:
		_tween.kill()
	AudioManager.play_sfx_3d(SOUND_BURST, global_position + Vector3.UP, false, 5.0)
	GameEvents.camera_shake_requested.emit(0.45, 0.25)
	_set_dent(1.0)
	_tween = create_tween()
	_tween.tween_method(func(value: float) -> void: _mesh.set_instance_shader_parameter(&"swell", value), 0.0, 1.0, 0.12)
	_tween.tween_callback(func() -> void:
		_mesh.hide()
		_splash.restart()
		$CollisionShape3D.disabled = true)
	_tween.tween_interval(_splash.lifetime + 0.2)
	_tween.tween_callback(queue_free)
