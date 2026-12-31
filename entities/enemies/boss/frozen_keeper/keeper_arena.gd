extends Node3D

## Вершина горы: круг радиусом 18 м, начало координат — середина пола. Вход с юга (+Z), врата с замком и костёр на севере.
## Здесь зубцы с сосульками, вьюга, ледяной след, стена на время боя и концовка: старик снимает замок и садится греться.
## Уже пройдена (persistent_id) — врата открыты, старик у огня.

signal solved

const SHAPES := preload("res://entities/enemies/boss/titan/titan_shapes.gd")
const LOOK := preload("res://entities/enemies/garden/garden_look.gd")
const TOOTH := preload("res://entities/enemies/boss/frozen_keeper/keeper_tooth.gd")
const IMP := preload("res://entities/enemies/boss/frozen_keeper/keeper_imp.gd")
const HOWL := preload("res://assets/audio/sfx/enemies/blower_blow.wav")
const CRACK := preload("res://assets/audio/sfx/glass/glass_break_01.wav")
const SMASH := preload("res://assets/audio/sfx/glass/glass_break_03.wav")
const LOCK_SOUND := preload("res://assets/audio/sfx/water/stone_rattle.wav")
const RADIUS := 18.0
const ENTER := 15.0 ## Герой внутри круга...
const WAKE := 12.0 ## ...и подошёл к старику
const TEETH := 10.0 ## Зубцы стоят на таком расстоянии от середины
const BODY := 0.85 ## Старик с шубой
const CATCH := 2.6 ## Сосулька чувствует удар посохом
const WALLS := 32
const FLAKES := 110
const SHELTER := 4.0 ## За зубцом тихо на столько метров
const TURN_EVERY := 6.5 ## Ветер меняет сторону
const WIND_WARN := 1.4
const FIRE := Vector3(5.2, 0, -20.6)
const GATE := -22.0

@export var persistent_id: StringName ## Пусто — бой каждый раз заново
@export var exit_path: NodePath ## Выход с уровня: работает только за открытыми вратами

var is_beaten := false
var wind := Vector3.ZERO ## Куда и как сильно дует сейчас, м/с

var _teeth: Array[Node3D] = []
var _leaves: Array[Node3D] = []
var _lock: Node3D
var _fire: Node3D
var _wall: StaticBody3D
var _snow: MultiMeshInstance3D
var _flakes := PackedVector3Array()
var _wind_side := 0
var _wind_time := 0.0
var _wind_on := false
var _howl := 0.0
var _ice: Array[Dictionary] = []
var _drift := Vector3.ZERO
var _storm_id := 0
var _outside := 0.0
var _clock := 0.0

@onready var _boss: CharacterBody3D = $Keeper


func _ready() -> void:
	_boss.arena = self
	_boss.died.connect(_on_died)
	_boss.phase_changed.connect(_on_phase_changed)
	for i in 6:
		var turn := TAU * (i + 0.5) / 6.0
		var tooth := TOOTH.new()
		tooth.name = "Tooth%d" % (i + 1)
		tooth.position = Vector3(sin(turn), 0, cos(turn)) * TEETH
		tooth.rotation.y = turn + PI
		tooth.landed.connect(_on_icicle_landed)
		add_child(tooth)
		_teeth.append(tooth)
	_build_gate()
	_build_fire()
	_build_wall()
	_build_snow()
	_set_exit.call_deferred(false)
	if not persistent_id.is_empty() and SaveManager.is_persistent_id_complete(PlayerData.visit_id(persistent_id)):
		is_beaten = true
		_boss.set_calm()
		_boss.position = _seat()
		_boss.rotation.y = _seat_yaw()
		_open_gate(true)
		_light_fire()


