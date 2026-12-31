extends Node

# --- НАСТРОЙКИ ВРЕМЕНИ ---
@export var transition_duration: float = 4.0 # Время перехода
@export var overlap_ratio: float = 0.4 # Нахлест (0.4 = 40% времени играют оба)

# Исследование: музыка звучит, уходит, молчит и возвращается
@export var music_interval_min: float = 60.0
@export var music_interval_max: float = 90.0
@export var silence_interval_min: float = 45.0
@export var silence_interval_max: float = 90.0
@export var silence_fade: float = 7.0 # Уход в тишину

# После боя мелодия не врывается сразу
@export var after_combat_silence_min: float = 20.0
@export var after_combat_silence_max: float = 35.0

@export var combat_cooldown_time: float = 3.0

# Громкость
const VOL_ON: float = 0.0
const VOL_OFF: float = -80.0

const PHRASE := 8.0 # Все слои — 120 ударов в минуту: четыре такта длятся 8 секунд
const SEGMENTS := 2 # Сколько аранжировок сменяется, пока музыка звучит

const LevelAmbience := preload("res://common/components/ambience/level_ambience.gd")

# --- ПУТИ К ФАЙЛАМ ---
const MUSIC_PATH = "res://assets/audio/music/"
const LAYERS: Array[String] = ["Base", "Calm", "Combat"]
const TITLE_SET := "Music_layer"
# Уровень: начало имени его трёх слоёв. Кого нет в списке, играет заглавную тему
const LEVEL_SETS: Dictionary[String, String] = {
	"Level_01": "dawn",
	"Level_01_Well": "dawn",
	"Level_02_SunkenGardens": "gardens",
}
const STORY_STREAM := preload("res://assets/audio/music/vabita_lullaby.ogg")

# --- СОСТОЯНИЕ ---
enum MusicState { MENU, LOADING, STORY, EXPLORE, COMBAT }
var current_state = MusicState.MENU:
	set(value):
		current_state = value
		_ambience.story = value == MusicState.STORY

enum ExploreArrangement { CALM_ONLY, BASE_ONLY, FULL_MIX, SILENCE }
var current_arrangement = ExploreArrangement.CALM_ONLY

var players: Dictionary = {}
var combat_agents_count: int = 0
var is_playing: bool = false
var _set := ""
var _story: AudioStreamPlayer
var _story_tween: Tween
var _ambience := LevelAmbience.new()
var _segments_left := 0
var _segment_time := 0.0

# Таймеры и Твины
var arrangement_timer: Timer
var combat_exit_timer: Timer
var active_tween: Tween 

var is_first_transition_pending: bool = true

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	arrangement_timer = Timer.new()
	arrangement_timer.one_shot = true
	arrangement_timer.ignore_time_scale = true
	arrangement_timer.timeout.connect(_on_arrangement_timer_timeout)
	add_child(arrangement_timer)
	
	combat_exit_timer = Timer.new()
	combat_exit_timer.one_shot = true
	combat_exit_timer.timeout.connect(_on_combat_cooldown_ended)
	add_child(combat_exit_timer)
	
	add_child(_ambience)
	_setup_players()
	call_deferred("_init_default_music_state")

# --- ПУБЛИЧНЫЕ ФУНКЦИИ ---

func play_menu_music():
	print("MusicBrain: Menu State")
	_use_set(TITLE_SET)
	stop_story_music(1.0)
	_ensure_playback_started()
	current_state = MusicState.MENU
	arrangement_timer.stop()
	_fade_to_volumes(VOL_ON, VOL_OFF, VOL_OFF, 2.0)

func start_loading_music():
	print("MusicBrain: Loading State")
	stop_story_music(0.5)
	current_state = MusicState.LOADING
	arrangement_timer.stop()
	_fade_to_volumes(VOL_OFF, VOL_OFF, VOL_OFF, 0.5)

func play_level_music():
	print("MusicBrain: Level Start")
	var level := get_tree().current_scene.scene_file_path.get_file().get_basename() if get_tree().current_scene else ""
	_use_set(LEVEL_SETS.get(level, TITLE_SET))
	stop_story_music(2.5)
	_ensure_playback_started()
	
	current_state = MusicState.EXPLORE
	combat_agents_count = 0
	is_first_transition_pending = true
	
	# Старт уровня: Calm
	current_arrangement = ExploreArrangement.CALM_ONLY
	_fade_to_volumes(VOL_OFF, VOL_ON, VOL_OFF, 2.0)
	_start_music_part()

