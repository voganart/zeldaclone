extends CanvasLayer

## Пауза — разворот дневника Тико. Автозагрузка: работает на любом уровне, где есть игрок.

const INPUT_PAUSE := "pause"
const TIKO := preload("res://assets/ui/diary/tiko_plain.png")
const TIKO_CAPE := preload("res://assets/ui/diary/tiko.png")
const ABILITY_ICONS: Dictionary[StringName, Texture2D] = {
	&"roll_ability": preload("res://assets/ui/diary/roll.png"),
	&"double_jump": preload("res://assets/ui/diary/double_jump.png"),
	&"3_hit_combo": preload("res://assets/ui/diary/fists.png"),
	&"ground_slam": preload("res://assets/ui/diary/ground_slam.png"),
	&"air_dash": preload("res://assets/ui/diary/air_dash.png"),
	&"lantern": preload("res://assets/ui/diary/lantern.png"),
	&"sword": preload("res://assets/ui/diary/sword.png"),
}

const SOUND_OPEN := preload("res://assets/audio/bookOpen.ogg")
const SOUND_CLOSE := preload("res://assets/audio/bookClose.ogg")
const SOUND_PAGE := preload("res://assets/audio/bookFlip1.ogg")

var _leaving := false

@onready var _root: Control = $Root
@onready var _center: Control = $Root/Center
@onready var _settings: Control = $Root/SettingsPanel
@onready var _bestiary: Control = $Root/BestiaryPage
@onready var _btn_resume: Button = $Root/Center/Buttons/BtnResume
@onready var _btn_restart: Button = $Root/Center/Buttons/BtnRestart
@onready var _btn_bestiary: Button = $Root/Center/Buttons/BtnBestiary
@onready var _btn_settings: Button = $Root/Center/Buttons/BtnSettings
@onready var _btn_hub: Button = $Root/Center/Buttons/BtnHub
@onready var _btn_menu: Button = $Root/Center/Buttons/BtnMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_btn_resume.pressed.connect(resume)
	_btn_restart.pressed.connect(func(): _leave(SceneManager.restart_last_level))
	_btn_settings.pressed.connect(_on_settings_pressed)
	_btn_hub.pressed.connect(func(): _leave(SceneManager.enter_level.bind(SceneManager.HUB_PATH)))
	_btn_menu.pressed.connect(func(): _leave(SceneManager.open_main_menu))
	_settings.closed.connect(_on_settings_closed)
	_btn_bestiary.pressed.connect(_on_bestiary_pressed)
	_bestiary.closed.connect(_on_bestiary_closed)
	_root.resized.connect(_fit_to_view)
	get_tree().scene_changed.connect(_on_scene_changed)
	_fit_to_view()


func _input(event: InputEvent) -> void:
	if not visible:
		if event.is_action_pressed(INPUT_PAUSE) and _can_open():
			get_viewport().set_input_as_handled()
			open()
		return
	if DebugTools.is_gameplay_input_blocked():
		return # Поверх паузы открыта панель F10
	if event.is_action_pressed(INPUT_PAUSE) or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not _leaving:
			resume()


func open() -> void:
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_center.visible = true
	_btn_hub.visible = _can_go_home()
	# Шестая строка не помещается над умениями без тесного шага
	$Root/Center/Buttons.add_theme_constant_override("separation", -13 if _btn_hub.visible else 0)
	_fill_page()
	visible = true
	_btn_resume.grab_focus()
	AudioManager.play_ui_sound(SOUND_OPEN)


# Ушли в другое место панелью F10 прямо из паузы: книга не должна остаться поверх
func _on_scene_changed() -> void:
	if not visible or _leaving:
		return
	visible = false
	_settings.visible = false
	_bestiary.visible = false
	_center.visible = true


func resume() -> void:
	if not visible or _leaving:
		return
	visible = false
	AudioManager.play_ui_sound(SOUND_CLOSE)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	# Пауза снимается чуть позже кнопки, иначе это же нажатие станет ударом или прыжком
	await get_tree().physics_frame
	await get_tree().physics_frame
	get_tree().paused = false


# Погибший игрок выходит из группы player, поэтому на экране смерти паузы нет
func _can_open() -> bool:
	return (
		not get_tree().paused
		and get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) != null
		and not SceneManager.is_transitioning()
		and not DebugTools.is_gameplay_input_blocked()
	)


# Домой — после первого прохождения Level_01. Уровень, брошенный посередине, остаётся непройденным
func _can_go_home() -> bool:
	return (
		PlayerData.level_clears.has(SceneManager.LEVEL_1_PATH)
		and get_tree().current_scene.scene_file_path != SceneManager.HUB_PATH
		and not SaveManager.writes_blocked
	)


# Игра стоит на паузе до полной темноты, иначе героя успеют ударить во время затемнения
func _leave(change_scene: Callable) -> void:
	if _leaving:
		return
	_leaving = true
	change_scene.call()
	while not SceneManager.is_screen_black():
		await get_tree().process_frame
	visible = false
	_leaving = false


func _on_settings_pressed() -> void:
	_center.visible = false
	_settings.open()
	AudioManager.play_ui_sound(SOUND_PAGE, -4.0)


func _on_settings_closed() -> void:
	_fill_page() # В настройках могли сменить язык
	_center.visible = true
	_btn_settings.grab_focus()
	AudioManager.play_ui_sound(SOUND_PAGE, -4.0)


func _on_bestiary_pressed() -> void:
	_center.visible = false
	_bestiary.open()
	AudioManager.play_ui_sound(SOUND_PAGE, -4.0)


func _on_bestiary_closed() -> void:
	_center.visible = true
	_btn_bestiary.grab_focus()
	AudioManager.play_ui_sound(SOUND_PAGE, -4.0)


# Левая страница: где Тико, сколько у него сердец и Вабо. Справа внизу — чему он научился
func _fill_page() -> void:
	var level_key := "level_name_" + get_tree().current_scene.scene_file_path.get_file().get_basename().to_lower()
	var level_name := tr(level_key)
	$Root/Center/LevelName.text = "" if level_name == level_key else level_name
	$Root/Center/Drawing.texture = TIKO_CAPE if PlayerData.is_ability_unlocked(&"air_dash") else TIKO
	$Root/Center/Stats/Vabo.text = str(PlayerData.current_vabo)
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if player:
		$Root/Center/Stats/Hearts.text = "%d / %d" % [ceili(player.health_component.current_health), ceili(player.health_component.max_health)]

	var list: HBoxContainer = $Root/Center/Abilities
	for child in list.get_children():
		child.queue_free()
	var found := false
	for ability in ABILITY_ICONS:
		if PlayerData.is_ability_unlocked(ability):
			found = true
			list.add_child(_make_ability(ability))
	$Root/Center/AbilitiesTitle.visible = found


func _make_ability(ability: StringName) -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 116.0
	var icon := TextureRect.new()
	icon.texture = ABILITY_ICONS[ability]
	icon.custom_minimum_size = Vector2(80, 80)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(icon)
	var label := Label.new()
	label.theme_type_variation = &"PaperLabel"
	label.text = "ability_%s" % ability
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_size_override("font_size", 27)
	label.add_theme_constant_override("line_spacing", -8)
	box.add_child(label)
	return box


# Разворот нарисован под 1920x1080: в проекте нет window/stretch, поэтому масштабируем сами
func _fit_to_view() -> void:
	_center.scale = Vector2.ONE * minf(_root.size.x / 1920.0, _root.size.y / 1080.0)