# ----------------------------------------------------------------------------
# Каждый кадр
# ----------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_clock += delta
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	_blow(player, delta)
	_melt_ice()
	if not player:
		return
	var spot := to_local(player.global_position)
	var away := Vector2(spot.x, spot.z).length()
	if _boss.fighting:
		_slide_player(player, spot, delta)
		# Выбило за стену: вернуть, иначе бой не закончить
		_outside = _outside + delta if (away > RADIUS + 0.6 or spot.y < -2.5) and not player.is_respawning else 0.0
		if _outside > 0.6:
			_outside = 0.0
			player.return_to(to_global(Vector3(0, 0.3, 12.0)))
	elif not is_beaten and away < ENTER and absf(spot.y) < 4.0 and player.is_on_floor() and spot.distance_to(_boss.position) < WAKE \
			and player.health_component.current_health > 0.0 and not player.is_respawning:
		_set_wall(true)
		_boss.start_fight()


func _on_phase_changed(phase: int) -> void:
	_wind_on = phase == 2
	_wind_time = 0.0


## Смена фазы или конец боя: ничего лишнего в воздухе и на полу
func calm_down() -> void:
	_storm_id += 1
	_wind_on = false
	for strip in _ice: # Дотаивает
		strip.born = minf(strip.born, _clock - strip.life + 0.6)
	get_tree().call_group(&"keeper_drops", &"queue_free")
	get_tree().call_group(&"keeper_imps", &"leave")


# ----------------------------------------------------------------------------
# Зубцы и сосульки
# ----------------------------------------------------------------------------
func icicles_left() -> int:
	return _teeth.filter(func(tooth: Node3D) -> bool: return tooth.hanging).size()


## Посох ударил в пол: сосулька рядом срывается прямо на старика, он как раз под ней нагнулся
func staff_hit(point: Vector3) -> void:
	var best: Node3D
	for tooth in _teeth:
		if tooth.hanging and _flat(tooth.spot() - point).length() < CATCH and (not best or _flat(tooth.spot() - point).length() < _flat(best.spot() - point).length()):
			best = tooth
	if best and _boss.shield_up:
		best.drop(_boss.global_position + _boss.global_basis.z * 0.3)


func _on_icicle_landed(at: Vector3, drawn: bool) -> void:
	if drawn and _boss.fighting and _boss.phase < 3 and _flat(_boss.global_position - at).length() < 1.8:
		_boss.stun(_boss.tuning.stun_time)


## Старик не проходит сквозь зубцы и не выходит за круг
func keep_inside(point: Vector3) -> Vector3:
	var spot := _flat(to_local(point)).limit_length(RADIUS - 1.5)
	for tooth in _teeth:
		var way := spot - tooth.position
		var gap := TOOTH.RADIUS + BODY
		if way.length() < gap:
			spot = tooth.position + (way.normalized() if way.length() > 0.01 else Vector3.BACK) * gap
	return to_global(spot)


## Первый зубец на пути скольжения
func tooth_ahead(from: Vector3, way: Vector3) -> Node3D:
	var best: Node3D
	var nearest := INF
	for tooth in _teeth:
		var to := _flat(tooth.global_position - from)
		var ahead := to.dot(way)
		if ahead > 0.0 and ahead < nearest and (to - way * ahead).length() < TOOTH.RADIUS + BODY - 0.25:
			nearest = ahead
			best = tooth
	return best


func slide_end(from: Vector3, way: Vector3, tooth: Node3D) -> Vector3:
	if tooth:
		var to := _flat(tooth.global_position - from)
		var ahead := to.dot(way)
		var side := (to - way * ahead).length()
		var gap := TOOTH.RADIUS + BODY
		return from + way * maxf(ahead - sqrt(maxf(gap * gap - side * side, 0.0)), 0.0)
	var spot := _flat(to_local(from))
	var along := spot.dot(way)
	var reach := RADIUS - 2.0
	return from + way * maxf(-along + sqrt(maxf(reach * reach - spot.length_squared() + along * along, 0.0)), 0.0)


