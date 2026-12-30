extends "res://entities/enemies/windhive/enemy_windhive_flyer.gd"

## Жужулаец уровня: пикирует, выхватывает Вабо и улетает с ними. Сбил — маска слетает, Вабо
## сыплются обратно, а малыш мирно улетает. У Королевы свои — zhuzhulaec_minion.gd.

signal gone ## Больше не враг: маска слетела или улетел с добычей

const WARN := Color(1.0, 0.25, 0.1)

@export_group("Steal")
@export_range(0.0, 1.0) var steal_share: float = 0.1 ## Какую долю Вабо героя выхватывает
@export var steal_max: int = 6 ## Больше стольких за раз не унесёт

@onready var loot: Node3D = $Loot
@onready var _body: MeshInstance3D = $Monstr/Zhuzhulaec/Skeleton3D/Body
@onready var _crystal: MeshInstance3D = $Monstr/Zhuzhulaec/Skeleton3D/Crystal
@onready var mask: MeshInstance3D = $Monstr/Zhuzhulaec/Skeleton3D/Mask


func _ready() -> void:
	_crystal.visible = false
	await super()


func glow(strength: float) -> void:
	_body.set_instance_shader_parameter(&"hit_flash_color", WARN)
	_body.set_instance_shader_parameter(&"hit_flash_strength", strength)


func can_steal() -> bool:
	return PlayerData.current_vabo > 0


func steal() -> void:
	var wanted := clampi(ceili(PlayerData.current_vabo * steal_share), 1, steal_max)
	PlayerData.set_vabo(PlayerData.current_vabo - loot.take(wanted, player.global_position + Vector3.UP * 0.7))
	_crystal.visible = true


# С добычей в лапах держится еле-еле: сбивает любой удар
func take_damage(amount: float, knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	glow(0.0)
	super(maxf(amount, health_component.current_health) if loot.amount > 0 else amount, knockback_force, is_heavy_attack)


func _finalize_death() -> void:
	drop_loot()
	super()
	remove_from_group(GameConstants.GROUP_ENEMIES)
	collision_layer = 0
	gone.emit()


func drop_loot() -> void:
	loot.spill()
	_crystal.visible = false


## Перестаёт драться сам, как жужулаец Королевы
func leave() -> void:
	if not is_dead():
		_finalize_death()


## Удрал с добычей: больше не враг, но и наград за него нет
func escape() -> void:
	AIDirector.return_attack_token(self)
	set_combat_music(false)
	died.emit()
	gone.emit()
	queue_free()
