@tool
extends StaticBody3D

## Каменная свистулька: из неё бьёт поток. С раскрытым плащом он поднимает до height, без плаща не действует.
## pause_time > 0 — свистулька дышит: дует blow_time секунд, потом молчит, и герой плавно садится обратно на неё.

@export_range(1.0, 60.0, 0.1) var height: float = 8.0: ## На какую высоту поднимает, от верха свистульки
	set(value):
		height = value
		_resize()
@export_range(1.0, 20.0, 0.1) var strength: float = 6.5 ## Скорость подъёма, м/с
@export_range(0.5, 4.0, 0.05) var radius: float = 1.5:
	set(value):
		radius = value
		_resize()
@export_group("Breath")
@export_range(0.5, 20.0, 0.1) var blow_time: float = 3.5
@export_range(0.0, 10.0, 0.1) var pause_time: float = 0.0 ## 0 — дует без остановки

const BASE := 0.27 # Верх камня
const FADE_TIME := 0.35
const SOFTNESS := 2.5 # Как плавно поток гаснет у верха

var _power := 1.0
var _time := 0.0

@onready var _area: Area3D = $Wind
@onready var _shape: CollisionShape3D = $Wind/Shape
@onready var _swirl: MeshInstance3D = $Swirl
@onready var _feathers: GPUParticles3D = $Feathers


func _ready() -> void:
	_shape.shape = _shape.shape.duplicate()
	_feathers.process_material = _feathers.process_material.duplicate()
	_resize()
	set_process(not Engine.is_editor_hint() and pause_time > 0.0)
	if not Engine.is_editor_hint():
		_area.body_entered.connect(func(body: Node3D) -> void: if body is Player: body.glide_ability.enter_wind(self))
		_area.body_exited.connect(func(body: Node3D) -> void: if body is Player: body.glide_ability.exit_wind(self))


func _process(delta: float) -> void:
	_time = fmod(_time + delta, blow_time + pause_time)
	var blowing := _time < blow_time
	_power = move_toward(_power, 1.0 if blowing else 0.0, delta / FADE_TIME)
	_swirl.set_instance_shader_parameter("power", _power)
	_feathers.emitting = blowing


## Вертикальная скорость, которую поток даёт раскрытому плащу на этой высоте. −INF — не дует
func get_lift(at_height: float) -> float:
	if _power < 0.5:
		return -INF
	return clampf((global_position.y + BASE + height - at_height) * SOFTNESS, -INF, strength)


func _resize() -> void:
	if not is_node_ready():
		return
	var full := height + 1.0
	_shape.shape.radius = radius
	_shape.shape.height = full
	_shape.position.y = BASE + full * 0.5
	_swirl.position.y = BASE
	_swirl.scale = Vector3(radius, full, radius)
	_swirl.set_instance_shader_parameter("height", full)
	_feathers.position.y = BASE
	_feathers.lifetime = full / 2.6
	_feathers.visibility_aabb = AABB(Vector3(-radius, 0.0, -radius), Vector3(radius * 2.0, full, radius * 2.0))
	_feathers.process_material.set_shader_parameter("height", full)
	_feathers.process_material.set_shader_parameter("radius", radius * 0.85)
