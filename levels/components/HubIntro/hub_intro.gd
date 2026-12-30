class_name HubIntro
extends Cutscene

## Первый приход в Осколок Дома: пара фраз крупным планом. Тико, Хранитель, Тико кивает, Хранитель.
## Дальше Хранитель рассказывает уже поверх игры, см. levels/hub.gd.

const NAME_KEY := "name_keeper"

@onready var _line: StoryLine = $StoryLine


func play(player: Player, keeper: Node3D, hud: Control, camera_input: Node) -> void:
	_take_over(player, hud, camera_input)
	_black.color.a = 0.0
	_start_input()
	var hero := player.global_position + Vector3.UP * 1.15
	var face := keeper.global_position + Vector3.UP * 1.95
	var to_keeper := (face - hero).slide(Vector3.UP).normalized()
	var hero_side := to_keeper.cross(Vector3.UP)
	var front := keeper.global_basis.z.normalized()
	var front_side := front.cross(Vector3.UP)
	player.global_rotation.y = atan2(to_keeper.x, to_keeper.z)
	player.reset_physics_interpolation()

	_tween = create_tween()
	_shot(hero + to_keeper * 3.0 + hero_side * 1.1, hero + to_keeper * 2.4 + hero_side * 0.9, hero, 1.5)
	_shot(face + front * 3.4 - front_side * 0.9, face + front * 3.0 - front_side * 0.8, face, 2.9)
	_during(0.15, _speak.bind(keeper, "hub_film_1", 1.0))
	_shot(hero + to_keeper * 2.0 + hero_side * 0.6, hero + to_keeper * 1.8 + hero_side * 0.5, hero, 1.5)
	_during(0.2, func() -> void: player.react(&"nod"))
	_shot(face + front * 3.0 + front_side * 0.8, face + front * 2.7 + front_side * 0.7, face, 3.6)
	_during(0.15, _speak.bind(keeper, "hub_film_2", 1.0))
	_return_to_game()
	await _done
	_line.hide_line()
	_give_back()


## Строка внизу экрана с его бормотанием, игра при этом идёт
func say(keeper: Node3D, key: String) -> void:
	await _speak(keeper, key, 1.6)


func _speak(keeper: Node3D, key: String, hold: float) -> void:
	_line.say(NAME_KEY, key, hold)
	keeper.murmur(key)
	await get_tree().create_timer(tr(key).length() * StoryLine.LETTER_TIME + hold + 0.6, false).timeout


func _shot(from: Vector3, to: Vector3, target: Vector3, time: float) -> void:
	_tween.tween_method(func(weight: float) -> void:
		_camera.look_at_from_position(from.lerp(to, weight), target),
		0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _during(delay: float, action: Callable) -> void:
	_tween.parallel().tween_callback(action).set_delay(delay)