# ----------------------------------------------------------------------------
# Удары по полу
# ----------------------------------------------------------------------------
## Шипы встают один за другим от посоха наружу
func raise_spikes(from: Vector3, way: Vector3, long: float, half: float) -> void:
	var paint := LOOK.paint(Color("#b4e8fa"))
	var count := int(long / 1.4)
	for i in count:
		var at := from + way * (0.8 + i * 1.4)
		if _flat(to_local(at)).length() > RADIUS - 0.4 or _tooth_at(at):
			return
		var group := Node3D.new()
		add_child(group)
		group.add_to_group(&"keeper_drops")
		group.global_position = Vector3(at.x, global_position.y - 2.0, at.z)
		for k in 3:
			var cone := SHAPES.tube(group, 0.42, 0.0, 1.9 - 0.4 * absf(k - 1), paint, Vector3.UP * 0.7 + way.cross(Vector3.UP) * (k - 1) * 0.62, 5)
			cone.rotation = Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2))
		var tween := group.create_tween()
		tween.tween_property(group, "global_position:y", global_position.y, 0.09).set_ease(Tween.EASE_OUT)
		tween.tween_interval(0.8)
		tween.tween_property(group, "global_position:y", global_position.y - 2.2, 0.35)
		tween.tween_callback(group.queue_free)
		if i % 3 == 0:
			AudioManager.play_sfx_3d(CRACK, at, true, -4.0)
		var player := _player()
		if player:
			var gap := _flat(player.global_position - at)
			if absf(gap.dot(way)) < 0.95 and absf(gap.dot(way.cross(Vector3.UP))) < half + 0.15 and player.global_position.y - global_position.y < 1.3:
				_boss.hurt_player(at - way, 6.0)
		await get_tree().create_timer(0.045, false).timeout


func _tooth_at(at: Vector3) -> bool:
	return _teeth.any(func(tooth: Node3D) -> bool: return _flat(tooth.global_position - at).length() < TOOTH.RADIUS)


## Волны сосулек с неба: первая под героя, остальные вразброс, между кругами всегда есть проход
func storm(waves: int, drops: int, warn: float) -> void:
	_storm_id += 1
	var id := _storm_id
	for wave in waves:
		var player := _player()
		if id != _storm_id or not player:
			return
		var aim := to_local(player.global_position)
		if not is_sheltered(player.global_position): # Стоящего снесёт ветром: круг ложится туда
			aim += wind * warn
		var spots: Array[Vector3] = [_flat(aim).limit_length(RADIUS - 1.5)]
		for i in drops * 6:
			var turn := randf() * TAU
			var spot := Vector3(sin(turn), 0, cos(turn)) * sqrt(randf()) * (RADIUS - 2.0)
			if i % 2: # Половина — около героя, чтобы выбирать клетку, а не стоять
				spot = (spots[0] + spot.normalized() * randf_range(3.6, 7.0)).limit_length(RADIUS - 1.5)
			if spots.all(func(other: Vector3) -> bool: return other.distance_to(spot) > 3.6) and spots.size() < drops:
				spots.append(spot)
		for spot in spots:
			_fall(spot, warn)
		await get_tree().create_timer(warn * 0.85, false).timeout


func _fall(spot: Vector3, warn: float) -> void:
	var drop := Node3D.new()
	add_child(drop)
	drop.add_to_group(&"keeper_drops")
	drop.position = spot
	var paint := SHAPES.paint(Color(1.0, 0.22, 0.16, 0.25), true)
	SHAPES.tube(drop, 1.25, 1.25, 0.03, paint, Vector3.UP * 0.06, 20)
	var core := SHAPES.tube(drop, 1.25, 1.25, 0.03, SHAPES.paint(Color(1.0, 0.2, 0.15, 0.45), true), Vector3.UP * 0.08, 20)
	core.scale = Vector3(0.05, 1, 0.05)
	var spike := SHAPES.tube(drop, 0.0, 0.5, 1.9, LOOK.paint(Color("#cdf1ff")), Vector3.UP * 15.0, 6)
	var tween := drop.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(core, "scale", Vector3.ONE, warn)
	tween.parallel().tween_property(spike, "position:y", 0.9, 0.35).set_delay(warn - 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		core.visible = false
		paint.albedo_color.a = 0.0
		AudioManager.play_sfx_3d(SMASH, drop.global_position, true, -7.0)
		VfxPool.spawn_effect(12, drop.global_position)
		var player := _player()
		if player and _flat(player.global_position - drop.global_position).length() < 1.35 and player.global_position.y - global_position.y < 2.0:
			_boss.hurt_player(drop.global_position, 5.0))
	tween.tween_interval(0.35)
	tween.tween_property(spike, "position:y", -1.5, 0.3)
	tween.tween_callback(drop.queue_free)


