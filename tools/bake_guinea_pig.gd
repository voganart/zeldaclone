extends SceneTree

## Собирает entities/npc/guinea_pig/guinea_pig.tscn из guinea_pig.glb: скелет, четыре вида шерсти, обводка,
## анимации (guinea_pig_anims.res), материалы окрасок.
##   godot --headless --path . -s tools/bake_guinea_pig.gd

const OUTLINE := preload("res://common/utils/smooth_outline.gd")
const D := "res://assets/models/characters/guinea_pig/"
const E := "res://entities/npc/guinea_pig/"
const LOOPS: Array[StringName] = [&"idle", &"walk", &"run", &"sniff", &"dig"]


func _initialize() -> void:
	for coat: String in ["belt", "choco", "silver", "rose", "gold", "curly"]:
		var path := E + "coat_%s.tres" % coat
		if ResourceLoader.exists(path): # настройки автора не затираем
			continue
		var material: ShaderMaterial = load("res://entities/enemies/windhive/windhive_monster_palette.tres").duplicate()
		material.set_shader_parameter("albedo_texture", load(D + "coat_%s.png" % coat))
		material.set_shader_parameter("gradient_strength", 0.45)
		ResourceSaver.save(material, path)

	var root := Node3D.new()
	root.name = "GuineaPig"
	var model := Node3D.new()
	model.name = "Model"
	root.add_child(model)
	model.owner = root
	var source: Node = load(D + "guinea_pig.glb").instantiate()
	var skeleton: Skeleton3D = source.find_children("*", "Skeleton3D", true, false)[0]
	var parts: Dictionary[String, MeshInstance3D] = {}
	for raw: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		parts[String(raw.name).to_lower()] = raw
	var rig := Skeleton3D.new()
	rig.name = "Skeleton3D"
	for bone in skeleton.get_bone_count():
		rig.add_bone(skeleton.get_bone_name(bone))
		rig.set_bone_parent(bone, skeleton.get_bone_parent(bone))
		rig.set_bone_rest(bone, skeleton.get_bone_rest(bone))
	rig.reset_bone_poses()
	model.add_child(rig)
	rig.owner = root
	for shape: String in ["Smooth", "Tuft", "Long", "Curl"]:
		var raw := parts[shape.to_lower()]
		var arrays := raw.mesh.surface_get_arrays(0)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var part := _part(root, rig, shape, mesh, D + shape + ".res", raw.skin, NodePath(".."))
		part.visible = shape == "Smooth"
		var line := _part(root, part, "Outline", _outline(raw.mesh, arrays), D + shape + "_outline.res", raw.skin, NodePath("../.."))
		line.material_override = OUTLINE.OUTLINE
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var from: AnimationPlayer = source.find_children("*", "AnimationPlayer", true, false)[0]
	var library := AnimationLibrary.new()
	for title in from.get_animation_list():
		var clip: Animation = from.get_animation(title).duplicate(true)
		for track in clip.get_track_count():
			clip.track_set_path(track, "Model/Skeleton3D:" + clip.track_get_path(track).get_concatenated_subnames())
		clip.loop_mode = Animation.LOOP_LINEAR if title in LOOPS else Animation.LOOP_NONE
		library.add_animation(title, clip)
	ResourceSaver.save(library, D + "guinea_pig_anims.res")
	library.take_over_path(D + "guinea_pig_anims.res")
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	player.add_animation_library(&"", library)
	player.playback_default_blend_time = 0.2
	root.add_child(player)
	player.owner = root
	source.free()
	root.set_script(load(E + "guinea_pig.gd"))
	var scene := PackedScene.new()
	scene.pack(root)
	print("PIG SCENE ", error_string(ResourceSaver.save(scene, E + "guinea_pig.tscn")))
	root.free()
	quit()


func _part(root_node: Node, parent: Node, title: String, mesh: ArrayMesh, path: String, skin: Skin, rig: NodePath) -> MeshInstance3D:
	ResourceSaver.save(mesh, path)
	mesh.take_over_path(path)
	var view := MeshInstance3D.new()
	view.name = title
	view.mesh = mesh
	view.skin = skin
	view.skeleton = rig
	view.layers = 2 # Characters, как у героя
	parent.add_child(view)
	view.owner = root_node
	return view


## Обводка гнётся вместе с телом: к сглаженной копии добавлены кости и веса
func _outline(mesh: Mesh, arrays: Array) -> ArrayMesh:
	var out := OUTLINE.build(mesh).surface_get_arrays(0)
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		bones.append_array(arrays[Mesh.ARRAY_BONES].slice(i * 4, i * 4 + 4))
		weights.append_array(arrays[Mesh.ARRAY_WEIGHTS].slice(i * 4, i * 4 + 4))
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return result
