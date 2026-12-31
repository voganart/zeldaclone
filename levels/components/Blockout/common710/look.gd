extends RefCounted

## Простые формы для заглушек: краска, коробка, круглая метка удара, подпись.


static func paint(color: Color, glow := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material


static func add(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	mesh.material = material
	node.mesh = mesh
	node.position = at
	parent.add_child(node)
	return node


static func box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return add(parent, mesh, at, material)


static func capsule(parent: Node3D, height: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = height * 0.2
	mesh.height = height
	return add(parent, mesh, at, material)


## Метка удара на полу: лежит там, куда ударят, и больше не двигается
static func ring(parent: Node3D, radius: float, at: Vector3) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.04
	var node := add(parent, mesh, Vector3.ZERO, paint(Color(1.0, 0.2, 0.15, 0.45), 0.6))
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.global_position = at + Vector3.UP * 0.05
	return node


static func solid(parent: CollisionObject3D, size: Vector3, at: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.position = at
	parent.add_child(shape)