func imps_left() -> int:
	return get_tree().get_nodes_in_group(&"keeper_imps").filter(func(imp: Node) -> bool: return not imp.is_dead()).size()


func call_imps(count: int) -> void:
	var player := _player()
	if not player:
		return
	var center := _flat(to_local(player.global_position))
	for i in count:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / maxi(count, 1) + randf())
		var spot := (center + way * 4.0).limit_length(RADIUS - 2.5)
		var imp := IMP.new()
		add_child(imp)
		imp.home = global_position
		imp.home_radius = RADIUS - 2.0
		imp.jump_in(to_global(spot + way * 0.6 + Vector3.DOWN * 0.9), to_global(spot))
		VfxPool.spawn_effect(12, to_global(spot))


# ----------------------------------------------------------------------------
# Вьюга
# ----------------------------------------------------------------------------
func _blow(player: Player, delta: float) -> void:
	var goal := Vector3.ZERO
	if _wind_on and _boss.fighting:
		_wind_time += delta
		if _wind_time >= TURN_EVERY:
			_wind_time = 0.0
			_wind_side += 1
		# Перед сменой стихает: пора перебежать за другой зубец
		if _wind_time > WIND_WARN:
			goal = Vector3.BACK.rotated(Vector3.UP, TAU * (_wind_side * 0.38 + 0.13)) * _boss.tuning.wind
	wind = wind.move_toward(goal, delta * 3.0)
	_snow.visible = _wind_on or wind.length() > 0.1
	if not _snow.visible:
		return
	_fly_snow(delta)
	if wind.length() < 0.2:
		_howl = 0.0
		return
	_howl -= delta
	if _howl <= 0.0:
		_howl = 1.4
		AudioManager.play_sfx_3d(HOWL, player.global_position if player else global_position, true, -13.0)
	if player and not player.is_respawning and not player.is_rolling and not is_sheltered(player.global_position):
		player.move_and_collide(wind * delta)


## За зубцом не дует
func is_sheltered(point: Vector3) -> bool:
	if wind.length() < 0.1:
		return true
	var way := wind.normalized()
	for tooth in _teeth:
		var to := _flat(point - tooth.global_position)
		var behind := to.dot(way)
		if behind > 0.0 and behind < SHELTER and (to - way * behind).length() < 1.5:
			return true
	return false


# Хлопья летят по ветру: сторона видна и без звука
func _build_snow() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.06, 0.06, 1.0)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = FLAKES
	_snow = MultiMeshInstance3D.new()
	_snow.multimesh = many
	_snow.material_override = SHAPES.paint(Color(1, 1, 1, 0.7), true)
	_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow.custom_aabb = AABB(Vector3(-25, -2, -25), Vector3(50, 14, 50))
	_snow.visible = false
	add_child(_snow)
	for i in FLAKES:
		_flakes.append(Vector3(randf_range(-RADIUS, RADIUS), randf_range(0.2, 6.0), randf_range(-RADIUS, RADIUS)))


func _fly_snow(delta: float) -> void:
	var step := wind * 6.0 * delta + Vector3.DOWN * delta
	var long := clampf(wind.length(), 0.12, 2.2)
	var turn := Basis(Vector3.UP, atan2(wind.x, wind.z)) * Basis.from_scale(Vector3(1, 1, long))
	for i in FLAKES:
		var at := _flakes[i] + step
		at.x = wrapf(at.x, -RADIUS, RADIUS)
		at.z = wrapf(at.z, -RADIUS, RADIUS)
		at.y = wrapf(at.y, 0.1, 6.0)
		_flakes[i] = at
		_snow.multimesh.set_instance_transform(i, Transform3D(turn, at))


