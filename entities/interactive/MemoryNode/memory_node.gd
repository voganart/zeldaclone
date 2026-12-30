class_name MemoryNode
extends Node3D

const CRYSTAL_HEIGHT := 1.5
const LOCKED_DROP := -0.55 # Спящий кристалл лежит в лепестках
const PROMPT_KEY := "memory_anchor_prompt"
const LOCKED_PROMPT_KEY := "memory_locked_prompt"
const TEACH_PROMPT_KEY := "memory_teach_prompt"
const AWAKE_PROMPT_KEY := "memory_awake_prompt"
const AWAKE_PROMPT_TIME := 7.0
const USED_PREFIX := "altar_used_"

@export var checkpoint_id: StringName
@export var activation_sound: AudioStream
@export var teaches := false ## Первый алтарь: подсказка объясняет, зачем он нужен, а луч зовёт подойти

@export_group("Look")
@export var idle_light := 0.35
@export var active_light := 1.1
@export var active_beacon := 0.8

@onready var interaction_area: InteractionArea = $InteractionArea
@onready var spawn_point: Marker3D = $SpawnPoint
@onready var light: OmniLight3D = $OmniLight3D
@onready var crystal: MeshInstance3D = $Crystal
@onready var activation_vfx: GPUParticles3D = $ActivationVfx
@onready var base: MeshInstance3D = $Base
@onready var shards: Node3D = $Shards
@onready var beacon: MeshInstance3D = $Beacon
@onready var motes: GPUParticles3D = $Motes
@onready var wave: GPUParticles3D = $Wave

var _active := false
var _locked := false
var _used := false # Каждый алтарь сохраняет один раз за прохождение
var _tween: Tween
var _time := randf() * TAU
var _power := 0.0 # 0 - спит, 1 - текущая точка сохранения
var _spin := 0.0 # Добавочное вращение во время активации
var _lift := 0.0


func _ready() -> void:
	interaction_area.interact_callable = _on_interact
	if not SaveManager.checkpoint_changed.is_connected(_on_checkpoint_changed):
		SaveManager.checkpoint_changed.connect(_on_checkpoint_changed)
	_active = PlayerData.active_checkpoint_id == String(checkpoint_id)
	_used = _active or PlayerData.is_persistent_id_complete(_used_id())
	interaction_area.monitoring = not _used
	teaches = teaches and PlayerData.active_checkpoint_id.is_empty()
	if teaches:
		interaction_area.set_prompt("interact", TEACH_PROMPT_KEY)
	_set_power(1.0 if _active else 0.0)
	_set_fill(1.0)


func _process(delta: float) -> void:
	_time += delta
	crystal.position.y = CRYSTAL_HEIGHT + sin(_time * 1.4) * 0.045 + _lift
	crystal.rotate_y((0.25 + 0.45 * _power + _spin) * delta)
	shards.position.y = CRYSTAL_HEIGHT + sin(_time * 1.1 + 1.0) * 0.06 + _lift * 0.6
	shards.rotate_y(-(0.15 + 0.6 * _power + _spin * 0.7) * delta)


## Пока рядом живы враги, алтарь спит и не сохраняет
func set_locked(value: bool) -> void:
	if _locked == value:
		return
	_locked = value
	interaction_area.set_prompt("" if value else "interact", LOCKED_PROMPT_KEY if value else _open_prompt_key())
	motes.emitting = not value
	light.visible = not value
	if value:
		_lift = LOCKED_DROP
		_set_power(-0.2)
	else:
		_play_wake()
		if teaches:
			_call_player()


func _open_prompt_key() -> String:
	return TEACH_PROMPT_KEY if teaches else PROMPT_KEY


func _call_player() -> void:
	var hud := get_tree().get_first_node_in_group("hud") as PlayerHUD
	if not hud:
		return
	hud.tutorial_overlay.show_prompt("", AWAKE_PROMPT_KEY)
	await get_tree().create_timer(AWAKE_PROMPT_TIME).timeout
	if is_instance_valid(hud):
		hud.tutorial_overlay.hide_prompt()


func _on_interact() -> void:
	if _locked or _used:
		return
	var player := get_tree().get_first_node_in_group("player")
	if player:
		activate(player)


