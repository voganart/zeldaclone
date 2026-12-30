extends RefCounted

## Привязки кнопок: что чем занято, смена с обменом, чтение и запись в файл настроек.
## Живёт в GameSettings.bindings. Клавиши хранятся по физическому месту, а не по букве раскладки.

signal changed

enum Device { KEYBOARD, GAMEPAD }
enum Result {
	SET, ## Кнопка была свободна
	SWAPPED, ## Обменялись с другим действием
	TOOK_SPARE, ## Забрали запасную кнопку другого действия
	RESERVED, ## Кнопка служебная
	MENU_KEY, ## Кнопкой управляют меню, этому действию она не подходит
	NO_SWAP, ## Кнопка занята, а отдать взамен нечего
}

const SECTION := "bindings"
const DEVICE_KEYS: Dictionary[Device, String] = {Device.KEYBOARD: "keyboard", Device.GAMEPAD: "gamepad"}

const MOVE_ACTIONS: Array[StringName] = [&"up", &"down", &"left", &"right"] ## На геймпаде это стик
const ACTIONS: Array[StringName] = [
	&"up", &"down", &"left", &"right", &"jump", &"run", &"sprint",
	&"first_attack", &"crouch", &"interact", &"pause", &"toggle_camera", &"lantern", &"swap_weapon",
]
## Эти кнопки закрывают и нажимают меню и лавку, поэтому не могут их же листать
const MENU_ACTIONS: Array[StringName] = [&"pause", &"interact"]
const MENU_STEPS: Array[StringName] = [&"ui_up", &"ui_down", &"ui_left", &"ui_right"]

const LEFT_CLICK := "mouse:1"
const PAUSE_ONLY: Array[String] = ["key:%d" % KEY_ESCAPE, "joy:%d" % JOY_BUTTON_START]
const ARROWS: Array[String] = ["key:%d" % KEY_UP, "key:%d" % KEY_DOWN, "key:%d" % KEY_LEFT, "key:%d" % KEY_RIGHT]
const DEBUG_ACTIONS: Array[StringName] = [&"spawn", &"debug_flight_toggle", &"debug_panel_toggle"]
## Цифровой блок меняет скорость игры, Alt открывает отладочные сочетания
const RESERVED_KEYS: Array[Key] = [
	KEY_ALT, KEY_META, KEY_MENU, KEY_PRINT, KEY_KP_ADD, KEY_KP_SUBTRACT, KEY_KP_ENTER, KEY_KP_0,
]

# Устройство -> действие -> коды кнопок, главная первой
var _codes: Dictionary[Device, Dictionary] = {}
var _defaults: Dictionary[Device, Dictionary] = {}
# Стики не меняются: их события возвращаем в InputMap как есть
var _sticks: Dictionary[StringName, Array] = {}


## Запомнить привязки из project.godot. Один раз, до чтения настроек
func capture_defaults() -> void:
	for device in DEVICE_KEYS:
		_defaults[device] = {}
	for action in ACTIONS:
		var keyboard: Array[String] = []
		var gamepad: Array[String] = []
		_sticks[action] = []
		for event in InputMap.action_get_events(action):
			var code := code_of(event)
			if code.is_empty():
				_sticks[action].append(event)
			elif device_of(code) == Device.GAMEPAD:
				gamepad.append(code)
			elif code in ARROWS:
				keyboard.append(code) # Стрелки запасные, главная — буква
			else:
				keyboard.push_front(code)
		_defaults[Device.KEYBOARD][action] = keyboard
		_defaults[Device.GAMEPAD][action] = gamepad
	_codes = _defaults.duplicate(true)


## Все кнопки действия, главная первой
func get_events(action: StringName, device: Device) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	for code: String in _codes[device][action]:
		events.append(_event_of(code))
	return events


func is_default(action: StringName, device: Device) -> bool:
	return _codes[device][action] == _defaults[device][action]


## Скрытые действия на странице не показаны, но свои кнопки берегут
static func is_hidden(action: StringName) -> bool:
	return action in [&"lantern", &"swap_weapon"] or (action == &"toggle_camera" and not GameConstants.CAMERA_TOGGLE_ENABLED)


## Сделать кнопку главной для действия. Возвращает result и other — чью кнопку взяли
func rebind(action: StringName, event: InputEvent) -> Dictionary:
	var code := code_of(event)
	var device := device_of(code)
	if _is_reserved(code):
		return _answer(Result.RESERVED)
	if not _fits(action, code):
		return _answer(Result.MENU_KEY)
	var own: Array = _codes[device][action]
	var result := Result.SET
	var other := &"" if code in own else _owner_of(code, device)
	if other:
		var theirs: Array = _codes[device][other]
		if theirs[0] != code:
			theirs.erase(code)
			result = Result.TOOK_SPARE
		elif not own.is_empty():
			if not is_hidden(other) and not _fits(other, own[0]):
				return _answer(Result.NO_SWAP, other)
			theirs[0] = own[0]
			result = Result.SWAPPED
		elif theirs.size() > 1:
			theirs.remove_at(0)
			result = Result.TOOK_SPARE
		else:
			return _answer(Result.RESERVED if is_hidden(other) else Result.NO_SWAP, other)
	if code in own:
		own.erase(code)
		own.push_front(code)
	elif own.is_empty():
		own.append(code)
	else:
		own[0] = code
	_apply()
	return _answer(Result.SET if is_hidden(other) else result, other)


