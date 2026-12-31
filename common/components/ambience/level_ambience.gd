extends Node

## Фон локации: петли-подложки и редкие отдельные звуки вокруг игрока.
## Уровень узнаётся по имени сцены. Новый уровень — запись в LEVELS и файлы в assets/audio/ambience
## (их делает tools/audio/gen_ambience.py).

const PATH := "res://assets/audio/ambience/"
const BUS := &"Ambience"
const OFF := -80.0
const SILENT := [OFF, OFF]

# Отдельные звуки, файлы имя_1.ogg … имя_N.ogg. height — насколько выше игрока,
# water — звучит с открытой воды (нужен PiranhaWater)
const SPOTS: Dictionary[String, Dictionary] = {
	"bird": {"count": 8, "db": -15.0, "height": 6.0},
	"owl": {"count": 5, "db": -20.0, "height": 7.0},
	"drip": {"count": 5, "db": -17.0, "height": 1.0},
	"lap": {"count": 5, "db": -16.0, "height": 0.0, "water": true},
	"frog": {"count": 4, "db": -16.0, "height": 0.0, "water": true},
	"creak": {"count": 4, "db": -18.0, "height": 4.0},
	"lava_pop": {"count": 4, "db": -14.0, "height": -1.0},
	"anvil": {"count": 3, "db": -21.0, "height": 2.0},
	"ice_crack": {"count": 4, "db": -17.0, "height": 3.0},
	"crystal": {"count": 5, "db": -23.0, "height": 3.0},
	"puff": {"count": 4, "db": -15.0, "height": 0.5},
	"cave_drip": {"count": 5, "db": -16.0, "height": 2.0},
	"bell": {"count": 3, "db": -23.0, "height": 6.0},
	"swing": {"count": 3, "db": -22.0, "height": 1.0},
	"steam": {"count": 4, "db": -21.0, "height": 1.5},
	"gear": {"count": 4, "db": -19.0, "height": 2.0},
	"bee": {"count": 3, "db": -21.0, "height": 1.0},
}

