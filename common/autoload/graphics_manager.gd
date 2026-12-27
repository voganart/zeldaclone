extends Node

signal quality_changed(settings: Dictionary)

enum Quality { MINIMAL, LOW, MEDIUM, HIGH, ULTRA }

var current_quality: Quality = Quality.HIGH
var settings_path: String = SETTINGS_PATH

# Имя группы для объектов, которые должны исчезать
const GROUP_DETAIL_OBJECTS = "level_detail_objects"

const SETTINGS_PATH = "user://settings.cfg"
const SETTINGS_SECTION = "graphics"
const SETTINGS_KEY = "preset"

const FoliageLod = preload("res://common/utils/foliage_lod.gd")
const FallingLeaves = preload("res://vfx/falling_leaves/falling_leaves.gd")

var _foliage_lod: Node
var _project_max_fps := Engine.max_fps
var _level_ambient := {} # Рассеянный свет уровня до правки пресетом

# Без SDFGI небо заливает тени синим: вместо него ровный рассеянный свет, похожий на отскок от камня и травы
const FLAT_AMBIENT_COLOR := Color(0.62, 0.74, 0.86)
const FLAT_AMBIENT_ENERGY := 0.42

var presets = {
	# Для слабых компьютеров и телефонов: только солнце, ближние тени и уменьшенная картинка
	Quality.MINIMAL: {
		"scale_3d": 0.7,
		"msaa": Viewport.MSAA_DISABLED,
		"fxaa": true,
		"vsync": DisplayServer.VSYNC_ENABLED,
		"max_fps": 60,
		
		"shadow_size": 1024,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"shadow_16_bits": true,
		"pos_shadow_size": 0,
		
		"sun_shadow_mode": DirectionalLight3D.SHADOW_ORTHOGONAL,
		"sun_max_dist": 32.0,
		"sun_blend_splits": false,
		
		"ssao": false, "ssil": false, "sdfgi": false, "ssr": false, "glow": false, "volumetric_fog": false,
		"gi_half_res": true, "fog_volume_size": 64, "cloud_steps": 12,
		
		"lod_threshold": 4.0,
		"grass_distance": 32.0, "grass_level": 6.0,
		"vis_range": 160.0, "vis_margin": 30.0,
		"leaf_lod_dists": [10.0, 22.0] as Array[float], "falling_leaf_dist": 0.0,
		
		"ai_anim_lod_dists_sq": [5.0*5.0, 10.0*10.0, 15.0*15.0] as Array[float],
		"ai_anim_lod_skips": [2, 4, 10] as Array[int],
		"ai_phys_lod_dist_sq": 15.0 * 15.0,
		"ai_phys_lod_skip": 25,
	},
	Quality.LOW: {
		# --- ОБЩИЕ ---
		"scale_3d": 0.85,
		"msaa": Viewport.MSAA_DISABLED,
		"fxaa": true,
		"vsync": DisplayServer.VSYNC_DISABLED,
		
		# --- ТЕНИ ---
		"shadow_size": 2048,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"shadow_16_bits": true,
		"pos_shadow_size": 2048,
		
		# --- НАСТРОЙКИ СОЛНЦА (DirectionalLight3D) ---
		# 2 сплита сохраняют читаемые ближние тени при ограниченной дальности
		"sun_shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"sun_max_dist": 100.0,
		"sun_blend_splits": false,
		
		# --- ЭФФЕКТЫ ---
		# Туман, свечение и отскок света есть везде: без них уровень меняет цвет, а стоят они мало
		"ssao": true, "ssil": false, "sdfgi": true, "ssr": false, "glow": true, "volumetric_fog": true,
		"gi_half_res": true, "fog_volume_size": 64, "cloud_steps": 24,
		
		# --- LOD ---
		"lod_threshold": 2.0,
		"grass_distance": 65.0, "grass_level": 10.0,
		"vis_range": 300.0, "vis_margin": 50.0,
		"leaf_lod_dists": [18.0, 38.0] as Array[float], "falling_leaf_dist": 18.0,
		
		# --- AI LOD ---
		"ai_anim_lod_dists_sq": [5.0*5.0, 10.0*10.0, 15.0*15.0] as Array[float],
		"ai_anim_lod_skips": [2, 4, 10] as Array[int],
		"ai_phys_lod_dist_sq": 15.0 * 15.0,
		"ai_phys_lod_skip": 25,
	},
	Quality.MEDIUM: {
		# --- ОБЩИЕ ---
		"scale_3d": 1.0,
		"msaa": Viewport.MSAA_2X,
		"fxaa": true,
		"vsync": DisplayServer.VSYNC_DISABLED,
		
		# --- ТЕНИ ---
		"shadow_size": 4096,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"shadow_16_bits": true,
		"pos_shadow_size": 2048,
		
		# --- НАСТРОЙКИ СОЛНЦА ---
		# 2 сплита - золотая середина производительности
		"sun_shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"sun_max_dist": 110.0,
		"sun_blend_splits": false,
		
		# --- ЭФФЕКТЫ ---
		"ssao": true, "ssil": false, "sdfgi": true, "ssr": false, "glow": true, "volumetric_fog": true,
		"gi_half_res": true, "fog_volume_size": 64, "cloud_steps": 32,
		
		# --- LOD ---
		"lod_threshold": 1.0,
		"grass_distance": 90.0, "grass_level": 15.0,
		"vis_range": 300.0, "vis_margin": 50.0,
		"leaf_lod_dists": [25.0, 50.0] as Array[float], "falling_leaf_dist": 25.0,

		# --- AI LOD ---
		"ai_anim_lod_dists_sq": [7.0*7.0, 12.0*12.0, 18.0*18.0] as Array[float],
		"ai_anim_lod_skips": [2, 4, 8] as Array[int],
		"ai_phys_lod_dist_sq": 22.0 * 22.0,
		"ai_phys_lod_skip": 15,
	},
	Quality.HIGH: {
		# --- ОБЩИЕ ---
		"scale_3d": 1.0,
		"msaa": Viewport.MSAA_2X,
		"fxaa": true,
		"vsync": DisplayServer.VSYNC_DISABLED,
		
		# --- ТЕНИ ---
		"shadow_size": 4096,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"shadow_16_bits": true,
		"pos_shadow_size": 2048,
		
		# --- НАСТРОЙКИ СОЛНЦА ---
		# 4 сплита на 140 м: атлас 4096 даёт почти ту же плотность, что 8192 на 200 м
		"sun_shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
		"sun_max_dist": 140.0,
		"sun_blend_splits": true,
		
		# --- ЭФФЕКТЫ ---
		# SDFGI держит вид уровня; SSIL дублирует его отскок света, SSR почти не виден на матовых материалах
		"ssao": true, "ssil": false, "sdfgi": true, "ssr": false, "glow": true, "volumetric_fog": true,
		# GI в полном разрешении: половинное даёт пятна на листве, прозрачной через дизеринг
		"gi_half_res": false, "fog_volume_size": 128, "cloud_steps": 40,
		
		# --- LOD ---
		"lod_threshold": 1.0,
		"grass_distance": 120.0, "grass_level": 20.0,
		"vis_range": 300.0, "vis_margin": 50.0,
		"leaf_lod_dists": [35.0, 70.0] as Array[float], "falling_leaf_dist": 32.0,

		# --- AI LOD ---
		"ai_anim_lod_dists_sq": [8.0*8.0, 15.0*15.0, 20.0*20.0] as Array[float],
		"ai_anim_lod_skips": [2, 3, 6] as Array[int],
		"ai_phys_lod_dist_sq": 30.0 * 30.0,
		"ai_phys_lod_skip": 10,
	},
	# Без клавиши: F4 занята toggle_camera. Включается в настройках
	Quality.ULTRA: {
		# --- ОБЩИЕ ---
		"scale_3d": 1.0,
		"msaa": Viewport.MSAA_4X,
		"fxaa": true,
		"vsync": DisplayServer.VSYNC_DISABLED,
		
		# --- ТЕНИ (УЛУЧШЕННЫЕ) ---
		"shadow_size": 8192,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		"shadow_16_bits": true,
		"pos_shadow_size": 8192,
		
		# --- НАСТРОЙКИ СОЛНЦА ---
		# 4 сплита - максимальная четкость на всех дистанциях
		"sun_shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
		"sun_max_dist": 200.0,
		"sun_blend_splits": true,
		
		# --- ЭФФЕКТЫ ---
		"ssao": true, "ssil": true, "sdfgi": true, "ssr": true, "glow": true, "volumetric_fog": true,
		"gi_half_res": false, "fog_volume_size": 512, "cloud_steps": 64,
		
		# --- LOD ---
		"lod_threshold": 0.5,
		"grass_distance": 120.0, "grass_level": 20.0,
		"vis_range": 300.0, "vis_margin": 50.0,
		"leaf_lod_dists": [60.0, 110.0] as Array[float], "falling_leaf_dist": 35.0,

		# --- AI LOD ---
		"ai_anim_lod_dists_sq": [8.0*8.0, 15.0*15.0, 20.0*20.0] as Array[float],
		"ai_anim_lod_skips": [2, 3, 6] as Array[int],
		"ai_phys_lod_dist_sq": 30.0 * 30.0,
		"ai_phys_lod_skip": 10,
	}
}

