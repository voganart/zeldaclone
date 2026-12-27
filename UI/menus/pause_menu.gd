extends CanvasLayer

## Пауза. Автозагрузка: работает на любом уровне, где есть игрок.

const INPUT_PAUSE := "pause"

var _leaving := false

@onready var _root: Control = $Root
@onready var _center: Control = $Root/Center
@onready var _settings: Control = $Root/SettingsPanel
@onready var _title: Label = $Root/Center/Panel/VBox/Title
@onready var _btn_resume: Button = $Root/Center/Panel/VBox/BtnResume
@onready var _btn_restart: Button = $Root/Center/Panel/VBox/BtnRestart
@onready var _btn_settings: Button = $Root/Center/Panel/VBox/BtnSettings
@onready var _btn_menu: Button = $Root/Center/Panel/VBox/BtnMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_btn_resume.pressed.connect(resume)
	_btn_restart.pressed.connect(func(): _leave(SceneManager.restart_last_level))
	_btn_settings.pressed.connect(_on_settings_pressed)
	_btn_menu.pressed.connect(func(): _leave(SceneManager.open_main_menu))
	_settings.closed.connect(_on_settings_closed)
	_root.resized.connect(_fit_to_view)
	_fit_to_view()


func _input(event: InputEvent) -> void:
	if not visible:
		if event.is_action_pressed(INPUT_PAUSE) and _can_open():
			get_viewport().set_input_as_handled()
			open()
		return
	# Панель отладки поверх паузы запутала бы курсор и фокус
	if event.is_action_pressed(GameConstants.INPUT_DEBUG_PANEL_TOGGLE):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(INPUT_PAUSE) or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not _leaving:
			resume()


func open() -> void:
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_center.visible = true
	visible = true
	_btn_resume.grab_focus()


func resume() -> void:
	if not visible or _leaving:
		return
	visible = false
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


func _on_settings_closed() -> void:
	_center.visible = true
	_btn_settings.grab_focus()


# В проекте нет window/stretch, поэтому размеры подбираем от высоты окна
func _fit_to_view() -> void:
	var k := lerpf(1.0, clampf(_root.size.y / 720.0, 1.0, 2.0), 0.6)
	_title.add_theme_font_size_override("font_size", roundi(44 * k))
	for button: Button in [_btn_resume, _btn_restart, _btn_settings, _btn_menu]:
		button.add_theme_font_size_override("font_size", roundi(24 * k))
		button.custom_minimum_size.x = 360 * k
