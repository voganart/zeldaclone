class_name WakeUpCutscene
extends Cutscene

## Начало игры: Тико лежит на земле, приходит в себя и встаёт. Играет один раз за прохождение.
## Точки камеры — дети узла: Marker3D в осях героя (+Z вперёд). Камера проходит их по порядку.

const SEEN_ID := &"level01_wake_up"
const ANIMATION := &"boy_wake_up"

@export var animation: Animation
@export var cloth_sound: AudioStream
@export var step_sound: AudioStream
@export var hold_time := 1.2 ## Тико лежит неподвижно


func should_play() -> bool:
	return PlayerData.active_checkpoint_id.is_empty() and not PlayerData.is_persistent_id_complete(SEEN_ID)


## Ждать до конца: await play(...)
func play(player: Player, hud: Control, camera_input: Node) -> void:
	PlayerData.complete_persistent_id(SEEN_ID)
	_take_over(player, hud, camera_input)
	global_transform = _player.global_transform

	var tree: AnimationTree = _player.get_node("character/AnimationTree")
	var clips: AnimationPlayer = _player.get_node("character/AnimationPlayer")
	var library := clips.get_animation_library(&"")
	if not library.has_animation(ANIMATION):
		library.add_animation(ANIMATION, animation)
	tree.active = false
	var speed := clips.speed_scale
	clips.speed_scale = 0.0
	clips.play(ANIMATION, 0.0)
	clips.seek(0.0, true)
	_player.face.show_emotion(&"blink", 0.0, 0.0)

	_move_camera(0.0)
	MusicBrain.play_story_music(3.0)
	while SceneManager.is_transitioning():
		await get_tree().process_frame

	_start_input()
	_tween = create_tween()
	_tween.tween_property(_black, "color:a", 0.0, 1.8).set_trans(Tween.TRANS_SINE)
	_tween.parallel().tween_method(_move_camera, 0.0, 1.0, hold_time + animation.length).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.parallel().tween_callback(clips.set_speed_scale.bind(1.0)).set_delay(hold_time)
	for cue: Array in [[2.4, cloth_sound], [3.5, step_sound], [4.5, step_sound]]:
		_tween.parallel().tween_callback(AudioManager.play_sfx_3d.bind(cue[1], _player.global_position, true, -4.0)).set_delay(hold_time + cue[0])
	_tween.parallel().tween_callback(_player.face.calm.bind(0.5)).set_delay(hold_time + 0.5)
	_tween.tween_callback(tree.set_active.bind(true))
	_return_to_game()
	await _done

	clips.speed_scale = speed
	tree.active = true
	_player.face.calm()
	_give_back()


# Камера проходит точки плавной кривой и смотрит на голову, а к концу — на всего героя
func _move_camera(progress: float) -> void:
	var points: Array[Vector3] = []
	for child in get_children():
		if child is Marker3D:
			points.append(child.position)
	var at := progress * (points.size() - 1)
	var i := mini(int(at), points.size() - 2)
	var place := points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, points.size() - 1)], at - i)
	var head := _player.get_node("character/root/Skeleton3D") as Skeleton3D
	var target := head.global_transform * head.get_bone_global_pose(head.find_bone("head.x")).origin
	target = target.lerp(_player.global_position + Vector3.UP * look_height, 0.35)
	_camera.look_at_from_position(global_transform * place, target)
