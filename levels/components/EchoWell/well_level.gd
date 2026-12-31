extends "res://levels/level_01.gd"

## Колодец под ареной: подуровень, для книги и сохранения это всё ещё parent_level. Герой падает на ярус, мелочь
## сбегается со всех сторон. Перебил — пол трескается, следующий удар роняет ярусом ниже. Погиб — колодец заново.
## Ярусы — дети Shaft/Tiers сверху вниз: Floor, Mark и Spawns.

const RUNT := preload("res://entities/enemies/enemy_gogo_runt.tscn")
const PORTAL := preload("res://entities/enemies/spawners/EnemyPortal.tscn")
const DUST_VFX := 12
const VABO := 1 # Номер в ItemPool
const SPAWN_GAP := 0.22
const WAVE_GAP := 1.2
const MESSAGE_GAP := 2.0
const NAV_SIDES := 24

@export_file("*.tscn") var parent_level := "res://levels/Level_01.tscn"
@export var need_tier := 2 ## Ступень удара о землю
@export var waves: Array[PackedInt32Array] = [PackedInt32Array([10]), PackedInt32Array([16]), PackedInt32Array([8, 8, 8])] ## Волны каждого яруса
@export var max_alive := 10
@export var reward := 15 ## Вабо за весь колодец, сверх добычи с врагов
@export var radius := 11.0 ## Внутренний радиус шахты
@export var persistent_id: StringName = &"level_01_well"

var _tier := 0
var _wave := 0
var _to_spawn := 0
var _alive := 0
var _leaving := false
var _message_at := -INF

@onready var _tiers: Array[Node] = $Shaft/Tiers.get_children()
@onready var _way_out: Area3D = $Shaft/WayOut


func _ready() -> void:
	_way_out.body_entered.connect(func(body: Node3D) -> void:
		if body is Player and _way_out.visible:
			_leave())
	_way_out.visible = false
	_build_walls()
	for tier: Node3D in _tiers:
		tier.get_node("Mark").visible = false
		tier.get_node("Floor").slammed.connect(_on_floor_slammed.bind(tier))
		_add_navigation(tier)
	await super()
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	player.last_safe_global_position = _tiers[0].global_position + Vector3.UP * 0.1
	player.process_mode = Node.PROCESS_MODE_DISABLED # Полёт вниз должен начаться, когда экран уже светлеет
	while SceneManager.is_screen_black():
		await get_tree().process_frame
	player.process_mode = Node.PROCESS_MODE_INHERIT
	_begin_tier(0)


func _register_level() -> void:
	PlayerData.sublevel_path = scene_file_path
	if PlayerData.current_level_path.is_empty(): # Запущен прямо из редактора
		PlayerData.current_level_path = parent_level


# Стена видна только изнутри: камера проходит сквозь неё и смотрит в колодец
func _build_walls() -> void:
	var wall: MeshInstance3D = $Shaft/Wall
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(wall.mesh.get_faces())
	var node := CollisionShape3D.new()
	node.shape = shape
	$Shaft/Wall/Body.add_child(node)


func _add_navigation(tier: Node3D) -> void:
	var mesh := NavigationMesh.new()
	var map := get_world_3d().navigation_map
	mesh.cell_size = NavigationServer3D.map_get_cell_size(map)
	mesh.cell_height = NavigationServer3D.map_get_cell_height(map)
	var points := PackedVector3Array()
	var ring := PackedInt32Array()
	for i in NAV_SIDES:
		var turn := TAU * i / NAV_SIDES
		points.append(Vector3(sin(turn), 0.0, cos(turn)) * (radius - 0.9))
		ring.append(i)
	mesh.vertices = points
	mesh.add_polygon(ring)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = mesh
	tier.add_child(region)


func _on_floor_slammed(tier: int, place: Node3D) -> void:
	if _leaving or _tiers[_tier] != place or not place.get_node("Mark").visible:
		return
	if tier < need_tier:
		_say(&"well_weak")
		return
	place.get_node("Mark").visible = false
	place.get_node("Floor").open()
	_begin_tier(_tier + 1)


func _begin_tier(index: int) -> void:
	_tier = index
	_wave = 0
	await get_tree().create_timer(WAVE_GAP, false).timeout
	_begin_wave()


func _begin_wave() -> void:
	_to_spawn = waves[_tier][_wave]
	_alive = 0
	_spawn_more()


func _spawn_more() -> void:
	while _to_spawn > 0 and _alive < max_alive:
		_to_spawn -= 1
		_alive += 1
		_spawn_one()
		await get_tree().create_timer(SPAWN_GAP, false).timeout
		if not is_inside_tree():
			return


# Порталы по очереди с разных сторон: толпу приходится собирать
func _spawn_one() -> void:
	var tier: Node3D = _tiers[_tier]
	var spawns := tier.get_node("Spawns").get_children()
	var spot: Node3D = spawns[_to_spawn % spawns.size()]
	var portal := PORTAL.instantiate()
	portal.enemy_scene = RUNT
	portal.portal_scale = 0.7
	tier.add_child(portal)
	portal.global_position = spot.global_position + Vector3(randf_range(-0.8, 0.8), 0.0, randf_range(-0.8, 0.8))
	portal.enemy_spawned.connect(_on_spawned)
	portal.spawn()


func _on_spawned(enemy: Node) -> void:
	enemy.died.connect(_on_died, CONNECT_ONE_SHOT)
	enemy.hear_alert(get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER))


func _on_died() -> void:
	_alive -= 1
	if _to_spawn > 0:
		if _alive == max_alive - 1: # Остальных уже ждёт прошлый вызов
			_spawn_more()
	elif _alive == 0:
		_end_wave()


func _end_wave() -> void:
	_wave += 1
	if _wave < waves[_tier].size():
		await get_tree().create_timer(WAVE_GAP, false).timeout
		_begin_wave()
	elif _tier + 1 < _tiers.size():
		var tier: Node3D = _tiers[_tier]
		tier.get_node("Mark").visible = true
		VfxPool.spawn_effect(DUST_VFX, tier.global_position)
		GameEvents.camera_shake_requested.emit(0.4, 0.4)
		_say(&"well_floor")
	else:
		_finish()


func _finish() -> void:
	_way_out.visible = true
	_say(&"well_done")
	if not PlayerData.is_visit_spent():
		for i in reward:
			var turn := TAU * i / reward
			ItemPool.spawn_item(VABO, _way_out.global_position + Vector3(sin(turn) * 1.5, 1.0, cos(turn) * 1.5))
	SaveManager.complete_persistent_id(PlayerData.visit_id(persistent_id))


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	PlayerData.left_sublevel = scene_file_path
	SceneManager.change_scene_with_loading(parent_level)


func _say(key: StringName) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _message_at < MESSAGE_GAP:
		return
	_message_at = now
	GameEvents.save_feedback_requested.emit(key)
