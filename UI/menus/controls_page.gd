extends Control

## Страница «Управление»: какие кнопки у каких действий и смена кнопки. Открывается из настроек.

signal closed

const Bindings := preload("res://ui/menus/controls_bindings.gd")
const LEFT_ACTIONS: Array[StringName] = [&"up", &"down", &"left", &"right", &"jump", &"run", &"sprint"]
const RIGHT_ACTIONS: Array[StringName] = [&"first_attack", &"crouch", &"interact", &"pause", &"toggle_camera"]
const NAMES: Dictionary[StringName, String] = {
	&"up": "controls_up", &"down": "controls_down", &"left": "controls_left", &"right": "controls_right",
	&"jump": "ui_jump", &"run": "controls_run", &"sprint": "controls_sprint", &"first_attack": "ui_attack",
	&"crouch": "controls_crouch", &"interact": "controls_interact", &"pause": "ui_pause",
	&"toggle_camera": "ui_toggle_camera",
}
const HINTS: Dictionary[StringName, String] = {
	&"run": "controls_hint_run", &"sprint": "controls_hint_sprint", &"interact": "controls_hint_menu",
	&"pause": "controls_hint_menu",
}
const RESULTS: Dictionary[Bindings.Result, String] = {
	Bindings.Result.SET: "controls_set",
	Bindings.Result.SWAPPED: "controls_swapped",
	Bindings.Result.TOOK_SPARE: "controls_took_spare",
	Bindings.Result.RESERVED: "controls_reserved",
	Bindings.Result.MENU_KEY: "controls_menu_key",
	Bindings.Result.NO_SWAP: "controls_no_swap",
}
const INK := preload("res://ui/menus/controls_ink.gdshader")
const NAME_WIDTH := 350.0
const CELL_SIZE := Vector2(170, 80)
const ICON_SIZE := 64.0
const SPARE_ICON_SIZE := 42.0
const SPARE_ALPHA := 0.55
const CAPTURE_TIME := 6.0
const TRIGGER_PRESSED := 0.5

var _cells: Dictionary[Bindings.Device, Dictionary] = {} # Устройство -> действие -> кнопка
var _pad_pictures: Dictionary[TextureRect, StringName] = {} # Стик и заголовок столбца
var _action: StringName
var _device: Bindings.Device
var _time_left := 0.0
var _skip_echo := false # Клавишу ещё держат: её повторы не должны листать меню
var _confirm_reset := false
var _ink := ShaderMaterial.new()

@onready var _center: Control = $Center
@onready var _btn_run_mode: Button = $Center/BtnRunMode
@onready var _btn_reset: Button = $Center/BtnReset
@onready var _btn_back: Button = $Center/BtnBack
@onready var _result: Label = $Center/Result
@onready var _hint: Label = $Center/Hint
@onready var _capture: Control = $Center/Capture
@onready var _refusal: Label = $Center/Capture/Sheet/Refusal
@onready var _cancel: Label = $Center/Capture/Sheet/Cancel


func _ready() -> void:
	visible = false
	_ink.shader = INK
	for device: Bindings.Device in Bindings.DEVICE_KEYS:
		_cells[device] = {}
	_build($Center/Left, LEFT_ACTIONS)
	_build($Center/Right, RIGHT_ACTIONS)
	var accent := _btn_back.get_theme_color("font_hover_color")
	_result.add_theme_color_override("font_color", accent)
	_refusal.add_theme_color_override("font_color", accent)
	_btn_run_mode.pressed.connect(_on_run_mode_pressed)
	_btn_run_mode.focus_entered.connect(_show_hint.bind("controls_hint_run_mode"))
	_btn_reset.pressed.connect(_on_reset_pressed)
	_btn_reset.focus_entered.connect(_show_hint.bind("controls_hint"))
	_btn_reset.focus_exited.connect(_ask_reset.bind(false))
	_btn_back.focus_entered.connect(_show_hint.bind("controls_hint"))
	_btn_back.pressed.connect(close)
	InputHelper.device_changed.connect(func(_new_device, _id): _refresh())
	resized.connect(_fit_to_view)
	_fit_to_view()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _capture.visible:
		_capture_input(event)
	elif _skip_echo and event is InputEventKey and event.echo:
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		AudioManager.play_ui_sound(AudioManager.UI_BACK, -4.0)
		close()
	elif event is InputEventKey:
		_skip_echo = false


