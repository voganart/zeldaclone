extends Node3D

@export var enemy_scene: PackedScene # Кого спавнить
@export var spawn_delay: float = 1.0 # Задержка перед появлением (пока идет анимация)
@export var portal_color := Color(1.0, 0.25, 0.08)
@export var portal_scale := 1.0 # 1.0 под врага ~2 м, для босса 3.5 м — около 1.8
@export var open_sound: AudioStream
@export var close_sound: AudioStream

signal enemy_spawned(enemy_node)

@onready var visuals: Node3D = $Visuals
@onready var disc: MeshInstance3D = $Visuals/Disc
@onready var runes: MeshInstance3D = $Runes
@onready var light: OmniLight3D = $Visuals/OmniLight3D
@onready var sparks: GPUParticles3D = $Visuals/Sparks
@onready var burst: GPUParticles3D = $Visuals/Burst
@onready var flash: GPUParticles3D = $Visuals/Flash

var _tween: Tween


func _ready() -> void:
	visuals.scale = Vector3.ONE * portal_scale
	runes.scale = Vector3.ONE * 1.5 * portal_scale
	runes.set_instance_shader_parameter("tint", portal_color)
	disc.set_instance_shader_parameter("tint", portal_color)
	light.light_color = portal_color
	light.omni_range *= portal_scale
	_set_open(0.0)
	_set_flash(0.0)
	_set_runes(0.0)
	_face_camera()


func _process(delta: float) -> void:
	_face_camera()
	runes.rotate_y(0.9 * delta)


func spawn():
	_play_open()

	await get_tree().create_timer(spawn_delay).timeout

	if enemy_scene:
		var enemy = enemy_scene.instantiate()
		get_parent().add_child(enemy) # Добавляем в ту же сцену, где портал
		enemy.global_position = $SpawnPoint.global_position
		enemy.rotation = global_rotation # Чтобы смотрел туда же, куда портал

		# Подключаем его к системе (если надо, например к Арене)
		emit_signal("enemy_spawned", enemy)

	_play_close()
	await _tween.finished

	queue_free() # Удаляем портал после использования


# Диск всегда развёрнут к камере вокруг вертикали, иначе сбоку его не видно
func _face_camera() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var to_camera := camera.global_position - global_position
	visuals.global_rotation = Vector3(0.0, atan2(to_camera.x, to_camera.z), 0.0)


# Сначала загорается круг на земле, затем диск распахивается с отскоком
func _play_open() -> void:
	AudioManager.play_sfx_3d(open_sound, global_position)
	sparks.restart()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_runes, 0.0, 1.0, 0.35)
	_tween.tween_method(_set_open, 0.0, 1.0, 0.75).set_delay(0.12).set_trans(Tween.TRANS_ELASTIC)
	_tween.tween_method(_set_flash, 0.6, 0.0, 0.25).set_delay(0.12)
	_tween.tween_property(light, "light_energy", 3.0, 0.3)


# Враг вышел: вспышка, диск схлопывается в точку
func _play_close() -> void:
	AudioManager.play_sfx_3d(close_sound, global_position)
	if _tween and _tween.is_valid():
		_tween.kill()
	sparks.emitting = false
	burst.restart()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_flash, 0.0, 0.7, 0.08)
	_tween.tween_method(_set_flash, 0.7, 0.1, 0.2).set_delay(0.08)
	_tween.tween_property(light, "light_energy", 6.0, 0.1)
	_tween.tween_method(_set_open, 1.0, 0.0, 0.32).set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_tween.tween_method(_set_runes, 1.0, 0.0, 0.4).set_delay(0.15)
	_tween.tween_property(light, "light_energy", 0.0, 0.3).set_delay(0.25)
	_tween.tween_callback(flash.restart).set_delay(0.4)
	_tween.tween_interval(0.75)


func _set_open(value: float) -> void:
	disc.set_instance_shader_parameter("open", value)


func _set_flash(value: float) -> void:
	disc.set_instance_shader_parameter("flash", value)


func _set_runes(value: float) -> void:
	runes.set_instance_shader_parameter("power", value)
	runes.set_instance_shader_parameter("fill", value)
