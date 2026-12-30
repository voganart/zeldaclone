@tool
class_name EnemyZone
extends Area3D

## Область врагов: они не замечают игрока, пока он в неё не войдёт, и патрулируют внутри.
## Привязанный алтарь просыпается только после победы над всеми врагами области.

signal cleared

@export var size := Vector3(10, 4, 10):
	set(value):
		size = value
		_apply_size()
@export var enemies: Array[Enemy] = []
@export var memory_node: MemoryNode

var _alive := 0


func _ready() -> void:
	_apply_size()
	if Engine.is_editor_hint():
		return
	# Возродились у этого алтаря: враги вокруг него уже побеждены
	if memory_node and PlayerData.active_checkpoint_id == String(memory_node.checkpoint_id):
		for enemy in enemies:
			enemy.queue_free()
		return
	for enemy in enemies:
		_adopt(enemy)
	_alive = enemies.size()
	if memory_node and _alive > 0:
		memory_node.set_locked(true)


## Ещё один враг области, уже во время игры
func add_enemy(enemy: Enemy) -> void:
	enemies.append(enemy)
	_adopt(enemy)
	_alive += 1


func _adopt(enemy: Enemy) -> void:
	enemy.vision_component.watch_area = self
	enemy.patrol_zone = self
	enemy.died.connect(_on_enemy_died)


func _on_enemy_died() -> void:
	_alive -= 1
	if _alive > 0:
		return
	if memory_node:
		memory_node.set_locked(false)
	cleared.emit()


func _apply_size() -> void:
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if not shape_node:
		return
	var box := BoxShape3D.new()
	box.size = size
	shape_node.shape = box
	shape_node.position.y = size.y * 0.5
