extends Node3D

## Эхо Пустоты: сфера из тумана, вокруг неё кольца, внутри тёплый огонёк (docs/design/BOSSES.md, раздел 10).
## Полосы здоровья нет: останови кольца — откроется огонёк. Фаза 1: кольцо бьёт в пол и застревает, удар сверху освобождает сразу.
## Фаза 2: три кольца помнят прошлых боссов, каждое быстрее поддаётся своему оружию. Фаза 3: купол тишины, свет и волна, три огонька.

signal solved

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const RING := preload("res://levels/components/Blockout/level_10/echo_ring.gd")
const ZONE := preload("res://levels/components/Blockout/level_10/silence_zone.gd")
const MIST := preload("res://levels/components/Blockout/level_10/echo_sphere.gdshader")
const WAVE := preload("res://entities/enemies/boss/shockwave_ring.tscn")
const SND_WINDUP: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/void_echo/windup_01.wav"), preload("res://assets/audio/sfx/monsters/void_echo/windup_02.wav"), preload("res://assets/audio/sfx/monsters/void_echo/windup_03.wav")]
const SND_HIT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/void_echo/strike_01.wav"), preload("res://assets/audio/sfx/monsters/void_echo/strike_02.wav"), preload("res://assets/audio/sfx/monsters/void_echo/strike_03.wav")]
const SND_HURT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/void_echo/hurt_01.wav"), preload("res://assets/audio/sfx/monsters/void_echo/hurt_02.wav"), preload("res://assets/audio/sfx/monsters/void_echo/hurt_03.wav")]
const SND_PHASE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/void_echo/taunt_01.wav"), preload("res://assets/audio/sfx/monsters/void_echo/taunt_02.wav")]
const SND_BYE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/void_echo/death_01.wav"), preload("res://assets/audio/sfx/monsters/void_echo/death_02.wav")]
const SND_FREE := preload("res://assets/audio/sfx/SFX_Item_Pickup_Heart.wav")
const STONE := Color(0.62, 0.6, 0.72)
const WARM := Color(1.0, 0.8, 0.45)
const HIT := 2.2 ## Радиус удара кольца
const FLOAT := 8.0 ## Высота сферы
const FLY := 7.0 ## Кольцо висит над героем на такой высоте
## Кольца второй фазы: цвет, своё оружие
const MEMORIES := [
	{"kind": &"fire", "color": Color(1.0, 0.42, 0.18), "weapon": &"hammer"},
	{"kind": &"ice", "color": Color(0.45, 0.85, 1.0), "weapon": &"sword"},
	{"kind": &"wind", "color": Color(0.6, 0.95, 0.5), "weapon": &"yarn"},
]

static var _reached := 1 ## Погиб — бой продолжится с этой фазы

@export var sectors: Array[Node3D] = [] ## Куски пола по кругу, у каждого поворот — его начало
@export var ending: Node3D ## Подпись последней сцены, видна после победы
@export var arena_radius := 14.0
@export var aim_time := 1.1
@export var warn_time := 0.95
@export var stuck_time := 3.6
@export var rest_time := 0.9
@export var ring_health := 8.0 ## Столько урона обычным оружием
@export var key_power := 2.5 ## Во столько раз сильнее своё оружие
@export var damage := 1.0
@export var gone_time := 5.0 ## Столько куска пола нет
@export var beam_speed := 24.0 ## Свет третьей фазы, градусы в секунду
@export var beam_half := 15.0
@export var notice_time := 0.4 ## Столько можно стоять на свету
@export var wave_every := 6.0
@export var touch_time := 0.8

var phase := 1
var bestiary_id := &"void_echo" ## Страница в дневнике
var is_cleared := false
var freed := 0
var is_stuck := false
var radius := 60.0 ## Для удара о землю: точно проверяет on_ground_slam

var _started := false
var _core: Node3D
var _mist: ShaderMaterial
var _light: OmniLight3D
var _orbits: Array[StaticBody3D] = []
var _ring: StaticBody3D ## Кольцо, которое сейчас бьёт
var _kind := &""
var _key := &""
var _health := 0.0
var _wave: Node3D
var _zone: Node3D
var _beams: Node3D
var _seen := 0.0
var _next_wave := 0.0
var _sparks: Array[Node3D] = []
var _touch := 0.0
var _way := 1.0


