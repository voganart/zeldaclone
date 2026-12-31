extends "res://entities/enemies/boss/titan/titan_ember.gd"

## Ледышка: родня уголька Титана, только из снега. Не ранит, толкает из-за укрытия под сосульки.

const ICE := Color("#8fd6f4")


func _ready() -> void:
	super()
	add_to_group(&"keeper_imps")
	for view: MeshInstance3D in _view.get_children():
		if view.material_override != _paint:
			view.material_override = SHAPES.paint(Color("#24405e") if view.mesh is BoxMesh else Color("#e6faff"), true)


func _physics_process(delta: float) -> void:
	super(delta)
	_paint.albedo_color = ICE.lerp(Color.WHITE, _time / windup_time if _state == Mode.WINDUP else 0.0)
