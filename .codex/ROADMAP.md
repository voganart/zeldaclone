# Project Roadmap and Wishlist

This is the persistent backlog for ideas agreed in Codex chats. Keep features
here until they are implemented or deliberately rejected.

## Project-wide Rules

- All player-facing text must use keys from
  `assets/translations/texts.csv`.
- Add English and Russian values together; do not hardcode UI copy in scripts
  or scenes.

## Completed

### Memory Save System

- One versioned save slot.
- Placeable Memory Nodes for checkpoints and healing.
- Auto-save after permanent abilities and completed one-shot puzzles.
- Reload the level on death: reset enemies, crates, and temporary hazards.
- Preserve Vabo during death reloads in the current session.
- Preserve completed puzzles and permanent routes by unique ID.
- First integration target: `Level_01`.
- Dynamic `New Game / Continue` main-menu action.
- English and Russian save feedback.

Design:
`docs/superpowers/specs/2026-07-29-memory-save-system-design.md`.

### Player Progress Feedback

- Show current Vabo below the hearts with a temporary diamond icon.
- Hide locked abilities without reserving empty slots.
- Show Roll charges and radial cooldowns for Ground Slam, Air Dash, and
  3-hit combo.
- Desaturate Double Jump after the second jump until landing.
- Keep Air Dash unavailable feedback visible until landing.

Design:
`docs/superpowers/specs/2026-07-29-player-progress-feedback-design.md`.

### F10 Debug Panel

- Compact `320 px` left-side panel toggled with `F10`.
- Collapsible Save, Player, Progression, and Checkpoint categories.
- Reset save, restore health, reload level, set Vabo, lock/unlock abilities,
  and teleport to the active checkpoint.
- Gameplay continues while player input is blocked.
- Mouse capture stays disabled while open; F10 and the title close button both
  restore the previous mouse mode.
- Debug tools do not initialize in release exports.
- English and Russian UI copy.

Design:
`docs/superpowers/specs/2026-07-29-f10-debug-panel-design.md`.

## Next

### Current Plan (2026-12-27, вторая половина дня)

Идём блоками. После каждого блока — проверка в игре и правки, потом следующий.
Числа ниже — стартовые, подгоняются после игры.

**Сделано перед планом:** враги обходят стены и пролезают в низкие проходы
(навигация Level_01 перепечена со стенами); `EnemyZone` — враги не замечают
игрока, пока он не вошёл в их область; алтарь спит, пока живы враги области.

**Готово:** блок 1 (пираньи, ложные платформы и кувшинки) и блок 2 (скрытность) —
подробности в коммите `cad2e08`.

#### Блок 2а. Ночь, приседание, полигон

Замысел дня и ночи — в `docs/design/GDD.md`, раздел 5.
Пункты 1–6 сделаны 2026-12-27, ждут проверки в игре (главное меню → Полигон, только в отладочной сборке).

1. Обзор врагов проще: у дневных виден только когда игрок присел; сектор меньше,
   почти прозрачный, без полос и кругов. У ночных духов виден всегда.
2. Присед на Ctrl / правый стик: медленнее, тише, замечают с меньшего расстояния;
   из приседа можно кувыркнуться и остаться в приседе.
3. Часы суток в HUD, сигнал наступления ночи.
4. Мраколаец: ходит по точкам, бить бесполезно, касание убивает.
5. Полигон `levels/test_level/playground.tscn`: боевой двор с вызовом врагов,
   дневной двор «дойди до сундука незамеченным», ночные руины с лунным сундуком.
6. Больше врагов на Level_01 и Level_02.

**Следующий шаг — ночь на Level_02** (ждёт решения автора, схема в GDD, раздел 5):
1. Наборы «день» и «ночь» на уровне, смена на закате; часы пускает первый алтарь.
2. Духи и 2–3 лунных сундука: теплица, колоннада, боковая скала.
3. Часы стоят на арене и у босса; сон у алтаря.
4. Лунное Вабо отдельной валютой: теряется при смерти, сохраняется у алтаря.

Посмотреть любой уровень ночью: F10 → Уровни → День / ночь.

#### Блок 2б. Новый вид: интерфейс и герой

- Герой: выбран вариант B «Искра Ткакамчи», модель в игре. Алый плащ
  (`entities/player/components/Cape`) появляется вместе с рывком в полёте.
