@tool
extends "res://entities/traps/trap.gd"

## Гриб-чихун. Наступил или пробежал рядом — надувается и чихает: враги вокруг бегут на шум.

const NEAR := 1.4 ## Бегущий мимо
const STEP_ON := 0.7 ## Наступивший, даже шагом
const REST := 4.0
const INHALE := preload("res://assets/audio/sfx/enemies/blower_inhale.wav")
const SNEEZE := preload("res://assets/audio/sfx/enemies/blower_deflate.wav")

@export var radius := 10.0 ## Как далеко слышно

var _cap: Node3D
var _cloud: MeshInstance3D
var _ring: MeshInstance3D
var _started := -1.0
var _sneezed := false


func build() -> void:
	cylinder(0.22, 0.45, Color("#f4ecd8"), Vector3(0, 0.22, 0), null, 0.16)
	_cap = node(Vector3(0, 0.45, 0))
	ball(0.55, Color("#e0539a"), Vector3.ZERO, _cap).scale.y = 0.6
	for i in 5:
		var at := Vector3(0.34, 0.24, 0).rotated(Vector3.UP, i * TAU / 5.0)
		ball(0.09, Color("#fff4c8"), at, _cap)
	ball(0.1, Color("#fff4c8"), Vector3(0, 0.33, 0), _cap)
	var zone := TorusMesh.new()
	zone.inner_radius = NEAR - 0.07
	zone.outer_radius = NEAR
	zone.rings = 32
	zone.ring_segments = 3
	part(zone, paint(Color("#e0539a", 0.55), true), Vector3(0, 0.02, 0)).scale.y = 0.2
	_cloud = ball(1.0, Color.WHITE, Vector3(0, 0.9, 0))
	_cloud.material_override = paint(Color("#ffe27a", 0.45), true)
	_cloud.visible = false
	# Волна показывает, докуда слышно
	var wave := TorusMesh.new()
	wave.inner_radius = 0.96
	wave.outer_radius = 1.0
	wave.rings = 48
	wave.ring_segments = 3
	_ring = part(wave, paint(Color("#ffe27a", 0.7), true), Vector3(0, 0.1, 0))
	_ring.visible = false


func step(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if _started < 0.0:
		if not player:
			return
		var at := to_local(player.global_position)
		var flat := Vector2(at.x, at.z).length()
		var running := Vector2(player.velocity.x, player.velocity.z).length() > player.base_speed * 1.1
		if absf(at.y) < 0.8 and (flat < STEP_ON or (flat < NEAR and running)):
			_started = _clock
			_sneezed = false
			sfx(INHALE, global_position, -4.0)
		return
	var since := _clock - _started
	if since < WARN: # Надувается
		_cap.scale = Vector3.ONE * (1.0 + since / WARN * 0.6)
		_cap.position.x = sin(_clock * 45.0) * 0.05
		return
	if not _sneezed:
		_sneezed = true
		_sneeze(player)
	var k := clampf((since - WARN) / 0.8, 0.0, 1.0)
	_cap.position.x = 0.0
	_cap.scale = Vector3.ONE * lerpf(0.7, 1.0, clampf((since - WARN) / REST * 2.0, 0.0, 1.0))
	_cloud.visible = k < 1.0
	_cloud.scale = Vector3.ONE * (0.4 + k * 1.6)
	_ring.visible = k < 1.0
	_ring.scale = Vector3(radius * k + 0.5, 1.0, radius * k + 0.5)
	if since > WARN + REST:
		_started = -1.0


func _sneeze(player: Player) -> void:
	sfx(SNEEZE, global_position, 0.0)
	if not player:
		return
	for enemy in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if enemy is Enemy and not enemy.is_dead() and enemy.global_position.distance_to(global_position) <= radius:
			enemy.hear_alert(player)
