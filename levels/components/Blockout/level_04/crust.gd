@tool
extends StaticBody3D

## Остывшая корка поперёк прохода. Молот раскалывает её за три удара, всё остальное только высекает искры.
## Перед ней (+Z) крутится знак молота: видно, чего не хватает.

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")
const PROP := preload("res://entities/player/hammer/HammerProp.tscn")
const HITS := 3

@export var size := Vector3(7, 5, 1.6)
@export var persistent_id: StringName
@export var state := 99 ## При такой ступени лавы корки уже нет

var _left := HITS
var _hot := KIT.paint(KIT.HOT, true)
var _lumps: Array[MeshInstance3D] = []
var _sign: Node3D
var _shape: CollisionShape3D
var _clock := 0.0


func _ready() -> void:
	collision_layer = 8 | 16
	collision_mask = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var dark := KIT.paint(Color("#4b4152"))
	KIT.box(self, Vector3(size.x * 0.84, size.y * 0.8, size.z * 0.5), _hot, Vector3(0, size.y * 0.4, 0))
	var across := int(size.x / 1.5)
	var rows := int(size.y / 1.25)
	for x in across:
		for y in rows:
			var lump := SphereMesh.new()
			lump.radius = 0.92
			lump.height = 1.7
			lump.radial_segments = 6
			lump.rings = 3
			var aside := (x + 0.5 + (0.25 if y % 2 else -0.15) + rng.randf_range(-0.12, 0.12)) / across
			var at := Vector3((aside - 0.5) * size.x * 0.92, (y + 0.4 + rng.randf_range(-0.1, 0.1)) / rows * size.y, rng.randf_range(-0.2, 0.2))
			var view := KIT.part(self, lump, dark, at)
			view.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
			view.scale = Vector3.ONE * rng.randf_range(0.95, 1.3)
			_lumps.append(view)
	_sign = PROP.instantiate()
	add_child(_sign)
	_sign.position = Vector3(0, 2.8, size.z * 0.5 + 1.2)
	_sign.scale = Vector3.ONE * 1.4
	_shape = KIT.solid(self, size, Vector3(0, size.y * 0.5, 0))
	if Engine.is_editor_hint():
		set_process(false)
		return
	if PlayerData.is_persistent_id_complete(PlayerData.visit_id(persistent_id)):
		queue_free()


func _process(delta: float) -> void:
	_clock += delta
	_sign.rotation.y = _clock * 1.2
	var lake := get_tree().get_first_node_in_group(&"lava_lake")
	if lake and lake.state >= state:
		queue_free()


func take_damage(_amount: float, _knockback: Vector3 = Vector3.ZERO, _is_heavy: bool = false) -> void:
	if _left <= 0:
		return
	var player := KIT.hero(self)
	var spot := player.global_position.lerp(global_position, 0.4)
	spot.y = player.global_position.y + 1.0
	VfxPool.spawn_effect(KIT.SPARKS, spot)
	if PlayerData.held_weapon() != &"hammer":
		AudioManager.play_sfx_3d(KIT.CLANG.pick_random(), spot)
		var hint := create_tween()
		hint.tween_property(_sign, "scale", Vector3.ONE * 2.0, 0.1)
		hint.tween_property(_sign, "scale", Vector3.ONE * 1.4, 0.3)
		return
	_left -= 1
	AudioManager.play_sfx_3d(KIT.CRUMBLE, spot)
	for i in _lumps.size():
		if i % HITS == _left and _lumps[i].visible:
			_lumps[i].visible = false
			VfxPool.spawn_effect(KIT.DUST, _lumps[i].global_position)
	if _left == 0:
		_break()


func _break() -> void:
	AudioManager.play_sfx_3d(KIT.BOOM, global_position)
	GameEvents.camera_shake_requested.emit(0.7, 0.35)
	_shape.set_deferred(&"disabled", true)
	SaveManager.complete_persistent_id(PlayerData.visit_id(persistent_id))
	queue_free()
