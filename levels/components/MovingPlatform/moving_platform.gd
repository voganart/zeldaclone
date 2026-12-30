@tool
extends Node3D

@export_category("Movement Configuration")
@export var platform_node: AnimatableBody3D

@export var move_offset: Vector3 = Vector3(0, 0, 0):
	set(value):
		move_offset = value
		if Engine.is_editor_hint():
			_update_debug_line()
			_update_platform_position()

@export_range(0.0, 1.0) var preview_progress: float = 0.0:
	set(value):
		preview_progress = value
		if Engine.is_editor_hint():
			_update_platform_position()

@export var speed: float = 3.0
@export var pause_at_ends: float = 1.0
@export var enabled: bool = true
## Время пути в одну сторону, сек. 0 — считается из speed. Одинаковое у соседних
## платформ держит их в одной фазе: цикл у всех идёт от общих часов.
@export var travel_time: float = 0.0
## Сдвиг по циклу: 0 — стартует из начала, 0.5 — из конца пути.
@export_range(0.0, 1.0) var phase: float = 0.0
## Светящиеся точки вдоль пути: видно, куда платформа приедет.
@export var show_path: bool = true

@export_group("Animation")
@export var transition_type: Tween.TransitionType = Tween.TRANS_SINE
@export var ease_type: Tween.EaseType = Tween.EASE_IN_OUT

@export_category("Destruction")
@export var is_fragile: bool = false
@export var stand_time: float = 0.0 ## Сколько можно простоять до предупреждения. 0 — сразу
@export var collapse_delay: float = 1.0 ## Сколько мигает и дрожит перед падением
@export var respawn_time: float = 3.0

var _body: AnimatableBody3D
var _trigger: Area3D
var _rider: Node3D
var _stood: float = 0.0
var _visuals: MeshInstance3D
var _visuals_rest: Vector3
var _blink: StandardMaterial3D

const RATTLE_SOUND := preload("res://assets/audio/sfx/water/stone_rattle.wav")
const CRUMBLE_SOUND := preload("res://assets/audio/sfx/water/stone_crumble.wav")
const CRACKS_MATERIAL := preload("res://levels/components/MovingPlatform/Mat_platform_cracks.tres")
const CRUMBLE_VFX := 12
const BLINKS := 4

# Дебаг
var debug_mesh_instance: MeshInstance3D
var debug_mesh: ImmediateMesh

var start_pos: Vector3 = Vector3.ZERO
var target_pos: Vector3 = Vector3.ZERO

# Общие часы всех платформ: идут только пока игра не на паузе
static var _clock: float = 0.0
static var _clock_frame: int = -1

const PATH_DOT_SPACING: float = 1.0
const PATH_DOT_COLOR := Color(0.45, 0.95, 1.0)
# За столько секунд до отправления платформа вздрагивает
const DEPART_WARNING_TIME: float = 0.45

var is_collapsing: bool = false

# === ФИЗИКА ===
# Эту переменную будет читать игрок при прыжке
var current_velocity: Vector3 = Vector3.ZERO
var _prev_global_pos: Vector3 = Vector3.ZERO

func _ready() -> void:
	_initialize_nodes()
	
	start_pos = Vector3.ZERO 
	target_pos = move_offset
	
	if Engine.is_editor_hint():
		_setup_debug_drawing()
		_update_debug_line()
		_update_platform_position()
		return

	if _body:
		_update_platform_position()
		_prev_global_pos = _body.global_position
		# ВАЖНО: Включаем sync_to_physics, чтобы CharacterBody3D корректно ездил на платформе
		_body.sync_to_physics = true
	
	if is_fragile and _body:
		_setup_fragile()
	
	if enabled and not move_offset.is_zero_approx():
		_apply_schedule()
		if show_path:
			_create_path_dots()

func _initialize_nodes() -> void:
	if platform_node:
		_body = platform_node
	else:
		var child = get_node_or_null("PlatformBody")
		if child is AnimatableBody3D:
			_body = child
		else:
			for c in get_children():
				if c is AnimatableBody3D:
					_body = c
					break

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not _body: return
	
	if _clock_frame != Engine.get_physics_frames():
		_clock_frame = Engine.get_physics_frames()
		_clock += delta
	if is_fragile:
		_update_fragile(delta)
	if enabled and not is_collapsing:
		_apply_schedule()
	
	var curr_g_pos = _body.global_position
	if delta > 0.0001:
		var diff = curr_g_pos - _prev_global_pos
		# Фильтр телепортации: если смещение слишком огромное, считаем скорость 0
		if diff.length_squared() > 4.0: 
			current_velocity = Vector3.ZERO
		else:
			current_velocity = diff / delta
	else:
		current_velocity = Vector3.ZERO
		
	_prev_global_pos = curr_g_pos

# --- ДВИЖЕНИЕ ---
func _get_travel_time() -> float:
	if travel_time > 0.0:
		return travel_time
	return maxf(move_offset.length() / maxf(speed, 0.1), 0.1)

# Положение — чистая функция общих часов, поэтому фазы соседних платформ не расползаются
func _apply_schedule() -> void:
	var travel := _get_travel_time()
	var half := travel + pause_at_ends
	# Старое поле preview_progress тоже задаёт стартовую точку, если phase не тронут
	var start := phase * 2.0 * half if phase > 0.0 else preview_progress * travel + pause_at_ends
	var time := fposmod(_clock + start, 2.0 * half)
	var is_returning := time >= half
	var leg_time := time - half if is_returning else time
	
	var from := target_pos if is_returning else start_pos
	var to := start_pos if is_returning else target_pos
	if leg_time < pause_at_ends:
		var warning := leg_time - (pause_at_ends - DEPART_WARNING_TIME)
		var dip := 0.0
		if warning > 0.0:
			dip = sin(warning / DEPART_WARNING_TIME * PI) * 0.12
		_body.position = from + Vector3.DOWN * dip
	else:
		_body.position = Tween.interpolate_value(
			from, to - from, leg_time - pause_at_ends, travel, transition_type, ease_type
		)

