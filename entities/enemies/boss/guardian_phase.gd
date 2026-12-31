extends Resource

## Одна фаза Древнего Стража. Файлы phases/phase_1..3.tres крутятся в инспекторе
## или на полигоне панелью F9 — числа одни и те же.

@export_range(4.0, 60.0, 1.0) var health := 15.0 ## Здоровье фазы; удар кулаком снимает 1
@export var shield := false ## Неуязвим, пока третий удар серии не разобьёт треснувший щит
@export_range(0.1, 1.0, 0.05) var stun_share := 0.5 ## Со щитом: какую долю фазы можно снять за одну оглушку
@export var minions := false ## Зовёт Жакамч

@export_group("Attacks")
@export var sweep := true ## Мах рукой
@export var jab := false ## Прямой с рывком
@export var twin := false ## Два удара о землю подряд
@export var quake := false ## Три удара о землю по кругу
@export_range(1, 3) var max_combo := 1 ## Ударов в связке
@export_range(0, 3) var rings := 0 ## Волн после удара о землю

@export_group("Pace")
@export_range(0.5, 4.0, 0.1) var walk_speed := 1.6
@export_range(60.0, 240.0, 5.0) var turn_speed := 115.0 ## Градусов в секунду
@export_range(0.5, 1.6, 0.05) var attack_speed := 0.95
@export_range(0.2, 4.0, 0.1) var pause := 1.6 ## Секунд между связками
@export_range(0.5, 5.0, 0.1) var stuck_time := 2.8 ## Столько кулаки торчат в земле после того, как ушла последняя волна

## Подписи для панели настройки
const LABELS := {
	"health": "Здоровье", "shield": "Щит", "stun_share": "Доля за оглушку", "minions": "Зовёт Жакамч",
	"sweep": "Мах рукой", "jab": "Прямой с рывком", "twin": "Двойной удар о землю", 
	"quake": "Удары по кругу", "max_combo": "Ударов в связке", "rings": "Волн после удара",
	"walk_speed": "Скорость шага", "turn_speed": "Скорость поворота", "attack_speed": "Скорость ударов",
	"pause": "Пауза между связками", "stuck_time": "Кулаки застряли, с",
}


func allows(combo: Array) -> bool:
	for kind: String in combo:
		if kind != "slam" and not get(kind):
			return false
	return combo.size() <= max_combo or combo[0] == "quake" and quake or combo.size() == 2 and combo[0] == "twin"
