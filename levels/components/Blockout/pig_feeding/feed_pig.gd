extends Node3D

## Свинка на лужайке: бегает, голодная — над головой кубик сена. Поймала сено — ест, потом снова проголодается.

const PIG := preload("res://entities/npc/guinea_pig/guinea_pig.tscn")
const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const SND_WHEEK: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/guinea_pig/hurt_wheek_01.wav"), preload("res://assets/audio/sfx/monsters/guinea_pig/hurt_wheek_02.wav"), preload("res://assets/audio/sfx/monsters/guinea_pig/hurt_wheek_03.wav")]
const SND_MUNCH: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/guinea_pig/taunt_munch_01.wav"), preload("res://assets/audio/sfx/monsters/guinea_pig/taunt_munch_02.wav"), preload("res://assets/audio/sfx/monsters/guinea_pig/taunt_munch_03.wav")]
const RUN := 3.4
const EAT_TIME := 1.8
const FULL_TIME := 9.0 ## Столько сыта

var field := 18.0 ## Радиус лужайки
var is_hungry := true

var _goal := Vector3.ZERO
var _wait := 0.0
var _food := 0.0
var _mark: MeshInstance3D
var _pig: Node3D
var _anims: AnimationPlayer


func setup(coat: int, radius: float) -> void:
	field = radius
	_pig = PIG.instantiate()
	_pig.habits = false
	_pig.coat = coat
	add_child(_pig)
	_anims = _pig.get_node("AnimationPlayer")
	_mark = LOOK.box(self, Vector3.ONE * 0.28, Vector3.UP * 1.15, LOOK.paint(Color("#8fce5a"), 0.5))
	_pick_goal()


func _process(delta: float) -> void:
	_mark.rotation.y += delta * 2.0
	if _food > 0.0:
		_food -= delta
		if _food <= FULL_TIME and _anims.current_animation == "sniff":
			_wait = randf_range(0.3, 1.5)
		if _food <= 0.0:
			is_hungry = true
			AudioManager.play_sfx_3d(SND_WHEEK.pick_random(), global_position, true, -4.0)
			_mark.visible = true
		if _food > FULL_TIME:
			return
	if _wait > 0.0:
		_wait -= delta
		_play(&"idle")
		if _wait <= 0.0:
			_pick_goal()
		return
	var way := (_goal - position) * Vector3(1, 0, 1)
	if way.length() < 0.4:
		_wait = randf_range(0.4, 1.8)
		return
	rotation.y = lerp_angle(rotation.y, atan2(way.x, way.z), 1.0 - exp(-8.0 * delta))
	position += way.normalized() * RUN * delta * (1.0 if is_hungry else 0.6)
	_play(&"run" if is_hungry else &"walk")


## Поймала сено. Ложь — сыта, не берёт
func feed() -> bool:
	if not is_hungry:
		return false
	is_hungry = false
	_mark.visible = false
	_food = FULL_TIME + EAT_TIME
	AudioManager.play_sfx_3d(SND_MUNCH.pick_random(), global_position)
	_play(&"sniff")
	var tween := create_tween()
	tween.tween_property(_pig, "scale", Vector3(1.2, 0.8, 1.2), 0.1)
	tween.tween_property(_pig, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return true


## Позвали морковкой: бежит туда
func call_to(point: Vector3) -> void:
	if _food <= FULL_TIME:
		_wait = 0.0
		_goal = get_parent().to_local(point)


func _pick_goal() -> void:
	var turn := randf() * TAU
	_goal = Vector3(sin(turn), 0, cos(turn)) * sqrt(randf()) * field


func _play(clip: StringName) -> void:
	if _anims.current_animation != clip:
		_anims.play(clip, 0.15)