func _create_path_dots() -> void:
	var length := move_offset.length()
	var count := int(length / PATH_DOT_SPACING) + 1
	var mesh := SphereMesh.new()
	mesh.radius = 0.06
	mesh.height = 0.12
	mesh.radial_segments = 6
	mesh.rings = 3
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = PATH_DOT_COLOR
	mesh.material = material
	
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = count
	for i in count:
		var point := move_offset * (float(i) / maxf(count - 1, 1))
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, point))
	
	var dots := MultiMeshInstance3D.new()
	dots.name = "PathDots"
	dots.multimesh = multimesh
	dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dots)

# --- УТИЛИТЫ ---
func _update_platform_position():
	if not _body:
		_initialize_nodes()
		if not _body: return
	var current_target = Vector3.ZERO.lerp(move_offset, preview_progress)
	_body.position = current_target

# --- РАЗРУШЕНИЕ ---
func _on_player_stepped(body: Node3D) -> void:
	if body.is_in_group("player"):
		_rider = body

func _on_player_left(body: Node3D) -> void:
	if body == _rider:
		_rider = null

func _update_fragile(delta: float) -> void:
	if is_collapsing: return
	if _rider:
		_stood += delta
		if _stood >= stand_time:
			_start_collapse()
	else:
		_stood = maxf(_stood - delta, 0.0)

# Мигает и дрожит, потом рассыпается на камни и через respawn_time собирается обратно
func _start_collapse() -> void:
	is_collapsing = true
	AudioManager.play_sfx_3d(RATTLE_SOUND, _body.global_position)
	var shake := create_tween()
	for i in BLINKS:
		var step := collapse_delay / BLINKS
		var offset := Vector3(randf_range(-0.07, 0.07), 0, randf_range(-0.07, 0.07))
		shake.tween_property(_blink, "albedo_color:a", 0.7, step * 0.4)
		shake.parallel().tween_property(_visuals, "position", _visuals_rest + offset, step * 0.4)
		shake.tween_property(_blink, "albedo_color:a", 0.0, step * 0.6)
		shake.parallel().tween_property(_visuals, "position", _visuals_rest - offset, step * 0.6)
	await shake.finished

	_set_collision(false)
	_visuals.hide()
	Footprints.wipe(_body)
	AudioManager.play_sfx_3d(CRUMBLE_SOUND, _body.global_position)
	VfxPool.spawn_effect(CRUMBLE_VFX, _body.global_position + Vector3.UP * 0.25, _body.global_rotation)

	if respawn_time > 0:
		await get_tree().create_timer(respawn_time).timeout
		_reset_platform()

func _reset_platform() -> void:
	_visuals.position = _visuals_rest
	_visuals.scale = Vector3.ONE * 0.05
	_visuals.show()
	create_tween().tween_property(_visuals, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_set_collision(true)
	_stood = 0.0
	is_collapsing = false

func _setup_fragile() -> void:
	_visuals = _body.get_node("Visuals")
	_visuals_rest = _visuals.position
	_blink = StandardMaterial3D.new()
	_blink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blink.albedo_color = Color(1.0, 0.6, 0.3, 0.0)
	_visuals.material_overlay = _blink

	_trigger = _body.get_node("TriggerArea")
	_trigger.body_entered.connect(_on_player_stepped)
	_trigger.body_exited.connect(_on_player_left)
	# Датчик накрывает всю верхнюю грань: край платформы — тоже платформа
	var solid: CollisionShape3D = _body.get_node("CollisionShape3D")
	var top := BoxShape3D.new()
	top.size = Vector3(solid.shape.size.x, 0.4, solid.shape.size.z)
	var sensor: CollisionShape3D = _trigger.get_node("CollisionShape3D")
	sensor.shape = top
	sensor.position = solid.position + Vector3.UP * (solid.shape.size.y * 0.5 + 0.2)

	# Трещины сверху: ложную платформу видно заранее
	var cracks := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(solid.shape.size.x, solid.shape.size.z) * 0.92
	plane.material = CRACKS_MATERIAL
	cracks.mesh = plane
	cracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cracks.position = solid.position + Vector3.UP * (solid.shape.size.y * 0.5 + 0.02) - _visuals_rest
	_visuals.add_child(cracks)

func _set_collision(is_active: bool) -> void:
	if not _body: return
	var col = _body.find_child("CollisionShape3D", true, false)
	if col: col.set_deferred("disabled", not is_active)

# --- ДЕБАГ ---
func _setup_debug_drawing():
	if not has_node("DebugPathLines"):
		debug_mesh_instance = MeshInstance3D.new()
		debug_mesh_instance.name = "DebugPathLines"
		debug_mesh = ImmediateMesh.new()
		debug_mesh_instance.mesh = debug_mesh
		var mat = StandardMaterial3D.new()
		mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.5, 0.0)
		debug_mesh_instance.material_override = mat
		add_child(debug_mesh_instance)
	else:
		debug_mesh_instance = get_node("DebugPathLines")
		debug_mesh = debug_mesh_instance.mesh

func _update_debug_line():
	if not debug_mesh: return
	debug_mesh.clear_surfaces()
	debug_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	debug_mesh.surface_add_vertex(Vector3.ZERO)
	debug_mesh.surface_add_vertex(move_offset)
	debug_mesh.surface_end()
