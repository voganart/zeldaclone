@tool
extends StaticBody3D

## Шлюз: три удара чем угодно — заслонка падает, лава уходит на ступень ниже.

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")
const HITS := 3
const WIDE := 3.4
const TALL := 3.0

@export var id: StringName ## То же имя, что в drops у озера
@export var state := 1 ## При этой ступени лавы шлюз уже открыт

var _left := HITS
var _door := Node3D.new()
var _shape: CollisionShape3D
var _hot := KIT.paint(KIT.HOT, true)
var _arrow: MeshInstance3D
var _clock := 0.0


func _ready() -> void:
	collision_layer = 8 | 16
	collision_mask = 0
	var iron := KIT.paint(KIT.IRON)
	for side: int in [-1, 1]:
		KIT.box(self, Vector3(0.6, TALL + 1.6, 0.9), iron, Vector3(side * (WIDE * 0.5 + 0.3), (TALL + 1.6) * 0.5, 0))
	KIT.box(self, Vector3(WIDE + 1.8, 0.6, 1.1), iron, Vector3(0, TALL + 1.6, 0))
	add_child(_door)
	KIT.box(_door, Vector3(WIDE, TALL, 0.5), KIT.paint(Color("#8f6a5c")), Vector3(0, TALL * 0.5, 0))
	for y: float in [0.5, 1.5, 2.5]:
		KIT.box(_door, Vector3(WIDE + 0.02, 0.22, 0.56), _hot, Vector3(0, y, 0))
	_arrow = KIT.tube(self, 0.0, 0.5, 0.9, _hot, Vector3(0, TALL + 2.9, 0))
	_shape = KIT.solid(self, Vector3(WIDE + 1.2, TALL, 0.9), Vector3(0, TALL * 0.5, 0))
	if Engine.is_editor_hint():
		set_process(false)
		return
	var lake := _lake()
	if lake:
		lake.dropped.connect(_check)
		_check(lake.state)


func _lake() -> Node:
	for node in get_parent().find_children("*", "MeshInstance3D", true, false) + get_tree().get_nodes_in_group(&"lava_lake"):
		if node.is_in_group(&"lava_lake"):
			return node
	return null


func _process(delta: float) -> void:
	_clock += delta
	_arrow.position.y = TALL + 2.9 + sin(_clock * 4.0) * 0.2


func take_damage(_amount: float, _knockback: Vector3 = Vector3.ZERO, _is_heavy: bool = false) -> void:
	if _left <= 0:
		return
	_left -= 1
	var spot := global_position + Vector3.UP * 1.2
	AudioManager.play_sfx_3d(KIT.CLANG.pick_random(), spot)
	VfxPool.spawn_effect(KIT.SPARKS, spot)
	if _left > 0:
		create_tween().tween_property(_door, "position:y", -0.55 * (HITS - _left), 0.18).set_trans(Tween.TRANS_BACK)
		return
	_lake().drop(id)


func _check(now: int) -> void:
	if now < state:
		return
	_left = 0
	_arrow.visible = false
	_shape.set_deferred(&"disabled", true)
	create_tween().tween_property(_door, "position:y", -TALL - 0.2, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
