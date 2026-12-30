extends "res://levels/test_level/ai_test_arena.gd"

## Полигон испытания: гонка колец и меч в камне. Всё открыто, кроме меча.

@export var test_hearts := 5 ## Поставь 4, чтобы увидеть отказ у камня


func _ready() -> void:
	SaveManager.writes_blocked = true
	PlayerData.max_health = test_hearts
	super._ready()
	PlayerData.set_ability_unlocked(&"sword", false)