# ----------------------------------------------------------------------------
# Ледяной след
# ----------------------------------------------------------------------------
## След тянется за стариком, пока он едет
func lay_ice(who: Node3D, from: Vector3, way: Vector3, life: float) -> void:
	var view := SHAPES.box(self, Vector3(2.8, 0.03, 1.0), SHAPES.paint(Color(0.55, 0.9, 1.0, 0.7), true))
	view.rotation.y = atan2(way.x, way.z)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side: float in [-0.8, 0.1, 0.9]: # Блики
		SHAPES.box(view, Vector3(0.09, 0.012, 0.9), SHAPES.paint(Color(1, 1, 1, 0.75), true), Vector3(side, 0.02, 0))
	_ice.append({"view": view, "who": who, "from": _flat(to_local(from)), "way": way, "long": 0.1, "born": _clock, "life": life})


func _melt_ice() -> void:
	for strip in _ice.duplicate():
		if _boss.state == _boss.Mode.SLIDE and strip == _ice[-1]:
			strip.long = maxf(strip.long, (_flat(to_local(strip.who.global_position)) - strip.from).dot(strip.way))
		var left: float = strip.born + strip.life - _clock
		var view: MeshInstance3D = strip.view
		view.scale = Vector3(clampf(left, 0.02, 1.0), 1, strip.long + 0.8)
		view.position = strip.from + strip.way * strip.long * 0.5 + Vector3.UP * 0.045
		if left <= 0.0:
			view.queue_free()
			_ice.erase(strip)


func is_on_ice(spot: Vector3) -> bool:
	return _ice.any(func(strip: Dictionary) -> bool:
		var to := _flat(spot) - (strip.from as Vector3)
		var along := to.dot(strip.way)
		return along > -0.4 and along < strip.long + 0.4 and (to - strip.way * along).length() < 1.45)


# На льду герой едет туда, куда ехал, и поворачивает с опозданием
func _slide_player(player: Player, spot: Vector3, delta: float) -> void:
	var now := _flat(player.velocity)
	if player.is_on_floor() and not player.is_respawning and not player.is_knockback_stun and is_on_ice(spot):
		_drift = _drift.move_toward(now, 7.0 * delta)
		player.move_and_collide((_drift - now).limit_length(4.5) * 0.8 * delta)
	else:
		_drift = now


# ----------------------------------------------------------------------------
# Стена, врата, костёр
# ----------------------------------------------------------------------------
func _build_wall() -> void:
	_wall = StaticBody3D.new()
	_wall.collision_layer = 8
	_wall.collision_mask = 0
	add_child(_wall)
	var side := 2.0 * (RADIUS + 0.4) * tan(PI / WALLS)
	for i in WALLS:
		var turn := Basis(Vector3.UP, TAU * i / WALLS)
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(side, 9.0, 0.4)
		shape.transform = Transform3D(turn, turn.z * (RADIUS + 0.4) + Vector3.UP * 4.5)
		_wall.add_child(shape)
		for k in 2:
			var angle := TAU * (i + k * 0.5) / WALLS
			var spike := SHAPES.tube(_wall, 0.55, 0.0, 1.5 + 0.7 * absf(sin(i * 2.1 + k)), LOOK.paint(Color("#9ad4ee"), false), Vector3(sin(angle), 0, cos(angle)) * (RADIUS + 0.3) + Vector3.UP * 0.7, 5)
			spike.rotation = Vector3(cos(angle), 0, -sin(angle)) * 0.25
	_set_wall(false)


func _set_wall(on: bool) -> void:
	_wall.visible = on
	for child in _wall.get_children():
		if child is CollisionShape3D:
			child.set_deferred(&"disabled", not on)


