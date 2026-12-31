extends Resource

## Числа одной фазы Замёрзшего Хранителя. Файлы keeper_phases/phase_1..3.tres крутятся в инспекторе.

@export_range(4.0, 80.0, 1.0) var health := 24.0 ## Три ледяные пластины на спине; удар кулаком снимает 1
@export var pattern: PackedStringArray = ["staff", "shove"] ## По кругу: staff, shove, storm, call, slide
@export_range(0.2, 4.0, 0.1) var pause := 0.9 ## Не бьёт раньше, даже если герой рядом
@export_range(0.5, 6.0, 0.1) var walk_time := 2.8 ## Не дошёл за столько — бьёт издали
@export_range(0.5, 6.0, 0.1) var walk_speed := 2.4
@export_range(30.0, 400.0, 5.0) var turn_speed := 110.0 ## Градусов в секунду: зайти за спину можно, пока он медленный

@export_group("Staff") # Посох: дорожка шипов
@export_range(1, 3) var staff_count := 1
@export_range(0.2, 2.0, 0.05) var staff_raise := 0.6 ## Поднимает посох и целится
@export_range(0.3, 2.0, 0.05) var staff_mark := 0.75 ## Дорожка лежит и не двигается
@export_range(0.2, 3.0, 0.1) var staff_hold := 1.2 ## Посох в полу: время зайти за спину

@export_group("Storm") # Сосульки с неба, фаза 2
@export_range(1, 5) var waves := 3
@export_range(1, 12) var drops := 7 ## В волне; первая — под героя
@export_range(0.5, 2.0, 0.1) var drop_mark := 1.1 ## Столько лежит красный круг
@export_range(0.0, 5.0, 0.1) var wind := 0.0 ## Снос, м/с; герой бегает 6
@export_range(0, 6) var imps := 0 ## Ледышек сразу

@export_group("Slide") # Скольжение, фаза 3
@export_range(0.4, 2.0, 0.05) var slide_windup := 1.0
@export_range(6.0, 30.0, 0.5) var slide_speed := 18.0
@export_range(0.0, 20.0, 0.5) var ice_time := 9.0 ## Столько лежит ледяной след

@export_group("Window")
@export_range(1.0, 10.0, 0.5) var stun_time := 4.0
@export_range(0.2, 1.0, 0.05) var window_share := 0.5 ## Больше этой доли фазы за одно окно не снять
