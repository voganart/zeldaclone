extends Node

# Пути к сценам
const MAIN_MENU_PATH = "res://ui/menus/main_menu.tscn"
const LOADING_SCREEN_PATH = "res://ui/menus/loading_screen.tscn"
const GAME_OVER_PATH = "res://ui/menus/game_over.tscn"
const LEVEL_1_PATH = "res://levels/Level_01.tscn"
const INTERACTION_HINT_SCENE = preload("res://ui/3d_prompts/InteractionHint3D.tscn")

var _target_scene_path: String = ""
var last_played_level: String = "" 
var _loading: bool = false
var transition_layer: CanvasLayer
var color_rect: ColorRect

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS 
	
	transition_layer = CanvasLayer.new()
	transition_layer.layer = 100
	add_child(transition_layer)
	
	color_rect = ColorRect.new()
	color_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	color_rect.color = Color(0, 0, 0, 0)
	color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	transition_layer.add_child(color_rect)

# ... (Остальные функции смены сцен оставляем без изменений) ...

func is_transitioning() -> bool:
	return _loading or color_rect.color.a > 0.0

func is_screen_black() -> bool:
	return color_rect.color.a >= 1.0

func change_scene_simple(scene_path: String):
	await _fade_in()
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path)
	_fade_out()

func change_scene_with_loading(scene_path: String):
	last_played_level = scene_path
	PlayerData.begin_level_visit(scene_path)
	await _fade_in()
	_target_scene_path = scene_path
	get_tree().change_scene_to_file(LOADING_SCREEN_PATH)
	get_tree().paused = false
	await get_tree().process_frame
	ResourceLoader.load_threaded_request(_target_scene_path)
	_loading = true
	_fade_out()


func continue_or_start_game() -> void:
	if (
		SaveManager.has_save()
		and not PlayerData.current_level_path.is_empty()
	):
		change_scene_with_loading(PlayerData.current_level_path)
		return
	SaveManager.start_new_game()
	change_scene_with_loading(LEVEL_1_PATH)

func start_new_game() -> void:
	SaveManager.start_new_game()
	change_scene_with_loading(LEVEL_1_PATH)

func _process(_delta):
	if not _loading: return
	
	var status = ResourceLoader.load_threaded_get_status(_target_scene_path)
	
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_loading = false
		var new_scene_resource = ResourceLoader.load_threaded_get(_target_scene_path)
		
		color_rect.color.a = 1.0 
		
		get_tree().change_scene_to_packed(new_scene_resource)
		get_tree().paused = false
		
		await get_tree().process_frame
		await InputHelper.prewarm_icons()
		await _prewarm_interaction_hint()
		await VfxPool.prewarm_all_effects()
		await get_tree().create_timer(0.8).timeout 
		
		_fade_out()
		
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		printerr("SceneManager: Ошибка загрузки сцены ", _target_scene_path)
		_loading = false

## Уровень запущен напрямую из редактора, без экрана загрузки: греем эффекты под чёрным экраном,
## иначе первый слэм или удар подвисает на компиляции шейдеров.
func prewarm_direct_start() -> void:
	if color_rect.color.a > 0.0 or _target_scene_path == get_tree().current_scene.scene_file_path:
		return
	color_rect.color.a = 1.0
	await VfxPool.prewarm_all_effects()
	_fade_out()

func _prewarm_interaction_hint() -> void:
	var target_scene = get_tree().current_scene
	if not is_instance_valid(target_scene):
		return

	var hint = INTERACTION_HINT_SCENE.instantiate()
	target_scene.add_child(hint)

	var camera = get_viewport().get_camera_3d()
	if camera:
		hint.global_position = camera.global_position - camera.global_transform.basis.z * 3.0

	await hint.prewarm("jump", tr("tutorial_jump_prompt"))
	hint.queue_free()
	await get_tree().process_frame

func _fade_in():
	var tween = create_tween()
	tween.tween_property(color_rect, "color:a", 1.0, 0.5)
	await tween.finished

func _fade_out():
	var tween = create_tween()
	tween.tween_property(color_rect, "color:a", 0.0, 0.5)
	await tween.finished

# --- НОВЫЕ МЕТОДЫ ДЛЯ ГЕЙМПЛЕЯ ---

## Просто затемнить экран (для респавна)
func fade_screen_to_black(duration: float = 0.5):
	var tween = create_tween()
	tween.tween_property(color_rect, "color:a", 1.0, duration)
	await tween.finished

## Убрать затемнение
func fade_screen_from_black(duration: float = 0.5):
	var tween = create_tween()
	tween.tween_property(color_rect, "color:a", 0.0, duration)
	await tween.finished

# ---------------------------------

func reload_current_scene():
	await _fade_in()
	get_tree().reload_current_scene()
	get_tree().paused = false
	_fade_out()

func restart_last_level():
	var restart_path := PlayerData.current_level_path
	if restart_path.is_empty():
		restart_path = last_played_level
	if restart_path.is_empty():
		restart_path = LEVEL_1_PATH
	change_scene_with_loading(restart_path)
		
func open_main_menu():
	change_scene_simple(MAIN_MENU_PATH)
	
func open_game_over():
	change_scene_simple(GAME_OVER_PATH)
