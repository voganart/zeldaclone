extends Node

signal device_changed(device: Device, device_index: int)

enum Device { KEYBOARD, XBOX, PLAYSTATION, SWITCH, GENERIC }

var current_device: Device = Device.KEYBOARD
var current_joy_id: int = 0
var pad_device: Device = Device.XBOX ## Чей геймпад рисовать, пока в руках клавиатура
var _icon_cache: Dictionary[String, Texture2D] = {}
var _icons_prewarmed: bool = false

# Пути к папкам согласно твоей структуре
const PATH_KEYBOARD = "res://assets/ui/input_prompts/keyboard/"
const PATH_XBOX = "res://assets/ui/input_prompts/xbox/"
const PATH_PS = "res://assets/ui/input_prompts/playstation/"

const ControlsBindings := preload("res://ui/menus/controls_bindings.gd")
const PLATE_FONT := preload("res://assets/fonts/Nunito-Bold.ttf")
const ICON_SIZE := 64
const PLATE_HEIGHT := 48 ## Как у нарисованных клавиш
const MOVE_ACTIONS: Array[StringName] = [&"up", &"left", &"down", &"right"]
const MOVE_PLACES: Array[Vector2] = [Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Vector2(2, 1)]
## Имена файлов, которые не совпадают с именами клавиш в Godot
const KEY_FILES: Dictionary[String, String] = {
	"up": "arrow_up", "down": "arrow_down", "left": "arrow_left", "right": "arrow_right",
	"bracketleft": "bracket_open", "bracketright": "bracket_close", "quoteleft": "tilde",
	"backslash": "slash_back", "slash": "slash_forward", "equal": "equals",
	"pageup": "page_up", "pagedown": "page_down",
}
const PS_BUTTONS: Dictionary[int, String] = {
	JOY_BUTTON_A: "button_cross", JOY_BUTTON_B: "button_circle",
	JOY_BUTTON_X: "button_square", JOY_BUTTON_Y: "button_triangle",
	JOY_BUTTON_LEFT_STICK: "stick_l_press", JOY_BUTTON_RIGHT_STICK: "stick_r_press",
	JOY_BUTTON_LEFT_SHOULDER: "trigger_l1", JOY_BUTTON_RIGHT_SHOULDER: "trigger_r1",
	JOY_BUTTON_DPAD_UP: "dpad_up", JOY_BUTTON_DPAD_DOWN: "dpad_down",
	JOY_BUTTON_DPAD_LEFT: "dpad_left", JOY_BUTTON_DPAD_RIGHT: "dpad_right",
}
const XBOX_BUTTONS: Dictionary[int, String] = {
	JOY_BUTTON_A: "button_a", JOY_BUTTON_B: "button_b", JOY_BUTTON_X: "button_x", JOY_BUTTON_Y: "button_y",
	JOY_BUTTON_LEFT_STICK: "stick_l_press", JOY_BUTTON_RIGHT_STICK: "stick_r_press",
	JOY_BUTTON_LEFT_SHOULDER: "lb", JOY_BUTTON_RIGHT_SHOULDER: "rb",
	JOY_BUTTON_START: "button_start", JOY_BUTTON_BACK: "button_back",
	JOY_BUTTON_DPAD_UP: "dpad_up", JOY_BUTTON_DPAD_DOWN: "dpad_down",
	JOY_BUTTON_DPAD_LEFT: "dpad_left", JOY_BUTTON_DPAD_RIGHT: "dpad_right",
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(true)
	if not Input.get_connected_joypads().is_empty():
		pad_device = _get_device_type(Input.get_joy_name(Input.get_connected_joypads()[0]))

func prewarm_icons() -> void:
	if _icons_prewarmed:
		return

	for device in [Device.KEYBOARD, Device.XBOX, Device.PLAYSTATION]:
		get_icon("move", device)
		for action in InputMap.get_actions():
			# У встроенных ui_* десятки клавиш, которых игра не показывает
			if not action.begins_with("ui_") or action in [&"ui_accept", &"ui_cancel"]:
				get_icon(action, device)
		await get_tree().process_frame

	_icons_prewarmed = true

func _input(event: InputEvent) -> void:
	var new_device = current_device
	
	if event is InputEventKey or event is InputEventMouseButton:
		new_device = Device.KEYBOARD
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and abs(event.axis_value) > 0.2):
		current_joy_id = event.device
		new_device = _get_device_type(Input.get_joy_name(current_joy_id))
		pad_device = new_device

	if new_device != current_device:
		current_device = new_device
		device_changed.emit(current_device, current_joy_id)

