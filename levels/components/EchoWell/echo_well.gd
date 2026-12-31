extends Node3D

## Плита колодца на уровне (docs/design/PROGRESS.md): Эхо I и сильнее. Удар о землю II проламывает её, герой
## проваливается в темноту и попадает в подуровень sublevel. Сам колодец — levels/Level_01_Well.tscn, well_level.gd.

const STONES := preload("res://levels/components/EchoWell/WellStones.scn")
const HOLE_DEPTH := 4.4
const HOLE_RADIUS := 1.42 ## Вырез в земле: его кромку закрывает вывороченный край ямы
const STEP_TIME := 0.14
const FALL_TIME := 0.7
const STONE_TIME := 0.75
const MESSAGE_GAP := 2.0

@export_file("*.tscn") var sublevel := "res://levels/Level_01_Well.tscn"
@export var arena: Node3D ## Плита поддаётся, только когда арена пройдена
@export var from_rank := 1
@export var ground: MeshInstance3D ## Земля острова: в ней вырезается яма
@export var need_tier := 2 ## Ступень удара о землю
@export var persistent_id: StringName = &"level_01_well" ## Колодец пройден: плиты больше нет

var _busy := false
var _message_at := -INF
var _asleep_line := 0
var _xray: StandardMaterial3D = preload("res://assets/_master/x-ray_mat.tres")
var _xray_alpha := _xray.albedo_color.a

@onready var _plate: StaticBody3D = $Plate
@onready var _hole: Node3D = $Hole


func _ready() -> void:
	add_to_group("sublevel_doors")
	_hole.visible = false
	_plate.slammed.connect(_on_plate_slammed)
	if PlayerData.echo_rank >= from_rank and SaveManager.is_persistent_id_complete(PlayerData.visit_id(persistent_id)):
		_busy = true
		_plate.open()


func _exit_tree() -> void:
	_xray.albedo_color.a = _xray_alpha # Материал общий для всей игры


func get_spawn_transform() -> Transform3D:
	return $Return.global_transform


func _on_plate_slammed(tier: int) -> void:
	if _busy or arena and not arena.is_cleared:
		return
	if PlayerData.echo_rank < from_rank:
		_say_asleep()
	elif tier < need_tier:
		_say(&"well_weak")
	else:
		_fall_in()


# Плита проломлена: герой уходит в дыру, экран темнеет, дальше загрузка подуровня
func _fall_in() -> void:
	_busy = true
	_plate.open()
	_cut_ground()
	_hole.visible = true
	_drop_stones()
	_xray.albedo_color.a = 0.0 # Силуэт героя не просвечивает сквозь землю
	_hold_camera()
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	player.in_cutscene = true
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var center := Vector3(global_position.x, player.global_position.y, global_position.z)
	var tween := create_tween()
	tween.tween_property(player, "global_position", center, STEP_TIME)
	tween.tween_property(player, "global_position", center + Vector3.DOWN * HOLE_DEPTH, FALL_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	SceneManager.change_scene_with_loading(sublevel)


# Камера остаётся наверху и смотрит в яму
func _hold_camera() -> void:
	var camera: PhantomCamera3D = get_tree().current_scene.phantom_camera
	var anchor := Node3D.new()
	add_child(anchor)
	anchor.global_position = Vector3(global_position.x, camera.follow_target.global_position.y, global_position.z)
	camera.follow_target = anchor


# Землю режет вариант её же шейдера: сама модель острова цельная
func _cut_ground() -> void:
	var material := ground.get_active_material(0).duplicate() as ShaderMaterial
	var shader := Shader.new()
	shader.code = material.shader.code.replace("void fragment() {", """uniform vec4 hole;
void fragment() {
	if (distance(wpos.xz, hole.xz) < hole.w && wpos.y > hole.y - 1.0) discard;""")
	material.shader = shader
	var at := global_position
	material.set_shader_parameter("hole", Vector4(at.x, at.y, at.z, HOLE_RADIUS))
	ground.set_surface_override_material(0, material)


# Камни плиты подпрыгивают от удара и валятся в яму: от середины к краям
func _drop_stones() -> void:
	var stones := STONES.instantiate()
	add_child(stones)
	for stone: Node3D in stones.get_children():
		var from := stone.position
		var flat := Vector3(from.x, 0.0, from.z)
		var delay := flat.length() * 0.09
		var spin := Vector3(randf_range(-4, 4), randf_range(-2, 2), randf_range(-4, 4))
		var tween := stone.create_tween()
		tween.tween_property(stone, "position", from * 0.92 + Vector3.UP * randf_range(0.15, 0.4), 0.08 + delay) \
				.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(stone, "position", flat.limit_length(0.45) + Vector3.DOWN * HOLE_DEPTH, STONE_TIME) \
				.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.parallel().tween_property(stone, "rotation", spin, STONE_TIME)
		tween.parallel().tween_property(stone, "scale", Vector3.ONE * 0.45, STONE_TIME)


# Эхо слабое: реплики по кругу, последняя намекает, в чём дело
func _say_asleep() -> void:
	if _say(StringName("well_sleeps_%d" % (_asleep_line % 3 + 1))):
		_asleep_line += 1


func _say(key: StringName) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _message_at < MESSAGE_GAP:
		return false
	_message_at = now
	GameEvents.save_feedback_requested.emit(key)
	return true