## Колыбельная Вабиты для сюжетных сцен: музыка уровня молчит, пока не позовут play_level_music
func play_story_music(fade_time: float = 2.0) -> void:
	current_state = MusicState.STORY
	arrangement_timer.stop()
	_fade_to_volumes(VOL_OFF, VOL_OFF, VOL_OFF, 0.5)
	if _story_tween:
		_story_tween.kill()
	_story.volume_db = -30.0
	_story.play()
	_story_tween = create_tween()
	_story_tween.tween_property(_story, "volume_db", VOL_ON, fade_time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)

func stop_story_music(fade_time: float) -> void:
	if not _story.playing: return
	if _story_tween:
		_story_tween.kill()
	_story_tween = create_tween()
	_story_tween.tween_property(_story, "volume_db", -50.0, fade_time)
	_story_tween.tween_callback(_story.stop)

func set_combat_state(is_entering_combat: bool):
	if is_entering_combat:
		combat_agents_count += 1
		if combat_agents_count == 1:
			combat_exit_timer.stop()
			_enter_combat_mode()
	else:
		combat_agents_count = max(0, combat_agents_count - 1)
		if combat_agents_count == 0 and combat_exit_timer.is_stopped():
			combat_exit_timer.start(combat_cooldown_time)

# --- ВНУТРЕННЯЯ ЛОГИКА ---

func _init_default_music_state():
	if is_playing: return
	play_menu_music()

func _ensure_playback_started():
	if is_playing: return
	print("MusicBrain: Sync Start")
	for p in players.values():
		if not p.playing:
			p.volume_db = VOL_OFF
			p.play()
	is_playing = true

func _enter_combat_mode():
	if current_state == MusicState.COMBAT: return
	print("MusicBrain: !!! COMBAT !!!")
	current_state = MusicState.COMBAT
	arrangement_timer.stop()
	# Вход в бой резкий, без нахлеста
	_fade_to_volumes(VOL_OFF, VOL_OFF, VOL_ON, 0.5, false) 

func _on_combat_cooldown_ended():
	if combat_agents_count == 0:
		_exit_combat_mode()

func _exit_combat_mode():
	if current_state != MusicState.COMBAT: return
	print("MusicBrain: Back to Explore")
	current_state = MusicState.EXPLORE
	
	_start_silence(randf_range(after_combat_silence_min, after_combat_silence_max), 3.0)

# --- ГЛАВНАЯ ЛОГИКА ВЫБОРА МУЗЫКИ ---

func _start_music_part() -> void:
	_segments_left = SEGMENTS
	_segment_time = randf_range(music_interval_min, music_interval_max) / SEGMENTS
	arrangement_timer.start(_segment_time)

func _start_silence(duration: float, fade_time: float) -> void:
	print("MusicBrain: Silence ", snappedf(duration, 0.1))
	current_arrangement = ExploreArrangement.SILENCE
	_apply_current_exploration_arrangement(fade_time)
	arrangement_timer.start(_to_phrase(fade_time + duration))

# Сдвигает ожидание к ближайшему началу музыкальной фразы. Слои крутятся и в тишине, счёт не сбивается
func _to_phrase(time: float) -> float:
	var position: float = players["Base"].get_playback_position()
	return snappedf(position + time, PHRASE) - position

func _on_arrangement_timer_timeout():
	if current_state != MusicState.EXPLORE: return
	
	if current_arrangement == ExploreArrangement.SILENCE:
		_start_music_part()
	else:
		_segments_left -= 1
		if _segments_left == 0:
			_start_silence(randf_range(silence_interval_min, silence_interval_max), silence_fade)
			return
		# Последняя часть кончается так, чтобы затухание легло на конец фразы
		var wait := _segment_time
		if _segments_left == 1:
			wait = _to_phrase(_segment_time + silence_fade) - silence_fade
		arrangement_timer.start(wait)
	
	if is_first_transition_pending:
		# Первый переход всегда в BASE для динамики
		is_first_transition_pending = false
		current_arrangement = ExploreArrangement.BASE_ONLY
	else:
		current_arrangement = _pick_arrangement()
	print("MusicBrain: Cycle -> ", ExploreArrangement.keys()[current_arrangement])
	_apply_current_exploration_arrangement(transition_duration)

