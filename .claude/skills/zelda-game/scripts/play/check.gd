extends SceneTree
func _initialize() -> void:
	_go.call_deferred()
func _go() -> void:
	var n := 0; var bad := 0
	var dirs := ["res://common", "res://entities", "res://levels", "res://ui", "res://vfx"]
	while dirs.size():
		var d: String = dirs.pop_back()
		for s in DirAccess.get_directories_at(d): dirs.append(d + "/" + s)
		for f in DirAccess.get_files_at(d):
			if f.get_extension() in ["gd", "tscn", "gdshader"]:
				n += 1
				var r = load(d + "/" + f)
				if r == null or (r is GDScript and not r.can_instantiate() and not r.is_abstract()): bad += 1; print("BAD ", d + "/" + f)
	print("checked ", n, " bad ", bad); quit()
