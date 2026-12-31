extends SceneTree
var OUT: String = get_script().resource_path.get_base_dir() + "/" ## Снимки ложатся рядом со скриптом
var p
var keep := false
func _initialize() -> void: _run.call_deferred()
func _run() -> void: pass
func frames(n: int) -> void:
	for i in n: await physics_frame
func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + name + ".png")
func steer(dir: Vector3) -> void:
	for a in ["left", "right", "up", "down"]: Input.action_release(a)
	if dir.length() < 0.05: return
	var b: Basis = root.get_camera_3d().global_basis; var f := -b.z; f.y = 0; f = f.normalized(); var r := b.x; r.y = 0; r = r.normalized()
	var x := dir.dot(r); var y := dir.dot(f)
	Input.action_press("right" if x > 0 else "left", absf(x)); Input.action_press("up" if y > 0 else "down", absf(y))
func stop() -> void:
	for a in ["left", "right", "up", "down", "run", "jump", "first_attack", "interact"]: Input.action_release(a)
func tap(a: String) -> void:
	Input.action_release(a); await physics_frame; Input.action_press(a); await frames(2); Input.action_release(a)
func flat(v: Vector3) -> Vector3: return Vector3(v.x, 0, v.z)
func setup() -> void:
	root.get_node("SaveManager").save_path = "user://agent_test_save%d.json" % OS.get_process_id(); root.get_node("GameSettings").settings_path = "user://agent_test_settings%d.cfg" % OS.get_process_id(); root.get_node("GraphicsManager").settings_path = "user://agent_test_settings%d.cfg" % OS.get_process_id(); TranslationServer.set_locale("ru")
func level() -> void:
	while current_scene == null or get_first_node_in_group("player") == null: await physics_frame
	var wk = current_scene.get_node_or_null("WakeUpCutscene")
	if wk:
		while wk.should_play(): await physics_frame
		await frames(2)
		while wk._screen.visible:
			if wk._tween: wk._finish_early()
			await physics_frame
	var fp = current_scene.get_node_or_null("FirstPunch")
	if fp and not keep: fp.queue_free(); root.get_node("PlayerData").set_ability_unlocked(&"punch", true)
	await frames(40); p = get_first_node_in_group("player")
func put(v: Vector3) -> void:
	stop(); p.global_position = v; p.velocity = Vector3.ZERO; await frames(12)
func finish() -> void:
	stop()
	for f in ["agent_test_save%d.json" % OS.get_process_id(), "agent_test_settings%d.cfg" % OS.get_process_id()]: DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))
	quit()
func ground(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, -10, z), Vector3(x, -40, z), 8 | 64 | 16); var r: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(q)
	return r.position.y if r else -999.0
func edge(x: float, from: float, dir: float) -> float:
	var z := from
	while ground(x, z) > -21.6 and absf(z - from) < 30.0: z += dir * 0.1
	return z - dir * 0.1
# Прыжок к цели с земли: kind 0 — обычный, 1 — двойной, 2 — двойной + рывок, 3 — ещё и бонусный прыжок
func leap(target: Vector3, edge_z: float, kind: int) -> void:
	Input.action_press("run"); var k := 0
	while p.global_position.z < edge_z and k < 150: steer(flat(target - p.global_position).normalized()); await physics_frame; k += 1
	await tap("jump")
	if kind >= 1:
		for i in 20: steer(flat(target - p.global_position).normalized()); await physics_frame
		await tap("jump")
	if kind >= 2: await frames(18); await tap("run")
	if kind >= 3: await frames(16); await tap("jump")
	k = 0
	while k < 220 and (k < 8 or not p.is_on_floor()) and not p.is_respawning:
		var to := flat(target - p.global_position); steer(to.normalized() if to.length() > 0.5 else Vector3.ZERO); await physics_frame; k += 1
	stop()
