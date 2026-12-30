extends "res://entities/enemies/windhive/enemy_windhive_base.gd"

## Жёлудь: вблизи боксирует, издалека прячется под шляпку и катится по прямой.
## Ходит, ищет и держит строй, как старые враги; числа — на узлах StateMachine/Attack, Roll и Crash.

const WALK_CLIP_SPEED := 1.6 # При такой скорости ноги в клипе walk не скользят, м/с
const CLANG := 6
const OWN_WAY: Array[String] = ["roll", "crash"] # Здесь скорость ведёт состояние, а не навигация

@onready var roll: State = $StateMachine/Roll


func _physics_process(delta: float) -> void:
	super(delta)
	if is_knocked_back or hurt_lock_timer > 0.0 or pending_death or not state_name() in ["chase", "combatstance"]:
		return
	if not state_machine.states["combatstance"].engaging and roll.wants_to_roll(self) and AIDirector.request_attack_token(self):
		state_machine.change_state("roll")


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if not state_name() in OWN_WAY:
		super(safe_velocity)


func trigger_hit_oneshot() -> void:
	if not state_name() in OWN_WAY:
		super()


func update_movement_animation(_delta: float, _is_turning_in_place: bool = false) -> void:
	if is_knocked_back or hurt_lock_timer > 0.0 or not state_name() in ["idle", "patrol", "chase", "search", "frustrated", "combatstance", "evade"]:
		return
	var local := global_basis.inverse() * velocity
	var speed := Vector2(local.x, local.z).length()
	if speed > 0.25:
		var pace := clampf(speed / WALK_CLIP_SPEED, 0.6, 2.4)
		play_loop(&"walk", pace if local.z > -0.2 else -pace)
	elif anim_player.current_animation != &"hit":
		play_loop(&"idle")


## Закрытый шар держит удар спереди. Удар с неба отбивает его, как мяч
func take_damage(amount: float, knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	if is_dead() or state_name() != "roll" or not roll.is_ball():
		super(amount, knockback_force, is_heavy_attack)
		return
	if roll.is_deflected():
		return
	var from_sky: bool = is_heavy_attack and is_instance_valid(player) and player.ground_slam_ability.is_recovering
	if from_sky:
		$HitFlash.flash()
		sfx_heavy_hit.play_random()
		roll.deflect(flat(global_position - player.global_position))
	elif is_instance_valid(player) and roll.faces(player.global_position):
		sfx_flesh_hit.play_random()
		VfxPool.spawn_effect(CLANG, global_position + Vector3.UP * 0.6 + roll.heading * 0.6)
	elif amount >= health_component.current_health:
		super(amount, knockback_force, is_heavy_attack)
	else: # Сбоку и сзади ранит, но не останавливает
		$HitFlash.flash()
		sfx_flesh_hit.play_random()
		health_component.take_damage(amount)
