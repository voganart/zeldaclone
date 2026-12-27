class_name VisionIndicator
extends MeshInstance3D

## Показывает на земле, где спокойный враг увидит или услышит игрока.
## Видна только рядом с игроком; в бою исчезает. Создаёт его VisionComponent.

const RAYS := 48
const RAY_HEIGHT := 0.75

@export var show_distance := 14.0
@export var fade_time := 0.35
@export var ray_interval := 0.1
@export_flags_3d_physics var wall_mask := 8 | 64 | 256

var vision: VisionComponent
var enemy: Enemy

var _opacity := 0.0
var _ray_timer := 0.0
var _clip := PackedFloat32Array()
var _material: ShaderMaterial


func _ready() -> void:
	top_level = true
	_material = material_override
	_clip.resize(RAYS)
	_clip.fill(vision.sight_range)
	var box := BoxMesh.new()
	box.size = Vector3(vision.sight_range * 2.0, 1.6, vision.sight_range * 2.0)
	mesh = box
	_material.set_shader_parameter("sight_radius", vision.sight_range)
	_material.set_shader_parameter("half_angle", deg_to_rad(vision.sight_angle * 0.5))
	hide()


func _process(delta: float) -> void:
	var player := enemy.player
	var wanted := false
	if is_instance_valid(player) and enemy.is_unaware():
		wanted = enemy.global_position.distance_to(player.global_position) < show_distance
	_opacity = move_toward(_opacity, 1.0 if wanted else 0.0, delta / fade_time)
	visible = _opacity > 0.0
	if not visible:
		return
	global_position = enemy.global_position
	_material.set_shader_parameter("opacity", _opacity)
	_material.set_shader_parameter("center", global_position)
	_material.set_shader_parameter("yaw", enemy.global_rotation.y)
	_material.set_shader_parameter("hear_radius", vision.get_hear_range())
	_material.set_shader_parameter("awareness", vision.awareness)


func _physics_process(delta: float) -> void:
	_ray_timer -= delta
	if not visible or _ray_timer > 0.0:
		return
	_ray_timer = ray_interval
	var space := get_world_3d().direct_space_state
	var from := enemy.global_position + Vector3.UP * RAY_HEIGHT
	var query := PhysicsRayQueryParameters3D.create(from, from, wall_mask)
	for i in RAYS:
		var angle := enemy.global_rotation.y + (float(i) / RAYS - 0.5) * TAU
		query.to = from + Vector3(sin(angle), 0.0, cos(angle)) * vision.sight_range
		var hit := space.intersect_ray(query)
		_clip[i] = from.distance_to(hit.position) if hit else vision.sight_range + 1.0
	_material.set_shader_parameter("clip_dist", _clip)
