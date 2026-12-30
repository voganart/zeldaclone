extends Node3D

## Врата уровня в хабе: спят, пока не пройден предыдущий уровень. Пройденный уровень спрашивает силу Эха.
## Уровни, награды и порядок — в common/data/levels.gd. Номера без уровня — тёмная арка «позже».

const PANEL := preload("res://ui/portal/portal_panel.tscn")
const RANK_DARK := preload("res://levels/components/LevelPortal/Mat_rank_dark.tres")
const SEEN_ID := "hub_gate_%d"
const WAKE_DELAY := 1.2
const ENTER_TIME := 0.5

@export var level_index := 0 ## Номер в common/data/levels.gd, с нуля

var _path := ""
var _leaving := false
var _panel: CanvasLayer

@onready var _gate: Node3D = $Gate
@onready var _area: InteractionArea = $InteractionArea
@onready var _ranks: Array[Node] = $Ranks.get_children()


func _ready() -> void:
	if level_index < PlayerData.LEVELS.LEVELS.size():
		_path = PlayerData.LEVELS.LEVELS[level_index]["path"]
	_area.interact_callable = _use
	$Threshold.body_entered.connect(func(body: Node3D) -> void:
		if body.is_in_group(GameConstants.GROUP_PLAYER):
			_use())
	_gate.shards.visible = false # Вокруг врат летают только осколки пройденных ступеней
	_gate.light.omni_range = 5.0
	if _path.is_empty():
		for part: Node3D in _gate.fragments + [_gate.motes]:
			part.visible = false
	_show_ranks()
	_refresh_prompt()
	_wake()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_prompt()


func is_open() -> bool:
	return not _path.is_empty() and PlayerData.is_level_open(_path)


func _wake() -> void:
	if not is_open():
		return
	var id := StringName(SEEN_ID % level_index)
	if level_index == 0 or PlayerData.is_persistent_id_complete(id):
		_gate.is_open = true
		return
	# Врата, которые только что проснулись, открываются на глазах
	while SceneManager.is_transitioning():
		await get_tree().process_frame
	await get_tree().create_timer(WAKE_DELAY, false).timeout
	_gate.open()
	SaveManager.complete_persistent_id(id)


func _show_ranks() -> void:
	var cleared: int = PlayerData.level_clears.get(_path, 0)
	$Ranks.visible = is_open()
	for i in _ranks.size():
		var shard: MeshInstance3D = _ranks[i]
		shard.material_override = null if i < cleared else RANK_DARK
		shard.set_instance_shader_parameter(&"power", 1.0)


func _process(delta: float) -> void:
	for shard: Node3D in _ranks:
		shard.rotate_y(0.6 * delta)


func _refresh_prompt() -> void:
	if _path.is_empty():
		_area.set_prompt("", "portal_later")
	elif is_open():
		_area.set_prompt("interact", tr("portal_enter") % tr(PlayerData.LEVELS.LEVELS[level_index]["name"]))
	else:
		_area.set_prompt("", tr("portal_asleep") % tr(PlayerData.LEVELS.LEVELS[level_index - 1]["name"]))


func _use() -> void:
	if _leaving or not is_open() or SceneManager.is_transitioning():
		return
	if not PlayerData.level_clears.has(_path):
		_enter(0)
		return
	if not _panel:
		_panel = PANEL.instantiate()
		_panel.chosen.connect(_enter)
		add_child(_panel)
	_panel.open(level_index)


func _enter(rank: int) -> void:
	_leaving = true
	_gate.play_enter()
	# Игрок уходит в сияние врат, дальше управлять некем
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if player:
		player.velocity = Vector3.ZERO
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(ENTER_TIME, false).timeout
	SceneManager.enter_level(_path, rank)