func _ready() -> void:
	add_to_group(&"slam_seals")
	add_to_group(&"bestiary")
	if ending:
		ending.visible = false
	_core = Node3D.new()
	_core.position.y = FLOAT
	add_child(_core)
	var ball := SphereMesh.new()
	ball.radius = 2.7
	ball.height = 5.4
	_mist = ShaderMaterial.new()
	_mist.shader = MIST
	var mist := MeshInstance3D.new()
	mist.mesh = ball
	mist.material_override = _mist
	_core.add_child(mist)
	var heart := SphereMesh.new()
	heart.radius = 0.7
	heart.height = 1.4
	LOOK.add(_core, heart, Vector3.ZERO, LOOK.paint(WARM, 3.0))
	_light = OmniLight3D.new()
	_light.light_color = WARM
	_light.omni_range = 16.0
	_light.light_energy = 1.5
	_core.add_child(_light)
	for i in 8: # Шесть отрываются по одному, два тонких остаются до конца
		var ring: StaticBody3D = RING.new()
		ring.collision_layer = 0
		ring.collision_mask = 0
		_core.add_child(ring)
		ring.build(3.3 + i * 0.22, 0.34 if i < 6 else 0.18, _tone(i), 0.35 if i < 3 else 0.9)
		ring.rotation = Vector3(0.5 + i * 0.83, i * 1.7, i * 0.61)
		ring.speed = (0.5 + i * 0.09) * (-1.0 if i % 2 else 1.0)
		_orbits.append(ring)
	_wave = WAVE.instantiate()
	add_child(_wave)
	_wave.max_radius = arena_radius
	_wave.damage = damage
	phase = DebugTools.boss_phase if DebugTools.is_testing else _reached
	freed = (phase - 1) * 3
	for i in freed:
		_orbits[i].visible = false


func _tone(index: int) -> Color:
	return MEMORIES[index - 3]["color"] if index in [3, 4, 5] else STONE


func _physics_process(delta: float) -> void:
	var player := _find_player()
	if is_cleared or not player:
		return
	if not _started:
		var way := to_local(player.global_position)
		if player.is_on_floor() and absf(way.y) < 1.5 and Vector2(way.x, way.z).length() < arena_radius - 2.0:
			_started = true
			_fight()
	elif _beams:
		_quiet(player, delta)


func is_in_combat() -> bool: # Сфера высоко, в кадр у пола не попадает
	return _started


func _find_player() -> Player:
	return get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player


func _fight() -> void:
	while freed < 6:
		var player := _find_player()
		if not player or player.is_respawning:
			await get_tree().physics_frame
			continue
		await _attack(player)
		await get_tree().create_timer(rest_time).timeout
		_set_phase(1 + freed / 3)
	_begin_quiet()


func _set_phase(value: int) -> void:
	if value == phase:
		return
	phase = value
	_reached = value
	_sound(SND_PHASE, _core.global_position, 4.0)
	GameEvents.camera_shake_requested.emit(0.4, 0.5)
	var tween := create_tween()
	tween.tween_property(_core, "scale", Vector3.ONE * 1.25, 0.25).set_trans(Tween.TRANS_BACK)
	tween.tween_property(_core, "scale", Vector3.ONE, 0.6)


## Куда бить: под героя, но не в середину — она не падает
func _aim(player: Player) -> Vector3:
	var at := to_local(player.global_position)
	at.y = 0.0
	return (at if at.length() > 0.1 else Vector3.BACK).normalized() * clampf(at.length(), 5.5, arena_radius - 2.0)


