extends RefCounted

## «Эхо уровня»: на повторном проходе к каждому врагу приходит своя толпа Жакамч.
## Мелочь бьют одним ударом сверху, поэтому с каждым Эхом он нужнее.

const RUNT := preload("res://entities/enemies/enemy_gogo_runt.tscn")
const LEVEL_ZONE := preload("res://levels/components/EnemyZone/enemy_zone.gd")
const RADIUS := Vector2(1.6, 3.2)
const MAX_STEP := 1.0 ## Дальше этого точка уже не на той же земле


static func populate(level: Node) -> void:
	var rank: int = PlayerData.echo_rank
	if rank <= 0:
		return
	var zones := level.find_children("*", "", true, false).filter(
		func(node: Node) -> bool: return node.get_script() == LEVEL_ZONE)
	var map: RID = level.get_world_3d().navigation_map
	var hosts := level.get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES).filter(
		func(enemy: Node) -> bool: return enemy is Enemy and enemy.elite_chance > 0.0 or enemy.scene_file_path == RUNT.resource_path)
	for i in hosts.size():
		var host: Enemy = hosts[i]
		if host.is_queued_for_deletion():
			continue
		# Эхо I — новый враг через одного, II — к каждому, III — ещё и через одного второй
		var count := floori(rank * 0.5) + (rank % 2 if i % 2 == 0 else 0)
		var zone: Node = null
		for candidate in zones:
			if host in candidate.enemies:
				zone = candidate
		for j in count:
			_spawn_near(host, zone, map, float(i + j) * 2.4)


static func _spawn_near(host: Enemy, zone: Node, map: RID, angle: float) -> void:
	for attempt in 6:
		var turn := angle + attempt * TAU / 6.0
		var wanted := host.global_position + Vector3(cos(turn), 0.0, sin(turn)) * randf_range(RADIUS.x, RADIUS.y)
		var place := NavigationServer3D.map_get_closest_point(map, wanted)
		if Vector2(place.x - wanted.x, place.z - wanted.z).length() > MAX_STEP or absf(place.y - host.global_position.y) > MAX_STEP:
			continue
		var runt: Enemy = RUNT.instantiate()
		host.get_parent().add_child(runt)
		runt.global_position = place + Vector3.UP * 0.2
		runt.rotation.y = randf() * TAU
		if zone:
			zone.add_enemy(runt)
		else:
			runt.patrol_zone = host.patrol_zone
			runt.vision_component.watch_area = host.vision_component.watch_area
		return
