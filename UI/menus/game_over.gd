extends Control

@onready var btn_retry = $CenterContainer/VBox/BtnRetry
@onready var btn_menu = $CenterContainer/VBox/BtnMenu

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	btn_retry.grab_focus() # Чтобы сразу можно было нажать пробел/Enter
	
	btn_retry.pressed.connect(_on_retry_pressed)
	btn_menu.pressed.connect(_on_menu_pressed)
	resized.connect(_fit_to_view)
	_fit_to_view()

func _fit_to_view() -> void:
	var k := clampf(size.y / 720.0, 1.0, 2.0)
	$CenterContainer/VBox/Title.label_settings.font_size = roundi(92 * k)
	for button: Button in [btn_retry, btn_menu]:
		button.add_theme_font_size_override("font_size", roundi(34 * lerpf(1.0, k, 0.5)))
		button.custom_minimum_size.x = 380 * lerpf(1.0, k, 0.6)
	$Motes.position = size * Vector2(0.5, 0.58)

func _on_retry_pressed():
	# Перезагружаем текущий уровень (используя SceneManager для плавности)
	SceneManager.restart_last_level()

func _on_menu_pressed():
	# Возвращаемся в меню
	SceneManager.open_main_menu()