- Подсказки обучения сжаты до значка и 1–3 слов.
- Интерфейс: выбран вариант B «Дневник Тико», в игре. Глаз скрытности — вверху
  по центру, без подложки и текста. Картинки `assets/ui/diary/` собирает
  `tools/comfyui/ui_variants/bake.py`. Лавка памяти — в блоке хаба и магазина.

#### Блок 2в. Правки после игры (2026-12-27, сделано)

- Мягкие тени на персонажах; трупы не разлетаются, замирают и прозрачны у камеры.
- Сундук открывается 1,4 с (`open_time`), прерывается движением и уроном.
- Кнопки под значками способностей; обучение бегу и приседу на `Level_01`.
- Следы и примятая трава: `common/autoload/footprints.gd`.
- Враги идут к силуэту в последнем замеченном месте (`AIDirector`), обходят
  стены и ищут вокруг: состояние `Search`.

Вторая волна (2026-12-27, сделано, ждёт проверки в игре):

- Красная рамка выбора одна на все меню: `UI/focus_ring/focus_ring.gd`; WASD ходит по меню.
- Очередь на удар: каждый враг дожидается своей атаки (`AIDirector`).
- Звуки сундука, Вабо и глухие кулаки: `tools/audio/gen_hands_sfx.py`. Прежние
  звонкие взмахи отложены для меча: `assets/audio/sfx/combat/sword_whoosh_*`.
- Тексты лавки и меню: сначала польза, потом сухая шутка. Никаких мемов.
- Толпа дешевле: анимация по времени, а не по кадрам; рэгдолл живёт только у мёртвых.
- Пресет графики «Минимальная» для слабых устройств.

Подъём Тико: анимация автора из `tools/blender/hero_wake_up.blend` в игре.
Как обновить после правки — команды в шапке `tools/blender/hero_wake_up.py`.

#### Блок 2г. Вабита и рассказ

Сценарий встреч, что закладываем и чем платим — `docs/design/STORY_VABITA.md`.

Сделано 2026-12-27: пробуждение Тико, колыбельная, музыка уровней; модель Вабиты
(`entities/npc/vabita`), Амулет, общий компонент встречи
(`levels/components/MemoryMeeting`) и **первая встреча**: удар закрыт, пока Вабита
не покажет его у ящиков. Хранитель говорит «пу-пу-пу» и зазывает в облачке.

Дальше по одному, после каждого — проверка в игре:
1. Огонёк из Амулета улетает к месту следующей встречи.
2. Встреча 2, перекат: клубок и смех за стеной.
3. Встреча 3, двойной прыжок: погоня за ней прямо в игре, без ролика.
4. Встреча 4, тройной удар: она говорит не с Тико.
5. Встреча 5, плащ: падение дома — самая большая сцена.
6. Встреча 6: удар о землю Тико находит сам после босса.
7. Её вещи из сундуков — в дневник.
8. Первый серьёзный разговор с Хранителем (вместе с хабом, блок 5).

#### Блок 2д. Правки автора от 2026-12-27, вечер (следующие по очереди)

Записано со слов автора. Не начато. Порядок — предложение.

**Шаг 1. Ошибки**
1. Сектор обзора врагов мелькает и обновляется рывками, когда враг крутится у стены.
   Причина видна в коде: 24 луча раз в 0,12 с, между ними линейная склейка, поэтому
   край тени от стены прыгает; а заливка по глубине красит и стены до 0,7 м высотой.
   Нужно: ровный срез по стенам, плавное движение, на стены не ложится, не
   пересекается с призраком.
2. У сектора вырезать круг вокруг врага: начало не остриём, а дугой с отступом,
   чтобы не залезало на модель.
3. Мраколайцы: тот же силуэт «где тебя видели в последний раз» и тот же поиск, что у
   обычных врагов. Сейчас своя логика: 0,5 с после потери знают, где игрок, поэтому
   бегут сквозь укрытие, а потом резко бросают погоню.
4. Полигон: слизень слева у арки, перед надписью «Бой», прыгает на месте и ничего не
   делает. Найти причину, проверить слизней и на уровнях.
5. Телепорт в конце Level_01: у каменного кольца нет коллизии наверху. Сделать кольцо
   твёрдым целиком.

**Шаг 2. Бой**
6. Слизень: дальность укуса в 2 раза больше (сейчас `attack_range` 1,7), прыжок
   заметнее. Перед укусом на земле видно дальность и площадь.
7. Поведение врагов: сейчас окружают и ждут, атакуют редко (`MAX_ATTACKERS` = 2).
   Сначала изучить, как это сделано в играх с перекатом, потом предложить правила:
   роли, ложные замахи, давление, наказание за лечение и бегство, честная очередь.