# beds — петли: громкость [днём, ночью].
# day и night — отдельные звуки: пауза между ними [от, до] в секундах.
# shore — петля, которая громче у открытой воды, и прибавка в дБ
const RUINS := {
	"beds": {"wind_leaves": [-7.0, -7.0], "forest_birds": [-11.0, OFF], "crickets": [OFF, -13.0]},
	"day": {"bird": [5.0, 14.0]},
	"night": {"owl": [14.0, 34.0]},
}
const GARDENS := {
	"beds": {"water_lap": [-10.0, -11.0], "wind_leaves": [-13.0, -11.0], "crickets": [OFF, -16.0]},
	"day": {"lap": [2.5, 6.0], "drip": [4.0, 11.0], "bird": [18.0, 40.0], "frog": [25.0, 55.0]},
	"night": {"lap": [2.5, 6.0], "drip": [4.0, 11.0], "frog": [9.0, 22.0], "owl": [30.0, 60.0]},
	"shore": ["water_lap", 6.0],
}
const WINDHIVE := {
	"beds": {"wind_high": [-8.0, -7.0], "wind_leaves": [-12.0, -12.0], "hive_hum": [-15.0, -21.0]},
	"day": {"creak": [7.0, 18.0], "bird": [16.0, 36.0]},
	"night": {"creak": [6.0, 15.0], "owl": [25.0, 55.0]},
}
# Парящие острова
const RINGS := {
	"beds": {"wind_high": [-10.0, -9.0], "forest_birds": [-17.0, OFF]},
	"day": {"bird": [12.0, 28.0]},
	"night": {"owl": [25.0, 55.0]},
}
const UNDERGROUND := {
	"beds": {"cave": [-9.0, -9.0], "wind_hollow": [-18.0, -18.0]},
	"day": {"cave_drip": [5.0, 13.0]},
	"night": {"cave_drip": [5.0, 13.0]},
}
# На уровнях 4–10 смены дня и ночи нет, поэтому обе колонки одинаковые
const FORGE := {
	"beds": {"lava": [-7.0, -7.0], "wind_hollow": [-18.0, -18.0]},
	"day": {"lava_pop": [3.0, 9.0], "anvil": [14.0, 32.0]},
	"night": {"lava_pop": [3.0, 9.0], "anvil": [14.0, 32.0]},
}
const FROZEN := {
	"beds": {"blizzard": [-7.0, -7.0], "wind_high": [-16.0, -16.0]},
	"day": {"ice_crack": [9.0, 24.0], "crystal": [20.0, 45.0]},
	"night": {"ice_crack": [9.0, 24.0], "crystal": [20.0, 45.0]},
}
const MUSHROOMS := {
	"beds": {"crickets": [-13.0, -13.0], "wind_leaves": [-14.0, -14.0], "cave": [-17.0, -17.0]},
	"day": {"puff": [5.0, 14.0], "drip": [9.0, 22.0], "owl": [35.0, 70.0]},
	"night": {"puff": [5.0, 14.0], "drip": [9.0, 22.0], "owl": [35.0, 70.0]},
}
const CRYSTALS := {
	"beds": {"cave": [-8.0, -8.0], "wind_hollow": [-19.0, -19.0]},
	"day": {"cave_drip": [4.0, 11.0], "crystal": [9.0, 24.0]},
	"night": {"cave_drip": [4.0, 11.0], "crystal": [9.0, 24.0]},
}
const GHOST_TOWN := {
	"beds": {"wind_hollow": [-9.0, -9.0], "wind_leaves": [-19.0, -19.0]},
	"day": {"swing": [12.0, 28.0], "creak": [16.0, 38.0], "bell": [28.0, 60.0]},
	"night": {"swing": [12.0, 28.0], "creak": [16.0, 38.0], "bell": [28.0, 60.0]},
}
const CLOCKWORK := {
	"beds": {"clockwork": [-9.0, -9.0], "wind_hollow": [-16.0, -16.0]},
	"day": {"steam": [6.0, 16.0], "gear": [8.0, 20.0]},
	"night": {"steam": [6.0, 16.0], "gear": [8.0, 20.0]},
}
const CORE := {
	"beds": {"heart_hum": [-8.0, -8.0], "voices": [-15.0, -15.0]},
	"day": {"crystal": [12.0, 30.0]},
	"night": {"crystal": [12.0, 30.0]},
}
const MEADOW := {
	"beds": {"meadow": [-13.0, OFF], "forest_birds": [-10.0, OFF], "wind_leaves": [-13.0, -9.0], "crickets": [OFF, -13.0]},
	"day": {"bird": [6.0, 16.0], "bee": [9.0, 22.0]},
	"night": {"owl": [20.0, 45.0]},
}
const LEVELS: Dictionary[String, Dictionary] = {
	"Level_01": RUINS,
	"Hub": RUINS,
	"playground": RUINS,
	"Level_01_Well": UNDERGROUND,
	"Level_01_Rings": RINGS,
	"Level_01_Seals": UNDERGROUND,
	"Level_02_SunkenGardens": GARDENS,
	"Level_03_Windhive": WINDHIVE,
	"Level_04_AshForge": FORGE,
	"Level_05_FrozenSpires": FROZEN,
	"Level_06_MushroomForest": MUSHROOMS,
	"Level_07_CrystalCaves": CRYSTALS,
	"Level_08_GhostTown": GHOST_TOWN,
	"Level_09_ClockworkGraveyard": CLOCKWORK,
	"Level_10_Core": CORE,
	"Bonus_PigFeeding": MEADOW,
	"Bonus_PigRide": MEADOW,
}

const FADE_SPEED := 9.0 ## дБ/с: смена дня и ночи, вход на уровень
const LEAVE_SPEED := 60.0 ## дБ/с: уровень закрыт
const FADE_FLOOR := -55.0 ## Тише этого петля останавливается
const DUCK_SPEED := 16.0
const PAUSE_DUCK := -10.0
const STORY_DUCK := -6.0
const SPOT_VOICES := 4
const SPOT_NEAR := 7.0
const SPOT_FAR := 16.0
const PROBE_INTERVAL := 0.1
const PROBE_RADII: Array[float] = [2.5, 6.0]
const PROBE_COUNT := 16
const LAND_MASK := 8 | 64 | 256

var story := false ## Идёт сюжетная сцена, фон тише

var _table: Dictionary = {}
var _beds: Dictionary[String, AudioStreamPlayer] = {}
var _fades: Dictionary[String, float] = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _waits: Dictionary[String, float] = {}
var _last: Dictionary[String, int] = {}
var _streams: Dictionary[String, Array] = {} # грузятся при входе на уровень, а не посреди игры
var _duck := 0.0
var _water: Node3D
var _shore := 0.0
var _open_water: Dictionary[int, Vector3] = {} # номер пробы: точка, где под ней вода
var _probe := 0
var _probe_wait := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in SPOT_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = BUS
		voice.unit_size = 10.0
		voice.attenuation_filter_cutoff_hz = 20500.0
		voice.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(voice)
		_voices.append(voice)
	set_physics_process(false)
	get_tree().scene_changed.connect(_on_scene_changed)
	_on_scene_changed.call_deferred()


