class_name RandomAudioPlayer3D
extends AudioStreamPlayer3D

const MIN_POLYPHONY: int = 4

@export var streams: Array[AudioStream]
@export var randomize_pitch: bool = true
@export var min_pitch: float = 0.9
@export var max_pitch: float = 1.1

var _randomizer: AudioStreamRandomizer
var _built_streams: Array[AudioStream] = []

func _ready() -> void:
	max_polyphony = maxi(max_polyphony, MIN_POLYPHONY)

func play_random():
	if streams.is_empty():
		# Если массив пуст, пробуем проиграть то, что назначено в stream
		if stream:
			_apply_pitch()
			play()
		return

	if _randomizer == null or _built_streams != streams:
		_build_randomizer()
	_apply_randomizer_pitch()
	play()

# Смена stream обрывает все голоса плеера, поэтому stream назначается один раз,
# а звук и питч для каждого голоса выбирает AudioStreamRandomizer (без повторов подряд)
func _build_randomizer() -> void:
	_randomizer = AudioStreamRandomizer.new()
	_randomizer.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for item in streams:
		if item:
			_randomizer.add_stream(-1, item)
	_built_streams = streams.duplicate()
	stream = _randomizer

func _apply_randomizer_pitch() -> void:
	if randomize_pitch and min_pitch > 0.0 and max_pitch >= min_pitch:
		# Рандомайзер берёт питч из [1/r, r], вместе с pitch_scale это даёт [min_pitch, max_pitch]
		pitch_scale = sqrt(min_pitch * max_pitch)
		_randomizer.random_pitch = sqrt(max_pitch / min_pitch)
	else:
		pitch_scale = 1.0
		_randomizer.random_pitch = 1.0

func _apply_pitch():
	if randomize_pitch:
		pitch_scale = randf_range(min_pitch, max_pitch)
	else:
		pitch_scale = 1.0
