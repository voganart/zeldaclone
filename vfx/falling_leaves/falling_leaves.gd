extends GPUParticles3D

# Листья, падающие из кроны. Сцена лежит дочерним узлом в исходных сценах деревьев.
# Цвета берутся у листвы дерева-родителя; материал один на все деревья с той же листвой.

const LEAVES_PATH = "Crown/LeavesMultiMesh"
const CROWN_COLORS: Array[StringName] = [
	&"color_tint", &"leaf_shadow_color", &"spherical_center_color",
	&"spherical_outer_color", &"spherical_gradient_strength",
]

static var _materials: Dictionary = {}

func _ready() -> void:
	var leaves := get_parent().get_node_or_null(LEAVES_PATH) as MultiMeshInstance3D
	if not leaves:
		return
	var crown := leaves.material_override as ShaderMaterial
	if not crown:
		crown = leaves.multimesh.mesh.surface_get_material(0) as ShaderMaterial
	if crown:
		material_override = _get_material(crown)

## Дальность из пресета графики, 0 выключает эффект
func set_distance(distance: float) -> void:
	visible = distance > 0.0
	visibility_range_end = distance

func _get_material(crown: ShaderMaterial) -> ShaderMaterial:
	if not _materials.has(crown):
		var material: ShaderMaterial = draw_pass_1.surface_get_material(0).duplicate()
		for color in CROWN_COLORS:
			var value = crown.get_shader_parameter(color)
			if value != null:
				material.set_shader_parameter(color, value)
		_materials[crown] = material
	return _materials[crown]
