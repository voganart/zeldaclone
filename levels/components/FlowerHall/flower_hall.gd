extends Node3D

## Зал Цветка: вход, заросший корнями, ролик, бой, три крана и выход с уровня после победы.
## Колючки на входе рассыпаются в пыль, когда пройдена арена снаружи, и вырастают снова на время боя.

const MET := &"level_02_flower_met" ## Ролик уже видели: после гибели бой начинается сразу
const BEATEN := &"level_02_flower"
const ROOT_MODEL := preload("res://assets/models/characters/flower_boss/FlowerRoot.glb")
const CRUMBLE := preload("res://levels/components/FlowerHall/crumble.gdshader")
const SND_CRUMBLE: AudioStream = preload("res://assets/audio/sfx/water/stone_crumble.wav")
const ARCH_HALF := 7.04 ## Арка входа, размеры как в tools/gen_flower_hall.gd
const ARCH_SPRING := 5.06
const ARCH_RISE := 3.6
const ROOT_TALL := 1.95 # Рост корня в файле
const DOOR_ROWS: Array[Array] = [[9, 1.06, 0.0], [8, 0.92, -0.45], [9, 0.62, 0.45]] ## Сколько, доля высоты арки, сдвиг вглубь
const DOOR_HANGING := 7 ## Свисают с арки и закрывают верх между верхушками
const GROW_TIME := 0.8
const CRUMBLE_TIME := 1.7

@export var arena: Node3D ## BattleArena снаружи: её волны открывают вход. Пусто — вход открыт сразу
@export var exit_gate: Node3D ## Скрыт до победы
@export var level_done: StringName ## Уровень уже пройден — выход открыт и без боя
@export var plants: Node3D ## Трава острова: внутри зала её убираем
@export var clear_radius := 15.7

var _fighting := false
var _door_tween: Tween
var _door_closed := false
var _door_paint: ShaderMaterial
var _door_roots: Array[Node3D] = []
var _door_sizes: Array[Vector3] = []

@onready var _boss: Node3D = $FlowerBoss
@onready var _valves: Array[Node] = $Valves.get_children()
@onready var _film: Node3D = $FlowerFilm
@onready var _door: Node3D = $Door
@onready var _door_shape: CollisionShape3D = $Door/Body/Shape
@onready var _dust: Node3D = $DoorDust
@onready var _rain: GPUParticles3D = $Rain
@onready var _petals: GPUParticles3D = $Petals


func _ready() -> void:
	_build_door()
	_clear_plants()
	_rain.emitting = false
	_petals.emitting = false
	$Entrance.body_entered.connect(_on_entered)
	_boss.phase_changed.connect(_on_phase_changed)
	_boss.died.connect(_on_boss_died)
	_boss.defeated.connect(_on_boss_defeated)
	GameEvents.player_died.connect(_stop)
	for valve in _valves:
		valve.opened.connect(_on_valve_opened.bind(valve))
		valve.dried.connect(_count_valves)
	var beaten := _is_done(BEATEN)
	if beaten:
		_boss.set_calm()
	_show_exit(beaten or _is_done(level_done))
	var is_open: bool = beaten or not arena or arena.is_cleared or _is_done(arena.persistent_id)
	_set_door(not is_open, true)
	if arena:
		arena.cleared.connect(_on_arena_cleared)


func _is_done(id: StringName) -> bool:
	return not id.is_empty() and PlayerData.is_persistent_id_complete(PlayerData.visit_id(id))


func _show_exit(on: bool) -> void:
	if exit_gate:
		exit_gate.visible = on
		exit_gate.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _on_entered(body: Node3D) -> void:
	var player := body as Player
	if not player or _fighting or _boss.is_dead() or _boss.fighting:
		return
	_fighting = true
	_set_door(true)
	if not _is_done(MET):
		SaveManager.complete_persistent_id(PlayerData.visit_id(MET))
		await _film.wake_up(player, get_tree().current_scene, _boss)
		if not is_inside_tree():
			return
	_boss.start_fight()


func _on_phase_changed(phase: int) -> void:
	if phase == 3:
		for valve in _valves:
			valve.guard(_boss.tuning.guard_count, _boss.look)


func _on_valve_opened(valve: Node3D) -> void:
	valve.pour(_boss.tuning.water_time)
	_count_valves()


func _count_valves() -> void:
	var count := 0
	for valve in _valves:
		count += int(valve.is_open)
	_boss.set_open_valves(count, _valves.size())


func _on_boss_died() -> void:
	for valve in _valves:
		if valve.is_open:
			valve.pour_forever()
	_rain.emitting = true
	SaveManager.complete_persistent_id(PlayerData.visit_id(BEATEN))
	get_tree().create_timer(2.4).timeout.connect(_show_petals)
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if player:
		await _film.bloom(player, get_tree().current_scene, _boss)
	if is_inside_tree():
		_boss.finish()


# Напился: вода больше не закрывает лицо, летят лепестки
func _show_petals() -> void:
	_petals.emitting = true
	_rain.emitting = false
	for valve in _valves:
		valve.close()


func _on_boss_defeated() -> void:
	_fighting = false
	_rain.emitting = false
	_petals.emitting = false
	for valve in _valves:
		valve.close()
	_set_door(false)
	_show_exit(true)
	GameEvents.save_feedback_requested.emit(&"save_autosaved")