func _on_scene_changed() -> void:
	var scene := get_tree().current_scene
	var level := scene.scene_file_path.get_file().get_basename() if scene else ""
	_table = LEVELS.get(level, {})
	_water = null
	_open_water.clear()
	_shore = 0.0
	_waits.clear()
	_streams.clear()
	if _table.is_empty():
		return
	for spot: String in _table.day.keys() + _table.night.keys():
		if not _streams.has(spot):
			_streams[spot] = range(SPOTS[spot].count).map(
				func(i: int) -> AudioStream: return load("%s%s_%d.ogg" % [PATH, spot, i + 1])
			)
	for bed: String in _table.beds:
		if not _beds.has(bed):
			_add_bed(bed)
	if _table.has("shore"):
		_water = scene.find_children("*", "PiranhaWater", true, false).pop_front()
	set_physics_process(true)


func _add_bed(bed: String) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = load(PATH + bed + ".ogg")
	player.stream.loop = true
	player.bus = BUS
	add_child(player)
	_beds[bed] = player
	_fades[bed] = FADE_FLOOR


func _physics_process(delta: float) -> void:
	var paused := get_tree().paused
	var duck := PAUSE_DUCK if paused else (STORY_DUCK if story else 0.0)
	_duck = move_toward(_duck, duck, DUCK_SPEED * delta)
	var night := _is_night()
	_update_beds(night, delta)
	if _table.is_empty() or paused:
		return
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if not player:
		return
	if is_instance_valid(_water):
		_listen_to_water(player, delta)
	_update_spots(_table.night if night else _table.day, player, delta)


func _is_night() -> bool:
	var day_night := get_tree().get_first_node_in_group("day_night")
	return day_night != null and day_night.is_night()


func _update_beds(night: bool, delta: float) -> void:
	var volumes: Dictionary = _table.get("beds", {})
	var speed := LEAVE_SPEED if _table.is_empty() else FADE_SPEED
	for bed: String in _beds.keys():
		var player := _beds[bed]
		var target: float = maxf(volumes.get(bed, SILENT)[int(night)], FADE_FLOOR)
		_fades[bed] = move_toward(_fades[bed], target, speed * delta)
		if _fades[bed] <= FADE_FLOOR:
			if volumes.has(bed):
				player.stop()
			else:
				player.queue_free()
				_beds.erase(bed)
			continue
		player.volume_db = _fades[bed] + _duck
		if _table.has("shore") and _table.shore[0] == bed:
			player.volume_db += _shore * _table.shore[1]
		if not player.playing:
			player.play(randf() * player.stream.get_length())
	if _beds.is_empty():
		set_physics_process(false)


func _update_spots(spots: Dictionary, player: Node3D, delta: float) -> void:
	for spot: String in spots:
		var pause: Array = spots[spot]
		if not _waits.has(spot):
			_waits[spot] = randf_range(0.3, 1.0) * pause[1]
		_waits[spot] -= delta
		if _waits[spot] <= 0.0:
			_waits[spot] = randf_range(pause[0], pause[1])
			_play_spot(spot, player)


func _play_spot(spot: String, player: Node3D) -> void:
	var settings := SPOTS[spot]
	var at := player.global_position
	if settings.has("water"):
		if _open_water.is_empty():
			return
		at = _open_water.values().pick_random()
	else:
		var side := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		at += side * randf_range(SPOT_NEAR, SPOT_FAR) + Vector3.UP * settings.height
	for voice in _voices:
		if voice.playing:
			continue
		# Любой, кроме прошлого
		var streams := _streams[spot]
		var index: int = (_last.get(spot, 0) + randi_range(1, streams.size() - 1)) % streams.size()
		_last[spot] = index
		voice.stream = streams[index]
		voice.volume_db = settings.db + randf_range(-3.0, 1.0) + _duck
		voice.pitch_scale = randf_range(0.95, 1.05)
		voice.global_position = at
		voice.play()
		return


# По одному лучу вниз вокруг игрока: где земли нет, там открытая вода
func _listen_to_water(player: Node3D, delta: float) -> void:
	_probe_wait -= delta
	if _probe_wait <= 0.0:
		_probe_wait = PROBE_INTERVAL
		_probe = (_probe + 1) % PROBE_COUNT
		var side := Vector3.FORWARD.rotated(Vector3.UP, TAU * _probe / PROBE_COUNT)
		var point := player.global_position + side * PROBE_RADII[_probe % PROBE_RADII.size()]
		var from := point + Vector3.UP * 4.0
		point.y = _water.global_position.y
		var query := PhysicsRayQueryParameters3D.create(from, point + Vector3.DOWN * 0.3, LAND_MASK)
		if player.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			_open_water[_probe] = point
		else:
			_open_water.erase(_probe)
	# На самом берегу вода занимает около трети проб
	var height := player.global_position.y - _water.global_position.y
	var near := minf(_open_water.size() / (PROBE_COUNT * 0.3), 1.0) * clampf(1.0 - (height - 2.5) / 8.0, 0.0, 1.0)
	_shore = move_toward(_shore, near, 0.6 * delta)
