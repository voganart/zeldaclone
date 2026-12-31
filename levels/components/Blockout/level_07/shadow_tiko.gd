extends "res://levels/components/Blockout/level_07/echo_shade.gd"

## Босс «Тень Тико» (BOSSES.md, 7): тот же Отголосок, но отстаёт на секунду и бьёт насмерть.
## Повторила приём и промахнулась — открыта, в это время бей. Удар о землю у кристалла повторит и она: кристалл её оглушит.
## Фаза 2 — повторяет два последних приёма подряд. Фаза 3 — вторая Тень с задержкой 2 с, их удары ранят друг друга.
## Облик (вариант C): чёрное граненое тело, светлая кромка, красный плащ. Осколки кружат рядом, слетаются в место удара, а у открытой лежат на полу.

signal fight_started
signal solved

enum Guard { UP, CRACKED, DOWN } ## Как у других боссов: по нему полоса здоровья рисует золото
enum Mode { FOLLOW, ACT, OPEN }

const BAR := preload("res://entities/enemies/boss/boss_health_bar.tscn")
const HEALTH := preload("res://ui/health_component/HealthComponent.tscn")
const BODY := preload("res://levels/components/Blockout/level_07/echo_shadow.gdshader")
const EDGE := preload("res://levels/components/Blockout/level_07/echo_shadow_edge.gdshader")
const CAPE := preload("res://levels/components/Blockout/level_07/echo_shadow_cape.gdshader")
const RED := Color(1.0, 0.07, 0.04)
const DARK := Color(0.6, 0.4, 1.0)
const TWIN := Color(1.0, 0.35, 0.7)
const TWIN_RED := Color(0.75, 0.04, 0.2)
const PALE := Color(0.95, 0.9, 1.0) ## Кромка открытой Тени
const SHARDS := 7
const GATHER := 0.35 ## За столько до удара осколки слетаются, с
const DARK_WINDUP: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/shadow_tiko/windup_01.wav"), preload("res://assets/audio/sfx/monsters/shadow_tiko/windup_02.wav"), preload("res://assets/audio/sfx/monsters/shadow_tiko/windup_03.wav")]
const DARK_STRIKE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/shadow_tiko/strike_01.wav"), preload("res://assets/audio/sfx/monsters/shadow_tiko/strike_02.wav"), preload("res://assets/audio/sfx/monsters/shadow_tiko/strike_03.wav")]
const DARK_HURT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/shadow_tiko/hurt_01.wav"), preload("res://assets/audio/sfx/monsters/shadow_tiko/hurt_02.wav"), preload("res://assets/audio/sfx/monsters/shadow_tiko/hurt_03.wav")]
const DARK_BYE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/shadow_tiko/death_01.wav"), preload("res://assets/audio/sfx/monsters/shadow_tiko/death_02.wav")]
const PAIR_GAP := 0.5 ## Между двумя приёмами подряд
const ACT_WARN := 0.95

@export var full_health := 36.0
@export var open_time := 1.5
@export var stun_time := 4.0
@export var closed_part := 0.25 ## Доля урона, пока закрыта
@export var patience := 4.5 ## Столько ждёт твоего удара, потом бьёт сама последним приёмом
@export var wake_radius := 11.0
@export var arena := 13.0
@export var persistent_id: StringName

static var _reached := 1 ## Погиб — бой продолжится с этой фазы

var guard := Guard.UP
var phase := 1
var is_cleared := false
var fighting := false
var main: Node3D ## У второй Тени — первая

var _mode := Mode.FOLLOW
var _mode_time := 0.0
var _plan: Array[Dictionary] = [] ## Приёмы, которые Тень сейчас повторяет: strike, shift, at
var _known: Array[Dictionary] = [] ## Два последних приёма героя
var _queued := false
var _bored := 0.0
var _missed := true
var _twin: Node3D
var _hp: Node
var _shards: Array[MeshInstance3D] = []
var _eyes: Array[Node3D] = []
var _gather := 0.0
var _burst := 0.0
var _fallen := 0.0
var _clock := 0.0


