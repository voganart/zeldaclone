extends "res://levels/level_01.gd"

## Дорога колец: подуровень Level_01, Эхо II (docs/design/PROGRESS.md). Острова дальше обычного рывка: летишь через
## кольцо, оно возвращает рывок. На следующем острове уже ждёт толпа. Перебил — горит новое кольцо.
## Острова и кольца — дети Islands и Rings по порядку: Ring1 ведёт с Island0 на Island1.

const RUNT := preload("res://entities/enemies/enemy_gogo_runt.tscn")
const PORTAL := preload("res://entities/enemies/spawners/EnemyPortal.tscn")
const SND_RING := preload("res://assets/audio/sfx/SFX_Item_Pickup_Vabo.wav")
const RING_VFX := 7
const VABO := 1 # Номер в ItemPool
const SPAWN_GAP := 0.1
const COLOR_NEXT := Color(0.45, 0.95, 1.0, 0.95)
const COLOR_LATER := Color(0.6, 0.6, 0.9, 0.16)

@export_file("*.tscn") var parent_level := "res://levels/Level_01.tscn"
@export var reward := 20 ## Вабо за всю дорогу, сверх добычи с врагов
@export var persistent_id: StringName = &"level_01_rings"

var _goal := 0 # Остров, к которому сейчас горит кольцо
var _alive := 0
var _landed := false
var _leaving := false
var _crowd: Array[Node] = []
var _player: Player

@onready var _islands: Array[Node] = $Islands.get_children()
@onready var _rings: Array[Node] = $Rings.get_children()
@onready var _way_out: Area3D = $WayOut


func _ready() -> void:
	_way_out.visible = false
	_way_out.body_entered.connect(func(body: Node3D) -> void:
		if body is Player and _way_out.visible:
			_leave())
	for i in _rings.size():
		var mesh: MeshInstance3D = _rings[i].get_node("Mesh")
		mesh.material_override = mesh.material_override.duplicate()
		_rings[i].body_entered.connect(_on_ring_entered.bind(i))
	_show_rings()
	await super()
	_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	_open_next()
	GameEvents.save_feedback_requested.emit(&"rings_help")


func _register_level() -> void:
	PlayerData.sublevel_path = scene_file_path
	if PlayerData.current_level_path.is_empty(): # Запущен прямо из редактора
		PlayerData.current_level_path = parent_level


func _physics_process(_delta: float) -> void:
	if _landed or not _player or _goal >= _islands.size():
		return
	if _player.is_on_floor() and _islands[_goal].holds(_player.global_position):
		_landed = true
		for enemy in _crowd:
			if is_instance_valid(enemy):
				enemy.hear_alert(_player)


# Горит кольцо к следующему острову, и там собирается толпа: прилетел — сразу бей сверху
func _open_next() -> void:
	_goal += 1
	_show_rings()
	if _goal >= _islands.size():
		_finish()
		return
	_landed = false
	_crowd.clear()
	var island: Node3D = _islands[_goal]
	_alive = island.crowd
	for i in island.crowd:
		var turn: float = TAU * i / island.crowd
		var portal := PORTAL.instantiate()
		portal.enemy_scene = RUNT
		portal.portal_scale = 0.7
		island.add_child(portal)
		portal.global_position = island.global_position + Vector3(sin(turn), 0.0, cos(turn)) * (1.2 + 1.6 * (i % 2)) + Vector3.UP * 0.05
		portal.enemy_spawned.connect(_on_spawned)
		portal.spawn()
		await get_tree().create_timer(SPAWN_GAP, false).timeout
		if not is_inside_tree():
			return


func _on_spawned(enemy: Node) -> void:
	_crowd.append(enemy)
	enemy.died.connect(_on_died, CONNECT_ONE_SHOT)
	if _landed:
		enemy.hear_alert(_player)


func _on_died() -> void:
	_alive -= 1
	if _alive == 0:
		if _goal + 1 < _islands.size():
			GameEvents.save_feedback_requested.emit(&"rings_open")
		_open_next()


func _on_ring_entered(body: Node3D, index: int) -> void:
	if not body is Player or index >= _goal:
		return
	_player.air_dash_ability.dash_used_in_air = false
	_player.air_dash_ability.cooldown_timer = 0.0
	AudioManager.play_sfx_3d(SND_RING, _rings[index].global_position, false)
	VfxPool.spawn_effect(RING_VFX, _rings[index].global_position)


# Пройденные остаются гореть: упал назад или вернулся — путь тот же
func _show_rings() -> void:
	for i in _rings.size():
		var lit := i < _goal
		_rings[i].get_node("Mesh").material_override.albedo_color = COLOR_NEXT if lit else COLOR_LATER
		_rings[i].get_node("Wind").visible = lit


func _finish() -> void:
	_way_out.visible = true
	GameEvents.save_feedback_requested.emit(&"rings_done")
	if not PlayerData.is_visit_spent():
		for i in reward:
			var turn := TAU * i / reward
			ItemPool.spawn_item(VABO, _islands[-1].global_position + Vector3(sin(turn) * 1.5, 1.0, cos(turn) * 1.5))
	SaveManager.complete_persistent_id(PlayerData.visit_id(persistent_id))


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	PlayerData.left_sublevel = scene_file_path
	SceneManager.change_scene_with_loading(parent_level)
