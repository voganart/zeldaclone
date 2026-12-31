extends RefCounted

## Приёмы для дневника: значок, кнопки по порядку и что открывает. Тексты — move_<id> и move_<id>_about,
## у обычных умений свои: ability_<id>. «~» перед кнопкой — держать.

const ART := "res://assets/ui/diary/%s.png"
const HOLD := "~"

const MOVES: Dictionary[StringName, Dictionary] = {
	&"punch": {"icon": "fists", "keys": ["first_attack"], "need": &"punch"},
	&"3_hit_combo": {"icon": "fists", "keys": ["first_attack", "first_attack", "first_attack"], "need": &"3_hit_combo"},
	&"sneak": {"icon": "eye_closed", "keys": ["crouch", "first_attack"], "need": &"punch", "own": true},
	&"roll_ability": {"icon": "roll", "keys": ["run"], "need": &"roll_ability"},
	&"double_jump": {"icon": "double_jump", "keys": ["jump", "jump"], "need": &"double_jump"},
	&"air_dash": {"icon": "air_dash", "keys": ["jump", "jump", "run"], "need": &"air_dash"},
	&"glide": {"icon": "glide", "keys": ["jump", "~jump"], "need": &"glide"},
	&"ground_slam": {"icon": "ground_slam", "keys": ["jump", "jump", "first_attack"], "need": &"ground_slam"},
	&"sword": {"icon": "sword", "keys": ["swap_weapon", "first_attack"], "need": &"sword"},
	&"lunge": {"icon": "sword", "keys": ["run", "first_attack"], "need": &"sword", "own": true},
	&"plunge": {"icon": "plunge", "keys": ["jump", "~first_attack"], "need": &"sword", "upgrade": &"plunge", "own": true},
	&"lantern": {"icon": "lantern", "keys": ["lantern"], "need": &"lantern"},
	&"hammer": {"icon": "hammer", "keys": ["swap_weapon", "first_attack"], "need": &"hammer"},
	&"hammer_slam": {"icon": "hammer", "keys": ["jump", "jump", "first_attack"], "need": &"hammer", "own": true},
	&"yarn": {"icon": "yarn", "keys": ["swap_weapon", "first_attack"], "need": &"yarn"},
	&"yarn_storm": {"icon": "yarn_storm", "keys": ["jump", "jump", "first_attack"], "need": &"yarn", "own": true},
}


static func name_key(id: StringName) -> String:
	return "move_%s" % id if MOVES[id].has("own") else "ability_%s" % id


static func about_key(id: StringName) -> String:
	return "move_%s_about" % id if MOVES[id].has("own") else "ability_%s_hint" % id


static func is_known(id: StringName) -> bool:
	var move := MOVES[id]
	return PlayerData.is_ability_unlocked(move["need"]) and (not move.has("upgrade") or PlayerData.get_upgrade_level(move["upgrade"]) > 0)
