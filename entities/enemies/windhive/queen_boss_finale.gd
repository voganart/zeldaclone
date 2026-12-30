extends Cutscene

## Конец боя: камера смотрит, как с Королевы слетает маска и она закрывает собой малышей.
## Что делает Королева, решает queen_boss.gd; здесь только камера, полосы и пропуск.

signal skipped

const COME_TIME := 1.1


func play(player: Player, level: Node, look_at_point: Vector3, from: Vector3, close: Vector3, hold: float) -> void:
	_take_over(player, level.hud, level.phantom_camera.get_node("CameraInput"))
	_black.color.a = 0.0
	for bar in _bars:
		bar.scale.y = 0.0
	var start := _camera.global_transform
	var wide := Transform3D(Basis.IDENTITY, from).looking_at(look_at_point)
	var near := Transform3D(Basis.IDENTITY, close).looking_at(look_at_point + Vector3.UP * 0.2)
	_tween = create_tween()
	_tween.tween_method(func(t: float) -> void: _camera.global_transform = start.interpolate_with(wide, smoothstep(0.0, 1.0, t)), 0.0, 1.0, COME_TIME)
	_tween.parallel().tween_property(_bars[0], "scale:y", 1.0, COME_TIME)
	_tween.parallel().tween_property(_bars[1], "scale:y", -1.0, COME_TIME)
	_tween.tween_method(func(t: float) -> void: _camera.global_transform = wide.interpolate_with(near, smoothstep(0.0, 1.0, t)), 0.0, 1.0, maxf(hold - COME_TIME, 0.1))
	_return_to_game()
	_start_input()
	await _done
	if _skipping:
		skipped.emit()
	_give_back()
