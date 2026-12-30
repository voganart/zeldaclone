extends "lib.gd"
## Общее для проверок новой карты
const LVL := "res://levels/Level_01.tscn"
func open_level(wait_player := true) -> void:
	setup(); change_scene_to_file(LVL); await level()
	for m in current_scene.get_node("Meetings").get_children(): if m is Marker3D == false and not keep: m.queue_free()
	await frames(10)
func hud(v: bool) -> void:
	for n in ["PlayerHUD", "DebugOverlay"]: current_scene.get_node(n).visible = v
func view(from: Vector3, to: Vector3, n: String, fov := 50.0) -> void:
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = fov; cam.far = 900; cam.cull_mask = 983039; cam.look_at_from_position(from, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.FORWARD); cam.make_current(); await frames(14); await shot(n); cam.queue_free(); await frames(2)
