extends SkeletonModifier3D

## Жесты Тико: он немой и отвечает позой. Клипы — hero_reactions.tres (tools/gen_hero_reactions.gd).
## Жест ложится поверх AnimationTree, как присед: дерево не выключается, поэтому вход и выход без щелчка.
## Голова добавляет движение к тому, куда уже смотрит: кивок виден, даже когда в ролике держат взгляд.

const HIT := &"hit" ## Метка удара в клипе
const HEAD := "head.x"
const FADE_IN := 0.08
const FADE_OUT := 0.22 ## Возврат в стойку в конце клипа
const FADE_BREAK := 0.12 ## То же, когда жест оборвали
const FADE_NEXT := 0.15 ## Новый жест поверх недоигранного
const RUN_INPUT := 0.1

## Жест -> эмоция; держится почти до конца клипа
const EMOTIONS: Dictionary[StringName, StringName] = {
	&"nod": &"smile", &"shake_head": &"annoyed", &"startle": &"scared", &"annoyed": &"annoyed", &"joy": &"joy",
	&"call": &"wonder", &"reach": &"sad", &"cape_grip": &"sad", &"punch_ground": &"annoyed",
	&"slip": &"scared",
}

@export var player: Player
@export var clips: AnimationLibrary

var _clip: Animation
var _time := 0.0
var _weight := 0.0
var _broken := false
var _carry := 0.0 # Сколько осталось от позы прошлого жеста
var _last_pose: Array[Transform3D] = []
var _shown_pose: Array[Transform3D] = [] # Кости в последнем кадре жеста
var _bones := PackedInt32Array() # Кость каждой дорожки
var _head_chain := PackedInt32Array() # От корня до головы
var _head_start: Basis # Голова в первом кадре клипа


func _ready() -> void:
	active = false
	set_process(false)
	var skeleton := get_skeleton()
	var bone := skeleton.find_bone(HEAD)
	while bone >= 0:
		_head_chain.insert(0, bone)
		bone = skeleton.get_bone_parent(bone)


## Длина жеста в секундах; 0 — такого нет или сейчас не до него (бежит, в воздухе, бьётся)
## force — жест начинает само состояние героя, спрашивать не о чем
func play(id: StringName, force: bool = false) -> float:
	if not clips.has_animation(id) or not force and (not player.is_on_floor() or _is_busy()):
		return 0.0
	_last_pose = _shown_pose.duplicate()
	_carry = 1.0 if active and _last_pose else 0.0
	_clip = clips.get_animation(id)
	_time = 0.0
	_weight = 0.0
	_broken = false
	_bones.clear()
	for track in _clip.get_track_count():
		_bones.append(get_skeleton().find_bone(_clip.track_get_path(track).get_concatenated_subnames()))
	_head_start = _head_basis(0.0)
	player.face.show_emotion(EMOTIONS[id], maxf(_clip.length - 0.3, 0.1))
	active = true
	set_process(true)
	return _clip.length


## Через сколько секунд от начала жеста кулак бьёт; 0 — удара в нём нет
func hit_time(id: StringName) -> float:
	if clips.has_animation(id) and clips.get_animation(id).has_marker(HIT):
		return clips.get_animation(id).get_marker_time(HIT)
	return 0.0


func _is_busy() -> bool:
	if player.state_machine.current_state.name == &"Slip":
		return player.is_knockbacked
	return (
		player.state_machine.current_state.name != &"Move"
		or player.is_knockbacked
		or player.interaction_cast.is_active
		or player.input_handler.move_vector.length() > RUN_INPUT
	)


func _process(delta: float) -> void:
	_time += delta
	if not _broken and _time < _clip.length and _is_busy():
		_broken = true
		if not player.is_knockbacked: # У боли своё лицо
			player.face.calm()
	if _broken:
		_weight = move_toward(_weight, 0.0, delta / FADE_BREAK)
	else:
		_weight = minf(_time / (FADE_NEXT if _last_pose else FADE_IN), (_clip.length - _time) / FADE_OUT)
	_weight = clampf(_weight, 0.0, 1.0)
	_carry = move_toward(_carry, 0.0, delta / FADE_NEXT)
	if _weight <= 0.0:
		active = false
		_shown_pose.clear()
		set_process(false)
		return
	# Взгляд в роликах — такой же модификатор: жест должен считаться после него
	var last := get_parent().get_child_count() - 1
	if get_index() != last:
		get_parent().move_child(self, last)


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton or not _clip:
		return
	if _carry > 0.0:
		for bone in _last_pose.size():
			skeleton.set_bone_pose(bone, skeleton.get_bone_pose(bone).interpolate_with(_last_pose[bone], smoothstep(0.0, 1.0, _carry)))
	var weight := smoothstep(0.0, 1.0, _weight)
	var head := _head_chain[_head_chain.size() - 1]
	var look := skeleton.get_bone_global_pose(head).basis.orthonormalized()
	for track in _bones.size():
		var bone := _bones[track]
		if _clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
			skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone).lerp(_clip.position_track_interpolate(track, _time), weight))
		else:
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(_clip.rotation_track_interpolate(track, _time), weight))
	var move := Basis(Quaternion.IDENTITY.slerp((_head_start.inverse() * _head_basis(_time)).get_rotation_quaternion(), weight))
	skeleton.set_bone_global_pose(head, Transform3D(look * move, skeleton.get_bone_global_pose(head).origin))
	_shown_pose.clear()
	for bone in skeleton.get_bone_count():
		_shown_pose.append(skeleton.get_bone_pose(bone))


# Поворот головы в клипе, в осях скелета
func _head_basis(time: float) -> Basis:
	var turn := Basis.IDENTITY
	for bone in _head_chain:
		var track := -1
		for i in _bones.size():
			if _bones[i] == bone and _clip.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				track = i
		if track >= 0:
			turn = turn * Basis(_clip.rotation_track_interpolate(track, time))
		else:
			turn = turn * get_skeleton().get_bone_rest(bone).basis.orthonormalized()
	return turn