func reset() -> void:
	_codes = _defaults.duplicate(true)
	_apply()


func load_from(config: ConfigFile) -> void:
	_codes = _defaults.duplicate(true)
	for device in DEVICE_KEYS:
		for action in ACTIONS:
			var stored: Variant = config.get_value(SECTION, _config_key(action, device), false)
			if stored is PackedStringArray:
				_codes[device][action] = Array(stored)
		# Испорченный файл не должен оставить игрока без прыжка или паузы
		if not _is_valid(device):
			_codes[device] = _defaults[device].duplicate(true)
	_apply()


## В файл идут только отличия от стандартных
func save_to(config: ConfigFile) -> void:
	for device in DEVICE_KEYS:
		for action in ACTIONS:
			var key := _config_key(action, device)
			if not is_default(action, device):
				config.set_value(SECTION, key, PackedStringArray(_codes[device][action]))
			elif config.has_section_key(SECTION, key):
				config.erase_section_key(SECTION, key)


## Пустая строка — такое событие кнопкой не считается (стик, колесо мыши)
static func code_of(event: InputEvent) -> String:
	if event is InputEventKey:
		var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
		return "key:%d" % key if key else ""
	if event is InputEventMouseButton:
		var wheel: bool = event.button_index >= MOUSE_BUTTON_WHEEL_UP and event.button_index <= MOUSE_BUTTON_WHEEL_RIGHT
		return "" if wheel else "mouse:%d" % event.button_index
	if event is InputEventJoypadButton:
		return "joy:%d" % event.button_index
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		return "axis:%d" % event.axis
	return ""


static func device_of(code: String) -> Device:
	return Device.GAMEPAD if code.begins_with("joy:") or code.begins_with("axis:") else Device.KEYBOARD


func _answer(result: Result, other: StringName = &"") -> Dictionary:
	return {"result": result, "other": other}


func _config_key(action: StringName, device: Device) -> String:
	return "%s_%s" % [action, DEVICE_KEYS[device]]


func _owner_of(code: String, device: Device) -> StringName:
	for action in ACTIONS:
		if code in _codes[device][action]:
			return action
	return &""


func _is_reserved(code: String) -> bool:
	if code == "joy:%d" % JOY_BUTTON_GUIDE:
		return true
	if code.begins_with("key:"):
		var key := int(code.get_slice(":", 1))
		if key in RESERVED_KEYS or (key >= KEY_F1 and key <= KEY_F35):
			return true
	return _is_used_by(DEBUG_ACTIONS, code)


func _fits(action: StringName, code: String) -> bool:
	if code in PAUSE_ONLY:
		return action == &"pause"
	if action not in MENU_ACTIONS:
		return true
	if code == LEFT_CLICK or _is_used_by(MENU_STEPS, code):
		return false
	return action != &"pause" or not _is_used_by([&"ui_accept"], code)


func _is_used_by(actions: Array[StringName], code: String) -> bool:
	return actions.any(func(action: StringName) -> bool:
		return InputMap.action_get_events(action).any(
			func(event: InputEvent) -> bool: return code_of(event) == code
		)
	)


func _is_valid(device: Device) -> bool:
	var seen: Array[String] = []
	for action in ACTIONS:
		var codes: Array = _codes[device][action]
		if codes.is_empty() and not _defaults[device][action].is_empty():
			return false
		for code: String in codes:
			if code in seen or not _event_of(code) or device_of(code) != device:
				return false
			if code not in _defaults[device][action] and not is_hidden(action) and (
				_is_reserved(code) or not _fits(action, code)
			):
				return false
			seen.append(code)
	return true


func _apply() -> void:
	for action in ACTIONS:
		InputMap.action_erase_events(action)
		for device in DEVICE_KEYS:
			for event in get_events(action, device):
				InputMap.action_add_event(action, event)
		for event: InputEvent in _sticks[action]:
			InputMap.action_add_event(action, event)
	changed.emit()


func _event_of(code: String) -> InputEvent:
	var number := int(code.get_slice(":", 1))
	var event: InputEvent
	match code.get_slice(":", 0):
		"key":
			event = InputEventKey.new()
			event.physical_keycode = number
		"mouse":
			event = InputEventMouseButton.new()
			event.button_index = number
		"joy":
			event = InputEventJoypadButton.new()
			event.button_index = number
		"axis":
			event = InputEventJoypadMotion.new()
			event.axis = number
			event.axis_value = 1.0
		_:
			return null
	event.device = -1 # Любая клавиатура и любой геймпад
	return event