# Случайная аранжировка, кроме нынешней. Веса: Calm 4, Base 2, Mix 1
func _pick_arrangement() -> ExploreArrangement:
	var choices: Array[ExploreArrangement] = []
	for choice: Array in [
		[ExploreArrangement.CALM_ONLY, 4], [ExploreArrangement.BASE_ONLY, 2], [ExploreArrangement.FULL_MIX, 1]
	]:
		if choice[0] != current_arrangement:
			for i in choice[1]:
				choices.append(choice[0])
	return choices.pick_random()

func _apply_current_exploration_arrangement(fade_time: float):
	match current_arrangement:
		ExploreArrangement.CALM_ONLY:
			_fade_to_volumes(VOL_OFF, VOL_ON, VOL_OFF, fade_time, true)
		
		ExploreArrangement.BASE_ONLY:
			_fade_to_volumes(VOL_ON, VOL_OFF, VOL_OFF, fade_time, true)
		
		ExploreArrangement.FULL_MIX:
			_fade_to_volumes(VOL_ON, VOL_ON, VOL_OFF, fade_time, true)
			
		ExploreArrangement.SILENCE:
			# Для тишины нахлест не нужен, просто плавный Fade Out всего
			_fade_to_volumes(VOL_OFF, VOL_OFF, VOL_OFF, fade_time, false)

# --- МИКШЕР ---

func _setup_players():
	for layer_name in LAYERS:
		var player = AudioStreamPlayer.new()
		player.name = layer_name
		
		# !!! ВАЖНО: ЗДЕСЬ УКАЗЫВАЕТСЯ ШИНА !!!
		# Если в Audio Layout (снизу) нет шины "Music", звук пойдет в Master
		player.bus = "Music" 
		
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		players[layer_name] = player
	_story = AudioStreamPlayer.new()
	_story.stream = STORY_STREAM
	_story.stream.loop = true
	_story.bus = "Music"
	add_child(_story)
	_use_set(TITLE_SET)

# Слои одного набора одной длины и стартуют вместе, поэтому не расходятся
func _use_set(set_name: String) -> void:
	if set_name == _set: return
	_set = set_name
	var extension := ".mp3" if set_name == TITLE_SET else ".ogg"
	for layer_name in LAYERS:
		var stream = load(MUSIC_PATH + set_name + "_" + layer_name.to_lower() + extension)
		stream.loop = true
		players[layer_name].stop()
		players[layer_name].volume_db = VOL_OFF
		players[layer_name].stream = stream
	is_playing = false

func _fade_to_volumes(base_vol: float, calm_vol: float, combat_vol: float, duration: float, use_overlap: bool = false):
	if active_tween and active_tween.is_valid():
		active_tween.kill()
	
	active_tween = create_tween().set_parallel()
	active_tween.tween_interval(duration) # Без единого шага твин ругается, когда громкость уже нужная
	
	_tween_single_track(players.get("Base"), base_vol, duration, use_overlap)
	_tween_single_track(players.get("Calm"), calm_vol, duration, use_overlap)
	_tween_single_track(players.get("Combat"), combat_vol, duration, use_overlap)

func _tween_single_track(player: AudioStreamPlayer, target_vol: float, duration: float, use_overlap: bool):
	if not player: return
	
	var current_vol = player.volume_db
	var is_fading_in = target_vol > current_vol
	
	if abs(target_vol - current_vol) < 1.0: return

	if is_fading_in:
		# Fade In: Сразу и быстро
		active_tween.tween_property(player, "volume_db", target_vol, duration)\
			.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	else:
		# Fade Out: С задержкой (если включен нахлест)
		if use_overlap:
			var delay_time = duration * overlap_ratio
			var fade_time = duration - delay_time
			
			active_tween.tween_property(player, "volume_db", target_vol, fade_time)\
				.set_delay(delay_time)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		else:
			active_tween.tween_property(player, "volume_db", target_vol, duration)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