8. Древний Страж: быстрый неожиданный удар с доводкой на игрока, живой поворот,
   анимации под каждый удар. Медленный в целом, но не предсказуемый.
9. Его волны от удара — уровня ground slam, но свои: камень и огонь, частицы.
10. Добавить Стража в полигон.
11. Обучение скрытности: сектор обзора, присед, силуэт, укрытия.

**Шаг 3. Управление**
12. Переназначение клавиш в настройках: отдельно клавиатура и геймпад, проверка
    повторов, сброс. Подсказки в игре берут новые кнопки.
13. Бег на нажатие левого стика (L3), сейчас на круге; режим «зажать» или
    «переключить». Учесть клавиатуру и будущий сенсорный экран.
14. Фонарь героя. Кнопка не выбрана.

**Шаг 4. Мир**
15. Удар о землю рядом с деревом: ствол и крона гнутся от центра, листья летят наружу.
16. Уровни выше и просторнее: большие разлёты под связку прыжок → прыжок → рывок →
    прыжок (см. блок 4).
17. Секреты: сундук под завалом ящиков; в ящиках бывают Вабо.
18. День и ночь: автору неясно, зачем и когда. Предложить простое правило
    (заготовка — GDD, раздел 5).

**Шаг 5. Монстры и бестиарий**
19. Цель — около 50 разных монстров. Делать пачками по роли, а не по внешности.
    Первый новый — дальний бой: стрелок на колоннах с вьюнком.
20. Цвета: не коричневые. Чистые, средней яркости, контрастный силуэт, мультяшно.
    Нынешних пять не перекрашивать.
21. Названия в стиле мира (Вабо, Гоголаец, Амуриша, Амбдулира, Ткакамча). Варианты,
    ждут выбора: слизень — Жамкамча / Глотулька / Чавбулаец; пиранья — Клацура /
    Кусамча / Хрумбулька.
22. Бестиарий листается: колесо мыши, на геймпаде L1/R1. Проверить английские тексты.

Автору нравится, сохранять: юмор описаний, вид бестиария без лишнего, Вабита,
ground slam.

#### Блок 3. Оружие

| | Кулаки | Меч | Булава |
| --- | --- | --- | --- |
| Темп | самый быстрый | быстрый | медленный |
| Цели | одна | все в дуге перед собой | все в малом круге удара |
| Урон 1-2-3 | 1-1-2 | 1-1-2 каждому | 2-2-4 |
| Особенность | сбивает атаку врага | режет кусты | ломает броню, роняет |

1. Каркас: `WeaponData` (темп, урон, форма удара, модель, анимации), слот в
   руке, смена оружия кнопкой, иконка в HUD, запись в сохранение.
2. Модели в Blender: меч с кристаллом Вабо, деревянная булава с камнем.
3. Анимации: по 3 удара на оружие, стойка и бег с ним; ключи только по краям и
   на пиках, чтобы можно было править руками.
4. Булава двуручная: правая рука держит кость оружия, левая притягивается к
   рукояти через IK. Первым делом — проба IK на скелете Тико.
5. Где взять (GDD, разделы 6–7): меч — гонка колец и камень на Level_02, булава —
   печати на Level_01 при возврате. В магазине оружия нет.

**Порядок работ (ждёт одобрения автора):**
1. Каркас испытания: круг старта, отсчёт с замершим управлением, таймер, кольца,
   возврат при падении, лучшее время в сохранении. Обкатка на полигоне: 10 колец.
2. Меч: пункты 1–3 выше, затем камень со шкалой сердец. Тоже сначала полигон.
3. Перенос на Level_02: вертикальные острова гонки, луч над мечом.
4. Дневник: карта с контурами и следующей целью.
5. Булава и подземный зал на Level_01, возврат на уровни через хаб (блок 5).

#### Блок 4. Level_02 заново: сложность, головоломки, высота

Принцип: остров учит одному, следующий смешивает это со старым. Врагов
становится больше после тройного удара и ещё больше после меча.

