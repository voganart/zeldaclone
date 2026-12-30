extends MeshInstance3D

## Клич вожака: кольцо расходится по земле от его ног

const RADIUS := 7.0
const TIME := 0.9

var _tween: Tween


func _init() -> void:
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position.y = 0.15
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ring := TorusMesh.new()
	ring.inner_radius = 0.9
	ring.outer_radius = 1.0
	ring.rings = 40
	ring.ring_segments = 3
	mesh = ring
	material_override = material


func play(color: Color) -> void:
	if _tween:
		_tween.kill()
	visible = true
	scale = Vector3.ONE * 0.5
	material_override.albedo_color = Color(color, 0.9)
	_tween = create_tween().set_parallel()
	_tween.tween_property(self, "scale", Vector3(RADIUS, 1.0, RADIUS), TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(material_override, "albedo_color:a", 0.0, TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(hide)
