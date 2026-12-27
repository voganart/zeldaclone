extends State

var enemy: Enemy
var unreachable_timer: float = 0.0

# --- ОПТИМИЗАЦИЯ: Таймер для обновления пути ---
# Как часто враг будет пересчитывать путь до игрока (в секундах)
@export var path_update_interval: float = 0.15 
var update_path_timer: float = 0.0
@export var lose_track_time: float = 14.0 ## Сколько идёт к последнему месту, прежде чем начать искать там, где стоит
@export var arrive_distance: float = 1.6 ## Ближе к силуэту подходить незачем
@export var stuck_time: float = 1.5
var lost_sight_timer: float = 0.0
var stuck_timer: float = 0.0
# -----------------------------------------------

func enter() -> void:
	enemy = entity as Enemy
	enemy.nav_agent.max_speed = enemy.run_speed
	unreachable_timer = 0.0
	lost_sight_timer = 0.0
	stuck_timer = 0.0
	# Врага подняли по тревоге: где игрок, ему крикнули. Иначе помним место, где его видели
	if is_instance_valid(enemy.player) and (enemy.sees_player() or AIDirector.is_player_trail_cold()):
		AIDirector.report_player(enemy.player)
	enemy.set_combat_music(true)
	enemy.set_move_mode("chase")

	# --- ОПТИМИЗАЦИЯ: Немедленное обновление пути при входе в состояние ---
	# И ставим таймер на случайное значение, чтобы враги не обновляли путь одновременно
	enemy.nav_agent.target_position = AIDirector.last_seen_position
	update_path_timer = randf() * path_update_interval # Десинхронизация
	# --------------------------------------------------------------------

	# --- ЛОГИКА ИНДИКАТОРА АГРО ---
	var prev_name = ""
	# Проверяем, существует ли прошлое состояние (его может не быть при старте игры)
	if state_machine.previous_state:
		prev_name = state_machine.previous_state.name.to_lower()
	
	# Показываем "!" только если мы пришли из спокойных состояний
	# Если мы пришли из "attack" или "hit", значит мы уже в бою, и "!" показывать не надо
	if prev_name in ["patrol", "idle", "frustrated", "flee", "search"]:
		if enemy.has_node("AlertIndicator"):
			enemy.alert_indicator.play_aggro()
	# ------------------------------
			
func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return

	# Видим игрока — идём к нему; потеряли — идём туда, где его видели, и там ищем
	var sees: bool = enemy.sees_player()
	if sees:
		lost_sight_timer = 0.0
		stuck_timer = 0.0
		AIDirector.report_player(enemy.player)
	else:
		lost_sight_timer += delta
		stuck_timer = stuck_timer + delta if enemy.velocity.length() < 0.3 else 0.0
		if not AIDirector.is_player_in_sight():
			var gap: Vector3 = AIDirector.last_seen_position - enemy.global_position
			var arrived := Vector2(gap.x, gap.z).length() < arrive_distance and absf(gap.y) < 1.5
			if arrived:
				AIDirector.on_last_seen_checked()
			if arrived or lost_sight_timer > lose_track_time or stuck_timer > stuck_time:
				transitioned.emit(self, GameConstants.STATE_SEARCH)
				return

	# --- ОПТИМИЗАЦИЯ: Обновление пути по таймеру ---
	update_path_timer -= delta
	if update_path_timer <= 0.0:
		update_path_timer = path_update_interval + randf_range(-0.05, 0.05) # Добавляем "дрожание"
		enemy.nav_agent.target_position = AIDirector.last_seen_position
	# -----------------------------------------------

	if sees and not enemy.nav_agent.is_target_reachable():
		unreachable_timer += delta
		if unreachable_timer > 1.5:
			transitioned.emit(self, GameConstants.STATE_FRUSTRATED)
			return
	else:
		unreachable_timer = 0.0

	var dist = enemy.global_position.distance_to(enemy.player.global_position)
	if sees and dist <= AIDirector.SLOT_DISTANCE + 1.5 and not enemy.is_player_walled_off():
		transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE)
		return

	enemy.move_toward_path()
	
	# Умный поворот
	var next_path_pos = enemy.nav_agent.get_next_path_position()
	var dir_to_path = (next_path_pos - enemy.global_position).normalized()
	var dir_to_player = (enemy.player.global_position - enemy.global_position).normalized()
	var alignment = dir_to_path.dot(dir_to_player)
	
	if sees and alignment > 0.7:
		enemy.handle_rotation(delta, enemy.player.global_position)
	else:
		enemy.handle_rotation(delta)

	enemy.update_movement_animation(delta)

func exit() -> void:
	# При выходе можно не сбрасывать, следующий стейт (Patrol или CombatStance) сам поставит нужный режим.
	pass
