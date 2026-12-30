extends Node

## Следы героя и врагов: отпечатки на земле и примятая трава. И то и другое со временем исчезает.

enum Kind { NONE = -1, BOOT, PAW, BLOB }

const TEXTURES: Array[Texture2D] = [
	preload("res://assets/vfx/footprints/boot.png"),
	preload("res://assets/vfx/footprints/paw.png"),
	preload("res://assets/vfx/footprints/blob.png"),
]
const BOOT_RIGHT := preload("res://assets/vfx/footprints/boot_right.png")
const SIZES: Array[Vector2] = [Vector2(0.22, 0.36), Vector2(0.44, 0.5), Vector2(0.75, 0.75)]
const STRIDES: Array[float] = [0.5, 0.65, 0.0] ## Слизень метит землю сам, когда приземляется: stamp()
const SPREADS: Array[float] = [0.11, 0.2, 0.0] ## На сколько след смещён от середины

const MAX_PRINTS := 180
const LIFE := 14.0
const FADE := 9.0 ## Последние секунды жизни след бледнеет
const OPACITY := 0.42
const MAX_DISTANCE_SQ := 32.0 * 32.0
const DECAL_LAYERS := 1 ## Герой и враги на втором слое: на них следы не ложатся

# Карта примятой травы бесшовная: клетка мира хранит время, до которого трава лежит
const MAP_CELLS := 256
const CELL := 0.25 ## Вместе с MAP_CELLS должно давать TRAIL_MAP_SIZE из grass.gdshaderinc
const GRASS_LIFE := 12.0
const MAP_UPDATE := 0.1

var _prints: Array[Decal] = []
var _born: Array[float] = []
var _grounds: Array[Node3D] = [] ## Платформа под следом, null — неподвижная земля
var _places: Array[Transform3D] = [] ## Место следа относительно платформы
var _next := 0
var _center := Vector3.ZERO
var _walkers: Dictionary[int, Dictionary] = {}
var _now := 0.0
var _map := Image.create_empty(MAP_CELLS, MAP_CELLS, false, Image.FORMAT_RF)
var _map_texture: ImageTexture
var _map_dirty := false
var _map_wait := 0.0


func _ready() -> void:
	_map_texture = ImageTexture.create_from_image(_map)
	RenderingServer.global_shader_parameter_set(&"trail_map", _map_texture)
	for i in MAX_PRINTS:
		var decal := Decal.new()
		decal.cull_mask = DECAL_LAYERS
		decal.upper_fade = 0.2
		decal.lower_fade = 0.2
		decal.normal_fade = 0.4
		decal.distance_fade_enabled = true
		decal.distance_fade_begin = 25.0
		decal.distance_fade_length = 8.0
		decal.visible = false
		decal.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(decal)
		_prints.append(decal)
		_born.append(-LIFE)
		_grounds.append(null)
		_places.append(Transform3D.IDENTITY)


func _process(delta: float) -> void:
	_now += delta
	RenderingServer.global_shader_parameter_set(&"trail_now", _now)
	for i in MAX_PRINTS:
		if _prints[i].visible:
			var left := LIFE - (_now - _born[i])
			_prints[i].visible = left > 0.0
			_prints[i].modulate.a = OPACITY * clampf(left / FADE, 0.0, 1.0)
			_ride(i)
	_map_wait -= delta
	if _map_dirty and _map_wait <= 0.0:
		_map_dirty = false
		_map_wait = MAP_UPDATE
		_map_texture.update(_map)


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not player:
		if not _walkers.is_empty():
			clear()
		return
	_center = player.global_position
	_track(player, _center)
	for enemy in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if enemy is CharacterBody3D:
			_track(enemy, _center)


## Один отпечаток под прыгающим врагом: каждый раз повёрнут и растянут по-своему
func stamp(body: CharacterBody3D, kind: Kind) -> void:
	if body.global_position.distance_squared_to(_center) > MAX_DISTANCE_SQ:
		return
	var ground := _ground_of(body, null)
	var normal := body.get_floor_normal() if body.is_on_floor() else Vector3.UP
	var forward := normal.cross(Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)).normalized()
	var scale: float = body.footprint_scale * randf_range(0.8, 1.1)
	_put_print(kind, body.global_position, forward, normal, scale, ground, Vector2(randf_range(0.8, 1.15), 1.0))
	if not ground:
		_press_grass(body.global_position, SIZES[kind].x * scale * 0.5 + 0.3)


