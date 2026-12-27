extends Control

@onready var btn_new_game = $UI_Layer/Margin/VBox/ButtonsVBox/BtnNewGame
@onready var btn_start_over = $UI_Layer/Margin/VBox/ButtonsVBox/BtnStartOver
@onready var btn_playground = $UI_Layer/Margin/VBox/ButtonsVBox/BtnPlayground
@onready var btn_settings = $UI_Layer/Margin/VBox/ButtonsVBox/BtnSettings
@onready var btn_exit = $UI_Layer/Margin/VBox/ButtonsVBox/BtnExit
@onready var title: Label = $UI_Layer/Margin/VBox/Title
@onready var subtitle: Label = $UI_Layer/Margin/VBox/Subtitle
@onready var background: TextureRect = $Background
@onready var settings_panel: Control = $UI_Layer/SettingsPanel

const PARALLAX := Vector2(0.010, 0.006)
var _parallax := Vector2.ZERO

func _ready():
	resized.connect(_fit_to_view)
	_fit_to_view()

	_update_texts()
	btn_start_over.pressed.connect(_on_start_over_pressed)

	# Фокус на первую кнопку для управления с геймпада/клавиатуры
	btn_new_game.grab_focus()
	
	btn_new_game.pressed.connect(_on_new_game_pressed)
	btn_playground.visible = OS.is_debug_build() # Игрокам полигон не показываем
	btn_playground.pressed.connect(DebugTools.open_playground)
	btn_settings.pressed.connect(_on_settings_pressed)
	btn_exit.pressed.connect(_on_exit_pressed)
	settings_panel.closed.connect(_on_settings_closed)
	
	# Проигрываем музыку меню (если есть)
	MusicBrain.play_menu_music()

	if SaveManager.invalid_save_recovered:
		$UI_Layer/Margin/VBox/SaveStatusLabel.text = tr(
			"save_data_invalid"
		)
		$UI_Layer/Margin/VBox/SaveStatusLabel.visible = true
		SaveManager.invalid_save_recovered = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_texts()

func _update_texts() -> void:
	# "Квантубикея: Эхо Пустоты" — имя крупно, подзаголовок отдельной строкой
	var title_parts := tr("game_title").split(": ", true, 1)
	title.text = title_parts[0]
	subtitle.text = title_parts[1] if title_parts.size() > 1 else ""
	
	var can_continue := (
		SaveManager.has_save()
		and not PlayerData.current_level_path.is_empty()
	)
	btn_new_game.text = tr("ui_continue" if can_continue else "ui_new_game")
	btn_start_over.text = tr("ui_new_game")
	btn_start_over.visible = can_continue

# В проекте нет window/stretch, поэтому размеры меню подбираем от высоты окна
func _fit_to_view() -> void:
	var k := clampf(size.y / 720.0, 1.0, 2.0)
	var logo := title.label_settings
	logo.font_size = roundi(112 * k)
	logo.set_stacked_outline_size(0, roundi(12 * k))
	logo.set_stacked_outline_size(1, roundi(7 * k))
	title.material.set_shader_parameter("split", logo.font_size * 0.82)
	subtitle.label_settings.font_size = roundi(50 * k)
	subtitle.label_settings.set_stacked_outline_size(0, roundi(9 * k))
	for button: Button in [btn_new_game, btn_start_over, btn_playground, btn_settings, btn_exit]:
		button.add_theme_font_size_override("font_size", roundi(34 * lerpf(1.0, k, 0.5)))
	btn_new_game.get_parent().custom_minimum_size.x = 380 * lerpf(1.0, k, 0.6)
	$Motes.position = size * Vector2(0.5, 0.58)

# Фон слегка следует за курсором и сам медленно «дышит»
func _process(delta: float) -> void:
	var view := get_viewport_rect().size
	var mouse := (get_global_mouse_position() / view - Vector2(0.5, 0.5)).clampf(-0.5, 0.5)
	var time := Time.get_ticks_msec() / 1000.0
	var target := mouse + Vector2(sin(time * 0.23), cos(time * 0.31)) * 0.35
	_parallax = _parallax.lerp(target, 1.0 - exp(-3.0 * delta))
	background.material.set_shader_parameter("offset", _parallax * PARALLAX)

func _on_new_game_pressed():
	SceneManager.continue_or_start_game()

# Новая игра поверх сохранения: первое нажатие просит подтверждения
func _on_start_over_pressed():
	if btn_start_over.text != tr("ui_new_game_confirm"):
		btn_start_over.text = tr("ui_new_game_confirm")
		return
	SceneManager.start_new_game()

func _on_settings_pressed():
	$UI_Layer/Margin.visible = false
	settings_panel.open()

func _on_settings_closed():
	$UI_Layer/Margin.visible = true
	btn_settings.grab_focus()

func _on_exit_pressed():
	get_tree().quit()
