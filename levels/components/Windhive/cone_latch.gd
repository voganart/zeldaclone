extends StaticBody3D

## Крепление верёвки: принимает удар кулака или меча. Что делать дальше, решает cone_trap.gd

signal hit


func take_damage(_amount: float, _knockback: Vector3 = Vector3.ZERO, _is_heavy: bool = false) -> void:
	hit.emit()
