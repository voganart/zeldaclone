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

#### Блок 1. Опасная вода и ложные платформы — сделано, ждёт проверки в игре

Сцены: `PiranhaWater`, `MovingPlatform` (`is_fragile`, `stand_time`), `LilyPad` (`is_false`).
На уровнях: Level_01 `FragilePath`, Level_02 `Water/PiranhaWater`, кувшинки 4, 5, 7.

1. Пираньи: в воде Level_02 время от времени выпрыгивают стайки по 2–3 рыбки
   («ам-ам») и ныряют обратно. Это только предупреждение, урона нет.
2. Падение в воду: Тико барахтается в анимации падения, стая из 6–8 рыбок
   окружает и кусает около 1,2 с → затемнение → предыдущий остров, −1 сердце.
   Последнее сердце вода не забирает (правило Level_01).
3. Ложная платформа: встал → через 1 с мигает и дрожит 0,6 с → рассыпается на
   камешки → через 4 с собирается обратно. Основа — `moving_platform.gd`
   (хрупкие камни `CollapseRun` уже так умеют).
   Первые две — в Zone05 на Level_01: по замыслу там «Хрупкий путь» к арене,
   сейчас платформы только движутся.
4. Ложная кувшинка: то же, но «бульк» — сжимается и уходит под воду, потом
   выныривает с отскоком. Отличается цветом (желтеющий край), чтобы игрок
   учился её узнавать.

#### Блок 2. Скрытность — сделано, ждёт проверки в игре

`VisionIndicator` создаёт `VisionComponent`; время до обнаружения — `notice_time`,
слух со спины — `quiet_hear_range`, урон исподтишка — `sneak_damage_multiplier`.

1. На земле вокруг спокойного врага — мягкий сектор обзора (реальные
   `sight_range` и `sight_angle`) и малый круг «слышит вплотную». Виден, когда
   игрок ближе ~14 м; обрезается стенами.
2. Цвет: спокоен — бледный, заметил — заливается за ~0,5 с, бой — исчезает.
   За эти 0,5 с можно успеть уйти из сектора.
3. Удар в спину незамеченному врагу — двойной урон.
4. Не каждый враг на пути обязателен: алтарь требует победы, проход дальше — нет.
5. Враги арены замечают игрока сразу: сейчас часть волны стоит спиной.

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
5. Где взять: меч — в сундуке Level_02 перед Колоннадой, булава — в магазине.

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
| Колоннада | 2 врага | сундук с мечом, сразу 6 слизней — почувствовать удар по толпе, за ними Бубулаец, в котором меч застревает; верхний путь по колоннам без боя |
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
   сердце 40 / 80 / 120…, сила удара 60 / 120, булава 100, дальность рывка 80,
   комбо 3 → 4 → 5 ударов 100 / 150. Позже: камни Ткакамча, лечение вне боя.
   Оружия в магазине Notion не было, добавлено по решению от 2026-12-27.
   Мост к следующему уровню достраивается светом после босса.
3. Заряды переката не продаём (правило GDD).

#### Блок 6. Общий баланс

Проход Level_01 → хаб → Level_02 с таблицей: сколько врагов, урона и Вабо на
остров. Цель: Level_01 проходится почти без смертей, Level_02 — за 2–4 попытки.

#### Хвосты прошлого плана

- Свободная или фиксированная камера — решить после игры.
- Музыка: лейтмотив и короткие сигналы (сундук, загадка, тайна) по списку в GDD.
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