## Кольцо отрывается от сферы, бьёт по-своему и застревает
func _attack(player: Player) -> void:
	_kind = MEMORIES[freed - 3]["kind"] if freed >= 3 else &"stone"
	_key = MEMORIES[freed - 3]["weapon"] if freed >= 3 else &""
	_health = ring_health
	_orbits[freed].visible = false
	_ring = RING.new()
	_ring.boss = self
	_ring.collision_layer = 16
	_ring.collision_mask = 0
	add_child(_ring)
	_ring.build(1.9, 0.42, _tone(freed), 0.5 if _kind == &"stone" else 1.4)
	_ring.speed = 5.0
	_ring.position = _core.position
	if _kind == &"ice":
		await _sweep(player)
	else:
		var times := 3 if _kind == &"wind" else 1
		for i in times:
			if not is_instance_valid(player):
				return
			await _strike(player, 1.0 if i == 0 else 0.45)
	await _wait_stuck()


func _strike(player: Player, slow: float) -> void:
	var left := aim_time * slow
	var turn := create_tween()
	turn.tween_property(_ring, "rotation:x", PI / 2.0, 0.4)
	while left > 0.0: # Ходит за героем, потом замирает
		var delta := get_physics_process_delta_time()
		left -= delta
		if not is_instance_valid(player):
			return
		_ring.position = _ring.position.move_toward(_aim(player) + Vector3.UP * FLY, delta * 16.0)
		await get_tree().physics_frame
	var spot := _aim(player)
	var mark := LOOK.ring(self, HIT, to_global(spot))
	_sound(SND_WINDUP, to_global(spot))
	var lift := create_tween()
	lift.tween_property(_ring, "position", spot + Vector3.UP * (FLY + 1.5), warn_time * maxf(slow, 0.7))
	await lift.finished
	var fall := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	fall.tween_property(_ring, "position", spot + Vector3.UP * 0.9, 0.13)
	await fall.finished
	mark.queue_free()
	_thud()
	if _kind == &"fire":
		_wave.speed = 6.0
		_wave.start_radius = 2.3
		_wave.launch(_ring.global_position + Vector3.DOWN * 0.9)
	if is_instance_valid(player):
		var way := to_local(player.global_position) - spot
		if Vector2(way.x, way.z).length() < HIT + 0.2 and way.y < 1.6:
			player.take_damage(damage, Vector3(way.x, 0, way.z).normalized() * 6.0 + Vector3.UP * 2.0)


## Ледяное кольцо: лежит плашмя и режет арену на высоте колена, туда и обратно. Перепрыгни
func _sweep(player: Player) -> void:
	var from := _aim(player).normalized() * -(arena_radius - 1.0)
	var down := create_tween().set_parallel()
	down.tween_property(_ring, "position", from + Vector3.UP * 0.5, 0.8)
	down.tween_property(_ring, "rotation:x", 0.0, 0.8)
	await down.finished
	_ring.speed = 14.0
	for pass_index in 2:
		var to := -from
		var lane := LOOK.box(self, Vector3(HIT * 2.0, 0.04, from.distance_to(to)), Vector3.UP * 0.06, LOOK.paint(Color(1.0, 0.2, 0.15, 0.4), 0.6))
		lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lane.rotation.y = atan2(to.x - from.x, to.z - from.z)
		_sound(SND_WINDUP, _ring.global_position)
		await get_tree().create_timer(warn_time).timeout
		lane.queue_free()
		var left := 1.0
		var is_hit := false
		while left > 0.0:
			left -= get_physics_process_delta_time() / 1.3
			_ring.position = from.lerp(to, 1.0 - maxf(left, 0.0)) + Vector3.UP * 0.5
			if not is_hit and is_instance_valid(player):
				var way := player.global_position - _ring.global_position
				if Vector2(way.x, way.z).length() < HIT and way.y < 0.35 and way.y > -1.5:
					is_hit = true
					player.take_damage(damage, Vector3(way.x, 0, way.z).normalized() * 6.0 + Vector3.UP * 2.0)
			await get_tree().physics_frame
		from = to
	_ring.position = from.normalized() * (arena_radius - 3.0) + Vector3.UP * 0.9
	_ring.rotation.x = PI / 2.0
	_thud()


func _thud() -> void:
	_sound(SND_HIT, _ring.global_position, 2.0)
	GameEvents.camera_shake_requested.emit(0.35, 0.25)


func _sound(list: Array[AudioStream], place: Vector3, volume_db := 0.0) -> void:
	AudioManager.play_sfx_3d(list.pick_random(), place, true, volume_db)


