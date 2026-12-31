extends AnimatableBody3D

## Срезка наверх: клеть стоит внизу. Встал — едет, постоял и поехала обратно, когда снова встанут.
## Крышка lid наверху закрывает колодец, пока клеть не поднимется в первый раз.

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")

@export var rise := 16.5
@export var speed := 4.0
@export var size := Vector3(3.8, 0.4, 3.8)
@export var lid: Node3D

var current_velocity := Vector3.ZERO ## Читает герой: прыжок с движущегося пола

var _home: Vector3
var _up := false
var _moving := false
var _stood := 0.0
var _left := false


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	_home = position
	LOOK.solid(self, size, Vector3.DOWN * size.y * 0.5)
	LOOK.box(self, size, Vector3.DOWN * size.y * 0.5, LOOK.paint(Color(0.85, 0.65, 0.35), 0.25))
	for x: float in [-1.0, 1.0]:
		LOOK.box(self, Vector3(0.18, 0.3, size.z), Vector3(x * (size.x * 0.5 - 0.1), 0.15, 0.0), LOOK.paint(Color(1.0, 0.8, 0.3), 1.2))


func _physics_process(delta: float) -> void:
	current_velocity = Vector3.ZERO
	if not _moving:
		var on := _has_hero()
		_left = _left or not on
		_stood = _stood + delta if on and _left else 0.0
		if _stood > 0.7:
			_moving = true
			_up = not _up
			_left = false
			if lid:
				lid.queue_free()
				lid = null
		return
	var next := position.move_toward(_home + Vector3.UP * (rise if _up else 0.0), speed * delta)
	current_velocity = (next - position) / delta
	if next == position:
		_moving = false
		_stood = 0.0
	position = next


func _has_hero() -> bool:
	var hero := get_tree().get_first_node_in_group("player") as Node3D
	var way := hero.global_position - global_position if hero else Vector3.INF
	return absf(way.x) < size.x * 0.5 and absf(way.z) < size.z * 0.5 and absf(way.y) < 0.5