| Остров | Сейчас | Станет |
| --- | --- | --- |
| Старт | пусто | вид на уровень, пираньи показывают себя |
| Грядки | 2 врага | первый Бубулаец + 3 слизня; можно обойти по краю за вазонами |
| Кувшинки | ровные прыжки | первая ложная кувшинка на безопасном месте, потом цепочка из 5 |
| Теплица | 2 врага | скрытность: 3 спящих слизня + Бубулаец; головоломка: удар с воздуха по 3 плитам открывает дверь |
| Боковая скала | Вабо | подъём ~12 м: уступы, ложные платформы, рывок; наверху четверть сердца |
| Остров лотоса | Вабо | головоломка: повернуть 3 лотоса, чтобы луч дошёл до кристалла; сундук |
| Колоннада | 2 врага | 6 слизней, за ними Бубулаец, в котором меч застревает; верхний путь по колоннам без боя |
| Ворота | прыжок | вертикальная шахта: движущиеся + ложные платформы, рывок между стенами |
| Арена | волны | 3 волны: 5 слизней → 3 Бубулайца → смешанная с гоголайцем, который кидает грязь; затем босс |

- Главный враг уровня — **Бубулаец** (новая модель): липкий плевок замедляет,
  после смерти делится на 2–3 мелких «Бубульков», меч может застрять и
  выдёргивается серией нажатий. Кулаки против него надёжнее.
- Гоголаец получает бросок грязью (замедляет) и звуки: чихает, рыгает,
  извиняется. Гоголаец в броне: её ломает булава или удар с воздуха.
- Награда уровня — двойной Air Dash, потом портал в Хаб.
- Босс Тиде-Клешнец — отдельной задачей после проверки уровня.
- Level_01 остаётся учебным: только +2 врага после тройного удара.

#### Блок 5. Хаб и магазин

1. Осколок Дома: маленький остров, Хранитель Памяти, алтарь, порталы на уровни.
   Попадаем после Level_01 и после каждого уровня.
2. Магазин за Вабо (на уровне лежит ~30, плюс враги и ящики):
   сердце 40 / 80 / 120…, сила удара 60 / 120, удар о землю (радиус 40 / 80,
   восстановление 40 / 80, урон 60 / 120), дальность рывка 80,
   комбо 3 → 4 → 5 ударов 100 / 150. Позже: камни Ткакамча, лечение вне боя.
   Оружие не продаём: оно берётся испытаниями.
   Мост к следующему уровню достраивается светом после босса.
3. Заряды переката не продаём (правило GDD).

#### Блок 6. Общий баланс

Проход Level_01 → хаб → Level_02 с таблицей: сколько врагов, урона и Вабо на
остров. Цель: Level_01 проходится почти без смертей, Level_02 — за 2–4 попытки.

#### Блок 7. Бестиарий и глоссарий

Бестиарий начат 2026-12-27: меню паузы → «Бестиарий». Неизвестный монстр —
клякса и «???», после первой встречи открываются рисунок, имя и совет. Есть слизень,
гоголаец, Древний Страж, мраколаец, пиранья.
Новый монстр: рисунок через `tools/comfyui/gen_bestiary.py`, строка в
`common/data/bestiary.gd`, две строки в `texts.csv`, `bestiary_id` у сцены врага.

Дальше по одному:
1. Слабое место открывается после нескольких побед.
2. Страница «Вещи бабушки» (вместе с блоком 2г).
3. Глоссарий: Вабо, Ткакамча, Амуриша и другие слова мира, коротко и с юмором.
4. Прокрутка — блок 2д, пункт 22.

#### Блок 8. Телефоны (позже, отдельная работа)

- Проверено на ПК: мобильный рендер Godot запускается и рисует `Level_01` с
  пресетом «Минимальная». На самом телефоне не проверялось.
- Нужно: сенсорное управление, сборка под Android, сжатие текстур, замер на
  реальном устройстве, выбор пресета при первом запуске.

#### Хвосты прошлого плана

- Свободная или фиксированная камера — решить после игры.
- Музыка: короткие сигналы (сундук, загадка, тайна) по списку в GDD.
- Жужулаец (ворует выпавшее Вабо) — враг Level_03.
- HUD на 1440p, инверсия Y и качество графики в настройках.
- Материалы `assets/materials/generated` не назначены.
- Производительность: облака, листва у камеры, шейдер неба.
- Камни Ткакамча (Пружина, Сверло) — после оружия.
- Чистка: `.tmp` / `.blend1` / `.depren`, `UI/` и `res://ui/`, деление
  `player.gd` и `enemy.gd`.
- Сундуки с Вабо после загрузки снова закрыты, хотя по правилу открыты навсегда.
- ProtonScatter: `use_computeshader` держать выключенным (зависание с оверлеями).

### Finish Level_01