func _wait_stuck() -> void:
	is_stuck = true
	_ring.speed = 0.4
	LOOK.solid(_ring, Vector3(3.8, 0.9, 3.8), Vector3.ZERO)
	var left := stuck_time + (1.4 if _kind != &"stone" else 0.0)
	if _kind == &"wind": # Завис над полом: достать клубком или в прыжке
		var hang := create_tween()
		hang.tween_property(_ring, "position:y", 2.6, 0.5)
	var spot := _ring.position
	while left > 0.0 and is_stuck:
		left -= get_physics_process_delta_time()
		_ring.rotation.z = sin(left * 30.0) * 0.03
		await get_tree().physics_frame
	var ring := _ring
	_ring = null
	ring.collision_layer = 0
	if is_stuck: # Не успел: кольцо вернулось к сфере, кусок пола упал
		is_stuck = false
		_crumble(spot)
		var away := create_tween()
		away.tween_property(ring, "position", _core.position, 0.6)
		await away.finished
		_orbits[freed].visible = true
	ring.queue_free()


func on_ground_slam() -> void:
	var player := _find_player()
	if is_stuck and _ring and player and player.global_position.distance_to(_ring.global_position) < 4.5:
		if _kind == &"stone":
			_free_ring()
		else:
			on_hit(ring_health * 0.4)


func on_hit(amount: float) -> void:
	if not is_stuck or not _ring:
		return
	_health -= amount * (key_power if _key != &"" and PlayerData.held_weapon() == _key else 1.0)
	_sound(SND_HURT, _ring.global_position)
	_ring.paint.emission_energy_multiplier = 3.0
	create_tween().tween_property(_ring.paint, "emission_energy_multiplier", 1.0, 0.25)
	if _health <= 0.0:
		_free_ring()


## Кольцо рассыпалось, из него вылетели огоньки
func _free_ring() -> void:
	is_stuck = false
	freed += 1
	VfxPool.spawn_effect(12, _ring.global_position)
	_release_sparks(_ring.position, 2)