func _ready() -> void:
	kind = "angry"
	bestiary_id = &"shadow_tiko"
	if not main:
		delay = 1.0
	zone = Vector3(arena * 2.0, 8.0, arena * 2.0)
	if not main:
		if not persistent_id.is_empty() and SaveManager.is_persistent_id_complete(PlayerData.visit_id(persistent_id)):
			is_cleared = true
			visible = false
			set_physics_process(false)
			return
		_make_bar()
	super()


func _make_bar() -> void:
	var parts := Node.new()
	parts.name = "Components"
	add_child(parts)
	_hp = HEALTH.instantiate()
	_hp.name = "HealthComponent"
	_hp.max_health = full_health
	parts.add_child(_hp)
	phase = DebugTools.boss_phase if DebugTools.is_testing else _reached
	health = full_health * health_share_after(phase - 1)
	var bar := BAR.instantiate()
	bar.name_key = &"boss_shadow_tiko"
	bar.fallback_name = "Тень Тико"
	add_child(bar)
	_hp.current_health = health


func health_share_after(passed: int) -> float:
	return 1.0 - passed / 3.0


func _voice() -> Array:
	return [DARK_WINDUP, DARK_STRIKE, DARK_HURT, DARK_BYE]


func _color() -> Color:
	return DARK if not main else TWIN


func _build() -> void:
	var look := _paint(BODY)
	look.set_shader_parameter("mantle", TWIN_RED if main else RED)
	var plain := _paint(BODY) # Оружие и осколки
	var edge := _paint(EDGE)
	look.next_pass = edge
	plain.next_pass = edge
	var cape := _paint(CAPE)
	cape.set_shader_parameter("color", TWIN_RED if main else RED)
	_paints = [look, plain, edge, cape]
	_model = _trail.make_ghost(look, cape)
	add_child(_model)
	for part: MeshInstance3D in _model.get_node("Parts").get_children():
		if part.material_override == look:
			part.material_override = plain
	_add_shards(plain)
	_add_eyes()
	_trail.get_player().add_collision_exception_with(self)


func _paint(shader: Shader) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("color", _color())
	paint.set_shader_parameter("body", 1.0) # Отсюда начинают вспышка и распад
	paint.set_shader_parameter("glow", 1.0)
	return paint