## Привязки сменились: все подсказки перерисуются так же, как при смене устройства
func refresh_icons() -> void:
	device_changed.emit(current_device, current_joy_id)

# --- ГЛАВНАЯ ФУНКЦИЯ ПОЛУЧЕНИЯ ИКОНКИ ---
func get_icon(action_name: String, device: Device = current_device) -> Texture2D:
	# Специальная логика для осей (Ходьба и Камера)
	if action_name == "move":
		return _get_move_icon(device)
	if action_name == "camera" or action_name == "look":
		return _get_camera_icon(device)
		
	for event in InputMap.action_get_events(action_name):
		var is_keyboard := event is InputEventKey or event is InputEventMouseButton
		if is_keyboard == (device == Device.KEYBOARD):
			return get_event_icon(event, device)
	return null

## Значок одной кнопки. Если картинки нет — плашка с названием
func get_event_icon(event: InputEvent, device: Device) -> Texture2D:
	if event is InputEventKey:
		return _get_key_texture(event.physical_keycode if event.physical_keycode else event.keycode)
	if event is InputEventMouseButton:
		return _get_mouse_texture(event.button_index)
	if event is InputEventJoypadButton:
		return _get_joy_btn_texture(event.button_index, device)
	if event is InputEventJoypadMotion:
		return _get_joy_axis_texture(event.axis, device)
	return null

# --- СПЕЦИАЛЬНЫЕ ИКОНКИ ДЛЯ ОСЕЙ ---
func _get_move_icon(device: Device) -> Texture2D:
	if device == Device.PLAYSTATION:
		return _load_texture(PATH_PS + "playstation_stick_l.png")
	if device != Device.KEYBOARD:
		return _load_texture(PATH_XBOX + "xbox_stick_l.png")
	if MOVE_ACTIONS.all(func(action: StringName) -> bool:
		return GameSettings.bindings.is_default(action, ControlsBindings.Device.KEYBOARD)
	):
		return _load_texture(PATH_KEYBOARD + "keyboard_arrows.png")
	return _get_move_cluster()

func _get_camera_icon(device: Device) -> Texture2D:
	if device == Device.KEYBOARD:
		return _load_texture(PATH_KEYBOARD + "mouse_move.png")
	elif device == Device.PLAYSTATION:
		return _load_texture(PATH_PS + "playstation_stick_r.png")
	else:
		return _load_texture(PATH_XBOX + "xbox_stick_r.png")

# --- ЗАГРУЗЧИКИ ТЕКСТУР ---

func _get_key_texture(keycode: int) -> Texture2D:
	var key_str := OS.get_keycode_string(keycode)
	var file: String = KEY_FILES.get(key_str.to_lower(), key_str.to_lower())
	var texture := _load_texture(PATH_KEYBOARD + "keyboard_" + file + ".png")
	return texture if texture else _get_plate(key_str.replace("Kp ", "Num "))

func _get_mouse_texture(btn_idx: int) -> Texture2D:
	match btn_idx:
		MOUSE_BUTTON_LEFT: return _load_texture(PATH_KEYBOARD + "mouse_left.png")
		MOUSE_BUTTON_RIGHT: return _load_texture(PATH_KEYBOARD + "mouse_right.png")
		MOUSE_BUTTON_MIDDLE: return _load_texture(PATH_KEYBOARD + "mouse_scroll.png")
	# Боковые кнопки: в Godot 8 и 9, на мышах их зовут 4 и 5
	return _get_plate("M%d" % (btn_idx - 4))

func _get_joy_btn_texture(btn_idx: int, device: Device) -> Texture2D:
	var texture: Texture2D = null
	if device == Device.PLAYSTATION:
		match btn_idx:
			JOY_BUTTON_START: texture = _load_texture(PATH_PS + "playstation3_button_start.png") # Или options для PS4/5
			JOY_BUTTON_BACK: texture = _load_texture(PATH_PS + "playstation3_button_select.png")
			JOY_BUTTON_TOUCHPAD: texture = _load_texture(PATH_PS + "playstation5_touchpad_press.png")
			_: texture = _load_texture(PATH_PS + "playstation_%s.png" % PS_BUTTONS.get(btn_idx, ""))
	else: # XBOX / GENERIC
		texture = _load_texture(PATH_XBOX + "xbox_%s.png" % XBOX_BUTTONS.get(btn_idx, ""))
	return texture if texture else _get_plate("B%d" % btn_idx)

