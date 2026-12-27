extends Node

const MAX_3D_SOUND_DB: float = -3.0
const UI_POOL_SIZE: int = 8
const SFX_3D_POOL_SIZE: int = 16
# Одинаковые звуки, запущенные почти одновременно, только складываются в громкость
const SAME_STREAM_WINDOW_MSEC: int = 30
const MAX_SAME_UI_STARTS: int = 1
const MAX_SAME_3D_STARTS: int = 2

# Звуки меню: кнопки и ползунки подключаются сами, как только появляются в сцене
const UI_FOCUS := preload("res://assets/audio/sfx/ui/ui_focus.wav")
const UI_CLICK := preload("res://assets/audio/sfx/ui/ui_click.wav")
const UI_BACK := preload("res://assets/audio/sfx/ui/ui_back.wav")
const UI_START := preload("res://assets/audio/sfx/ui/ui_start.wav")
const START_BUTTON := &"BtnNewGame"
const BACK_BUTTONS: Array[StringName] = [&"BtnBack", &"BtnResume", &"BtnClose", &"BtnExit", &"BtnMenu"]
const GROUP_OWN_SOUND := &"own_ui_sound" ## У таких кнопок звук свой (лавка)
const FOCUS_ACTIONS: Array[StringName] = [&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_focus_next", &"ui_focus_prev"]
const SLIDER_TICK_MSEC := 70

# Вабо: каждое следующее подряд звучит на ступень выше, а не поверх предыдущего
const VABO_NOTES: Array[AudioStream] = [
	preload("res://assets/audio/sfx/vabo/vabo_01.wav"), preload("res://assets/audio/sfx/vabo/vabo_02.wav"),
	preload("res://assets/audio/sfx/vabo/vabo_03.wav"), preload("res://assets/audio/sfx/vabo/vabo_04.wav"),
	preload("res://assets/audio/sfx/vabo/vabo_05.wav"), preload("res://assets/audio/sfx/vabo/vabo_06.wav"),
	preload("res://assets/audio/sfx/vabo/vabo_07.wav"), preload("res://assets/audio/sfx/vabo/vabo_08.wav"),
]
const VABO_STEP := 0.09 ## Чаще этого ноты не звучат
const VABO_QUEUE := 5 ## Больше за раз не копим, иначе мелодия отстанет от сбора
const VABO_RESET := 1.1 ## Пауза, после которой мелодия начинается заново
const VABO_VOLUME_DB := -9.0

# Плееры в пулах упорядочены по времени запуска: первый — самый старый
var _ui_pool: Array[Node] = []
var _sfx_3d_pool: Array[Node] = []
var _recent_starts: Dictionary = {}
var _last_slider_tick := 0
var _vabo_players: Array[AudioStreamPlayer] = []
var _vabo_fade: Tween
var _vabo_waiting := 0
var _vabo_step := 0
var _vabo_silence := INF


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	_create_pools()


func _process(delta: float) -> void:
	_vabo_silence += delta
	if _vabo_waiting == 0 or _vabo_silence < VABO_STEP:
		return
	if _vabo_silence > VABO_RESET:
		_vabo_step = 0
	_vabo_waiting -= 1
	_vabo_silence = 0.0
	# Дойдя до верха, мелодия качается на трёх последних нотах
	var last := VABO_NOTES.size() - 1
	var note: int = _vabo_step if _vabo_step <= last else last - [1, 2, 1, 0][(_vabo_step - last - 1) % 4]
	_vabo_step += 1
	# Прошлая нота быстро затихает, чтобы хвосты не копились
	var previous := _vabo_players[0]
	if _vabo_fade:
		_vabo_fade.kill()
	_vabo_fade = create_tween()
	_vabo_fade.tween_property(previous, "volume_db", VABO_VOLUME_DB - 24.0, 0.18)
	_vabo_players.push_back(_vabo_players.pop_front())
	var player := _vabo_players[0]
	player.stream = VABO_NOTES[note]
	player.volume_db = VABO_VOLUME_DB
	player.play()


func play_vabo() -> void:
	_vabo_waiting = mini(_vabo_waiting + 1, VABO_QUEUE)


func _on_node_added(node: Node) -> void:
	var player_3d := node as AudioStreamPlayer3D
	if player_3d:
		player_3d.max_db = minf(player_3d.max_db, MAX_3D_SOUND_DB)
	elif node is BaseButton:
		node.pressed.connect(_on_button_pressed.bind(node))
		node.focus_entered.connect(_on_control_focused.bind(node))
		node.mouse_entered.connect(_play_focus.bind(node))
	elif node is Slider:
		node.focus_entered.connect(_on_control_focused.bind(node))
		node.value_changed.connect(_on_slider_moved.bind(node))


func _on_button_pressed(button: BaseButton) -> void:
	if not button.is_in_group(GROUP_OWN_SOUND):
		play_ui_sound(UI_START if button.name == START_BUTTON else UI_BACK if button.name in BACK_BUTTONS else UI_CLICK, -3.0)


# Фокус, который меню ставит само при открытии, не звучит: только переход стрелками или стиком
func _on_control_focused(control: Control) -> void:
	if FOCUS_ACTIONS.any(func(action: StringName) -> bool: return Input.is_action_pressed(action)):
		_play_focus(control)


func _play_focus(control: Control) -> void:
	if not control.is_in_group(GROUP_OWN_SOUND) and not (control is BaseButton and control.disabled):
		play_ui_sound(UI_FOCUS, -6.0)


func _on_slider_moved(_value: float, slider: Slider) -> void:
	var now := Time.get_ticks_msec()
	if slider.has_focus() and slider.is_visible_in_tree() and now - _last_slider_tick > SLIDER_TICK_MSEC:
		_last_slider_tick = now
		play_ui_sound(UI_FOCUS, -6.0)


func _create_pools() -> void:
	for i in 3:
		var vabo_player := AudioStreamPlayer.new()
		vabo_player.bus = "SFX"
		add_child(vabo_player)
		_vabo_players.append(vabo_player)
	for i in UI_POOL_SIZE:
		var ui_player := AudioStreamPlayer.new()
		ui_player.bus = "SFX"
		ui_player.process_mode = Node.PROCESS_MODE_ALWAYS # Лавка звучит и на паузе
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
