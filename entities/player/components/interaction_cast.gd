extends Node

## Действие, на которое нужно время: Тико поворачивается к предмету и возится с ним руками.
## Любое новое движение, прыжок, удар или полученный урон его прерывают.

const CANCEL_ACTIONS: Array[StringName] = [
	&"left", &"right", &"up", &"down", &"jump", &"run", &"crouch", &"first_attack",
]
const STATES: Array[String] = ["move", "crouch"]

@export var turn_speed := 10.0

var is_active := false

var _player: Player
var _target: Node3D
var _on_done: Callable
var _duration := 1.0
var _elapsed := 0.0
var _health := 0.0
var _hud: PlayerHUD
var _sound := AudioStreamPlayer.new()


func _ready() -> void:
	_player = get_parent()
	_sound.bus = &"SFX"
	_sound.volume_db = -4.0
	add_child(_sound)
	set_physics_process(false)
	GameEvents.player_health_changed.connect(_on_health_changed)


func begin(target: Node3D, duration: float, text_key: String, on_done: Callable, sound: AudioStream = null, stop_on_damage := true) -> void:
	if is_active or not _can_work():
		return
	is_active = true
	_target = target
	_duration = duration
	_on_done = on_done
	_elapsed = 0.0
	_health = _player.health_component.current_health if stop_on_damage else 0.0
	# Зажатое направление не мешает: Тико останавливается, а прерывает только новое нажатие
	_player.input_handler.input_enabled = false
	_hud = get_tree().get_first_node_in_group("hud") as PlayerHUD
	if _hud:
		_hud.tutorial_overlay.hide()
		_hud.cast_bar.start(text_key)
	if sound:
		_sound.stream = sound
		_sound.play()
	set_physics_process(true)


func get_progress() -> float:
	return clampf(_elapsed / _duration, 0.0, 1.0)


func cancel() -> void:
	if is_active:
		_finish()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_target) or not _can_work() or _wants_to_stop():
		cancel()
		return
	_elapsed += delta
	if _hud:
		_hud.cast_bar.value = _elapsed / _duration
	var to := _target.global_position - _player.global_position
	if Vector2(to.x, to.z).length() > 0.1:
		_player.rotation.y = lerp_angle(_player.rotation.y, atan2(to.x, to.z), minf(turn_speed * delta, 1.0))
	if _elapsed >= _duration:
		var done := _on_done
		_finish()
		done.call()


func _can_work() -> bool:
	return _player.is_on_floor() and STATES.has(_player.state_machine.current_state.name.to_lower())


func _wants_to_stop() -> bool:
	return CANCEL_ACTIONS.any(func(action): return Input.is_action_just_pressed(action))


func _finish() -> void:
	is_active = false
	_sound.stop()
	_on_done = Callable()
	_player.input_handler.input_enabled = true
	if is_instance_valid(_hud):
		_hud.tutorial_overlay.show()
		_hud.cast_bar.stop()
	set_physics_process(false)


func _on_health_changed(current: float, _max: float) -> void:
	if is_active and current < _health:
		cancel()
