extends Node3D

## Арена Титана: круг радиусом 17 м, начало координат — середина пола. Три бака с рычагами, пять островков, огненная стена на время боя.
## Начинается, когда герой вошёл в круг. Уже пройдена (persistent_id) — стоит остывшая статуя, finished приходит сразу.
## Пол свой: под ареной ничего не стелить, иначе во второй фазе не видно лавы.

signal finished ## Титан остыл, путь дальше открыт

const SHAPES := preload("res://entities/enemies/boss/titan/titan_shapes.gd")
const CRACKS := preload("res://entities/enemies/boss/titan/titan_cracks.gd")
const SPLASH := preload("res://assets/audio/sfx/water/splash_02.wav")
const RUMBLE := preload("res://assets/audio/sfx/water/stone_rattle.wav")
const RADIUS := 17.0
const ISLAND := 3.1
const ENTER := 14.5 ## Вошёл глубже — бой начался
const PAD := 1.2
const EDGE := 0.35 ## Стоит ступнёй на краю — ещё не в лаве
const LAVA_LOW := -0.35
const WALLS := 28
const HOT := Color("#ff7a22")
const COOL := Color("#4c4456")

@export var persistent_id: StringName ## Пусто — бой каждый раз заново
@export var sink_time := 3.5 ## Столько островок под лавой

var molten := false
var is_beaten := false

var _lava_paint := SHAPES.paint(COOL, true)
var _islands: Array[Node] = []
var _pads: Array[Node] = []
var _tanks: Array[Node] = []
var _down: Array[bool] = [false, false, false, false, false]
var _warm := 0.0 # Сколько ещё греется пол
var _clock := 0.0
var _inside_time := 0.0
var _flames: Array[MeshInstance3D] = []
var _cracks: Node3D

@onready var _titan: CharacterBody3D = $Titan
@onready var _floor: StaticBody3D = $Floor
@onready var _lava: MeshInstance3D = $Lava
@onready var _wall: StaticBody3D = $Wall


func _ready() -> void:
	_islands = $Islands.get_children()
	_pads = $Pads.get_children()
	_tanks = $Tanks.get_children()
	_titan.arena = self
	_lava.material_override = _lava_paint
	_lava.visible = false
	_build_wall()
	_set_wall(false)
	_titan.phase_changed.connect(_on_phase_changed)
	_titan.froze.connect(_cool)
	_cracks = CRACKS.new()
	add_child(_cracks)
	_cracks.burned.connect(_titan.burn_player)
	_titan.crust_broken.connect(_on_crust_broken)
	_titan.warming.connect(_on_warming)
	_titan.died.connect(_on_died)
	_titan.defeated.connect(_on_defeated)
	if not persistent_id.is_empty() and SaveManager.is_persistent_id_complete(PlayerData.visit_id(persistent_id)):
		is_beaten = true
		_titan.set_calm()
		finished.emit.call_deferred()
		return


