extends SceneTree

## Снимает позы Boy_wake_up из игры в JSON, чтобы разложить их по контроллерам рига (hero_wake_up.py).
## Запуск: godot --headless --path . --script tools/blender/wake_up_dump.gd -- <куда.json>

const CLIP := "res://entities/player/animations/boy_wake_up.res"


func _initialize() -> void:
	var hero: Node = load("res://assets/models/characters/character.glb").instantiate()
	root.add_child(hero)
	await process_frame # до первого кадра скелет отдаёт позу покоя
	var skeleton: Skeleton3D = hero.find_children("*", "Skeleton3D", true, false)[0]
	var clip: Animation = load(CLIP)
	var out := {"times": [], "rest": {}, "poses": []}
	for bone in skeleton.get_bone_count():
		out.rest[skeleton.get_bone_name(bone)] = _pack(skeleton.get_bone_global_rest(bone))
	for key in clip.track_get_key_count(0):
		var time := clip.track_get_key_time(0, key)
		skeleton.reset_bone_poses()
		for track in clip.get_track_count():
			var bone := skeleton.find_bone(clip.track_get_path(track).get_concatenated_subnames())
			if clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
				skeleton.set_bone_pose_position(bone, clip.position_track_interpolate(track, time))
			else:
				skeleton.set_bone_pose_rotation(bone, clip.rotation_track_interpolate(track, time))
		skeleton.force_update_all_bone_transforms()
		var pose := {}
		for bone in skeleton.get_bone_count():
			pose[skeleton.get_bone_name(bone)] = _pack(skeleton.get_bone_global_pose(bone))
		out.times.append(time)
		out.poses.append(pose)
	FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE).store_string(JSON.stringify(out))
	print("DUMP ", out.times, " голова ", out.poses.map(func(pose): return snappedf(pose["head.x"][7], 0.01)))
	quit()


func _pack(t: Transform3D) -> Array:
	return [t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
		t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z]
