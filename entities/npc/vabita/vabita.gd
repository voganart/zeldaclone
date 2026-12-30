class_name Vabita
extends Node3D

## Вабита — светлое воспоминание о бабушке Тико. Появляется, показывает приём и тает.
## Скелет у неё от Тико, поэтому play() понимает и её клипы, и его: по полному имени (Boy_roll) или короткому (roll).

const HIT_TIME := 0.42 ## Когда кулак в клипе punch долетает до цели
const HERO := "res://assets/models/characters/character.glb"
const HERO_LIBRARY := &"tiko"
const HERO_CLIPS: Dictionary[StringName, StringName] = {
	&"attack_1": &"Boy_attack_naked_1", &"attack_2": &"Boy_attack_naked_2", &"attack_3": &"Boy_attack_naked_3",
	&"jump": &"Boy_jump_start", &"double_jump": &"Boy_jump_start", &"fall": &"Boy_jump_mid", &"land": &"Boy_jump_end",
	&"roll": &"Boy_roll", &"dash": &"Boy_air_dash", &"run": &"Boy_run", &"walk": &"Boy_walk", &"dance": &"Boy_dance",
}
const IDLE_BLEND := 0.35
const LIGHT_ENERGY := 1.3

## Доля пути, которую клипы Тико сами проходят вперёд (перекат — 4,6 м). 0 — всё на месте, двигает ролик.
@export_range(0.0, 1.0) var travel := 0.0

static var _hero_library: AnimationLibrary

var visibility := 0.0:
	set(value):
		visibility = value
		if is_node_ready():
			_mesh.set_instance_shader_parameter(&"visibility", value)
			_light.light_energy = LIGHT_ENERGY * value

var _tween: Tween

@onready var _mesh: MeshInstance3D = $Model/root/Skeleton3D/Vabita_mesh
@onready var _player: AnimationPlayer = $AnimationPlayer
@onready var _light: OmniLight3D = $Light
@onready var _sparks: GPUParticles3D = $Sparks
@onready var _burst: GPUParticles3D = $Burst
@onready var _eyes: Array[Node3D] = [$Model/root/Skeleton3D/Eyes/L, $Model/root/Skeleton3D/Eyes/R]


func _ready() -> void:
	if not _hero_library:
		_hero_library = _load_hero_library()
	_player.add_animation_library(HERO_LIBRARY, _hero_library)
	_player.animation_finished.connect(func(_clip: StringName) -> void: _player.play(&"idle", IDLE_BLEND))
	_player.play(&"idle")
	visibility = 0.0
	close_eyes()
	hide()


func _process(_delta: float) -> void:
	if travel > 0.0 and visible:
		global_position += $Model.global_basis * _player.get_root_motion_position() * travel


func appear(time := 1.2) -> void:
	show()
	_sparks.emitting = true
	_burst.restart()
	await _fade(1.0, time)


func vanish(time := 1.2) -> void:
	_sparks.emitting = false
	_burst.restart()
	if await _fade(0.0, time):
		hide()


## Глаза у неё всегда закрыты улыбкой. Открывает она их один раз — когда прощается
func open_eyes(time := 0.35) -> void:
	_mesh.set_instance_shader_parameter(&"eyes_open", 1.0)
	for eye in _eyes:
		eye.show()
		eye.scale.y = 0.05
		create_tween().tween_property(eye, ^"scale:y", 1.0, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_eyes() -> void:
	_mesh.set_instance_shader_parameter(&"eyes_open", 0.0)
	for eye in _eyes:
		eye.hide()


## Длина клипа в секундах; 0 — такого клипа нет
func play(animation: StringName, blend := 0.25) -> float:
	var clip := animation
	if not _player.has_animation(clip):
		clip = StringName("%s/%s" % [HERO_LIBRARY, HERO_CLIPS.get(animation, animation)])
	if not _player.has_animation(clip):
		push_warning("У Вабиты нет клипа %s" % animation)
		return 0.0
	if _player.current_animation == clip:
		_player.seek(0.0) # Второй прыжок подряд начинается заново
	_player.play(clip, blend)
	return _player.get_animation(clip).length


## false — показ перебили новым вызовом
func _fade(to: float, time: float) -> bool:
	if _tween:
		_tween.kill()
	var tween := create_tween()
	_tween = tween
	tween.tween_property(self, ^"visibility", to, maxf(time, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	while tween.is_valid() and tween.is_running():
		await get_tree().process_frame
	return _tween == tween


## Клипы лежат в модели Тико: берём их оттуда. Вызовы методов (удар, шаги) — дело героя, у неё они выключены
static func _load_hero_library() -> AnimationLibrary:
	var hero: Node = load(HERO).instantiate()
	var player: AnimationPlayer = hero.get_node("AnimationPlayer")
	var library := AnimationLibrary.new()
	for clip in player.get_animation_list():
		var animation := player.get_animation(clip)
		for track in animation.get_track_count():
			if animation.track_get_type(track) == Animation.TYPE_METHOD:
				if animation == player.get_animation(clip):
					animation = animation.duplicate()
				animation.track_set_enabled(track, false)
		library.add_animation(clip, animation)
	hero.free()
	return library
