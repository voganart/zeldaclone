class_name KeeperVoice
extends AudioStreamPlayer3D

## Голос Хранителя: «пу-пу-пу» вместо слов. Слогов столько же, сколько гласных в реплике.
## Работает и на паузе: в открытой лавке он тоже говорит.

signal syllable

const VOWELS := "аеёиоуыэюяaeiouy"
const STEP := 0.125 ## Секунд на слог
const PAUSE := 0.17 ## Добавка на знаке препинания
const MAX_SYLLABLES := 13 ## Длинные реплики не дочитывает
const SYLLABLES: Array[AudioStream] = [
	preload("res://assets/audio/sfx/keeper/keeper_pu.wav"), preload("res://assets/audio/sfx/keeper/keeper_pu.wav"),
	preload("res://assets/audio/sfx/keeper/keeper_pu.wav"), preload("res://assets/audio/sfx/keeper/keeper_po.wav"),
	preload("res://assets/audio/sfx/keeper/keeper_tu.wav"), preload("res://assets/audio/sfx/keeper/keeper_tu.wav"),
	preload("res://assets/audio/sfx/keeper/keeper_bo.wav"), preload("res://assets/audio/sfx/keeper/keeper_mu.wav"),
	preload("res://assets/audio/sfx/keeper/keeper_du.wav"), preload("res://assets/audio/sfx/keeper/keeper_pa.wav"),
]
const HUM := preload("res://assets/audio/sfx/keeper/keeper_hm.wav")

var _queue: Array[Dictionary] = [] # stream, pitch, wait
var _wait := 0.0
var _last: AudioStream


func speak(text: String) -> void:
	_queue.clear()
	var question := text.contains("?")
	for letter in text.to_lower():
		if VOWELS.contains(letter):
			if _queue.size() == MAX_SYLLABLES:
				break
			_queue.append({"stream": _pick(), "pitch": 1.0, "wait": STEP * randf_range(0.85, 1.15)})
		elif ".,:;?!".contains(letter) and not _queue.is_empty():
			_queue.back()["wait"] = STEP + PAUSE
	if _queue.is_empty():
		return
	if randf() < 0.3:
		_queue.push_front({"stream": HUM, "pitch": 1.0, "wait": 0.34})
	# Мелодия фразы: к концу голос садится, в вопросе — взлетает
	var last := _queue.size() - 1
	for i in _queue.size():
		var way := float(i) / maxi(last, 1)
		_queue[i]["pitch"] = lerpf(1.12, 0.9, way) * randf_range(0.93, 1.08)
	if question:
		_queue[last]["pitch"] = 1.35
	_wait = 0.0


func _process(delta: float) -> void:
	if _queue.is_empty():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	var next: Dictionary = _queue.pop_front()
	_wait = next["wait"]
	stream = next["stream"]
	pitch_scale = next["pitch"]
	play()
	syllable.emit()


func _pick() -> AudioStream:
	var stream_: AudioStream = SYLLABLES.pick_random()
	if stream_ == _last:
		stream_ = SYLLABLES.pick_random()
	_last = stream_
	return stream_