func activate(player: Node) -> void:
	if checkpoint_id.is_empty():
		push_warning("MemoryNode requires checkpoint_id")
		return

	var health_component: Node = player.get("health_component")
	if health_component:
		health_component.heal(health_component.max_health)

	var current_scene := get_tree().current_scene
	if not current_scene:
		return
	PlayerData.complete_persistent_id(_used_id())
	if (
		SaveManager.save_checkpoint(
			current_scene.scene_file_path,
			checkpoint_id
		)
		!= OK
	):
		return

	_used = true
	_set_active(true)
	teaches = false
	interaction_area.set_deferred("monitoring", false)
	_play_activation_feedback()
	GameEvents.save_feedback_requested.emit(&"save_memory_anchored")


func _used_id() -> StringName:
	return PlayerData.visit_id(StringName(USED_PREFIX + String(checkpoint_id)))


func get_spawn_transform() -> Transform3D:
	return spawn_point.global_transform


func is_active() -> bool:
	return _active


func _on_checkpoint_changed(new_checkpoint_id: StringName) -> void:
	_set_active(new_checkpoint_id == checkpoint_id)


func _set_active(value: bool) -> void:
	if value == _active:
		return
	_active = value
	_restart_tween()
	_tween.tween_method(_set_power, _power, 1.0 if value else 0.0, 0.8)


func _set_power(value: float) -> void:
	_power = value
	light.light_energy = lerpf(idle_light, active_light, value)
	beacon.strength = active_beacon * (1.0 if teaches and not _locked else value)
	motes.amount_ratio = lerpf(0.3, 1.0, minf(value, 1.0))
	base.set_instance_shader_parameter("power", lerpf(0.06, 1.0, value))
	crystal.set_instance_shader_parameter("power", value)
	for shard: MeshInstance3D in shards.get_children():
		shard.set_instance_shader_parameter("power", value)


func _set_fill(value: float) -> void:
	base.set_instance_shader_parameter("fill", value)


func _set_wave(value: float) -> void:
	base.set_instance_shader_parameter("wave", value)


func _set_flash(value: float) -> void:
	crystal.set_instance_shader_parameter("flash", value)


func _restart_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_spin = 0.0
	_lift = 0.0
	_set_fill(1.0)
	_set_wave(-1.0)
	_set_flash(0.0)


# Кристалл всплывает из лепестков, по рунам пробегает волна
func _play_wake() -> void:
	AudioManager.play_sfx_3d(activation_sound, global_position, false)
	_restart_tween()
	_lift = LOCKED_DROP
	wave.restart()
	_tween.tween_property(self, "_lift", 0.0, 0.9).set_trans(Tween.TRANS_BACK)
	_tween.tween_method(_set_power, -0.2, 0.0, 0.9)
	_tween.tween_method(_set_wave, -0.1, 1.4, 1.0)
	_tween.tween_method(_set_flash, 0.7, 0.0, 0.8)


# Руны загораются по кругу и по лепесткам, кристалл взлетает и раскручивается, столб вспыхивает
func _play_activation_feedback() -> void:
	AudioManager.play_sfx_3d(activation_sound, global_position, false)
	_restart_tween()
	wave.restart()
	_tween.tween_method(_set_fill, 0.0, 1.0, 0.7)
	_tween.tween_method(_set_wave, -0.1, 1.4, 0.85)
	_tween.tween_method(_set_power, _power * 0.5, 1.0, 0.45)
	_tween.tween_property(self, "_lift", 0.38, 0.55).set_trans(Tween.TRANS_BACK)
	_tween.tween_property(self, "_spin", 16.0, 0.5).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "_spin", 0.0, 0.7).set_delay(0.5)
	_tween.tween_callback(activation_vfx.restart).set_delay(0.5)
	_tween.tween_callback(wave.restart).set_delay(0.62)
	_tween.tween_method(_set_flash, 0.0, 0.6, 0.12).set_delay(0.5)
	_tween.tween_method(_set_flash, 0.6, 0.0, 0.55).set_delay(0.62)
	_tween.tween_method(_set_power, 1.0, 2.4, 0.12).set_delay(0.5)
	_tween.tween_method(_set_power, 2.4, 1.0, 0.6).set_delay(0.62)
	_tween.tween_property(self, "_lift", 0.0, 0.6).set_delay(0.62).set_trans(Tween.TRANS_BACK)
