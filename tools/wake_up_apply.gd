extends SceneTree

## Собирает boy_wake_up.res из кадров, снятых в Blender (tools/blender/hero_wake_up.py export).
## Запуск: godot --headless --path . --script tools/wake_up_apply.gd -- frames.json [куда.res]

const OUT := "res://entities/player/animations/boy_wake_up.res"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var hero: Node = load("res://assets/models/characters/character.glb").instantiate()
	root.add_child(hero)
	var skeleton: Skeleton3D = hero.find_children("*", "Skeleton3D", true, false)[0]
	var out := Animation.new()
	out.step = 1.0 / data.fps
	out.length = (data.frames.size() - 1) / float(data.fps)
	for bone in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(bone)
		var parent := skeleton.get_bone_parent(bone)
		var path := "root/%s:%s" % [skeleton.name, bone_name]
		var rotation := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(rotation, path)
		var position := out.add_track(Animation.TYPE_POSITION_3D)
		out.track_set_path(position, path)
		for i in data.frames.size():
			var pose := _unpack(data.frames[i][bone_name])
			if parent >= 0:
				pose = _unpack(data.frames[i][skeleton.get_bone_name(parent)]).affine_inverse() * pose
			out.rotation_track_insert_key(rotation, i / float(data.fps), pose.basis.get_rotation_quaternion())
			out.position_track_insert_key(position, i / float(data.fps), pose.origin)
	out.optimize()
	var path := args[1] if args.size() > 1 else OUT
	print("WAKE ", error_string(ResourceSaver.save(out, path)), " длина ", out.length, " дорожек ", out.get_track_count())
	quit()


func _unpack(a: Array) -> Transform3D:
	return Transform3D(Vector3(a[0], a[4], a[8]), Vector3(a[1], a[5], a[9]), Vector3(a[2], a[6], a[10]), Vector3(a[3], a[7], a[11])).orthonormalized()
