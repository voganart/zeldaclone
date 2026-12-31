@tool
extends MeshInstance3D

## Озеро лавы: дышит между отливом и приливом, а шлюз роняет его на ступень ниже и открывает путь.
## Перед приливом светлеет и рокочет, столбы tide_post.gd мигают. Упал — вернёшься на последнее сухое место.

signal dropped(state: int)

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")
const SHADER := preload("res://levels/components/Blockout/level_04/lava.gdshader")
const SPLASH := preload("res://assets/audio/sfx/water/splash_02.wav")
const WARN := 2.5 ## Столько рокочет до подъёма, с
const SINK := 0.2

@export var levels: PackedVector2Array = [Vector2(-11, -9)] ## Отлив и прилив каждой ступени
@export var drops: Array[StringName] = [] ## Что должно быть пройдено, чтобы лава ушла на следующую ступень
@export var radius := 96.0
@export var low_time := 12.0
@export var high_time := 4.0
@export var rate := 1.4 ## Скорость прилива, м/с
@export var drop_rate := 4.0

var state := 0

var _y := 0.0
var _clock := 0.0
var _phase := 0 # 0 отлив, 1 предупреждение, 2 прилив
var _dry := Vector3.INF
var _placed := false
var _hidden := {} ## Враги нижних витков, пока над ними лава
var _fresh := {} ## Враги, которых уже видели над лавой: эти тонут
var _paint := ShaderMaterial.new()


func _ready() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.02
	disc.radial_segments = 64
	disc.rings = 1
	_paint.shader = SHADER
	disc.material = _paint
	mesh = disc
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	global_position.y = levels[0].x
	_y = levels[0].x
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	add_to_group(&"lava_lake")
	for i in drops.size():
		if PlayerData.is_persistent_id_complete(PlayerData.visit_id(drops[i])):
			_set_state(i + 1)


func level() -> float:
	return _y


func high() -> float:
	return levels[state].y


func is_warning() -> bool:
	return _phase == 1


## Шлюз открыт: лава уходит ниже
func drop(id: StringName) -> void:
	SaveManager.complete_persistent_id(PlayerData.visit_id(id))
	if drops.find(id) + 1 <= state:
		return
	_set_state(drops.find(id) + 1, false)
	AudioManager.play_sfx_3d(KIT.CRUMBLE, KIT.hero(self).global_position, false, 2.0)
	GameEvents.camera_shake_requested.emit(0.5, 1.2)


func _set_state(value: int, at_once := true) -> void:
	state = maxi(state, value)
	_clock = 0.0
	_phase = 0
	if at_once:
		_y = levels[state].x
	dropped.emit(state)


func _physics_process(delta: float) -> void:
	var player := KIT.hero(self)
	if not player:
		return
	if not _placed: # Появился ниже лавы (точка сохранения, место из F10) — значит, шлюзы уже открыты
		_placed = true
		while state < levels.size() - 1 and player.global_position.y < levels[state].y - 0.3:
			_set_state(state + 1)
	_breathe(delta, player)
	global_position.y = _y
	_burn(player)


func _breathe(delta: float, player: Player) -> void:
	_clock += delta
	var tide := levels[state]
	var t := fposmod(_clock, low_time + high_time)
	var phase := 2 if t >= low_time else 1 if t > low_time - WARN else 0
	if phase != _phase:
		_phase = phase
		if phase > 0 and absf(player.global_position.y - tide.y) < 5.0:
			AudioManager.play_sfx_3d(KIT.RATTLE if phase == 1 else KIT.CRUMBLE, player.global_position, false, -8.0)
	var goal := tide.y if phase == 2 else tide.x
	_y = move_toward(_y, goal, (drop_rate if _y > tide.y + 0.1 else rate) * delta)
	var heat := 0.5 + 0.5 * sin(_clock * 9.0) if phase == 1 else 1.0 if phase == 2 else 0.0
	_paint.set_shader_parameter("heat", lerpf(_paint.get_shader_parameter("heat") if _paint.get_shader_parameter("heat") != null else 0.0, heat, 0.15))


func _burn(player: Player) -> void:
	for enemy in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if enemy is not Enemy or enemy.is_dead():
			continue
		var is_under: bool = enemy.global_position.y < _y - SINK
		if _hidden.has(enemy): # Ждал под лавой, пока её не спустили
			if not is_under:
				_hidden.erase(enemy)
				_show(enemy, true)
		elif is_under and enemy.can_process():
			if _fresh.has(enemy):
				_drown(enemy)
			else:
				_hidden[enemy] = true
				_show(enemy, false)
		elif not is_under:
			_fresh[enemy] = true
	if player.is_respawning or player.in_cutscene:
		return
	if player.global_position.y > _y - SINK:
		if player.is_on_floor() and player.last_safe_global_position.y > high() + 0.1:
			_dry = player.last_safe_global_position
		return
	AudioManager.play_sfx_3d(SPLASH, player.global_position)
	VfxPool.spawn_effect(13, player.global_position)
	player.state_machine.change_state(GameConstants.STATE_AIR)
	if _dry != Vector3.INF:
		player.last_safe_platform = null
		player.last_safe_global_position = _dry
	player._handle_fall_respawn(true)


func _show(enemy: Enemy, on: bool) -> void:
	enemy.visible = on
	enemy.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _drown(enemy: Enemy) -> void:
	VfxPool.spawn_effect(13, enemy.global_position)
	enemy.is_knocked_back = false
	enemy.take_damage(enemy.health_component.get_max_health() * 10.0, Vector3.ZERO)
	get_tree().create_timer(1.0).timeout.connect(func() -> void:
		if is_instance_valid(enemy):
			enemy.queue_free())
