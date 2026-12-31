@tool
extends "res://entities/traps/trap.gd"

## Лава, кислота или ледяная вода. Ранит и возвращает героя на твёрдое, как бездна. Врагов топит.

const SPLASH := preload("res://assets/audio/sfx/water/splash_02.wav")
const COLORS := {
	"lava": [Color("#f26a28"), Color("#ffc23c")],
	"acid": [Color("#8fd83c"), Color("#d8f46a")],
	"ice_water": [Color("#4ab4e8"), Color("#c8eefc")],
}

@export var size := Vector2(6, 6)
@export_enum("lava", "acid", "ice_water") var kind := "lava"

var _bubbles: Array[MeshInstance3D] = []
var _dry := Vector3.INF ## Последнее твёрдое место вне лужи


func build() -> void:
	var colors: Array = COLORS[kind]
	var top := box(Vector3(size.x, 0.04, size.y), colors[0], Vector3(0, 0.01, 0))
	top.material_override = paint(colors[0], true)
	frame(size + Vector2(0.4, 0.4), Color("#4a4468"), Vector3.ZERO, 0.3)
	_bubbles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in clampi(int(size.x * size.y / 3.0), 4, 40):
		var at := Vector3(rng.randf_range(-0.45, 0.45) * size.x, 0.03, rng.randf_range(-0.45, 0.45) * size.y)
		var bubble := ball(rng.randf_range(0.12, 0.28), colors[1], at)
		bubble.material_override = paint(colors[1], true)
		_bubbles.append(bubble)


func step(_delta: float) -> void:
	for i in _bubbles.size():
		var k := fposmod(_clock * 0.5 + i * 0.37, 1.0)
		_bubbles[i].scale = Vector3(k, k * 0.6, k)
	for body in targets():
		var at := to_local(body.global_position)
		if body is Player:
			_catch(body, at)
		elif _inside(at):
			_drown(body)


func _inside(at: Vector3, margin := 0.0) -> bool:
	return absf(at.x) < size.x * 0.5 + margin and absf(at.z) < size.y * 0.5 + margin and at.y < 0.25 and at.y > -4.0


func _catch(player: Player, at: Vector3) -> void:
	if player.is_respawning or player.is_in_water or player.in_cutscene:
		return
	if not _inside(at):
		if player.is_on_floor() and not _inside(at, 0.8):
			_dry = player.global_position
		return
	sfx(SPLASH, player.global_position, -4.0)
	VfxPool.spawn_effect(13, player.global_position)
	# Выйти из переката: лужа не бездна для неуязвимых
	player.state_machine.change_state(GameConstants.STATE_AIR)
	# Точку внутри лужи (пол под ней) не берём
	if _dry != Vector3.INF and _inside(to_local(player.last_safe_global_position), 0.8):
		player.last_safe_platform = null
		player.last_safe_global_position = _dry
	player._handle_fall_respawn(true)


func _drown(enemy: Node3D) -> void:
	sfx(SPLASH, enemy.global_position, -8.0)
	enemy.is_knocked_back = false
	enemy.take_damage(enemy.health_component.get_max_health() * 10.0, Vector3.ZERO)
	get_tree().create_timer(1.0).timeout.connect(func() -> void:
		if is_instance_valid(enemy):
			enemy.queue_free())
