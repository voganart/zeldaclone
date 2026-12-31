extends StaticBody3D

## То, по чему можно ударить отдельно от Титана: его кулак на полу и рычаг бака

signal struck(amount: float, is_heavy: bool, by_hammer: bool)

var finisher_breaks := 0 ## Молот на время удара пишет сюда число больше нуля (hammer.gd)
var armored := false ## Корка: молот бьёт по ней в полную силу


func armor_left() -> int:
	return int(armored)


func take_damage(amount: float, _knockback: Vector3, is_heavy: bool = false) -> void:
	struck.emit(amount, is_heavy, finisher_breaks > 0)
