extends Node3D

## Ковка молота. Три этапа: три слитка в горн, жар мехами, шесть ударов по заготовке. После каждого — волна врагов.
## Этап начинается сам, над нужным предметом качается стрелка. Ошибка ничего не отнимает: пробуй ещё.
## Законченное сохраняется. Молот уже есть — кузница спокойна. Корень стоит у жерла горна, -Z — в цех.

signal finished

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")
const PORTAL := preload("res://entities/enemies/spawners/EnemyPortal.tscn")
const RUNT := preload("res://entities/enemies/enemy_gogo_runt.tscn")
const GOGO := preload("res://entities/enemies/enemy.tscn")
const ARMORED := preload("res://entities/enemies/garden/enemy_armored_gogolaec.tscn")
const BUBULAEC := preload("res://entities/enemies/garden/enemy_bubulaec.tscn")
const WAVES := {
	1: [RUNT, RUNT, GOGO, RUNT, RUNT],
	3: [RUNT, BUBULAEC, RUNT, RUNT, GOGO, RUNT, RUNT],
	5: [ARMORED, RUNT, ARMORED, RUNT, RUNT, ARMORED],
}
const IRON := 0
const BELLOWS := 2
const ANVIL := 4
const DONE := 6
const PICK := 1.7
const POUR := 4.2 ## Донёс до горна ближе — слиток сам летит в огонь
const PAUSE := 1.2

@export var persistent_id: StringName = &"level_04_forge"
@export var at_once := 4 ## Сколько врагов сразу
@export var spots: PackedVector3Array = [] ## Где открываются порталы, от корня
@export var wake := 24.0 ## Недобитая прошлая волна начинается, когда герой подошёл

var step := -1
var foes_left := 0

var _queue: Array = []
var _alive := 0
var _carried: Node3D
var _fire: MeshInstance3D
var _light := OmniLight3D.new()
var _arrow: MeshInstance3D
var _clock := 0.0
var _heat := 0.25
var _player: Player
var _iron_in := 0
var _waiting := false

@onready var _ingots: Array[Node] = $Ingots.get_children()
@onready var _bellows: Node3D = $Bellows
@onready var _anvil: Node3D = $Anvil


func _ready() -> void:
	_fire = KIT.tube(self, 1.3, 0.1, 2.4, KIT.paint(KIT.HOT, true), Vector3(0, 1.4, -0.3))
	KIT.tube(_fire, 0.7, 0.05, 1.5, KIT.paint(Color("#ffe39a"), true), Vector3(0, -0.45, -0.75))
	_light.light_color = KIT.HOT
	_light.omni_range = 16.0
	_light.position = Vector3(0, 2.0, -1.5)
	add_child(_light)
	_arrow = KIT.tube(self, 0.0, 0.42, 0.8, KIT.paint(Color("#ffe04a"), true))
	_bellows.finished.connect(_finish_step)
	_anvil.finished.connect(_finish_step)
	var saved := 0
	while saved < DONE and PlayerData.is_persistent_id_complete(_id(saved)):
		saved += 1
	if PlayerData.is_ability_unlocked(&"hammer"):
		saved = DONE
	if saved > IRON:
		for ingot in _ingots:
			ingot.visible = false
	_go(saved, true)


func _id(value: int) -> StringName:
	return PlayerData.visit_id(StringName("%s_%d" % [persistent_id, value]))


func _go(value: int, from_save := false) -> void:
	step = value
	_heat = [0.25, 0.4, 0.4, 0.9, 1.0, 0.9, 0.5][step]
	_bellows.set_active(step == BELLOWS)
	_anvil.set_active(step == ANVIL)
	if step == DONE:
		_anvil.clear()
		if not from_save:
			finished.emit()
	elif WAVES.has(step):
		_waiting = from_save
		if not from_save:
			_start_wave()


func _finish_step() -> void:
	SaveManager.complete_persistent_id(_id(step))
	GameEvents.camera_shake_requested.emit(0.35, 0.4)
	_go(step + 1)


