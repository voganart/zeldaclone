extends "enemy_garden_base.gd"

## Бубулек: мелочь из лопнувшего Бубулайца. Скачет, кусает с прыжка, гибнет с одного удара.

@export_group("Birth")
@export var pop_up: float = 6.0 ## Подскок при появлении, м/с
@export var birth_safety: float = 0.35 ## Столько секунд его не задеть: удар, добивший большого, не бьёт мелких

var _safe := 0.0


func _physics_process(delta: float) -> void:
	_safe -= delta
	super(delta)


## Вылетел из лопнувшей капли и сразу в бой
func pop_out(push: Vector3) -> void:
	_safe = birth_safety
	hear_alert(player)
	velocity = push + Vector3.UP * pop_up
	is_knocked_back = true
	knockback_timer = 0.3


func take_damage(amount: float, knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	if _safe <= 0.0:
		super(amount, knockback_force, is_heavy_attack)