- Continue building the complete tutorial/gameplay route.
- GUI-validate the implemented `PlayerLowPassage` flow in both directions,
  while idle under the ceiling, when reversing, and with an extended obstacle.
  The state now keeps the reduced capsule, provides slow manual movement, and
  restores standing only after stable clearance and a safe crouch-loop phase.
- Validate the ability-gated traversal sequence.
- Reach a complete playable loop before broad UI or environment polish.

### Vertical Slice Iterations (agreed 2026-10-28)

Design source: `docs/design/GDD.md`.

1. Done: free 3D camera by default; F4 camera toggle disabled through
   `GameConstants.CAMERA_TOGGLE_ENABLED` (code kept).
2. Level_01 flow: arena waves and reward chest, enemies along Zone02-05,
   fill empty Zone04-06 breakables, remove the duplicate `_setup_*` calls.
3. Done: Level_01 finale "Сбой" (`CollapseRun`, see Current Plan 10).
   Next: richer platforming Zone05 -> Zone06
   (Jump -> Double Jump -> Dash -> Slam chain). Later: separate prologue
   level with the Great Failure escape on Hearth Isle.
4. Zone dressing via an editor `@tool` script (deterministic, re-runnable):
   grass -> ruins -> sand rocks -> lava teaser near the arena, using the
   existing `Mat_*_1k` materials and rock meshes.
5. Second enemy: Ancient Guardian mini-boss (scaled Monstr.glb, stone
   material, slow slam + spinning laser that requires Roll).
6. Main menu: 3D floating-island background with clouds, animated title,
   working Settings (volume, sensitivity, invert Y).
7. Done (prototype): Perfect Dodge — enemy hit lands in the first 0.3 s of
   Roll -> slow-mo, Vabo flash, roll charge refund, red-charged fists (x2
   damage, lethal-level hit stop, finisher knockback, 5 s lifetime).
8. Cleanup: `UI/` vs `res://ui/` case mismatch, tracked `*.tmp`/`.blend1`
   files, Level_01 dependency on `levels/test_level/enemy_spawner.tscn`.
9. Ability reveal through Vabita's spirit instead of chest drops: a ghostly
   low-poly variant of the player mesh with a glowing ghost shader,
   particles, short memory line; also used at key story beats.
10. Done: pause menu (resume, settings, restart from checkpoint, main menu)
    and a richer main menu.
11. Enemy AI bug pass and more interesting behaviour; animation polish for
    the player and enemies; general balance tuning.

### Save and Collectibles Rules (agreed 2026-10-28)

- Autosave on entering key places through `AutosaveZone`; Memory Nodes stay
  as manual heal + save points.
- Hand-placed Vabo is collected once per level visit: it does not come back
  after death, checkpoint reload, or Continue. It respawns when the level is
  entered again from another level (hub revisit). Collected IDs follow the
  same banking as Vabo: lost together if the player quits before a save.
- Enemies, crates, and their drops respawn after death (farmable).
- Abilities, opened chests, and cleared arenas are permanent.

### Progression and Hub

- Spend Vabo through the Keeper of Memory.
- Health upgrades.
- Ability upgrades and Tkakamcha modifiers.
- Return portal and level selection through the hub.

## Later Polish

- Add runtime object inspection and numeric transform editing to the F10 panel.
- Balance Vabo farming from respawned enemies and crates.
- Tune checkpoint spacing after `Level_01` is fully playable.
- Own sounds for the shrine, seal, gate and portals (existing files are reused).
- Add save-slot selection only if the project actually needs multiple slots.

## Archived / Not Active

- Experimental distant-cloud streaming and impostor LOD remain on the
  `codex/cloud-lod` branch and are not part of the current roadmap.

### Enemy AI and Tooling (2026-10-28)

- Tier-1 enemy Gogo Runt: `tools/blender/gen_gogo_runt.py` -> `GogoRunt.glb`
  (round one-eyed biter with its own small rig, actions named like Monstr), `entities/enemies/enemy_gogo_runt.tscn`. Hits scripted via
  `Enemy.fallback_attack_hit_times` (glTF has no method tracks).
- AI: slot ring around the player (AIDirector, rotating, flank-aware,
  navmesh/wall-validated), CombatStance waits on its slot and engages only
  with an attack token, chase loses track after 4 s, navmesh-projected
  retreats, no wall ramming.
- F10 panel: god mode, infinite HP/abilities, fly speed, time scale, enemy
  spawn/kill/freeze, AI/nav/collision debug, checkpoints teleport, stats.
  Hotkeys Alt+1..6. AI test arena: `levels/test_level/ai_test_arena.tscn`.
