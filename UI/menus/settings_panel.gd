extends Control

## Окно настроек. Общее для главного меню и паузы.

signal closed

const LANGUAGE_NAMES: Dictionary[String, String] = {"ru": "Русский", "en": "English"}

@onready var _box: VBoxContainer = $Center/Panel/VBox
@onready var _grid: GridContainer = $Center/Panel/VBox/Grid
@onready var _look: HSlider = $Center/Panel/VBox/Grid/LookSlider
@onready var _return: HSlider = $Center/Panel/VBox/Grid/ReturnSlider
@onready var _btn_difficulty: Button = $Center/Panel/VBox/DifficultyRow/BtnDifficulty
@onready var _btn_camera: Button = $Center/Panel/VBox/CameraRow/BtnCamera
@onready var _btn_controls: Button = $Center/Panel/VBox/ControlsRow/BtnControls
@onready var _controls: Control = $ControlsPage
@onready var _btn_graphics: Button = $Center/Panel/VBox/GraphicsRow/BtnGraphics
@onready var _btn_language: Button = $Center/Panel/VBox/LanguageRow/BtnLanguage
@onready var _btn_back: Button = $Center/Panel/VBox/BtnBack
@onready var _volume_sliders: Dictionary[String, HSlider] = {
	"master": $Center/Panel/VBox/Grid/MasterSlider,
	"music": $Center/Panel/VBox/Grid/MusicSlider,
	"sfx": $Center/Panel/VBox/Grid/SfxSlider,
}


func _ready() -> void:
	visible = false
	for key in _volume_sliders:
		_volume_sliders[key].value_changed.connect(_on_volume_changed.bind(key))
	_look.value_changed.connect(_on_look_changed)
	_return.value_changed.connect(_on_return_changed)
	_btn_difficulty.pressed.connect(_on_difficulty_pressed)
	_btn_camera.pressed.connect(_on_camera_pressed)
	_btn_controls.pressed.connect(_on_controls_pressed)
	_controls.closed.connect(_on_controls_closed)
	_btn_graphics.pressed.connect(_on_graphics_pressed)
	_btn_language.pressed.connect(_on_language_pressed)
	_btn_back.pressed.connect(close)
	resized.connect(_fit_to_view)
	_fit_to_view()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		AudioManager.play_ui_sound(AudioManager.UI_BACK, -4.0)
		close()


func open() -> void:
	for key in _volume_sliders:
		_volume_sliders[key].set_value_no_signal(GameSettings.get_volume(key) * 100.0)
		_show_percent(_volume_sliders[key])
	_look.set_value_no_signal(GameSettings.look_sensitivity * 100.0)
	_show_percent(_look)
	_return.set_value_no_signal(GameSettings.camera_return * 100.0)
	_show_percent(_return)
	_btn_language.text = LANGUAGE_NAMES[GameSettings.get_language()]
	_show_graphics()
	_show_camera()
	_show_difficulty()
	visible = true
	_volume_sliders["master"].grab_focus()


func close() -> void:
	if not visible:
		return
	GameSettings.save_settings()
	visible = false
	closed.emit()


func _on_volume_changed(value: float, key: String) -> void:
	GameSettings.set_volume(key, value / 100.0)
	_show_percent(_volume_sliders[key])


func _on_look_changed(value: float) -> void:
	GameSettings.look_sensitivity = value / 100.0
	_show_percent(_look)


func _on_return_changed(value: float) -> void:
	GameSettings.camera_return = value / 100.0
	_show_percent(_return)


func _on_difficulty_pressed() -> void:
	GameSettings.calm = not GameSettings.calm
	_show_difficulty()


func _show_difficulty() -> void:
	_btn_difficulty.text = "ui_difficulty_calm" if GameSettings.calm else "ui_difficulty_normal"


func _on_camera_pressed() -> void:
	GameSettings.auto_camera = not GameSettings.auto_camera
	_show_camera()


func _show_camera() -> void:
	_btn_camera.text = "ui_on" if GameSettings.auto_camera else "ui_off"


func _on_controls_pressed() -> void:
	$Center.visible = false
	_controls.open()


func _on_controls_closed() -> void:
	GameSettings.save_settings()
	$Center.visible = true
	_btn_controls.grab_focus()


func _on_graphics_pressed() -> void:
	var next := (GraphicsManager.current_quality + 1) % GraphicsManager.presets.size()
	GraphicsManager.select_preset(next as GraphicsManager.Quality)
	_show_graphics()


func _show_graphics() -> void:
	var preset: String = GraphicsManager.Quality.keys()[GraphicsManager.current_quality]
	_btn_graphics.text = "ui_graphics_" + preset.to_lower()


func _on_language_pressed() -> void:
	var languages := GameSettings.LANGUAGES
	var index := languages.find(GameSettings.get_language())
	GameSettings.set_language(languages[(index + 1) % languages.size()])
	_btn_language.text = LANGUAGE_NAMES[GameSettings.get_language()]


# Подпись с процентами стоит в сетке сразу за своим ползунком
func _show_percent(slider: HSlider) -> void:
	var label: Label = _grid.get_child(slider.get_index() + 1)
	label.text = "%d%%" % roundi(slider.value)


# В проекте нет window/stretch, поэтому размеры подбираем от высоты окна
func _fit_to_view() -> void:
	var k := lerpf(1.0, clampf(size.y / 720.0, 1.0, 2.0), 0.6)
	_box.get_node("Title").add_theme_font_size_override("font_size", roundi(50 * k))
	for node: Control in (
		_grid.get_children() + $Center/Panel/VBox/DifficultyRow.get_children()
		+ $Center/Panel/VBox/CameraRow.get_children()
		+ $Center/Panel/VBox/ControlsRow.get_children()
		+ $Center/Panel/VBox/GraphicsRow.get_children()
		+ $Center/Panel/VBox/LanguageRow.get_children()
	):
		if node is HSlider:
			node.custom_minimum_size.x = 280 * k
		else:
			node.add_theme_font_size_override("font_size", roundi(29 * k))
	_btn_difficulty.custom_minimum_size.x = 240 * k
	_btn_camera.custom_minimum_size.x = 240 * k
	_btn_controls.custom_minimum_size.x = 240 * k
	_btn_graphics.custom_minimum_size.x = 240 * k
	_btn_language.custom_minimum_size.x = 240 * k
	_btn_back.custom_minimum_size.x = 280 * k
	_btn_back.add_theme_font_size_override("font_size", roundi(34 * k))