func _get_joy_axis_texture(axis: int, device: Device) -> Texture2D:
	# Обработка курков (LT/RT, L2/R2)
	if axis == JOY_AXIS_TRIGGER_LEFT:
		if device == Device.PLAYSTATION: return _load_texture(PATH_PS + "playstation_trigger_l2.png")
		return _load_texture(PATH_XBOX + "xbox_lt.png")
	if axis == JOY_AXIS_TRIGGER_RIGHT:
		if device == Device.PLAYSTATION: return _load_texture(PATH_PS + "playstation_trigger_r2.png")
		return _load_texture(PATH_XBOX + "xbox_rt.png")
	return null

# --- СВОИ КАРТИНКИ ---

## Белая плашка с вырезанными буквами, как у нарисованных клавиш
func _get_plate(text: String) -> Texture2D:
	var id := "plate:" + text
	if _icon_cache.has(id):
		return _icon_cache[id]
	var margin := (ICON_SIZE - PLATE_HEIGHT) / 2.0
	var font_size := 28 if text.length() <= 3 else 22
	var text_width := PLATE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var width := maxf(PLATE_HEIGHT, ceilf(text_width) + 16.0)
	var viewport := _make_canvas(Vector2i(ceili(width + margin * 2.0), ICON_SIZE))

	var plate := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.set_corner_radius_all(8)
	plate.add_theme_stylebox_override("panel", style)
	plate.position = Vector2.ONE * margin
	plate.size = Vector2(width, PLATE_HEIGHT)
	viewport.add_child(plate)

	var label := Label.new()
	label.text = text
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_font_override("font", PLATE_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.BLACK)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = plate.position
	label.size = plate.size
	# Чёрный цвет с вычитанием убирает только непрозрачность: буквы становятся дырками
	var cut := CanvasItemMaterial.new()
	cut.blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
	label.material = cut
	viewport.add_child(label)
	_icon_cache[id] = viewport.get_texture()
	return _icon_cache[id]

## Четыре клавиши движения крестом
func _get_move_cluster() -> Texture2D:
	var icons: Array[Texture2D] = []
	var id := "move"
	for action in MOVE_ACTIONS:
		icons.append(get_icon(action, Device.KEYBOARD))
		id += ":%d" % icons[-1].get_instance_id()
	if _icon_cache.has(id):
		return _icon_cache[id]
	# Поля вокруг клавиш внахлёст: иначе в HUD буквы не прочесть
	var viewport := _make_canvas(Vector2i(PLATE_HEIGHT * 3, PLATE_HEIGHT * 2) + Vector2i.ONE * 4)
	var margin := (ICON_SIZE - PLATE_HEIGHT) / 2.0 - 2.0
	for i in icons.size():
		var icon := TextureRect.new()
		icon.texture = icons[i]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = MOVE_PLACES[i] * PLATE_HEIGHT - Vector2.ONE * margin
		icon.size = Vector2.ONE * ICON_SIZE
		viewport.add_child(icon)
	_icon_cache[id] = viewport.get_texture()
	return _icon_cache[id]

func _make_canvas(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	add_child(viewport)
	_draw_canvas(viewport)
	return viewport

# Второй раз — на случай, если внутри плашка, которая сама ещё не нарисована
func _draw_canvas(viewport: SubViewport) -> void:
	for i in 2:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw

func _load_texture(path: String) -> Texture2D:
	if _icon_cache.has(path):
		return _icon_cache[path]
	if not ResourceLoader.exists(path):
		return null

	var texture = load(path) as Texture2D
	if texture:
		_icon_cache[path] = texture
	return texture

func _get_device_type(joy_name: String) -> Device:
	joy_name = joy_name.to_lower()
	if "ps" in joy_name or "dual" in joy_name: return Device.PLAYSTATION
	return Device.XBOX
