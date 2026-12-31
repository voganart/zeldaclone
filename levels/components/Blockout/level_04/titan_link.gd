extends Node

## Связка с боссом: арена Титана лежит под лавой, пока сваи не вбиты; Титан побеждён — ворота к выходу опускаются.

@export var arena: Node3D
@export var gate: Node3D
@export var state := 3
@export var persistent_id: StringName


func _ready() -> void:
	arena.visible = false
	arena.process_mode = Node.PROCESS_MODE_DISABLED
	if arena.has_signal(&"finished"):
		arena.connect(&"finished", _open, CONNECT_ONE_SHOT)
	elif PlayerData.is_persistent_id_complete(PlayerData.visit_id(persistent_id)):
		_open()


func _process(_delta: float) -> void:
	var lake := get_tree().get_first_node_in_group(&"lava_lake")
	if lake and lake.state >= state:
		arena.visible = true
		if lake.level() < arena.global_position.y - 0.5:
			arena.process_mode = Node.PROCESS_MODE_INHERIT
			set_process(false)


func _open() -> void:
	var tween := create_tween()
	tween.tween_property(gate, "position:y", gate.position.y - gate.size.y - 0.3, 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