# Считаем по месту, а не зоной: при загрузке уровня герой на миг появляется в начале координат
func _wait_for_player(delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	var spot := to_local(player.global_position) if player else Vector3.INF
	var inside := Vector2(spot.x, spot.z).length() < ENTER and absf(spot.y) < 4.0
	_inside_time = _inside_time + delta if inside else 0.0
	if _inside_time > 0.15 and player.health_component.current_health > 0.0:
		_set_wall(true)
		_titan.start_fight()


func _on_phase_changed(phase: int) -> void:
	GameEvents.save_feedback_requested.emit(StringName("titan_hint_%d" % phase))
	if phase == 2:
		_on_warming(_titan.ROAR_TIME)
	else:
		_cool()


# В третьей фазе вместе с коркой трескается пол
func _on_crust_broken() -> void:
	if _titan.phase == 3:
		_cracks.open(_titan.position, RADIUS)


func _on_warming(time: float) -> void:
	_cracks.warm(time)
	if _titan.phase == 2:
		_warm = time
		_lava.visible = true
		AudioManager.play_sfx_3d(RUMBLE, global_position, true, 2.0)


func _on_died() -> void:
	is_beaten = true
	_cool()
	_cracks.close()
	for tank in _tanks:
		tank.pour_out()
	if not persistent_id.is_empty() and SaveManager.complete_persistent_id(PlayerData.visit_id(persistent_id)):
		GameEvents.save_feedback_requested.emit(&"save_autosaved")


func _on_defeated() -> void:
	_set_wall(false)
	finished.emit()


# ----------------------------------------------------------------------------
# Лава и островки
# ----------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_clock += delta
	if not is_beaten and not _titan.fighting and not _titan.is_dead():
		_wait_for_player(delta)
	for i in _flames.size():
		_flames[i].scale.y = 1.0 + 0.35 * sin(_clock * 7.0 + i * 1.9)
	for tank in _tanks:
		if tank.is_pouring:
			_titan.soak(tank.global_position, tank.radius)
		tank.is_called = tank.is_full and _titan.is_under(tank.global_position, tank.radius)
	if _warm > 0.0: # Пол мигает всё ярче: пора на островок
		_warm -= delta
		var hot := 0.5 + 0.5 * sin(_clock * 12.0)
		_lava_paint.albedo_color = COOL.lerp(HOT, hot)
		if _warm <= 0.0:
			_melt()
	if molten:
		_lava_paint.albedo_color = HOT.lerp(Color("#ffb13a"), 0.25 + 0.25 * sin(_clock * 2.0))
		_burn_player()


func _melt() -> void:
	molten = true
	_floor.visible = false
	_floor.get_node("Shape").set_deferred(&"disabled", true)
	create_tween().tween_property(_lava, "position:y", LAVA_LOW, 0.3)


# Застыла: снова пол, и утонувшие островки всплыли
func _cool() -> void:
	_warm = 0.0
	if not molten:
		_lava.visible = _lava.visible and not _floor.visible
		return
	molten = false
	_floor.get_node("Shape").set_deferred(&"disabled", false)
	var tween := create_tween().set_parallel()
	tween.tween_property(_lava_paint, "albedo_color", COOL, 0.4)
	tween.tween_property(_lava, "position:y", 0.0, 0.2)
	for i in _islands.size():
		_raise(i)


func _burn_player() -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player or player.is_respawning or player.in_cutscene:
		return
	var spot := to_local(player.global_position)
	if spot.y > 0.0 or spot.y < -6.0 or Vector2(spot.x, spot.z).length() > RADIUS or _is_dry(spot):
		return
	AudioManager.play_sfx_3d(SPLASH, player.global_position, true, -2.0)
	VfxPool.spawn_effect(13, player.global_position)
	player.state_machine.change_state(GameConstants.STATE_AIR)
	player.last_safe_platform = null
	player.last_safe_global_position = nearest_island(player.global_position) + Vector3.UP * 0.2
	player._handle_fall_respawn(true)


func _is_dry(spot: Vector3) -> bool:
	for i in _islands.size():
		if not _down[i] and _gap(spot, _islands[i]) < ISLAND + EDGE:
			return true
	for pad in _pads:
		if _gap(spot, pad) < PAD + EDGE:
			return true
	return false


static func _gap(spot: Vector3, place: Node3D) -> float:
	return Vector2(spot.x - place.position.x, spot.z - place.position.z).length()


## Середина ближайшего островка, который не под лавой
func nearest_island(place: Vector3) -> Vector3:
	var spot := to_local(place)
	var best := -1
	for i in _islands.size():
		if not _down[i] and (best < 0 or _gap(spot, _islands[i]) < _gap(spot, _islands[best])):
			best = i
	return to_global(Vector3(_islands[best].position.x, 0.0, _islands[best].position.z))


## Кулак попал: островок дрожит, тонет и через sink_time всплывает
func sink_island(place: Vector3) -> void:
	var spot := to_local(place)
	for i in _islands.size():
		var island: Node3D = _islands[i]
		if _down[i] or _gap(spot, island) > 0.5:
			continue
		var top := island.position.y
		var tween := create_tween()
		for shake in 6:
			tween.tween_property(island, "position:y", top - (0.1 if shake % 2 == 0 else 0.0), 0.08)
		tween.tween_callback(func() -> void: _down[i] = molten)
		tween.tween_callback(func() -> void:
			if not molten:
				return
			get_tree().call_group(&"titan_embers", &"leave")
			var sink := create_tween()
			sink.tween_property(island, "position:y", -2.0, 0.5)
			sink.tween_interval(sink_time)
			sink.tween_callback(_raise.bind(i)))


func _raise(index: int) -> void:
	if not _down[index]:
		return
	var tween := create_tween()
	tween.tween_property(_islands[index], "position:y", 0.04, 0.4)
	tween.tween_callback(func() -> void: _down[index] = false)


# ----------------------------------------------------------------------------
# Стена огня
# ----------------------------------------------------------------------------
func _build_wall() -> void:
	var paint := SHAPES.paint(Color("#ff9a3a"), true)
	var side := 2.0 * (RADIUS + 0.4) * tan(PI / WALLS)
	for i in WALLS:
		var turn := Basis(Vector3.UP, TAU * i / WALLS)
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(side, 9.0, 0.4)
		shape.transform = Transform3D(turn, turn.z * (RADIUS + 0.4) + Vector3.UP * 4.5)
		_wall.add_child(shape)
		for step in 2:
			var angle := TAU * (i + step * 0.5) / WALLS
			_flames.append(SHAPES.tube(_wall, 0.42, 0.0, 1.5, paint, Vector3(sin(angle), 0.0, cos(angle)) * (RADIUS - 0.1) + Vector3.UP * 0.6, 6))


func _set_wall(on: bool) -> void:
	_wall.visible = on
	for child in _wall.get_children():
		if child is CollisionShape3D:
			child.set_deferred(&"disabled", not on)
