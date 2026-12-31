extends Cutscene

## Ролики зала. open_door — волны снаружи пройдены, колючки на входе рассыпаются. wake_up — Цветок стоит как украшение, просыпается и рычит на героя. bloom — напоенный, он зацветает.

signal skipped

const COME_TIME := 0.9


func wake_up(player: Player, level: Node, boss: Node3D) -> void:
	_begin(player, level)
	var face := boss.global_position + Vector3.UP * 3.0
	var to_hero := (player.global_position - boss.global_position).slide(Vector3.UP).normalized()
	var side := to_hero.cross(Vector3.UP)
	player.global_rotation.y = atan2(-to_hero.x, -to_hero.z)
	player.reset_physics_interpolation()
	# Из-за плеча героя к серому неподвижному цветку
	_shot(player.global_position + to_hero * 2.6 + side * 1.3 + Vector3.UP * 2.1, boss.global_position + to_hero * 7.0 + side * 1.0 + Vector3.UP * 2.4, face, 2.8)
	# Лицо: веки, взгляд, ухмылка
	_tween.tween_callback(boss.wake.bind(player.global_position))
	_shot(boss.global_position + to_hero * 6.0 - side * 0.4 + Vector3.UP * 2.6, boss.global_position + to_hero * 4.6 - side * 0.3 + Vector3.UP * 2.7, face, 3.6)
	# Рёв снизу и сбоку: камера вернётся мимо героя, а не сквозь него
	_tween.tween_callback(boss.roar)
	_shot(boss.global_position + to_hero * 6.0 + side * 3.8 + Vector3.UP * 0.9, boss.global_position + to_hero * 5.6 + side * 3.6 + Vector3.UP * 0.9, face, 1.9)
	_return_to_game()
	_start_input()
	await _done
	if _skipping:
		skipped.emit()
	_give_back()


func open_door(player: Player, level: Node, door: Vector3, fall: Callable) -> void:
	_begin(player, level)
	_shot(door + Vector3(3.6, 2.4, 13.5), door + Vector3(1.2, 1.9, 11.5), door + Vector3.UP * 4.0, 1.0)
	_tween.tween_callback(fall)
	_shot(door + Vector3(1.2, 1.9, 11.5), door + Vector3(0.4, 1.8, 10.0), door + Vector3.UP * 4.0, 2.6)
	_return_to_game()
	_start_input()
	await _done
	if _skipping:
		skipped.emit()
	_give_back()


func bloom(player: Player, level: Node, boss: Node3D) -> void:
	_begin(player, level)
	var face := boss.global_position + Vector3.UP * 2.9
	var front := Vector3(sin(boss.get_aim()), 0.0, cos(boss.get_aim()))
	var side := front.cross(Vector3.UP)
	_shot(boss.global_position + front * 10.0 + side * 3.0 + Vector3.UP * 4.6, boss.global_position + front * 8.4 + side * 1.6 + Vector3.UP * 3.8, face, 1.8)
	_tween.tween_callback(boss.bloom)
	_shot(boss.global_position + front * 8.4 + side * 1.6 + Vector3.UP * 3.8, boss.global_position + front * 7.2 - side * 0.8 + Vector3.UP * 3.0, face, 5.4)
	_return_to_game()
	_start_input()
	await _done
	if _skipping:
		skipped.emit()
	_give_back()


func _begin(player: Player, level: Node) -> void:
	_take_over(player, level.hud, level.phantom_camera.get_node("CameraInput"))
	_black.color.a = 0.0
	_tween = create_tween()
	for bar in _bars:
		bar.scale.y = 0.0
	create_tween().tween_property(_bars[0], "scale:y", 1.0, COME_TIME)
	create_tween().tween_property(_bars[1], "scale:y", -1.0, COME_TIME)


func _shot(from: Vector3, to: Vector3, target: Vector3, time: float) -> void:
	_tween.tween_method(func(weight: float) -> void: _camera.look_at_from_position(from.lerp(to, weight), target),
			0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
