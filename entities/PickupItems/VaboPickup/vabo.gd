extends BasePickup

@export var amount: int = 1

# Вабо подряд звучат ступенями вверх, по одной ноте за раз: AudioManager.play_vabo()

var _placed_id: String = ""

func _ready():
	super._ready()

	# Расставленные на уровне Вабо (не из пула) подбираются один раз за заход
	if owner:
		_placed_id = str(get_path())
		add_to_group(PlayerData.GROUP_PLACED_VABO)
		if PlayerData.is_visit_spent() or PlayerData.is_pickup_collected(_placed_id):
			queue_free()

func get_placed_vabo() -> int:
	return amount

func _setup_audio_player():
	pass

func _apply_effect(_player):
	AudioManager.play_vabo()
	PlayerData.add_vabo(amount)
	PlayerData.mark_pickup_collected(_placed_id)
