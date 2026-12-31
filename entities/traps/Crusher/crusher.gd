@tool
extends "res://entities/traps/trap.gd"

## Пресс. Дрожит и мигает рамка — вот-вот ударит. Давит и врагов, разбивает их броню.
## Плита твёрдая, сверху шипы: ни сквозь неё, ни по ней не пройти. По бокам дороги — стенки wing, чтобы не обойти.
## Дорога идёт вдоль короткой стороны size.

const BLOCK := 1.4 ## Толщина плиты
const FALL := 0.15
const HOLD := 0.7
const RISE := 0.9
const WARNING := 0.7
const RATTLE := preload("res://assets/audio/sfx/water/stone_rattle.wav")
const IMPACT := preload("res://assets/audio/sfx/combat/slam_impact_02.wav")
const CALM := Color("#e8b93c")
const ALARM := Color("#e8433c")

@export var size := Vector2(3, 3)
@export var height := 4.0 ## Низ поднятой плиты
@export var period := 3.5
@export var delay := 0.0
@export var wing := Vector2(2.5, 2.5) ## Ширина стенок по бокам дороги; у квадратного пресса их нет
@export var wing_height := 9.0

const WALLS_LAYER := 64 ## Герой упирается, камера нет
const SPIKE := 0.55
const SHOVE := 9.0

var _block: Node3D
var _slab: AnimatableBody3D
var _came := 1.0 # С какой стороны дороги пришёл герой
var _under: Player # Герой под плитой: его ранит, но в пол не вдавливает
var _mark: StandardMaterial3D
var _phase := 0 # 0 ждёт, 1 замах, 2 падает, 3 лежит, 4 поднимается


func build() -> void:
	_mark = frame(size + Vector2(0.3, 0.3), CALM)
	var wide := maxf(size.x, size.y)
	var turn := node()
	turn.rotation.y = PI * 0.5 if size.y > size.x else 0.0
	var frame_body := StaticBody3D.new()
	frame_body.collision_layer = WALLS_LAYER
	frame_body.collision_mask = 0
	turn.add_child(frame_body)
	for side: int in [-1, 1]:
		_solid(frame_body, turn, Vector3(0.35, height + BLOCK + 0.6, 0.5), Color("#5d5488"), Vector3(side * (wide * 0.5 + 0.35), (height + BLOCK + 0.6) * 0.5, 0))
		var width := wing.x if side < 0 else wing.y
		if is_equal_approx(size.x, size.y) or width <= 0.0:
			continue
		var x := side * (wide * 0.5 + 0.52 + width * 0.5)
		_solid(frame_body, turn, Vector3(width, wing_height + 2.0, 0.7), Color("#4d4672"), Vector3(x, wing_height * 0.5 - 1.0, 0))
		var count := maxi(2, int(width / 0.7))
		for i in count:
			cylinder(0.2, 0.9, Color("#dfe6f2"), Vector3(x + ((i + 0.5) / count - 0.5) * width, wing_height + 0.45, 0), turn, 0.0)
	box(Vector3(wide + 1.1, 0.35, 0.6), Color("#7b6fa8"), Vector3(0, height + BLOCK + 0.75, 0), turn)
	_block = node(Vector3(0, height, 0))
	box(Vector3(size.x, BLOCK, size.y), Color("#8f86b8"), Vector3(0, BLOCK * 0.5, 0), _block)
	box(Vector3(size.x + 0.08, 0.28, size.y + 0.08), Color("#e8433c"), Vector3(0, 0.14, 0), _block)
	cylinder(0.22, 0.9, Color("#c9cfe0"), Vector3(0, BLOCK + 0.45, 0), _block)
	var nx := maxi(2, int(size.x / 0.8))
	var nz := maxi(2, int(size.y / 0.8))
	for i in nx:
		for k in nz:
			cylinder(0.17, SPIKE, Color("#dfe6f2"), Vector3(((i + 0.5) / nx - 0.5) * size.x, BLOCK + SPIKE * 0.5, ((k + 0.5) / nz - 0.5) * size.y), _block, 0.0)
	_slab = AnimatableBody3D.new()
	_slab.sync_to_physics = false
	_slab.collision_layer = WALLS_LAYER
	_slab.collision_mask = 0
	_block.add_child(_slab)
	_shape(_slab, Vector3(size.x, BLOCK, size.y), Vector3(0, BLOCK * 0.5, 0))


