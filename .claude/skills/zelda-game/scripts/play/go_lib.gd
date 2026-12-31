extends "lib.gd"
const P := preload("res://common/data/test_places.gd")
var d: Node; var data: Node
func go(l: int, pl: int, rank: int, hero: int, name: String) -> void:
	d.go_to_place(P.LEVELS[l], P.LEVELS[l]["places"][pl], rank, hero)
	var k := 0
	while (not root.get_node("SceneManager").is_transitioning() and k < 60): await physics_frame; k += 1
	while root.get_node("SceneManager").is_transitioning(): await physics_frame
	await frames(150)
	p = get_first_node_in_group("player")
	var boss := get_nodes_in_group("enemies").filter(func(e): return "phase" in e and "start_phase" in e)
	print("GO ", name, " ", current_scene.scene_file_path.get_file(), " pos ", p.global_position, " floor ", p.is_on_floor(), " echo ", data.echo_rank, " hp ", p.health_component.max_health, " upg ", data.upgrades, " cp ", data.active_checkpoint_id, " boss ", boss.map(func(e): return e.phase), " lent ", data._lent_abilities)
	await shot("go_" + name)
func begin() -> void:
	setup(); await frames(5); d = root.get_node("DebugTools"); data = root.get_node("PlayerData")
	root.get_node("SaveManager").start_new_game(); data.set_vabo(77); data.unlock_ability(&"roll_ability"); data.current_level_path = P.LEVEL_01
	change_scene_to_file("res://ui/menus/main_menu.tscn"); await frames(40)