func _process(delta: float) -> void:
	if not _capture.visible:
		return
	_time_left -= delta
	if _time_left <= 0.0:
		_stop_capture()
	else:
		_show_time()


func open() -> void:
	_result.text = ""
	_ask_reset(false)
	visible = true
	_refresh()
	_cells[Bindings.Device.KEYBOARD][&"up"].grab_focus()


func close() -> void:
	if not visible:
		return
	_capture.visible = false
	visible = false
	closed.emit()


# --- СМЕНА КНОПКИ ---

func _start_capture(action: StringName, device: Bindings.Device) -> void:
	_action = action
	_device = device
	_time_left = CAPTURE_TIME
	_result.text = ""
	_refusal.text = ""
	$Center/Capture/Sheet/Action.text = NAMES[action]
	$Center/Capture/Sheet/Prompt.text = "controls_press_" + Bindings.DEVICE_KEYS[device]
	_show_time()
	_capture.visible = true


func _stop_capture() -> void:
	_capture.visible = false


func _capture_input(event: InputEvent) -> void:
	# Движение мыши пропускаем, иначе замрёт курсор. Щелчки и всё остальное меню не видит
	if event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	if event.is_echo() or not _is_press(event):
		return
	var code := Bindings.code_of(event)
	if code.is_empty():
		return
	_skip_echo = true
	if Bindings.device_of(code) != _device or (code in Bindings.PAUSE_ONLY and _action != &"pause"):
		AudioManager.play_ui_sound(AudioManager.UI_BACK, -4.0)
		_stop_capture()
		return
	var answer := GameSettings.bindings.rebind(_action, event)
	var message := _message(answer)
	if answer["result"] in [Bindings.Result.RESERVED, Bindings.Result.MENU_KEY, Bindings.Result.NO_SWAP]:
		_refusal.text = message
		_time_left = CAPTURE_TIME
		AudioManager.play_ui_sound(AudioManager.UI_BACK, -4.0)
		return
	_result.text = message
	AudioManager.play_ui_sound(AudioManager.UI_CLICK, -3.0)
	_stop_capture()


