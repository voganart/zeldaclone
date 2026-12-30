extends Node3D

## Вабо, украденные духом: летят от Тико, кружат вокруг вора и высыпаются, когда дух их роняет.

const VABO := preload("res://assets/models/interactive/items_Vabo.res")
const VABO_POOL := 1
const MAX_LOOT := 30 ## Больше дух не унесёт
const MAX_SHOWN := 6 ## Сколько камней видно вокруг духа
const FLY_TIME := 0.45

var amount := 0

var _stones: Array[MeshInstance3D] = []
var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	for i in _stones.size():
		var angle := _time * 2.2 + TAU * i / _stones.size()
		_stones[i].position = Vector3(cos(angle) * 0.75, 0.9 + sin(_time * 3.0 + i) * 0.12, sin(angle) * 0.75)
		_stones[i].rotation.y = _time * 3.0


## Сколько на самом деле поместилось
func take(wanted: int, from: Vector3) -> int:
	var taken := mini(wanted, MAX_LOOT - amount)
	amount += maxi(taken, 0)
	for i in mini(taken, MAX_SHOWN):
		_fly(from, i)
	return maxi(taken, 0)


func _fly(from: Vector3, index: int) -> void:
	var stone := _make_stone()
	stone.top_level = true
	stone.global_position = from
	var side := Vector3(randf_range(-0.7, 0.7), randf_range(0.7, 1.4), randf_range(-0.7, 0.7))
	var tween := stone.create_tween()
	tween.tween_interval(index * 0.06)
	tween.tween_method(
		func(t: float) -> void:
			stone.global_position = from.lerp(global_position + Vector3.UP * 0.9, t * t) + side * sin(t * PI),
		0.0, 1.0, FLY_TIME)
	tween.tween_callback(_catch.bind(stone))


func _catch(stone: MeshInstance3D) -> void:
	if amount == 0 or _stones.size() >= mini(amount, MAX_SHOWN):
		stone.queue_free()
		return
	stone.top_level = false
	_stones.append(stone)


func spill() -> void:
	for i in amount:
		var angle := TAU * i / amount + randf_range(-0.2, 0.2)
		var side := Vector3(cos(angle), 0.0, sin(angle))
		var item: RigidBody3D = ItemPool.spawn_item(VABO_POOL, global_position + Vector3.UP + side * 0.2)
		if item:
			item.linear_velocity = side * randf_range(1.2, 2.6) + Vector3.UP * randf_range(2.5, 4.0)
	amount = 0
	for stone in _stones:
		stone.queue_free()
	_stones.clear()


func _make_stone() -> MeshInstance3D:
	var stone := MeshInstance3D.new()
	stone.mesh = VABO
	stone.scale = Vector3.ONE * 0.45
	stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stone.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(stone)
	return stone