func _physics_process(delta: float) -> void:
	if not _player:
		_player = KIT.hero(self)
		return
	_clock += delta
	if _waiting and _player.global_position.distance_to(global_position) < wake:
		_waiting = false
		_start_wave()
	if step == IRON:
		_carry()
	var heat: float = _bellows.heat if step == BELLOWS else _heat
	var flicker := 1.0 + sin(_clock * 13.0) * 0.06 + sin(_clock * 7.3) * 0.05
	_fire.scale = _fire.scale.lerp(Vector3(0.7 + heat * 0.5, 0.35 + heat * 1.1, 0.7 + heat * 0.5) * flicker, 0.2)
	_fire.position.y = 0.2 + 1.2 * _fire.scale.y
	_light.light_energy = 1.0 + heat * 4.0
	_point()


# ----------------------------------------------------------------------------
# Железо
# ----------------------------------------------------------------------------
func _carry() -> void:
	if not _carried:
		for ingot in _ingots:
			if ingot.can_take() and ingot.global_position.distance_to(_player.global_position) < PICK:
				_carried = ingot
				ingot.take(_player)
				break
		return
	if _player.is_respawning:
		_carried.go_home()
		_carried = null
	elif _player.is_knockbacked: # Ударили — выронил
		_carried.fall(_player.global_position)
		_carried = null
	elif _player.global_position.distance_to(global_position) < POUR:
		var ingot := _carried
		_carried = null
		await ingot.melt(global_position + Vector3.UP * 1.2)
		_iron_in += 1
		_heat += 0.12
		if _iron_in == _ingots.size():
			_finish_step()


# ----------------------------------------------------------------------------
# Волны
# ----------------------------------------------------------------------------
func _start_wave() -> void:
	_queue = WAVES[step].duplicate()
	for i in PlayerData.echo_rank * 2:
		_queue.append(RUNT)
	foes_left = _queue.size()
	_alive = 0
	await get_tree().create_timer(PAUSE).timeout
	_spawn_more()


func _spawn_more() -> void:
	while _alive < at_once and not _queue.is_empty():
		_alive += 1
		var portal := PORTAL.instantiate()
		portal.enemy_scene = _queue.pop_front()
		add_child(portal)
		portal.global_position = _free_spot()
		portal.enemy_spawned.connect(_on_spawned)
		portal.spawn()
		await get_tree().create_timer(0.6).timeout
		if not is_inside_tree():
			return


## Не под носом у героя
func _free_spot() -> Vector3:
	var far: Array[Vector3] = []
	for spot in spots:
		if to_global(spot).distance_to(_player.global_position) > 5.0:
			far.append(to_global(spot))
	return far.pick_random() if not far.is_empty() else to_global(spots[0])


func _on_spawned(enemy: Node3D) -> void:
	enemy.died.connect(_on_died, CONNECT_ONE_SHOT)
	if enemy.has_method(&"hear_alert"):
		enemy.hear_alert(_player)


func _on_died() -> void:
	_alive -= 1
	foes_left -= 1
	if foes_left == 0:
		await get_tree().create_timer(PAUSE).timeout
		_finish_step()
	else:
		_spawn_more()


# ----------------------------------------------------------------------------
# Стрелка над тем, что делать сейчас
# ----------------------------------------------------------------------------
func _point() -> void:
	var target := Vector3.INF
	match step:
		IRON:
			target = global_position + Vector3.UP * 4.0
			if not _carried:
				var near := INF
				for ingot in _ingots:
					var far: float = ingot.global_position.distance_to(_player.global_position)
					if ingot.visible and far < near:
						near = far
						target = ingot.global_position + Vector3.UP * 1.8
		BELLOWS:
			target = _bellows.global_position + Vector3.UP * 3.0
		ANVIL:
			target = _anvil.global_position + Vector3.UP * 4.2
	_arrow.visible = target != Vector3.INF
	if _arrow.visible:
		_arrow.global_position = target + Vector3.UP * sin(_clock * 4.0) * 0.2