func _ready() -> void:
	current_quality = _load_quality()
	_foliage_lod = FoliageLod.new()
	_foliage_lod.name = "FoliageLod"
	add_child(_foliage_lod)
	# world_env, солнце и деревья принадлежат сцене уровня, поэтому после её смены
	# пресет нужно применить заново
	get_tree().scene_changed.connect(_on_scene_changed)
	await get_tree().process_frame
	apply_preset(current_quality)

func _on_scene_changed() -> void:
	apply_preset(current_quality)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F1:
			select_preset(Quality.LOW)
			print("Graphics: LOW")
		elif event.keycode == KEY_F2:
			select_preset(Quality.MEDIUM)
			print("Graphics: MEDIUM")
		elif event.keycode == KEY_F3:
			select_preset(Quality.HIGH)
			print("Graphics: HIGH")

## Выбор игрока: применить и запомнить между запусками
func select_preset(quality: Quality) -> void:
	apply_preset(quality)
	var config = ConfigFile.new()
	# Сначала загрузка, чтобы не затереть чужие секции файла
	config.load(settings_path)
	config.set_value(SETTINGS_SECTION, SETTINGS_KEY, Quality.keys()[quality])
	config.save(settings_path)

func _load_quality() -> Quality:
	var config = ConfigFile.new()
	if config.load(settings_path) != OK:
		return Quality.HIGH
	var index = Quality.keys().find(config.get_value(SETTINGS_SECTION, SETTINGS_KEY, "HIGH"))
	return Quality.HIGH if index < 0 else index as Quality

