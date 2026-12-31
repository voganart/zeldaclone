extends Resource

## Числа одной фазы Титана. Файлы titan_phases/phase_1..3.tres крутятся в инспекторе.

@export_range(4.0, 80.0, 1.0) var health := 16.0 ## Здоровье фазы; удар кулаком снимает 1
@export var pattern: PackedStringArray = ["fist", "sweep", "fist", "spit"] ## Порядок ударов по кругу: fist, sweep, spit, call, wave
@export_range(0.2, 4.0, 0.1) var pause := 1.0 ## Секунд между ударами
@export_range(30.0, 300.0, 5.0) var turn_speed := 110.0 ## Градусов в секунду
@export_range(0.0, 4.0, 0.1) var walk_speed := 0.0 ## 0 — стоит в чаше

@export_group("Fist") # Кулак в метку
@export_range(1, 3) var fist_count := 1 ## Ударов подряд, руки чередуются
@export_range(0.3, 2.0, 0.05) var fist_raise := 0.8 ## Рука идёт вверх и следит за героем, метки ещё нет
@export_range(0.4, 2.0, 0.05) var fist_mark := 0.95 ## Метка лежит и не двигается: время уйти
@export_range(0.3, 5.0, 0.1) var fist_hold := 2.4 ## Кулак остаётся на полу: время дёрнуть рычаг
@export_range(1.0, 4.0, 0.1) var fist_radius := 2.6

@export_group("Sweep") # Ладонь метёт половину круга
@export_range(0.5, 3.0, 0.1) var sweep_windup := 1.3 ## Ладонь лежит на полу с краю, половина круга подсвечена
@export_range(0.6, 3.0, 0.1) var sweep_time := 1.7 ## За столько проходит половину круга

@export_group("Spit") # Плевок и лужа лавы
@export_range(1, 5) var spit_count := 2
@export_range(0.2, 2.0, 0.1) var spit_gap := 0.6 ## Секунд между плевками
@export_range(0.5, 2.5, 0.1) var spit_flight := 1.2 ## Столько лежит метка до падения
@export_range(0.8, 3.0, 0.1) var spit_radius := 1.7
@export_range(0.0, 15.0, 0.5) var puddle_time := 6.0

@export_group("Embers") # Угольки, фаза 2
@export_range(0, 6) var embers_max := 0
@export_range(1, 5) var embers_per_call := 3

@export_group("Wave") # Огненное кольцо, фаза 3
@export_range(0.4, 2.5, 0.1) var wave_windup := 1.1
@export_range(2.0, 10.0, 0.5) var wave_speed := 5.5

@export_group("Window") # Остужен
@export_range(3.0, 20.0, 0.5) var frozen_time := 7.0 ## Стоит застывший; не успел расколоть корку — трещины остаются
@export_range(1.0, 10.0, 0.5) var core_time := 4.0 ## Ядро открыто
@export_range(0.2, 1.0, 0.05) var window_share := 0.5 ## Больше этой доли фазы за одно окно не снять
@export_range(0.5, 5.0, 0.1) var thaw_time := 2.5 ## Разогревается; в фазе 2 за это время надо вернуться на островок