## Платформа рассыпалась: следы на ней тоже
func wipe(ground: Node3D) -> void:
	for i in MAX_PRINTS:
		if _grounds[i] == ground:
			_prints[i].visible = false


## Новый уровень начинается без чужих следов
func clear() -> void:
	_walkers.clear()
	for decal in _prints:
		decal.visible = false
	_map.fill(Color(0, 0, 0))
	_map_dirty = true


func _track(body: CharacterBody3D, center: Vector3) -> void:
	var kind: int = body.get("footprint_kind") if "footprint_kind" in body else Kind.NONE
	if kind == Kind.NONE or kind == Kind.BLOB:
		return
	var at := body.global_position
	var walker: Dictionary = _walkers.get_or_add(body.get_instance_id(), {"at": at, "side": 1.0, "ground": null})
	if not body.is_on_floor() or at.distance_squared_to(center) > MAX_DISTANCE_SQ:
		return
	# Шаги меряем относительно платформы: если едет она, а не герой, следов нет
	var ground := _ground_of(body, walker["ground"] if is_instance_valid(walker["ground"]) else null)
	var local := ground.global_transform.affine_inverse() * at if ground else at
	if ground != walker["ground"]:
		walker["ground"] = ground
		walker["at"] = local
		return
	var scale: float = body.footprint_scale
	var move: Vector3 = local - walker["at"]
	if ground:
		move = ground.global_basis * move
	var normal := body.get_floor_normal()
	move -= normal * move.dot(normal)
	if move.length() < STRIDES[kind] * scale:
		return
	walker["at"] = local
	walker["side"] *= -1.0
	var forward := move.normalized()
	var place: Vector3 = at + normal.cross(forward) * SPREADS[kind] * scale * walker["side"]
	_put_print(kind, place, forward, normal, scale, ground)
	if kind == Kind.BOOT and walker["side"] < 0.0:
		_prints[_next - 1].texture_albedo = BOOT_RIGHT
	if not ground:
		_press_grass(place, SIZES[kind].x * scale * 0.5 + 0.3)


## Подвижная платформа под ногами. Стоящий на месте не сталкивается с полом заново: помним прежнюю
func _ground_of(body: CharacterBody3D, known: Node3D) -> Node3D:
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		if hit.get_normal().y > 0.7:
			return hit.get_collider() as AnimatableBody3D
	return known


## След едет вместе с платформой
func _ride(index: int) -> void:
	if _grounds[index] == null:
		return
	if not is_instance_valid(_grounds[index]):
		_prints[index].visible = false
		return
	_prints[index].global_transform = _grounds[index].get_global_transform_interpolated() * _places[index]


func _put_print(kind: int, place: Vector3, forward: Vector3, normal: Vector3, scale: float, ground: Node3D, stretch := Vector2.ONE) -> void:
	var decal := _prints[_next]
	var index := _next
	_born[_next] = _now
	_next = (_next + 1) % MAX_PRINTS
	decal.texture_albedo = TEXTURES[kind]
	decal.size = Vector3(SIZES[kind].x * scale * stretch.x, 0.5, SIZES[kind].y * scale * stretch.y)
	# Верх картинки у Decal смотрит на -Z
	decal.global_transform = Transform3D(Basis(normal.cross(-forward), normal, -forward), place)
	_grounds[index] = ground
	if ground:
		_places[index] = ground.global_transform.affine_inverse() * decal.global_transform
	decal.modulate.a = OPACITY
	decal.visible = true


func _press_grass(place: Vector3, radius: float) -> void:
	var until := Color(_now + GRASS_LIFE, 0.0, 0.0)
	var x := place.x / CELL - 0.5
	var y := place.z / CELL - 0.5
	var reach := radius / CELL
	for i in range(floori(x - reach), ceili(x + reach) + 1):
		for j in range(floori(y - reach), ceili(y + reach) + 1):
			if Vector2(i - x, j - y).length() <= reach:
				_map.set_pixel(posmod(i, MAP_CELLS), posmod(j, MAP_CELLS), until)
	_map_dirty = true
