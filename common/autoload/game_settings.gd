extends Node

## Настройки игрока: громкость, чувствительность камеры, язык, привязки кнопок.
## Лежат в user://settings.cfg рядом с графическим пресетом.

const LANGUAGES: Array[String] = ["ru", "en"]
const SECTION_AUDIO := "audio"
const SECTION_CONTROLS := "controls"
const SECTION_GENERAL := "general"
const ControlsBindings := preload("res://ui/menus/controls_bindings.gd")
const BUSES: Dictionary[String, String] = {
	"master": "Master",
	"music": "Music",
	"sfx": "SFX",
}

var settings_path: String = GraphicsManager.SETTINGS_PATH

## Множитель к чувствительности, заданной в сцене уровня
var look_sensitivity: float = 1.0

## С геймпада камера сама заходит за спину
var auto_camera: bool = true

## Как быстро она это делает: 0 — еле-еле, 1 — почти сразу
var camera_return: float = 0.6

## Кнопка бега: false — бежит, пока держат, true — подержал чуть-чуть, и бежит сам
var run_toggle: bool = false

## Сложность. false — обычная, true — спокойная: враги слабее, реже и не толпой
var calm: bool = false

const CALM_HEALTH := 0.5
const CALM_PAUSE := 2.0

var bindings := ControlsBindings.new()

var _volumes: Dictionary[String, float] = {"master": 1.0, "music": 1.0, "sfx": 1.0}
# Громкость шин из default_bus_layout: 100% в настройках означает именно её
var _base_volumes_db: Dictionary[String, float] = {}


func _ready() -> void:
	for key in BUSES:
		_base_volumes_db[key] = AudioServer.get_bus_volume_db(
			AudioServer.get_bus_index(BUSES[key])
		)
	bindings.capture_defaults()
	bindings.changed.connect(InputHelper.refresh_icons)
	load_settings()


func is_calm() -> bool:
	return calm


## Множитель здоровья врагов
func enemy_health_factor() -> float:
	return CALM_HEALTH if calm else 1.0


## Множитель пауз между атаками врагов
func enemy_pause_factor() -> float:
	return CALM_PAUSE if calm else 1.0


func get_volume(key: String) -> float:
	return _volumes[key]


func set_volume(key: String, value: float) -> void:
	_volumes[key] = clampf(value, 0.0, 1.0)
	var bus := AudioServer.get_bus_index(BUSES[key])
	AudioServer.set_bus_mute(bus, _volumes[key] <= 0.0)
	if _volumes[key] > 0.0:
		AudioServer.set_bus_volume_db(
			bus, _base_volumes_db[key] + linear_to_db(_volumes[key])
		)


func get_language() -> String:
	var language := TranslationServer.get_locale().left(2)
	return language if language in LANGUAGES else "en"


func set_language(language: String) -> void:
	if language in LANGUAGES:
		TranslationServer.set_locale(language)


func load_settings() -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	for key in BUSES:
		set_volume(key, float(config.get_value(SECTION_AUDIO, key, 1.0)))
	look_sensitivity = clampf(
		float(config.get_value(SECTION_CONTROLS, "look_sensitivity", 1.0)), 0.2, 3.0
	)
	auto_camera = bool(config.get_value(SECTION_CONTROLS, "auto_camera", true))
	camera_return = clampf(float(config.get_value(SECTION_CONTROLS, "camera_return", 0.6)), 0.0, 1.0)
	run_toggle = bool(config.get_value(SECTION_CONTROLS, "run_toggle", false))
	calm = bool(config.get_value(SECTION_GENERAL, "calm", false))
	bindings.load_from(config)
	# Пока игрок не выбрал язык сам, остаётся язык системы
	set_language(String(config.get_value(SECTION_GENERAL, "language", "")))


func save_settings() -> void:
	var config := ConfigFile.new()
	# Сначала загрузка, чтобы не затереть графический пресет
	config.load(settings_path)
	for key in BUSES:
		config.set_value(SECTION_AUDIO, key, _volumes[key])
	config.set_value(SECTION_CONTROLS, "look_sensitivity", look_sensitivity)
	config.set_value(SECTION_CONTROLS, "auto_camera", auto_camera)
	config.set_value(SECTION_CONTROLS, "camera_return", camera_return)
	config.set_value(SECTION_CONTROLS, "run_toggle", run_toggle)
	bindings.save_to(config)
	config.set_value(SECTION_GENERAL, "language", get_language())
	config.set_value(SECTION_GENERAL, "calm", calm)
	config.save(settings_path)
