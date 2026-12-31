@tool
extends StaticBody3D

## Наковальня: кольцо сжимается к зелёной метке, удар в этот миг мнёт заготовку. Шесть хороших — и это молот.
## Промах только звенит. Готовый молот всплывает над наковальней: подошёл — взял.

signal finished

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")
const PROP := preload("res://entities/player/hammer/HammerProp.tscn")
const HITS := 6
const REACH := 3.2
const SHRINK := 1.7 ## За столько кольцо сходится, с
const FAR := 3.0
const NEAR := 0.7
const WINDOW := 0.24 ## Насколько кольцо может не совпасть с меткой
const REST := 0.5
const TOP := 1.25
const TAKE := 3.0

var hits := 0

var _active := false
var _t := 0.0
var _hammer: Node3D
var _can_take := false
var _hot := KIT.paint(KIT.HOT, true)
var _ring_paint := KIT.paint(Color.WHITE, true)
var _mark_paint := KIT.paint(KIT.GOOD, true)
var _rings := Node3D.new()
var _ring: MeshInstance3D
var _head: MeshInstance3D
var _neck: MeshInstance3D
var _clock := 0.0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	var iron := KIT.paint(KIT.IRON)
	KIT.box(self, Vector3(1.3, 0.4, 1.0), iron, Vector3(0, 0.2, 0))
	KIT.box(self, Vector3(0.8, 0.5, 0.6), iron, Vector3(0, 0.6, 0))
	KIT.box(self, Vector3(2.0, 0.4, 0.9), KIT.paint(KIT.IRON.lightened(0.2)), Vector3(0, TOP - 0.2, 0))
	KIT.tube(self, 0.42, 0.05, 0.9, iron, Vector3(-1.4, TOP - 0.25, 0)).rotation.z = PI * 0.5
	KIT.solid(self, Vector3(2.0, TOP, 1.0), Vector3(0, TOP * 0.5, 0))
	_head = KIT.box(self, Vector3.ONE, _hot)
	_neck = KIT.tube(self, 0.09, 0.09, 1.0, _hot)
	_neck.rotation.z = PI * 0.5
	add_child(_rings)
	_rings.position.y = TOP + 0.35
	KIT.ring(_rings, 1.0, 0.16, _mark_paint)
	_ring = KIT.ring(_rings, 1.0, 0.12, _ring_paint)
	_shape_bar()
	set_active(Engine.is_editor_hint())
	set_physics_process(not Engine.is_editor_hint())


func set_active(on: bool) -> void:
	_active = on
	_rings.visible = on
	_head.visible = on
	_neck.visible = on


func clear() -> void:
	set_active(false)


# Брусок оседает в голову молота, а из неё вытягивается рукоять
func _shape_bar() -> void:
	var part := float(hits) / HITS
	var head := Vector3(1.7, 0.26, 0.34).lerp(Vector3(0.5, 0.52, 0.85), part)
	_head.scale = head
	_head.position = Vector3(0.45 * part, TOP + head.y * 0.5, 0)
	var neck := lerpf(0.05, 1.25, clampf((part - 0.3) / 0.7, 0.0, 1.0))
	_neck.scale = Vector3(1, neck, 1)
	_neck.position = Vector3(_head.position.x - head.x * 0.5 - neck * 0.5 + 0.05, TOP + 0.26, 0)


func _physics_process(delta: float) -> void:
	_clock += delta
	var player := KIT.hero(self)
	if not player:
		return
	if _hammer:
		_offer(player, delta)
	if not _active:
		return
	var near := player.global_position.distance_to(global_position) < REACH
	_hot.albedo_color = KIT.HOT.lerp(Color("#ffe39a"), 0.5 + 0.5 * sin(_clock * 5.0))
	_t += delta
	if _t < 0.0:
		return
	_ring.visible = true
	var size := lerpf(FAR, NEAR, _t / SHRINK)
	_ring.scale = Vector3(size, 1.0, size)
	_ring_paint.albedo_color = KIT.GOOD if absf(size - 1.0) < WINDOW else Color.WHITE
	if near and KIT.struck(player, global_position, REACH):
		_strike(absf(size - 1.0) < WINDOW)
	elif _t >= SHRINK:
		_t = -0.25


func _strike(good: bool) -> void:
	_t = -REST
	_ring.visible = false
	var spot := global_position + Vector3.UP * (TOP + 0.2)
	if not good:
		AudioManager.play_sfx_3d(KIT.CLANG.pick_random(), spot, true, -6.0)
		_blink(Color("#8a8fa6"))
		return
	hits += 1
	AudioManager.play_sfx_3d(KIT.THUD, spot)
	VfxPool.spawn_effect(KIT.SPARKS, spot)
	GameEvents.camera_shake_requested.emit(0.3, 0.12)
	_blink(Color.WHITE)
	_shape_bar()
	if hits == HITS:
		_active = false
		_rings.visible = false
		_make_hammer()


func _blink(color: Color) -> void:
	_mark_paint.albedo_color = color
	create_tween().tween_property(_mark_paint, "albedo_color", KIT.GOOD, 0.35)


func _make_hammer() -> void:
	await get_tree().create_timer(0.4).timeout
	var spot := global_position + Vector3.UP * (TOP + 0.4)
	VfxPool.spawn_effect(KIT.DUST, spot)
	AudioManager.play_sfx_3d(KIT.BOOM, spot)
	GameEvents.camera_shake_requested.emit(0.6, 0.3)
	_head.visible = false
	_neck.visible = false
	_hammer = PROP.instantiate()
	add_child(_hammer)
	_hammer.position = Vector3(0, TOP, 0)
	_hammer.scale = Vector3.ONE * 0.3
	var tween := create_tween().set_parallel()
	tween.tween_property(_hammer, "position:y", TOP + 0.7, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_hammer, "scale", Vector3.ONE * 1.3, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished
	_can_take = true


func _offer(player: Player, delta: float) -> void:
	_hammer.rotation.y += delta * 1.6
	if not _can_take or player.global_position.distance_to(global_position) > TAKE:
		return
	_can_take = false
	VfxPool.spawn_effect(7, _hammer.global_position)
	_hammer.queue_free()
	_hammer = null
	player.unlock_ability("hammer")
	finished.emit()