func _solid(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.position = at
	body.add_child(shape)
	parent.add_child(body)
	return body


func _build_gate() -> void:
	var gate := Node3D.new()
	gate.position.z = GATE
	add_child(gate)
	var ice := LOOK.paint(Color("#8cc8e8"), false)
	var wood := LOOK.paint(Color("#8a5f48"), false)
	var iron := LOOK.paint(Color("#767c92"), false)
	for side: float in [-1.0, 1.0]:
		SHAPES.box(gate, Vector3(1.3, 6.0, 1.3), ice, Vector3(side * 3.0, 3.0, 0))
		SHAPES.tube(gate, 0.95, 0.0, 1.8, ice, Vector3(side * 3.0, 6.8, 0), 5)
		_solid(gate, Vector3(1.3, 6.0, 1.3), Vector3(side * 3.0, 3.0, 0))
		var leaf := Node3D.new()
		leaf.position = Vector3(side * 2.35, 0, 0)
		gate.add_child(leaf)
		for i in 4:
			SHAPES.box(leaf, Vector3(0.55, 4.5, 0.24), wood, Vector3(-side * (0.3 + i * 0.58), 2.3, 0))
		for y: float in [1.0, 3.6]:
			SHAPES.box(leaf, Vector3(2.2, 0.26, 0.34), iron, Vector3(-side * 1.15, y, 0))
		_solid(leaf, Vector3(2.35, 5.4, 0.4), Vector3(-side * 1.17, 2.7, 0))
		_leaves.append(leaf)
	SHAPES.box(gate, Vector3(7.6, 0.9, 1.4), ice, Vector3(0, 5.3, 0))
	_lock = Node3D.new()
	_lock.position = Vector3(0, 2.2, 0.4)
	gate.add_child(_lock)
	var gold := LOOK.paint(Color("#e2b04a"))
	SHAPES.box(_lock, Vector3(0.8, 0.7, 0.3), gold)
	SHAPES.box(_lock, Vector3(0.12, 0.3, 0.06), LOOK.paint(Color("#4a3a40"), false), Vector3(0, -0.05, 0.16))
	var bow := TorusMesh.new()
	bow.inner_radius = 0.2
	bow.outer_radius = 0.33
	bow.rings = 12
	bow.ring_segments = 6
	SHAPES.part(_lock, bow, gold, Vector3(0, 0.38, 0)).rotation.x = PI * 0.5


func _build_fire() -> void:
	var pit := Node3D.new()
	pit.position = FIRE
	add_child(pit)
	for i in 7:
		var turn := TAU * i / 7.0
		SHAPES.ball(pit, 0.26, LOOK.paint(Color("#8791b5"), false), Vector3(sin(turn), 0.12, cos(turn)) * Vector3(0.85, 1, 0.85))
	for i in 3:
		var log_view := SHAPES.tube(pit, 0.13, 0.13, 1.2, LOOK.paint(Color("#7a5444"), false), Vector3(0, 0.25, 0), 6)
		log_view.basis = Basis(Vector3.UP, TAU * i / 3.0) * Basis(Vector3.RIGHT, 1.2)
	SHAPES.tube(self, 0.5, 0.45, 0.5, LOOK.paint(Color("#8a5f48"), false), _seat() + Vector3.UP * 0.22, 8) # Пенёк
	_fire = Node3D.new()
	_fire.visible = false
	pit.add_child(_fire)
	for i in 4:
		SHAPES.tube(_fire, 0.32 - i * 0.05, 0.0, 1.0 + 0.2 * i, SHAPES.paint(Color("#ffb03a") if i % 2 else Color("#ff7a2a"), true), Vector3(sin(i * 1.9) * 0.22, 0.7, cos(i * 1.9) * 0.22), 5)
	var glow := OmniLight3D.new()
	glow.light_color = Color("#ffb060")
	glow.light_energy = 2.5
	glow.omni_range = 9.0
	glow.position.y = 1.2
	_fire.add_child(glow)


func _light_fire() -> void:
	_fire.visible = true
	var tween := _fire.create_tween().set_loops()
	tween.tween_property(_fire, "scale", Vector3(0.92, 1.2, 0.92), 0.22)
	tween.tween_property(_fire, "scale", Vector3(1.05, 0.88, 1.05), 0.27)


func _seat() -> Vector3:
	return FIRE + Vector3(1.9, 0, 0.5)


func _seat_yaw() -> float:
	var way := FIRE - _seat()
	return atan2(way.x, way.z)


func _set_exit(on: bool) -> void:
	var way_out := get_node_or_null(exit_path) as Area3D
	if way_out and (on or not is_beaten):
		way_out.monitoring = on


func _open_gate(at_once := false) -> void:
	_lock.visible = false
	for i in 2:
		var turn := 1.75 * (1.0 if i == 0 else -1.0)
		if at_once:
			_leaves[i].rotation.y = turn
		else:
			create_tween().tween_property(_leaves[i], "rotation:y", turn, 1.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_set_exit(true)
	solved.emit.call_deferred()


# ----------------------------------------------------------------------------
# Концовка
# ----------------------------------------------------------------------------
func _on_died() -> void:
	is_beaten = true
	_set_wall(false)
	if not persistent_id.is_empty() and SaveManager.complete_persistent_id(PlayerData.visit_id(persistent_id)):
		GameEvents.save_feedback_requested.emit(&"save_autosaved")
	await _pause(2.2)
	_boss.set_pose(&"calm")
	await _pause(0.8)
	var player := _player() # Смотрит на плащ Тико
	if player:
		await _face(_flat(player.global_position - _boss.global_position), 0.7)
	await _pause(1.6)
	# В обход зубцов: сперва к середине прохода, потом к вратам
	if _boss.position.z > -12.0:
		await _walk(Vector3(0, 0, -5.0) if _boss.position.z > -5.0 else Vector3(0, 0, -12.0))
	await _walk(Vector3(0, 0, GATE + 1.5))
	await _face(Vector3.FORWARD, 0.3)
	_boss.set_pose(&"reach")
	await _pause(0.9)
	AudioManager.play_sfx_3d(LOCK_SOUND, _lock.global_position, true, 2.0)
	var fall := create_tween()
	fall.tween_property(_lock, "position", Vector3(0.9, 0.3, 1.1), 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.parallel().tween_property(_lock, "rotation:z", -1.4, 0.45)
	await fall.finished
	await _pause(0.4)
	_open_gate()
	await _pause(0.8)
	await _walk(_seat() + Vector3(0, 0, 0.9))
	await _walk(_seat())
	await _face(FIRE - _seat(), 0.4)
	_boss.set_pose(&"sit")
	_light_fire()


func _pause(time: float) -> Signal:
	return get_tree().create_timer(time, false).timeout


func _face(way: Vector3, time: float) -> void:
	var from: float = _boss.global_rotation.y
	var turn := create_tween()
	turn.tween_property(_boss, "global_rotation:y", from + angle_difference(from, atan2(way.x, way.z)), time)
	await turn.finished


# Идёт сам, обходя зубцы, до точки арены
func _walk(goal: Vector3) -> void:
	_boss.set_pose(&"walk")
	var left := 12.0
	while left > 0.0:
		var delta := get_physics_process_delta_time()
		left -= delta
		var way := _flat(goal - _boss.position)
		if way.length() < 0.12:
			break
		_boss.rotation.y = lerp_angle(_boss.rotation.y, atan2(way.x, way.z), minf(delta * 6.0, 1.0))
		_boss.position += way.limit_length(3.0 * delta)
		for tooth in _teeth:
			var side := _flat(_boss.position - tooth.position)
			if side.length() < TOOTH.RADIUS + BODY:
				_boss.position = tooth.position + side.normalized().rotated(Vector3.UP, 0.03) * (TOOTH.RADIUS + BODY)
		await get_tree().physics_frame
	_boss.set_pose(&"calm")


func _player() -> Player:
	return get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
