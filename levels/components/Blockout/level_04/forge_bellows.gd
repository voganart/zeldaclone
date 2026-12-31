@tool
extends StaticBody3D

## Меха: сперва стоят, запускает их удар сверху. Дальше сами набирают воздух, удар выжимает его в горн. Полные дают больше жара, поэтому бить надо в такт.
## Жар держится в зелёной зоне — загораются три лампы. Перегрел — пар, короткая пауза, лампы целы.

signal finished

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")
const FILL := 0.9 ## Полный вдох, с
const GAIN := 0.24
const COOL := 0.15 ## Остывание в секунду
const GREEN := Vector2(0.52, 0.82)
const LAMP_TIME := 2.0 ## Столько в зелёной зоне на одну лампу
const LAMPS := 3
const JAM := 1.6
const TALL := 3.2
const REACH := 3.4
const FULL_TOP := 1.5
const FLAT_TOP := 0.55
const SLAM := &"ground_slam"
const HELP := 7.0 ## Подсказка видна отсюда

@export var gauge_at := Vector3(2.6, 0, 0.6) ## Где столб с жаром

var heat := 0.35

var radius := 4.5 ## Удар сверху достаёт отсюда: зовёт его группа slam_seals
var _active := false
var _asleep := false
var _helped := false
var _air := 1.0
var _jam := 0.0
var _held := 0.0
var _lid: Node3D
var _folds: Array[MeshInstance3D] = []
var _gauge := Node3D.new()
var _level: MeshInstance3D
var _level_paint := KIT.paint(KIT.HOT, true)
var _green := KIT.paint(KIT.GOOD, true)
var _lamps: Array[StandardMaterial3D] = []
var _ready_ring: MeshInstance3D


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	var wood := KIT.paint(Color("#a9705c"))
	KIT.box(self, Vector3(2.0, 0.3, 2.6), wood, Vector3(0, 0.25, 0))
	KIT.tube(self, 0.32, 0.2, 1.4, KIT.paint(KIT.IRON), Vector3(0, 0.5, 1.8)).rotation.x = PI * 0.5
	for i in 4:
		_folds.append(KIT.box(self, Vector3(1.8 - i % 2 * 0.25, 0.3, 2.3), KIT.paint(Color("#c8505a") if i % 2 else Color("#e0707a"))))
	_lid = Node3D.new()
	add_child(_lid)
	KIT.box(_lid, Vector3(2.0, 0.24, 2.6), wood)
	KIT.box(_lid, Vector3(0.24, 0.24, 1.2), KIT.paint(KIT.IRON), Vector3(0, 0.1, -1.7))
	_ready_ring = KIT.ring(_lid, 0.7, 0.14, KIT.paint(KIT.GOOD, true), Vector3.UP * 0.2)
	KIT.solid(self, Vector3(2.0, 1.4, 2.6), Vector3(0, 0.7, 0))
	_build_gauge()
	_draw()
	set_physics_process(not Engine.is_editor_hint())


func _build_gauge() -> void:
	add_child(_gauge)
	_gauge.position = gauge_at
	KIT.box(_gauge, Vector3(1.0, TALL + 0.4, 0.2), KIT.paint(Color("#2c2a3c"), true), Vector3(0, 1.0 + TALL * 0.5, 0.1))
	KIT.box(_gauge, Vector3(0.94, TALL * (GREEN.y - GREEN.x), 0.1), _green, Vector3(0, 1.0 + TALL * (GREEN.x + GREEN.y) * 0.5, -0.02))
	_level = KIT.box(_gauge, Vector3(0.5, 1.0, 0.1), _level_paint)
	for i in LAMPS:
		var mat := KIT.paint(KIT.IRON, true)
		_lamps.append(mat)
		var bulb := SphereMesh.new()
		bulb.radius = 0.24
		bulb.height = 0.48
		KIT.part(_gauge, bulb, mat, Vector3((i - 1) * 0.6, 1.0 + TALL + 0.65, 0))


func set_active(on: bool) -> void:
	_active = on
	_gauge.visible = on
	_ready_ring.visible = on
	heat = 0.35
	_asleep = on and PlayerData.is_ability_unlocked(SLAM)
	if _asleep:
		_gauge.visible = false
		heat = 0.12
		add_to_group("slam_seals")