func _stop() -> void:
	for valve in _valves:
		valve.close()


# ----------------------------------------------------------------------------
# Вход и трава
# ----------------------------------------------------------------------------
# Кусты разного роста заполняют всю арку: у краёв ниже, посередине до самого верха
func _build_door() -> void:
	_door_paint = ShaderMaterial.new()
	_door_paint.shader = CRUMBLE
	_door_paint.set_shader_parameter(&"albedo_texture", _boss.look.get_paint().get_shader_parameter(&"albedo_texture"))
	_door_paint.set_shader_parameter(&"base_y", global_position.y)
	_door_paint.set_shader_parameter(&"height", ARCH_SPRING + ARCH_RISE)
	var random := RandomNumberGenerator.new()
	random.seed = 3
	for row: Array in DOOR_ROWS:
		var count: int = row[0]
		for i in count:
			var x := (ARCH_HALF - 0.5) * (2.0 * (i + 0.5) / count - 1.0)
			var tall := ARCH_SPRING + ARCH_RISE * sqrt(maxf(1.0 - pow(x / ARCH_HALF, 2.0), 0.0))
			var root := _add_door_root(random)
			root.position = Vector3(x, 0.0, row[2] + random.randf_range(-0.2, 0.2))
			root.rotation = Vector3(0.0, random.randf() * TAU, 0.0)
			root.scale = Vector3.ONE * tall * row[1] * random.randf_range(0.95, 1.0) / ROOT_TALL
			_door_sizes.append(root.scale)
	for i in DOOR_HANGING:
		var turn := PI * (0.12 + 0.76 * i / (DOOR_HANGING - 1.0))
		var root := _add_door_root(random)
		root.position = Vector3(cos(turn) * ARCH_HALF, ARCH_SPRING + sin(turn) * (ARCH_RISE + 0.25), -0.1)
		root.basis = Basis(Vector3.BACK, turn + PI * 0.5) * Basis(Vector3.UP, random.randf() * TAU)
		root.scale = Vector3.ONE * random.randf_range(1.5, 1.8)
		_door_sizes.append(root.scale)


func _add_door_root(random: RandomNumberGenerator) -> Node3D:
	var root := ROOT_MODEL.instantiate() as Node3D
	_door.add_child(root)
	for skeleton in root.find_children("*", "Skeleton3D", true, false):
		skeleton.add_to_group(&"cut_view")
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.name == &"Body":
			for surface in mesh.mesh.get_surface_count():
				mesh.set_surface_override_material(surface, _door_paint)
		else:
			mesh.visible = false # Белая обводка — для врагов, а это преграда
	(root.get_node("AnimationPlayer") as AnimationPlayer).play("idle", -1, random.randf_range(0.5, 0.8))
	_door_roots.append(root)
	return root


func _set_door(closed: bool, at_once := false) -> void:
	_door_shape.set_deferred("disabled", not closed)
	var was_closed := _door_closed
	_door_closed = closed
	if _door_tween:
		_door_tween.kill()
	if at_once:
		_door.visible = closed
		return
	if closed:
		_grow_door()
	elif was_closed:
		_crumble_door()


# Вырастают из земли один за другим
func _grow_door() -> void:
	_door_paint.set_shader_parameter(&"amount", 0.0)
	_door.visible = true
	_door_tween = create_tween().set_parallel()
	for i in _door_roots.size():
		_door_roots[i].scale = _door_sizes[i] * 0.02
		_door_tween.tween_property(_door_roots[i], "scale", _door_sizes[i], GROW_TIME).set_delay(0.03 * (i % 7)) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	GameEvents.camera_shake_requested.emit(0.25, GROW_TIME)


# Осыпаются сверху вниз, облако пыли идёт следом
func _crumble_door() -> void:
	_dust.position.y = ARCH_SPRING + ARCH_RISE - 0.8
	for flow: GPUParticles3D in _dust.get_children():
		flow.explosiveness = 0.0
		flow.restart()
	AudioManager.play_sfx_3d(SND_CRUMBLE, _door.global_position + Vector3.UP * 3.0, true, 2.0)
	_door_tween = create_tween().set_parallel()
	_door_tween.tween_method(func(value: float) -> void: _door_paint.set_shader_parameter(&"amount", value), 0.0, 1.0, CRUMBLE_TIME)
	_door_tween.tween_property(_dust, "position:y", 0.6, CRUMBLE_TIME)
	_door_tween.chain().tween_callback(_door.hide)
	GameEvents.camera_shake_requested.emit(0.15, CRUMBLE_TIME)


# Волны снаружи пройдены: камера показывает, что вход свободен
func _on_arena_cleared() -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if player and player.health_component.current_health > 0.0 and _door_closed:
		await _film.open_door(player, get_tree().current_scene, _door.global_position, _set_door.bind(false))
	if is_inside_tree() and _door_closed and not _fighting:
		_set_door(false) # Ролик пропустили раньше, чем колючки осыпались


func _clear_plants() -> void:
	if not plants:
		return
	for grass: MultiMeshInstance3D in plants.find_children("*", "MultiMeshInstance3D", true, false):
		var mesh := grass.multimesh
		for i in mesh.instance_count:
			var place := mesh.get_instance_transform(i)
			var offset := to_local(grass.to_global(place.origin))
			if Vector2(offset.x, offset.z).length() < clear_radius:
				mesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), place.origin + Vector3.DOWN * 5.0))
