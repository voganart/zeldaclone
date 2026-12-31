extends Node3D

## Сваи-дети вбиты в верном порядке — лава уходит, металл течёт и застывает мостом. Ошибка поднимает все сваи.

signal solved

@export var order: Array[int] = [2, 3, 1] ## Зарубки по порядку, тот же ряд на картине рядом
@export var bridge: Node3D
@export var persistent_id: StringName ## Он же в drops у озера лавы
@export var pour_delay := 2.5 ## Лава сначала отступает

var _next := 0
var _piles: Array[Node] = []


func _ready() -> void:
	_piles = get_children().filter(func(node: Node) -> bool: return node.has_signal(&"driven"))
	for pile in _piles:
		pile.driven.connect(_on_driven)
	if PlayerData.is_persistent_id_complete(PlayerData.visit_id(persistent_id)):
		_next = order.size()
		for pile in _piles:
			pile.set_down()
		bridge.pour.call_deferred(true)


func _on_driven(pile: Node3D) -> void:
	if _next >= order.size():
		return
	if pile.mark == order[_next]:
		_next += 1
		if _next == order.size():
			solved.emit()
			var lake := get_tree().get_first_node_in_group(&"lava_lake")
			if lake:
				lake.drop(persistent_id)
			await get_tree().create_timer(pour_delay).timeout
			bridge.pour()
		return
	_next = 0
	await get_tree().create_timer(0.7).timeout
	for each in _piles:
		if each.is_down:
			each.rise()
