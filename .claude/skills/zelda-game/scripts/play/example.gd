extends "mp_lvl.gd"
## Образец: открыть уровень, поставить героя, снять кадр. Скопировать и поменять
func _run() -> void:
	setup() # Сначала всегда: своё временное сохранение, файлы автора не трогаем
	change_scene_to_file("res://levels/Level_01.tscn"); await level()
	await put(Vector3(2, 0.5, 5))
	await view(p.global_position + Vector3(4, 5, 7), p.global_position + Vector3.UP, "example", 50.0)
	finish() # Последним всегда: убирает временное сохранение