func _release_sparks(from: Vector3, count: int) -> void:
	AudioManager.play_sfx_3d(SND_FREE, to_global(from))
	for i in count:
		var spark := _make_spark(from + Vector3(i - (count - 1) * 0.5, 1.0, 0))
		var tween := create_tween().set_parallel()
		tween.tween_property(spark, "position", spark.position + Vector3((i - 0.5) * 2.0, 18.0, 0), 2.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
		tween.tween_property(spark, "rotation:y", 9.0, 2.6)
		tween.chain().tween_callback(spark.queue_free)


## Огонёк Вабо: гранёный светлый кристаллик
func _make_spark(at: Vector3) -> Node3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.28
	mesh.height = 0.9
	mesh.radial_segments = 4
	mesh.rings = 1
	return LOOK.add(self, mesh, at, LOOK.paint(Color(0.5, 0.95, 1.0), 2.2))


func _crumble(spot: Vector3) -> void:
	var step := TAU / sectors.size()
	var sector := sectors[int(fposmod(atan2(spot.x, spot.z), TAU) / step) % sectors.size()]
	var home := sector.position
	for i in 24: # Дрожит: есть время уйти
		sector.position = home + Vector3(randf_range(-0.06, 0.06), 0, randf_range(-0.06, 0.06))
		await get_tree().physics_frame
	sector.position = home
	var player := _find_player()
	if player: # Иначе упавшего вернёт на кусок, которого нет
		player.last_safe_platform = null
		player.last_safe_global_position = global_position + Vector3.UP * 0.2
	var shape := sector.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D
	shape.disabled = true
	var tween := create_tween()
	tween.tween_property(sector, "position:y", home.y - 14.0, 0.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_interval(gone_time)
	tween.tween_property(sector, "position:y", home.y, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	await tween.finished
	shape.disabled = false


# --- Фаза 3: тишина ---

func _begin_quiet() -> void:
	_set_phase(3)
	_zone = ZONE.new()
	_zone.radius = arena_radius + 1.5
	_zone.has_lever = false
	add_child(_zone)
	_beams = Node3D.new()
	_beams.position.y = 0.12
	add_child(_beams)
	for side in 2:
		var fan := MeshInstance3D.new()
		fan.mesh = _make_fan()
		var glow := LOOK.paint(Color(1.0, 0.85, 0.45, 0.5), 0.8)
		glow.cull_mode = BaseMaterial3D.CULL_DISABLED
		fan.material_override = glow
		fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fan.rotation.y = PI * side
		_beams.add_child(fan)
	for i in 3:
		var turn := TAU * i / 3.0 + 0.5
		_sparks.append(_make_spark(Vector3(sin(turn), 0, cos(turn)) * 10.5 + Vector3.UP * 0.9))
	_next_wave = wave_every * 0.7


func _make_fan() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var half := deg_to_rad(beam_half)
	for i in 8:
		var a := lerpf(-half, half, i / 8.0)
		var b := lerpf(-half, half, (i + 1) / 8.0)
		tool.add_vertex(Vector3.ZERO)
		tool.add_vertex(Vector3(sin(a), 0, cos(a)) * arena_radius)
		tool.add_vertex(Vector3(sin(b), 0, cos(b)) * arena_radius)
	return tool.commit()


## Свет ищет стоящего: присядь, и он пройдёт над тобой. Волна идёт понизу: её перепрыгни
func _quiet(player: Player, delta: float) -> void:
	_beams.rotation.y += deg_to_rad(beam_speed) * delta * _way
	_next_wave -= delta
	_light.light_energy = 1.5 if _next_wave > 0.9 else 6.0 # Огонёк вспыхнул — сейчас пойдёт волна
	if _next_wave <= 0.0:
		_next_wave = wave_every
		_wave.speed = 4.5
		_wave.start_radius = 1.0
		_wave.launch(global_position)
	if player.is_respawning:
		return
	var way := to_local(player.global_position)
	var turn := wrapf(atan2(way.x, way.z) - _beams.rotation.y, -PI / 2.0, PI / 2.0) # Лучей два, напротив
	var is_lit := absf(turn) < deg_to_rad(beam_half) and Vector2(way.x, way.z).length() < arena_radius and not player.is_crouching
	_seen = _seen + delta if is_lit else maxf(_seen - delta, 0.0)
	if _seen > notice_time:
		_seen = -1.2
		_way = -_way
		player.take_damage(damage, Vector3(way.x, 0, way.z).normalized() * 5.0 + Vector3.UP * 2.0)
	var near: Node3D
	for spark in _sparks:
		spark.rotation.y += delta * 2.0
		if Vector2(spark.position.x - way.x, spark.position.z - way.z).length() < 1.5:
			near = spark
	_touch = _touch + delta if near else 0.0
	for spark in _sparks:
		spark.scale = Vector3.ONE * (1.0 + (_touch if spark == near else 0.0))
	if near and _touch >= touch_time:
		_touch = 0.0
		_sparks.erase(near)
		freed += 1
		_release_sparks(near.position, 1)
		near.queue_free()
		if _sparks.is_empty():
			_finish()


## Кольца встали, туман рассеялся, остался тёплый огонёк
func _finish() -> void:
	is_cleared = true
	_sound(SND_BYE, _core.global_position, 4.0)
	_reached = 1
	_wave.stop()
	_beams.queue_free()
	_beams = null
	_zone.pull()
	_light.light_energy = 4.0
	var tween := create_tween().set_parallel()
	for i in _orbits.size():
		_orbits[i].visible = i >= 6
		tween.tween_property(_orbits[i], "speed", 0.0, 1.5)
		tween.tween_property(_orbits[i], "rotation", Vector3.ZERO, 2.0).set_trans(Tween.TRANS_SINE)
	tween.tween_method(func(value: float) -> void: _mist.set_shader_parameter(&"fade", value), 1.0, 0.12, 2.5)
	tween.tween_property(_core, "position:y", 4.0, 2.5).set_trans(Tween.TRANS_SINE)
	await tween.finished
	_release_sparks(Vector3.UP, 5)
	if ending:
		ending.visible = true
	solved.emit()
