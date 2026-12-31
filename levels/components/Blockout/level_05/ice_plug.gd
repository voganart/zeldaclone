@tool
extends StaticBody3D

## Сосулька у ледяной щели: ударил — падает и затыкает её, ветер стихает.

@export var plug_offset := Vector3(0, 0, -3) ## Куда встанет, от своего места
@export var fan: Node3D ## WindFan, который она закроет
@export var push := 9.0 ## С какой силой этот ветер сдувает снежный ком

var is_plugged := false

var _ice := MeshInstance3D.new()


func _ready() -> void:
	collision_layer = 8 | 16
	collision_mask = 0
	var cone := CylinderMesh.new()
	cone.top_radius = 1.1
	cone.bottom_radius = 0.25
	cone.height = 3.4
	cone.radial_segments = 7
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.62, 0.9, 1.0)
	paint.emission_enabled = true
	paint.emission = Color(0.2, 0.5, 0.7)
	cone.material = paint
	_ice.mesh = cone
	_ice.position.y = 2.2
	add_child(_ice)
	var shape := CollisionShape3D.new()
	shape.shape = cone.create_convex_shape()
	shape.position = _ice.position
	add_child(shape)
	if not Engine.is_editor_hint():
		add_to_group(&"ice_plugs")


func take_damage(_amount: float, _knockback: Vector3 = Vector3.ZERO, _is_heavy: bool = false) -> void:
	if is_plugged:
		return
	is_plugged = true
	var tween := create_tween()
	tween.tween_property(self, "position", position + basis * plug_offset - Vector3.UP * 0.6, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		fan.force = 0.0
		fan.visible = false
		fan.process_mode = Node.PROCESS_MODE_DISABLED)


## Куда дует в этой точке; ноль — не дует
func wind_at(point: Vector3) -> Vector3:
	if is_plugged:
		return Vector3.ZERO
	var local := fan.to_local(point)
	var inside: bool = absf(local.x) < fan.size.x * 0.5 and local.z < 0.5 and local.z > -fan.size.z and absf(local.y) < fan.size.y
	return -fan.global_basis.z * push if inside else Vector3.ZERO
