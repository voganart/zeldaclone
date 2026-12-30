extends SceneTree

## Сохраняет голову Тико из hero_head.glb (tools/blender/gen_hero_face.py) в ресурсы, которые стоят в character.tscn.
## Запуск: godot --headless --path . --script tools/hero_head_bake.gd

const DIR := "res://assets/models/characters/"


func _initialize() -> void:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	document.append_from_file(DIR + "hero_head.glb", state)
	var scene := document.generate_scene(state)
	var head := scene.find_child("Hero_head", true, false) as MeshInstance3D
	head.mesh.surface_set_material(0, null)
	print("mesh ", ResourceSaver.save(head.mesh, DIR + "hero_head_mesh.res", ResourceSaver.FLAG_COMPRESS), " skin ", ResourceSaver.save(head.skin, DIR + "hero_head_skin.res"))
	for i in head.skin.get_bind_count():
		if head.skin.get_bind_name(i) in [&"head.x", &"root.x"] or i < 2:
			print(i, " ", head.skin.get_bind_name(i), " ", head.skin.get_bind_bone(i))
	scene.free()
	quit()
