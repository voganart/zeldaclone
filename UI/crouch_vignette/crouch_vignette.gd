extends ColorRect

## Затемняет края экрана, пока игрок крадётся (и пока катится из приседа в присед).

const STRENGTH := 0.8
const TIME_IN := 0.35
const TIME_OUT := 0.25

var _amount := 0.0


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	var low := player != null and (player.is_crouching or player.crouch_after_roll)
	_amount = move_toward(_amount, 1.0 if low else 0.0, delta / (TIME_IN if low else TIME_OUT))
	visible = _amount > 0.0
	if visible:
		(material as ShaderMaterial).set_shader_parameter("amount", smoothstep(0.0, 1.0, _amount) * STRENGTH)