func _is_press(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		return event.axis_value > TRIGGER_PRESSED
	return event.is_pressed()


func _message(answer: Dictionary) -> String:
	var text := tr(RESULTS[answer["result"]]).replace("{action}", tr(NAMES[_action]))
	return text.replace("{other}", tr(NAMES[answer["other"]])) if "{other}" in text else text


func _show_time() -> void:
	var key := "controls_cancel_pause_" if _action == &"pause" else "controls_cancel_"
	_cancel.text = tr(key + Bindings.DEVICE_KEYS[_device]) % ceili(_time_left)


# --- ОСТАЛЬНЫЕ КНОПКИ ---

func _on_run_mode_pressed() -> void:
	GameSettings.run_toggle = not GameSettings.run_toggle
	_show_run_mode()


func _show_run_mode() -> void:
	_btn_run_mode.text = "controls_run_toggle" if GameSettings.run_toggle else "controls_run_hold"


func _on_reset_pressed() -> void:
	if not _confirm_reset:
		_ask_reset(true)
		return
	_ask_reset(false)
	GameSettings.run_toggle = false
	GameSettings.bindings.reset()
	_result.text = "controls_reset_done"


func _ask_reset(asking: bool) -> void:
	_confirm_reset = asking
	_btn_reset.text = "controls_reset_confirm" if asking else "controls_reset"


func _show_hint(key: String) -> void:
	_hint.text = key


# --- ТАБЛИЦА ---

func _build(grid: GridContainer, actions: Array[StringName]) -> void:
	grid.add_child(_make_name(""))
	var keyboard := _make_picture(ICON_SIZE, CELL_SIZE.x)
	keyboard.texture = load(InputHelper.PATH_KEYBOARD + "keyboard.png")
	grid.add_child(keyboard)
	var gamepad := _make_picture(ICON_SIZE, CELL_SIZE.x)
	_pad_pictures[gamepad] = &""
	grid.add_child(gamepad)
	for action in actions:
		if Bindings.is_hidden(action):
			continue
		grid.add_child(_make_name(NAMES[action]))
		grid.add_child(_make_cell(action, Bindings.Device.KEYBOARD))
		if action in Bindings.MOVE_ACTIONS:
			var stick := _make_picture(ICON_SIZE, CELL_SIZE.x)
			_pad_pictures[stick] = action
			grid.add_child(stick)
		else:
			grid.add_child(_make_cell(action, Bindings.Device.GAMEPAD))


func _make_name(text: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"PaperLabel"
	label.text = text
	label.custom_minimum_size.x = NAME_WIDTH
	label.add_theme_font_size_override("font_size", 42)
	return label


func _make_cell(action: StringName, device: Bindings.Device) -> Button:
	var cell := Button.new()
	cell.theme_type_variation = &"PaperButton"
	cell.custom_minimum_size = CELL_SIZE
	cell.pressed.connect(_start_capture.bind(action, device))
	cell.focus_entered.connect(_show_hint.bind(HINTS.get(action, "controls_hint")))
	var row := HBoxContainer.new()
	row.name = "Row"
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(row)
	_cells[device][action] = cell
	return cell


func _make_picture(size_y: float, size_x: float) -> TextureRect:
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(size_x, size_y)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.material = _ink
	return picture


func _refresh() -> void:
	if not visible:
		return
	var pad := InputHelper.pad_device
	var is_ps := pad == InputHelper.Device.PLAYSTATION
	for picture in _pad_pictures:
		if _pad_pictures[picture]:
			picture.texture = _stick_picture(_pad_pictures[picture], is_ps)
		else:
			picture.texture = load(
				InputHelper.PATH_PS + "controller_playstation5.png" if is_ps
				else InputHelper.PATH_XBOX + "controller_xboxseries.png"
			)
	for device in _cells:
		for action: StringName in _cells[device]:
			_fill_cell(action, device, InputHelper.Device.KEYBOARD if device == Bindings.Device.KEYBOARD else pad)
	_show_run_mode()


func _stick_picture(action: StringName, is_ps: bool) -> Texture2D:
	var path := InputHelper.PATH_PS + "playstation" if is_ps else InputHelper.PATH_XBOX + "xbox"
	return load("%s_stick_l_%s.png" % [path, action])


func _fill_cell(action: StringName, device: Bindings.Device, icon_set: InputHelper.Device) -> void:
	var cell: Button = _cells[device][action]
	var row: HBoxContainer = cell.get_node("Row")
	for child in row.get_children():
		child.queue_free()
	var events := GameSettings.bindings.get_events(action, device)
	cell.text = "—" if events.is_empty() else ""
	for i in events.size():
		var texture := InputHelper.get_event_icon(events[i], icon_set)
		var icon_size := ICON_SIZE if i == 0 else SPARE_ICON_SIZE
		var width := icon_size * maxf(1.0, float(texture.get_width()) / texture.get_height())
		var picture := _make_picture(icon_size, minf(width, CELL_SIZE.x - 20.0))
		picture.texture = texture
		if i > 0:
			picture.self_modulate.a = SPARE_ALPHA
		row.add_child(picture)


# Разворот нарисован под 1920x1080: в проекте нет window/stretch, поэтому масштабируем сами
func _fit_to_view() -> void:
	_center.scale = Vector2.ONE * minf(size.x / 1920.0, size.y / 1080.0)
