class_name Piranha
extends Node3D

## Одна рыбка: прыжок по дуге из воды в воду, по пути щёлкает челюстью.

const SPLASH_VFX := 13
const JAW_OPEN := deg_to_rad(52.0)

@export var chomp_sounds: Array[AudioStream] = []
@export var splash_sounds: Array[AudioStream] = []
@export var bestiary_id: StringName = &"piranha" ## Страница в дневнике

@onready var _jaw: Node3D = $Model/Jaw
@onready var _model: Node3D = $Model

var busy := false


func _ready() -> void:
	add_to_group("bestiary")
	visible = false


## from и to лежат на поверхности воды
func leap(from: Vector3, to: Vector3, height: float, duration: float, chomps: int, delay := 0.0, volume_db := -8.0) -> void:
	busy = true
	var tween := create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_callback(_enter_exit_water.bind(from, true, volume_db))
	tween.tween_method(_fly.bind(from, to, height, chomps), 0.0, 1.0, duration)
	# Челюсть закрывается chomps раз за полёт, щелчок — в момент закрытия
	var clicks := create_tween()
	clicks.tween_interval(delay)
	for i in chomps:
		clicks.tween_interval(duration / chomps)
		clicks.tween_callback(_click.bind(volume_db))
	await tween.finished
	_enter_exit_water(to, false, volume_db)
	busy = false


func _fly(t: float, from: Vector3, to: Vector3, height: float, chomps: int) -> void:
	# Начинаем и заканчиваем чуть под водой
	var arc := 4.0 * t * (1.0 - t)
	global_position = from.lerp(to, t) + Vector3.UP * (arc * (height + 0.35) - 0.35)
	var flat := to - from
	var run := maxf(flat.length(), 0.01)
	var climb := (height + 0.35) * 4.0 * (1.0 - 2.0 * t)
	rotation = Vector3(-atan2(climb, run), atan2(flat.x, flat.z), 0.0)
	_jaw.rotation.x = JAW_OPEN * (0.5 - 0.5 * cos(t * chomps * TAU))
	_model.rotation.y = sin(t * 26.0) * 0.16


func _click(volume_db: float) -> void:
	if not chomp_sounds.is_empty():
		AudioManager.play_sfx_3d(chomp_sounds.pick_random(), global_position, true, volume_db)


func _enter_exit_water(at: Vector3, out: bool, volume_db: float) -> void:
	visible = out
	VfxPool.spawn_effect(SPLASH_VFX, at)
	if not splash_sounds.is_empty():
		AudioManager.play_sfx_3d(splash_sounds.pick_random(), at, true, volume_db - (4.0 if out else 8.0))
