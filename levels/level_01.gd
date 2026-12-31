extends Node3D

const ECHO_CROWD := preload("res://levels/components/Echo/echo_crowd.gd")

@export_group("Setup")
@export var player_scene: PackedScene 
@export var auto_spawn_player: bool = true

@export_group("References")
@export var player_start: Marker3D 
@export var phantom_camera: PhantomCamera3D 
@export var hud: PlayerHUD 

# Теперь тип TutorialManager должен быть виден (если файл сохранен)
@export var tutorial_manager: TutorialManager 

@export var teaches_punch := false ## Здесь Вабита ещё только научит Тико бить
@export var wake_up: WakeUpCutscene ## Ролик в начале игры, необязательно

var _spawned_at_autosave := false

func _ready() -> void:
	_register_level()
	if not teaches_punch:
		PlayerData.set_ability_unlocked(&"punch", true)
	# ... (Код поиска камеры, как был раньше) ...
	var main_cam = get_viewport().get_camera_3d()
	if not main_cam:
		main_cam = find_child("Camera3D", true, false)
		if main_cam:
			main_cam.current = true
			main_cam.add_to_group("main_camera")

	# 1. Спавн игрока
	var current_player = get_tree().get_first_node_in_group("player")
	if not current_player and auto_spawn_player and player_scene:
		current_player = _spawn_player()
	
	# Ждем кадр для инициализации
	await get_tree().process_frame
	
	# 2. Настройка зависимостей
	if current_player:
		_setup_camera(current_player)
		_setup_hud(current_player)
		
		if wake_up and wake_up.should_play():
			SceneManager.prewarm_direct_start()
			await wake_up.play(current_player, hud, phantom_camera.get_node("CameraInput"))
		
		# 3. ЗАПУСК ТУТОРИАЛА
		# Проверяем, что все компоненты на месте
		if tutorial_manager and hud and hud.tutorial_overlay:
			tutorial_manager.setup(current_player, hud.tutorial_overlay)
		else:
			print("Warning: Tutorial system missing components.")
			if not tutorial_manager: print("- TutorialManager node not assigned in Level Inspector")
			if not hud: print("- HUD not assigned")
			elif not hud.tutorial_overlay: print("- TutorialOverlay not found in HUD scene")
	await get_tree().process_frame # Ждем кадр для надежности
	
	if current_player:
		_setup_camera(current_player)
		_setup_hud(current_player)
		if _spawned_at_autosave:
			_look_along(current_player)
	
	ECHO_CROWD.populate(self)
	
	# ЗАПУСКАЕМ МУЗЫКУ УРОВНЯ
	MusicBrain.play_level_music()
	SceneManager.prewarm_direct_start()
	
func _register_level() -> void:
	PlayerData.current_level_path = scene_file_path
	PlayerData.sublevel_path = ""
	PlayerData.count_level(self)


func _spawn_player() -> CharacterBody3D:
	var new_player = player_scene.instantiate()
	add_child(new_player)
	new_player.global_transform = resolve_player_spawn_transform()
	new_player.last_safe_global_position = new_player.global_position # Иначе падение вернёт в начало координат
	return new_player


func resolve_player_spawn_transform() -> Transform3D:
	# Вернулись из подуровня: встать у входа в него
	for door: Node in get_tree().get_nodes_in_group("sublevel_doors"):
		if is_ancestor_of(door) and door.sublevel == PlayerData.left_sublevel:
			PlayerData.left_sublevel = ""
			return door.get_spawn_transform()
	var checkpoint_id := PlayerData.active_checkpoint_id
	if (
		not checkpoint_id.is_empty()
		and PlayerData.current_level_path == scene_file_path
	):
		for node: Node in get_tree().get_nodes_in_group("memory_nodes"):
			if (
				is_ancestor_of(node)
				and node.has_method("get_spawn_transform")
				and String(node.get("checkpoint_id")) == checkpoint_id
			):
				_spawned_at_autosave = node is AutosaveZone
				return node.call("get_spawn_transform")
	if player_start:
		return player_start.global_transform
	return global_transform


func _setup_camera(player_node: CharacterBody3D) -> void:
	if not phantom_camera: return
	var target_node = player_node.get_node_or_null("CameraTarget")
	if not target_node: target_node = player_node
	phantom_camera.follow_target = target_node
	phantom_camera.look_at_target = null 
	if phantom_camera.has_method("snap_to_target"):
		phantom_camera.snap_to_target()

# Камера смотрит туда же, куда герой: по +Z зоны сохранения, вперёд по уровню
func _look_along(player_node: Node3D) -> void:
	if not phantom_camera: return
	var camera_rotation: Vector3 = phantom_camera.get_third_person_rotation()
	camera_rotation.y = player_node.global_rotation.y + PI
	phantom_camera.set_third_person_rotation(camera_rotation)

func _setup_hud(player_node: CharacterBody3D) -> void:
	if hud:
		hud.setup_player(player_node)