func on_ground_slam() -> void:
	if not _active or not _asleep:
		return
	_asleep = false
	remove_from_group("slam_seals")
	_gauge.visible = true
	heat = 0.45
	_air = 0.0
	AudioManager.play_sfx_3d(KIT.BLOW, global_position, true, 0.0)
	VfxPool.spawn_effect(KIT.DUST, global_position + Vector3.UP)
	GameEvents.camera_shake_requested.emit(0.25, 0.3)


# Пока стоят — как запустить, потом — как держать жар
func _help() -> void:
	var player := KIT.hero(self)
	var hud := get_tree().get_first_node_in_group("hud")
	if not player or not hud or not hud.get("tutorial_overlay"):
		return
	var near := _active and player.global_position.distance_to(global_position) < HELP
	if near:
		hud.tutorial_overlay.show_area_prompt(self, "first_attack", "forge_bellows_slam" if _asleep else "forge_bellows_beat")
	elif _helped:
		hud.tutorial_overlay.hide_area_prompt(self)
	_helped = near


func _physics_process(delta: float) -> void:
	_air = minf(_air + delta / FILL, 1.0)
	if _asleep and _active:
		var hero := KIT.hero(self) # Удар мечом с неба тоже годится
		if hero and hero.plunge_ability.phase == hero.plunge_ability.Phase.REST and hero.global_position.distance_to(global_position) < radius:
			on_ground_slam()
	elif _active:
		_blow(delta)
	if Engine.get_physics_frames() % 15 == 0:
		_help()
	_draw()
	var camera := get_viewport().get_camera_3d()
	if camera and _gauge.visible: # Столб лицом к камере
		var way := _gauge.global_position - camera.global_position
		_gauge.global_rotation = Vector3(0, atan2(way.x, way.z), 0)


func _blow(delta: float) -> void:
	_jam = maxf(_jam - delta, 0.0)
	heat = maxf(heat - COOL * delta * (3.0 if _jam > 0.0 else 1.0), 0.08)
	var player := KIT.hero(self)
	if player and _jam <= 0.0 and KIT.struck(player, global_position, REACH):
		heat += GAIN * _air * _air
		AudioManager.play_sfx_3d(KIT.BLOW, global_position, true, lerpf(-14.0, -2.0, _air))
		_air = 0.0
		if heat >= 1.0:
			_jam = JAM
			heat = 0.95
			VfxPool.spawn_effect(KIT.DUST, global_position + Vector3.UP)
			AudioManager.play_sfx_3d(KIT.HISS, global_position)
	if heat < GREEN.x or heat > GREEN.y:
		return
	var before := int(_held / LAMP_TIME)
	_held += delta
	if int(_held / LAMP_TIME) == before:
		return
	AudioManager.play_sfx_3d(KIT.CHIME, global_position)
	if before + 1 >= LAMPS:
		_active = false
		_help()
		finished.emit()


func _draw() -> void:
	var top := lerpf(FLAT_TOP, FULL_TOP, _air)
	_lid.position.y = top
	_lid.rotation.x = -0.12 * _air
	for i in _folds.size():
		_folds[i].position.y = lerpf(0.45, top - 0.15, (i + 0.5) / _folds.size())
		_folds[i].scale.y = (top - 0.5) / 1.2
	_ready_ring.scale = Vector3.ONE * (1.2 + sin(Time.get_ticks_msec() * 0.006) * 0.3 if _asleep else 1.0 if _air >= 1.0 else 0.4)
	_level.scale.y = maxf(heat * TALL, 0.02)
	_level.position = Vector3(0, 1.0 + heat * TALL * 0.5, -0.1)
	var good := heat >= GREEN.x and heat <= GREEN.y
	_level_paint.albedo_color = Color(0.75, 0.75, 0.8) if _jam > 0.0 else Color("#ffe04a") if good else Color("#ff4a3a") if heat > GREEN.y else KIT.HOT
	_green.albedo_color = KIT.GOOD if good else KIT.GOOD.darkened(0.35)
	for i in _lamps.size():
		_lamps[i].albedo_color = KIT.GOOD if _held >= (i + 1) * LAMP_TIME else KIT.IRON