func _solid(body: CollisionObject3D, parent: Node3D, measure: Vector3, color: Color, pos: Vector3) -> void:
	box(measure, color, pos, parent)
	_shape(body, measure, pos)


func _shape(body: CollisionObject3D, measure: Vector3, pos: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = measure
	shape.position = pos
	body.add_child(shape)


func _over(at: Vector3, more: float) -> bool:
	return absf(at.x) < size.x * 0.5 + more and absf(at.z) < size.y * 0.5 + more


# Кого накрыло — тому плита не твёрдая, пока не выберется. Врагов она не толкает никогда
func _let_under(phase: int, low: float) -> void:
	if phase == 2:
		for body in targets():
			if body is Player:
				if not _under and _over(to_local(body.global_position), 0.35) and to_local(body.global_position).y < low + 0.3:
					_under = body
					_slab.add_collision_exception_with(body)
			else:
				_slab.add_collision_exception_with(body)
	elif _under and (not is_instance_valid(_under) or low > 2.0 or not _over(to_local(_under.global_position), 0.45)):
		if is_instance_valid(_under):
			_slab.remove_collision_exception_with(_under)
		_under = null


# На шипах сверху не постоять: скидывает назад по дороге
func _prick(low: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player or player == _under:
		return
	var at := to_local(player.global_position)
	var along := at.z if size.x >= size.y else at.x
	if not _over(at, 0.0):
		_came = signf(along + 0.001)
	if _over(at, 0.2) and at.y > low + BLOCK - 0.25 and at.y < low + BLOCK + SPIKE:
		var out := Vector3(0, 0, _came) if size.x >= size.y else Vector3(_came, 0, 0)
		hurt(player, global_basis * out, true)
		player.velocity = global_basis * out * SHOVE + Vector3.UP * 4.0 # И в перекате, и пока мигает после удара


func step(_delta: float) -> void:
	# Круг: замах, падение, лежит, подъём, ожидание
	var t := fposmod(_clock - delay, period)
	var phase := 0
	var low := height
	var shake := 0.0
	if t < WARNING:
		phase = 1
		shake = sin(_clock * 55.0) * 0.07
	elif t < WARNING + FALL:
		phase = 2
		low = height * (1.0 - pow((t - WARNING) / FALL, 2.0))
	elif t < WARNING + FALL + HOLD:
		phase = 3
		low = 0.0
	elif t < WARNING + FALL + HOLD + RISE:
		phase = 4
		low = height * (t - WARNING - FALL - HOLD) / RISE
	if phase != _phase:
		_phase = phase
		if phase == 1:
			sfx(RATTLE, _block.global_position, -6.0)
		elif phase == 3:
			sfx(IMPACT, global_position, -2.0)
	_let_under(phase, low)
	_block.position = Vector3(shake, low, 0)
	_prick(low)
	_mark.albedo_color = ALARM if phase in [2, 3] or (phase == 1 and fposmod(_clock, 0.2) < 0.12) else CALM
	if not phase in [2, 3]:
		return
	for body in targets():
		var at := to_local(body.global_position)
		if absf(at.x) > size.x * 0.5 + 0.2 or absf(at.z) > size.y * 0.5 + 0.2 or at.y < -0.8 or at.y > low + 0.3 or low > 1.8:
			continue
		var out := global_basis * Vector3(at.x, 0, at.z + 0.01)
		if body.has_method("armor_left") and body.armor_left() > 0:
			while body.armor_left() > 0: # Все горшки разом, как о стену
				body.crash(out.normalized())
			_safe[body.get_instance_id()] = _clock + COOLDOWN
		else:
			hurt(body, out, true, 6.0)
