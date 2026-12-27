extends Node

const MAX_3D_SOUND_DB: float = -3.0
const UI_POOL_SIZE: int = 8
const SFX_3D_POOL_SIZE: int = 16
# Одинаковые звуки, запущенные почти одновременно, только складываются в громкость
const SAME_STREAM_WINDOW_MSEC: int = 30
const MAX_SAME_UI_STARTS: int = 1
const MAX_SAME_3D_STARTS: int = 2

# Плееры в пулах упорядочены по времени запуска: первый — самый старый
var _ui_pool: Array[Node] = []
var _sfx_3d_pool: Array[Node] = []
var _recent_starts: Dictionary = {}


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	_create_pools()


func _on_node_added(node: Node) -> void:
	var player_3d := node as AudioStreamPlayer3D
	if player_3d:
		player_3d.max_db = minf(player_3d.max_db, MAX_3D_SOUND_DB)


func _create_pools() -> void:
	for i in UI_POOL_SIZE:
		var ui_player := AudioStreamPlayer.new()
		ui_player.bus = "SFX"
		add_child(ui_player)
		_ui_pool.append(ui_player)
	for i in SFX_3D_POOL_SIZE:
		var player_3d := AudioStreamPlayer3D.new()
		player_3d.bus = "SFX"
		player_3d.unit_size = 5.0
		player_3d.max_distance = 20.0
		add_child(player_3d)
		_sfx_3d_pool.append(player_3d)


# Свободный плеер, а если все заняты — самый старый (его звук обрывается)
func _take_player(pool: Array[Node]) -> Node:
	var index := 0
	for i in pool.size():
		if not pool[i].playing:
			index = i
			break
	var player: Node = pool.pop_at(index)
	pool.append(player)
	return player


func _can_start(stream: AudioStream, max_starts: int) -> bool:
	var now := Time.get_ticks_msec()
	var starts: Array = _recent_starts.get(stream.get_instance_id(), [])
	starts = starts.filter(func(time: int) -> bool: return now - time < SAME_STREAM_WINDOW_MSEC)
	var allowed := starts.size() < max_starts
	if allowed:
		starts.append(now)
	_recent_starts[stream.get_instance_id()] = starts
	return allowed


# Для 2D звуков (UI, подбор предметов)
# Добавили аргумент volume_db с дефолтным значением 0.0
func play_ui_sound(stream: AudioStream, volume_db: float = 0.0):
	if not stream: return # Защита от пустых звуков
	if not _can_start(stream, MAX_SAME_UI_STARTS): return
	
	var player: AudioStreamPlayer = _take_player(_ui_pool)
	player.stream = stream
	player.volume_db = volume_db # Применяем громкость
	player.play()

# Для 3D звуков (удары, шаги, взрывы)
func play_sfx_3d(stream: AudioStream, position: Vector3, pitch_random: bool = true, volume_db: float = 0.0):
	if not stream: return
	if not _can_start(stream, MAX_SAME_3D_STARTS): return
	
	var player: AudioStreamPlayer3D = _take_player(_sfx_3d_pool)
	player.stream = stream
	player.position = position
	player.volume_db = volume_db
	player.pitch_scale = randf_range(0.9, 1.1) if pitch_random else 1.0
	player.play()
