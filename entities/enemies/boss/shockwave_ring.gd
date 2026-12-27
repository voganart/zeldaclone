extends Node3D

## Ударное кольцо: бежит по земле от кулаков босса, перепрыгивается.

@export var speed: float = 5.0
@export var start_radius: float = 2.3
@export var max_radius: float = 13.0
@export var damage: float = 1.0
@export var half_width: float = 0.35 ## Полуширина опасной полосы
@export var danger_height: float = 0.45 ## Ступни выше — кольцо проходит под ногами
@export var knockback: float = 6.0

const SEGMENTS := 48
const FADE_DISTANCE := 2.0
const CREST_HEIGHT := 0.5

static var _mesh: ArrayMesh

var active := true
var boss # ancient_guardian.gd: общая пауза между попаданиями
var _radius := 0.0

@onready var _visual: MeshInstance3D = $Visual

func _ready() -> void:
	_radius = start_radius
	if _mesh == null:
		_mesh = _build_mesh()
	_visual.mesh = _mesh
	_visual.custom_aabb = AABB(Vector3(-max_radius, 0, -max_radius), Vector3(max_radius * 2.0, 1.0, max_radius * 2.0))
	_apply()

func _physics_process(delta: float) -> void:
	_radius += speed * delta
	if _radius >= max_radius:
		queue_free()
		return
	_apply()
	if active:
		_try_hit()

func _apply() -> void:
	_visual.set_instance_shader_parameter("radius", _radius)
	_visual.set_instance_shader_parameter("fade", clampf((max_radius - _radius) / FADE_DISTANCE, 0.0, 1.0))

func _try_hit() -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if not player:
		return
	var to_player := player.global_position - global_position
	var height := to_player.y
	to_player.y = 0.0
	if absf(to_player.length() - _radius) > half_width or height > danger_height or height < -1.0:
		return
	active = false
	var push := to_player.normalized() * knockback
	push.y = 3.0
	if boss == null or (is_instance_valid(boss) and boss.claim_hit()):
		player.take_damage(damage, push, true)

# Профиль волны: крутой передний скат, гребень, пологий хвост. UV.x — сдвиг по радиусу, UV.y — высота
static func _build_mesh() -> ArrayMesh:
	var profile := [Vector2(-0.6, 0.0), Vector2(-0.12, 0.62), Vector2(0.06, 1.0), Vector2(0.3, 0.0)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGMENTS:
		for j in profile.size() - 1:
			for corner in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				var angle: float = TAU * corner[0] / SEGMENTS
				var point: Vector2 = profile[corner[1]]
				st.set_uv(Vector2(point.x, point.y))
				st.add_vertex(Vector3(cos(angle), point.y * CREST_HEIGHT, sin(angle)))
	return st.commit()