func _add_shards(paint: Material) -> void:
	var tips := [Vector3.UP * 0.24, Vector3.DOWN * 0.17]
	var belt := [Vector3(0.075, 0.0, 0.0), Vector3(0.0, 0.03, 0.055), Vector3(-0.06, 0.0, 0.0), Vector3(0.0, -0.02, -0.07)]
	var points := PackedVector3Array()
	for i in 4:
		points.append_array([belt[(i + 1) % 4], tips[0], belt[i], belt[i], tips[1], belt[(i + 1) % 4]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(Array(points).map(func(point: Vector3) -> Vector3: return point.normalized()))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for i in SHARDS:
		var shard := MeshInstance3D.new()
		shard.mesh = mesh
		shard.material_override = paint
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shard.top_level = true
		add_child(shard)
		_shards.append(shard)


## Два белых глаза с косым верхом. Места — в покое героя, дальше их носит кость головы
func _add_eyes() -> void:
	var bones: Skeleton3D = _model.get_node("Bones")
	var head := BoneAttachment3D.new()
	bones.add_child(head)
	head.bone_name = "head.x"
	var rest := bones.get_bone_global_rest(bones.find_bone("head.x")).affine_inverse()
	for side: float in [-1.0, 1.0]:
		var eye := Node3D.new()
		head.add_child(eye)
		eye.transform = rest * Transform3D(Basis(Vector3.UP, side * 0.35), Vector3(side * 0.125, 1.44, 0.365))
		_add_lens(eye, side, 0.085, Vector3.ZERO, Color(1.0, 0.97, 1.0))
		_add_lens(eye, side, 0.036, Vector3(-side * 0.022, -0.004, 0.006), Color(0.02, 0.01, 0.04))
		_eyes.append(eye)


func _add_lens(eye: Node3D, side: float, size: float, at: Vector3, color: Color) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8: # Полукруг, наклонён внутрь к переносице
		for angle: float in [PI + PI * i / 8.0, PI + PI * (i + 1) / 8.0]:
			tool.add_vertex(Vector3(cos(angle), sin(angle), 0.0) * size)
		tool.add_vertex(Vector3.ZERO)
	var lens := MeshInstance3D.new()
	lens.mesh = tool.commit()
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.albedo_color = color
	lens.material_override = paint
	lens.position = at
	lens.rotation.z = side * 0.38
	eye.add_child(lens)


func _move_shards(delta: float) -> void:
	_clock += delta
	var goal := global_position
	var near := false
	for mark: Dictionary in _marks:
		if mark["at"] - _trail.tick < GATHER * Engine.physics_ticks_per_second:
			near = true
			goal = mark["spot"]
			break
	if _gather > 0.9 and not near:
		_burst = 1.0
	_gather = move_toward(_gather, 1.0 if near else 0.0, delta / (GATHER * 0.8 if near else 0.12))
	_burst = move_toward(_burst, 0.0, delta * 2.0)
	_fallen = move_toward(_fallen, 1.0 if _mode == Mode.OPEN else 0.0, delta * 4.0)
	for eye in _eyes: # Открыта — щурится
		eye.scale.y = lerpf(1.0, 0.35, _fallen)
	for i in SHARDS:
		var angle := _clock * 1.3 + TAU * i / SHARDS
		var way := Vector3(cos(angle), 0.0, sin(angle))
		var free := global_position + way * (0.95 + 0.2 * sin(i * 2.4) + _burst * 1.1) + Vector3.UP * (0.45 + 0.35 * (i % 4) + 0.08 * sin(_clock * 2.0 + i))
		free = free.lerp(global_position + Vector3(cos(i * 0.9), 0.0, sin(i * 0.9)) * (1.0 + 0.12 * i) + Vector3.UP * 0.08, _fallen)
		var pin := goal + way * 0.4 + Vector3.UP * 0.35
		var turn := Basis.from_euler(Vector3(lerpf(sin(_clock + i) * 0.5, PI * 0.5, _fallen), i * 1.7 + _clock * (1.0 - _fallen), 0.0))
		_shards[i].global_transform = Transform3D(turn.scaled(Vector3.ONE * (0.8 + 0.25 * (i % 3))), free.lerp(pin, _gather * _gather))


func _physics_process(delta: float) -> void:
	if not _trail or not _trail.is_ready() or health <= 0.0:
		return
	if not _model:
		_build()
		_show(_trail.rest, global_transform)
	_move_shards(delta)
	var hero: Vector3 = _trail.get_player().global_position
	if not fighting:
		_seen = _trail.tick
		if not main and (hero - _home.origin).length() < wake_radius:
			fighting = true
			fight_started.emit()
			if phase == 3:
				_call_twin()
		return
	_mode_time -= delta
	_bored += delta
	_read_strikes()
	match _mode:
		Mode.FOLLOW:
			_follow(delta)
			if _queued:
				_queued = false
				_plan_strikes(ACT_WARN)
			elif _bored > patience and not _known.is_empty() and _inside(hero) and not main:
				_plan_one(_known[-1], hero - _known[-1]["spot"], ACT_WARN)
		Mode.ACT:
			_act(delta)
		Mode.OPEN:
			_model.rotation.z = sin(_mode_time * 9.0) * 0.12
			if _mode_time <= 0.0:
				_set_mode(Mode.FOLLOW)
	_count_marks()


func _set_mode(mode: Mode, time := 0.0) -> void:
	_mode = mode
	_mode_time = time
	guard = Guard.DOWN if mode == Mode.OPEN else Guard.UP
	for look in _paints.slice(0, 3): # Плащ красный всегда
		look.set_shader_parameter("color", PALE if mode == Mode.OPEN else _color())


## Запоминаем приём героя. Свободна — повторит через delay, занята — сразу, как освободится
func _read_strikes() -> void:
	for strike: Dictionary in _trail.strikes:
		if strike["tick"] <= _seen or not _inside(strike["spot"]):
			continue
		_seen = strike["tick"]
		_known.append(strike)
		if _known.size() > 2:
			_known.pop_front()
		if _mode == Mode.FOLLOW:
			_plan_strikes(delay)
		else:
			_queued = true


func _plan_strikes(time: float) -> void:
	var both := phase == 2 and _known.size() > 1
	if both:
		_plan_one(_known[0], Vector3.ZERO, time)
	_plan_one(_known[-1], Vector3.ZERO, time + (PAIR_GAP if both else 0.0))


func _plan_one(strike: Dictionary, shift: Vector3, time: float) -> void:
	if _mode != Mode.ACT:
		_plan.clear()
		_missed = true
		_set_mode(Mode.ACT)
	_bored = 0.0
	_plan.append({"strike": strike, "shift": shift, "at": _trail.tick + int(time * Engine.physics_ticks_per_second)})
	_put_mark(strike["spot"] + shift, strike["radius"], time)


## Повторяет приём кадр в кадр: клип записан вместе с местом
func _act(delta: float) -> void:
	if _plan.is_empty():
		_set_mode(Mode.OPEN, open_time if _missed else 0.3)
		return
	var step: Dictionary = _plan[0]
	var clip: Array = step["strike"]["clip"]
	var index: int = _trail.tick - step["at"] + TRAIL.BEFORE
	var last: bool = index >= clip.size() - 1 or (_plan.size() > 1 and _trail.tick >= step["at"] + 4)
	var shot: Dictionary = clip[clampi(index, 0, clip.size() - 1)]
	var goal: Transform3D = shot["at"]
	goal.origin += step["shift"]
	var spot := goal.origin if index > 0 else global_position.move_toward(goal.origin, CATCH_UP * delta)
	if index > 0 and global_position.distance_to(goal.origin) > 1.0:
		spot = global_position.move_toward(goal.origin, CATCH_UP * 2.0 * delta)
	_show(shot, Transform3D(goal.basis, spot))
	if last and _trail.tick > step["at"]:
		_plan.pop_front()


func _hit(spot: Vector3, radius: float) -> bool:
	var caught := super(spot, radius)
	if caught:
		_missed = false
	var slam: bool = not _plan.is_empty() and _plan[0]["strike"]["kind"] in [&"Slam", &"Storm"]
	for crystal in get_tree().get_nodes_in_group(&"arena_crystals"):
		if (crystal.global_position - spot).length() < radius + 0.8:
			crystal.sing()
			if slam:
				_plan.clear()
				_set_mode(Mode.OPEN, stun_time)
				GameEvents.camera_shake_requested.emit(0.5, 0.3)
	var other: Node3D = main if main else _twin
	if is_instance_valid(other) and (other.global_position - spot).length() < radius + 0.3:
		other.hurt_by_shadow()
	return caught


func hurt_by_shadow() -> void:
	_plan.clear()
	for mark: Dictionary in _marks:
		mark["view"].queue_free()
	_marks.clear()
	_set_mode(Mode.OPEN, open_time)
	_lose(2.0)


func take_damage(amount: float, _force: Vector3, _heavy: bool = false) -> void:
	if fighting:
		_lose(amount * (1.0 if guard == Guard.DOWN else closed_part))


func _lose(amount: float) -> void:
	_flash()
	if main:
		main._lose(amount * 0.5)
		return
	if health <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	_hp.current_health = health
	if health > 0.0:
		_sound(_voice()[2], 2.0)
	if health <= 0.0:
		_finish()
	elif phase < 3 and health <= full_health * health_share_after(phase):
		phase += 1
		_reached = phase
		if phase == 3:
			_call_twin()


func _call_twin() -> void:
	_twin = StaticBody3D.new()
	_twin.set_script(get_script())
	_twin.main = self
	_twin.delay = 2.0
	_twin.arena = arena
	_twin.fighting = true
	get_parent().add_child(_twin)
	_twin.global_transform = _home.translated_local(Vector3.RIGHT * 3.0) # Рядом, а не внутри первой
	_twin._home = _twin.global_transform
	_twin.health = 1.0
	_twin._seen = _trail.tick


func vanish(time := 0.45) -> void:
	for eye in _eyes:
		eye.hide()
	super(time)


func _finish() -> void:
	is_cleared = true
	_reached = 1
	if is_instance_valid(_twin):
		_twin.vanish(0.6)
	if not persistent_id.is_empty():
		SaveManager.complete_persistent_id(PlayerData.visit_id(persistent_id))
	vanish(1.6)
	solved.emit()