func apply_preset(quality: Quality) -> void:
	current_quality = quality
	var p = presets[quality]
	DisplayServer.window_set_vsync_mode(p["vsync"])
	Engine.max_fps = p.get("max_fps", _project_max_fps)
	var viewport = get_viewport()
	
	# 1. Viewport
	viewport.scaling_3d_scale = p["scale_3d"]
	viewport.msaa_3d = p["msaa"]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p["fxaa"] else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.mesh_lod_threshold = p["lod_threshold"]
	
	# 2. RenderingServer (Тени)
	RenderingServer.directional_shadow_atlas_set_size(p["shadow_size"], p["shadow_16_bits"])
	RenderingServer.directional_soft_shadow_filter_set_quality(p["shadow_filter"])
	viewport.positional_shadow_atlas_size = p["pos_shadow_size"]
	RenderingServer.gi_set_use_half_resolution(p["gi_half_res"])
	# Перекрывает volumetric_fog/volume_size=512 из project.godot; глубина 64 - значение по умолчанию
	RenderingServer.environment_set_volumetric_fog_volume_size(p["fog_volume_size"], 64)
	
	# 3. Environment
	_apply_environment_settings(p)
	
	# 4. Настройка Солнца
	_apply_sun_settings(p)
	
	# 5. Обновление объектов
	_update_detail_objects(p)
	_foliage_lod.configure(p)
	
	# 6. Сигнал
	quality_changed.emit(p)

func _apply_environment_settings(p: Dictionary) -> void:
	var world_env = get_tree().get_first_node_in_group("world_env")
	if not world_env or not world_env.environment:
		return
		
	var env = world_env.environment
	env.ssao_enabled = p["ssao"]
	env.ssil_enabled = p["ssil"]
	env.sdfgi_enabled = p["sdfgi"]
	env.ssr_enabled = p["ssr"]
	env.glow_enabled = p["glow"]
	env.volumetric_fog_enabled = p["volumetric_fog"]
	
	if _level_ambient.get("env") != env:
		_level_ambient = {
			"env": env, "source": env.ambient_light_source,
			"color": env.ambient_light_color, "energy": env.ambient_light_energy,
		}
	var flat: bool = not p["sdfgi"]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if flat else _level_ambient["source"]
	env.ambient_light_color = FLAT_AMBIENT_COLOR if flat else _level_ambient["color"]
	env.ambient_light_energy = FLAT_AMBIENT_ENERGY if flat else _level_ambient["energy"]

func _apply_sun_settings(p: Dictionary) -> void:
	var directional_lights = get_viewport().find_children("*", "DirectionalLight3D", true, false)
	for light in directional_lights:
		light.directional_shadow_mode = p["sun_shadow_mode"]
		light.directional_shadow_max_distance = p["sun_max_dist"]
		light.directional_shadow_blend_splits = p["sun_blend_splits"]

func _update_detail_objects(p: Dictionary) -> void:
	var nodes = get_tree().get_nodes_in_group(GROUP_DETAIL_OBJECTS)
	for node in nodes:
		_apply_visibility_recursive(node, p)

func _apply_visibility_recursive(node: Node, p: Dictionary) -> void:
	if node is FallingLeaves:
		node.set_distance(p["falling_leaf_dist"])
	elif node is GeometryInstance3D:
		node.visibility_range_end = p["vis_range"]
		node.visibility_range_end_margin = p["vis_margin"]
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for child in node.get_children():
		_apply_visibility_recursive(child, p)
