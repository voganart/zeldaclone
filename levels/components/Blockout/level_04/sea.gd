@tool
extends MeshInstance3D

## Светящаяся гладь под островами: только вид, упавшего возвращает сама бездна.

@export var size := Vector2(200, 200)
@export var color := Color(1.0, 0.35, 0.08)
@export var glow := 1.0


func _ready() -> void:
	var plane := PlaneMesh.new()
	plane.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.emission_enabled = true
	paint.emission = color
	paint.emission_energy_multiplier = glow
	plane.material = paint
	mesh = plane
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
