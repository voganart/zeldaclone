@tool
extends Node3D

## Слиток: подошёл — он над головой, ударили — упал рядом, утонул вместе с тобой — вернулся на место.

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")
const OVER := 2.1 ## Высота над полом, когда несёшь

var _holder: Node3D
var _home := Transform3D.IDENTITY
var _busy := 0.0
var _body: MeshInstance3D
var _paint := KIT.paint(Color("#b9c4dc"))
var _halo: MeshInstance3D
var _clock := 0.0


func _ready() -> void:
	_body = KIT.box(self, Vector3(1.1, 0.4, 0.5), _paint, Vector3.UP * 0.25)
	KIT.box(_body, Vector3(0.8, 0.12, 0.34), KIT.paint(Color("#e4ebf7")), Vector3.UP * 0.22)
	_halo = KIT.ring(self, 0.95, 0.1, KIT.paint(Color("#ffe04a"), true), Vector3.UP * 0.05)
	_home = global_transform
	set_physics_process(not Engine.is_editor_hint())


func can_take() -> bool:
	return visible and not _holder and _busy <= 0.0


func take(who: Node3D) -> void:
	_holder = who
	_halo.visible = false
	AudioManager.play_sfx_3d(KIT.CLANG[0], global_position, true, -6.0)


func fall(at: Vector3) -> void:
	_drop()
	var tween := create_tween()
	tween.tween_property(self, "global_position", at, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	AudioManager.play_sfx_3d(KIT.CLANG[1], at)


func go_home() -> void:
	_drop()
	global_transform = _home


func _drop() -> void:
	_holder = null
	_busy = 1.2
	_halo.visible = true


## Летит дугой в огонь, краснеет и пропадает
func melt(to: Vector3) -> void:
	_holder = null
	_busy = 99.0
	var from := global_position
	var tween := create_tween()
	tween.tween_method(func(part: float) -> void:
		global_position = from.lerp(to, part) + Vector3.UP * sin(part * PI) * 1.6
		_paint.albedo_color = Color("#b9c4dc").lerp(KIT.HOT, part), 0.0, 1.0, 0.7)
	await tween.finished
	visible = false
	VfxPool.spawn_effect(KIT.SPARKS, to)
	AudioManager.play_sfx_3d(KIT.HISS, to)


func _physics_process(delta: float) -> void:
	_clock += delta
	_busy = maxf(_busy - delta, 0.0)
	_halo.scale = Vector3.ONE * (1.0 + sin(_clock * 4.0) * 0.12)
	if _holder:
		global_position = global_position.lerp(_holder.global_position + Vector3.UP * OVER, minf(delta * 18.0, 1.0))
		rotation.y = lerp_angle(rotation.y, _holder.rotation.y, delta * 10.0)
