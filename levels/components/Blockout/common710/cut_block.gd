@tool
extends "res://levels/components/Blockout/block.gd"

## Кубик, который растворяется перед героем и под roof_cut.gd: стены, крыши, колонны.

const CUT_GRID := preload("res://levels/components/Blockout/common710/cut_grid.gdshader")

@export var gable := false: ## Двускатная крыша, конёк вдоль Z
	set(value):
		gable = value
		_build()
@export var glow := 0.0:
	set(value):
		glow = value
		_build()

static var _paints: Dictionary[String, ShaderMaterial] = {}


func _build() -> void:
	super()
	if not is_node_ready():
		return
	if gable:
		var prism := PrismMesh.new()
		prism.size = size
		$Mesh.mesh = prism
		$Shape.shape = prism.create_convex_shape()
	var key := "%s %s" % [color, glow]
	if not _paints.has(key):
		var paint := ShaderMaterial.new()
		paint.shader = CUT_GRID
		paint.set_shader_parameter("color", color)
		paint.set_shader_parameter("glow", glow)
		_paints[key] = paint
	$Mesh.mesh.material = _paints[key]
