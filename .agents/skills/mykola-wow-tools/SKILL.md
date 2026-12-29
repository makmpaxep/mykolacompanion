---
name: mykola-wow-tools
description: >-
  Інструкція по локальних CLI-утилітах MykolaCompanion та базах даних WoW Forever
  (Mealbook, Spoken ruRU, DonData, Leveldon, OpenXP, WhatsTraining Camelot, ForeverDungeonJournal,
  OpenMap, SavedVariables Auctionator/Questdon). Використовуй, коли треба перевірити стан
  персонажа, знайти квест/НПС/рецепт/білд, провести аудит банку або валідувати аддон.
---

# 🛠️ Інструменти та бази даних WoW Forever для Колі

## 1. Основні CLI-команди (`tools/`)
Скрипт `tools/mykola_cli.py` працює в обох режимах:
* **У `Interface\AddOns\MykolaCompanion-CLI\` (пакет для гравців поруч із CurseForge-аддоном):** доступні `status`, `find`, `audit`, `lookup`, `validate` (читає бази з `..\MykolaCompanion\Data\` і сейви з `..\..\..\WTF\`, **0 `.toc`/`.lua` файлів** всередині — безпечно для автооновлень CurseForge App).
* **У зовнішньому dev-репозиторії розробника (`MykolaCompanion-Dev\`, шлях до WoW через `.wow_root` / `MYKOLA_WOW_ROOT`):** додатково містить `sync`, `package`, `deploy`, `release` і генератори `tools/build_*_db.py` (вирізаються з CurseForge ZIP через `.pkgmeta`).

* **Свіжий статус активного персонажа** (автоматично шукає найсвіжіший `WTF\Account\...\MykolaCompanion.lua`, виводить рівень, XP, професії, таланти `v2`, білд-план, шмот, застарілі скіли на барах і квести з лімітом **40**):
  ```powershell
  python tools/mykola_cli.py status
  ```
* **Швидкий пошук по `SavedVariables` і список перельотів** (один виклик по сумках, банку, надітому шмоту, активним квестам, відкритим перельотам і репутаціям; прапорець `--flights` показує всі відкриті перельоти по континентах):
  ```powershell
  python tools/mykola_cli.py find "<ID_або_назва>"
  python tools/mykola_cli.py find --flights
  ```
* **Повний аудит сумок і банку** за правилами WoW Forever (**4 категорії:** `ВЕНДОРУ`, `НА АУКЦІОН`, `ЗАЛИШИТИ`, `ХВОСТИ`):
  ```powershell
  python tools/mykola_cli.py audit
  ```
* **Наскрізний пошук по базах WoW Forever** (`..\MykolaCompanion\Data\` — `CookingDB`, `ProfessionsDB`, `RecipesDB`, `TalentBuildsDB`, `PreBisDB`, `ProfLevelingDB`, `ForeverItemsDB`, `QuestItemsDB`, `QuestRouteDB`, `WaylaidCratesDB`; плюс опційні сусідні аддони `Mealbook`, **російські таблиці `SpokenQuestsAudioShared_ruRU`**, `DonData` [включно зі `Spawns.lua`], `Camelot/*.lua` і `ForeverDungeonJournal`):
  ```powershell
  python tools/mykola_cli.py lookup "<ID_або_назва_RU_чи_EN>"
  ```
* **Валідатор** (у `MykolaCompanion-CLI\` перевіряє чистоту `0 .toc / 0 .lua` + сусідній CurseForge-аддон; у dev-репо також перевіряє `cli/`, `.toc` з **43** модулями, UTF-8, баланс Lua, `<150` локалів/файл, заборону квадратних гліфів `FRIZQT__.TTF`, ключі `UA/RU/EN` **`991`**, **32** білди талантів на 51 очко, `PreBisDB` `22`/`1,227` / `ProfLevelingDB` `134`/`149` / `WaylaidCratesDB` `30` / `CombatLogger` / `QuestEngine` + `QuestItemsDB` + `ForeverItemsDB` `602`, інваріанти безпеки):
  ```powershell
  python tools/mykola_cli.py validate
  ```
* **Збірка релізних архівів (maintainer-only, у dev-репо):** проганяє `validate` і пакує чистий CurseForge ZIP `dist/MykolaCompanion-<ver>.zip` та пакет `dist/MykolaCompanion-CLI-<ver>.zip`:
  ```powershell
  python tools/mykola_cli.py package
  ```
* **Локальний деплой для тесту `/reload` (maintainer-only, у dev-репо):** копіює чистий білд аддона в `Interface\AddOns\MykolaCompanion\`:
  ```powershell
  python tools/mykola_cli.py deploy
  ```
* **Публікація на CurseForge API (maintainer-only, у dev-репо):** заливає `dist/MykolaCompanion-<ver>.zip` через локальний gitignored `.curseforge_token` (`--dry-run` для перевірки):
  ```powershell
  python tools/mykola_cli.py release --dry-run
  python tools/mykola_cli.py release --changelog "### vX.Y.Z ..."
  ```
* **Перевірка оновлень сусідніх аддонів і актуалізація автономних БД (maintainer-only: потрібні локально встановлені сусідні аддони в `Interface\AddOns\`):** перевіряє `[FRESH]`/`[STALE]`/`[NO SRC]` проти `DonData`, `OpenMap`, `Mealbook`, `AtlasLootClassic`, `ForeverFishing`, `Dropdon`, `FDJ`, `Spoken`, `Camelot`, а з `--apply` / `--apply --web` автоматично перезбирає застарілі БД та запускає `validate`:
  ```powershell
  python tools/mykola_cli.py sync
  python tools/mykola_cli.py sync --apply --web
  ```
* **Перегенерація `Data/RecipesDB.lua` (`475` `REAGENT_SKILLS` + `48` філерів + `166` `FOOD_EFFECTS` + `FOOD_SKILL`)** із `AtlasLootClassic`, `Mealbook` (`123` живих рецепти, 9 SoD виключено) і `ForeverFishing`:
  ```powershell
  python tools/build_recipes_db.py
  ```
* **Перегенерація `Data/QuestItemsDB.lua` (`3,095` `QUEST_ITEM_LINKS`, `2,864` `QUEST_META`)** із `DonData` (`ATT_Quests` + `Extra_Quests` + `Item_Starts`) та `SpokenQuestsAudioShared_ruRU`:
  ```powershell
  python tools/build_quest_db.py
  ```
* **Перегенерація `Data/QuestRouteDB.lua` (`55` зон, `35` данжів, `67` перельотів, `23` транспортів, `1,661` НПС, `4,804` точок здачі, `5,171` точок квестів)** із `DonData`, `OpenMap`, `OpenXP_ruRU` і `Spoken ruRU`:
  ```powershell
  python tools/build_route_db.py
  ```
* **Перегенерація `Data/ForeverItemsDB.lua` (`602` записів: секрети, табір `Camping 101`, креслення, `Merchant Favor`, кастомні стартери)** із `DonData`, `WhatsTraining/Camelot`, `Spoken ruRU` та `foreverchanges.pro`:
  ```powershell
  python tools/build_forever_items_db.py
  ```
* **Перегенерація `Data/PreBisDB.lua` (`22` спеки P0+P1, `1,227` предметів) і `Data/ProfLevelingDB.lua` (`8` проф, `134` рес., `149` кроків):**
  ```powershell
  python tools/build_bis_db.py
  python tools/build_prof_calc_db.py
  ```
* **Перевірка синхронізації `CookingDB.lua` & `ProfessionsDB.lua` з `Mealbook/Recipes_Forever.lua`:**
  ```powershell
  python tools/sync_forever_db.py
  ```

---

## 2. Локальні бази сусідніх аддонів (`Interface\AddOns\`)
> **Важливо:** Завжди перевіряй список папок у батьківському каталозі `..\` (`Interface\AddOns\`) — гравець може оновлювати або додавати аддони.

* **`..\SpokenQuestsAudioShared_ruRU\generated\`** — **ОБОВ'ЯЗКОВИЙ місток `ruRU ↔ ID`** (`title_table.lua`, `text_table.lua`, `npc_name_lookups.lua`, `quest_id_lookups.lua`). Клієнт гравця російський, а `DonData`, `Leveldon` та `OpenXP` — англійські! Спочатку бери `questID` / `npcID` через `lookup` або ці таблиці.
* **`..\DonData\Data\`**:
  * `ATT_Quests.lua` (`ns.ATT_QUESTS`) — координати **ВЗЯТТЯ / СТАРТУ (`giver` / `s=`)**, фракція, мін-рівень, пререквізити; `ATT_QUESTITEMS` — зв'язки предметів і квестів.
  * `Extra_Quests.lua` -> **`ns.QUEST_ENDS[qID] = { mapID, x, y, npcID }`** — **точні координати ЗДАЧІ (turn-in)**! Також `EXTRA_QUESTS`, `EXTRA_OBJECTIVES`, `EXTRA_PREREQS`, `LEARNED_PREREQS`.
  * `Quest_Texts.lua` — тексти завдань, імена старт-НПС `s="..."` та фінальних НПС здачі `e="..."`.
  * `Spawns.lua` — спавни мобів, НПС та об'єктів по зонах (зокрема кастомний *Лесоречье / Riverglades* mapID `2548`).
* **`..\Questdon\` та `..\DonMap\` / `..\OpenMap\`**:
  * Логіка пінів, квест-лінії та карти підземель/печер Forever (`..\OpenMap\Data\Forever\{CaveMinimap.lua, Places.lua, FlightData.lua}` і `..\DonData\Data\Services.lua`).
  * **Нові маршрути й данжі WoW Forever (завжди перевіряй у `Places.lua` / `FlightData.lua`, не вигадуй ванільну логістику!):**
    * **Кораблі:** `Powderfuse Port (Лесоречье) ↔ Steamwheedle Port (Танаріс)` (прямий рейс!), `Stormwind ↔ Auberdine`, трикутник `Menethil → Southshore → Auberdine`, а також `Menethil ↔ Theramore`, `Booty Bay ↔ Ratchet`, `Feathermoon ↔ Forgotten Coast`.
    * **Повітряні кораблі (`airship`):** `Alterac ↔ Zephras Isle`, `Mulgore ↔ Zephras Isle` (+ дирижаблі Орди `Grom'gol / Orgrimmar / Undercity`).
    * **Нові польоти:** `Farholde Keep` (A) / `Rog'mar` (H) у Лесоріччі та `Tainted Foothills` / `Summit of Eternity` у Гіжалі.
    * **Кастомні данжі Forever:** *The Hall of Thanes* (13–20), *Ruins of Lordaeron* (15–22), *Excavation Site: Wetlands* (26–33), *City of Dalaran* (28–35), *The Drowned City* (35–42), *Krol'dok Stronghold* (40–47), *Alcaz Prison* (48–55), *Blackmaw Hold* (55–60), *Shaper's Terrace* (58–60).
  * Пам'ятай: `Questdon` показує `[X, Y]` у площині без висоти — підземні НПС (підвали/печери) та мобільні ескорт-НПС (примітка `Доступно: только по данным, не подтверждено`) часто фізично знаходяться під поверхнею або тимчасово на маршруті ескорту.
* **`..\OpenXP\`** — гайди 1–60 (автор уже переклав їх російською; `MykolaCompanion` використовує лише `OpenXPCharDB` для імпорту відкритих польотів у `RouteEngine.lua` та `OpenXP_ruRU\Names.lua` під час збірки `build_route_db.py`).
* **`..\Mealbook\Recipes_Forever.lua`** — база кулінарії WoW Forever (**`123` живих рецепти**, 9 неіснуючих SoD-записів відфільтровано в `build_recipes_db.py`).
* **`..\WhatsTraining\Crafting\Recipes\Camelot\`** — кастомні рецепти Forever для Enchanting, Tailoring, Alchemy, Blacksmithing, Engineering, Mining, Leatherworking, FirstAid (а також класові скіли/ранги у `..\WhatsTraining\`).
* **`..\Leveldon\` та `..\Leveldon_*\`** — маршрути 1–60 по локаціях і підказки проходів у печери.
* **`..\ForeverDungeonJournal\`** — данжеві квести, пререквізити, лут босів, входи.
* **`..\ForeverFishing\`** — зони риболовлі, шанси улову, `MasterChefData.lua`.
* **`..\AtlasLootClassic*\` та `..\AtlasBIStooltips\`** — таблиці луту й крафту (`AtlasLootClassic\Data\Profession.lua`).
* **Персональні `WTF\Account\...\SavedVariables\`:**
  * `Auctionator.lua` (`AUCTIONATOR_PRICE_DATABASE`) — ринкові ціни.
  * `<Realm>\<Character>\SavedVariables\Questdon.lua` & `DonData.lua` — здані квести, підтверджені/недоступні офери НПС, локальні відкриті факти.

---

## 3. Протокол квестів WoW Forever (типові пастки)
1. **Журнал квестів WoW Forever = `40` слотів (НЕ `20`!).** Коли у `status` видно `20/40`, у гравця вільна ще половина журналу.
2. **НІКОЛИ не плутай старт і здачу:** перед тим як вести гравця здавати `[ГОТОВ]` квест, перевір **`Extra_Quests.lua` (`ns.QUEST_ENDS`)** і **`Quest_Texts.lua` (`e=`)** — у `ATT_QUESTS` часто стоять координати квестгівера в *іншій* локації, який цей квест видавав!
3. **Печери та ескорти:** якщо НПС немає за піном на землі, перевір опис у `Quest_Texts.lua` (`cave beneath`, `cellar`), `CaveMinimap.lua` і маршрути ескорту (`Extra_Quests.lua` дві точки `start -> end`).

---

## 4. Залізні інваріанти безпеки аддона
1. **Рейд-їжа Forever (`raidFood = true`, 20 предметів у `CookingDB.lua`):** `12184`, `12202`, `12203`, `3712`, `3404`, `3730`, `5471`, `12223`, `7974`, `13755`, `13756`, `13759`, `13760`, `13888`, `13889`, `13893`, `18255`, `20424`, `21024`, `249796` — ЗАВЖДИ захищені (плюс класові/feast інгредієнти з `maxGrey >= 250`).
2. **Інчант / Тканина / Цінні ресурси:** Жодних `ENCHANTING_DB` (окрім `247786` при скілі >= 100), `TAILORING_CLOTH_DB`, `PROTECTED_CRAFT_MATS` або `ALWAYS_AUCTION_DB` не можна класифікувати як `VENDOR`.
3. **Квестові речі, хвости й `QuestEngine.lua`:** квестові предмети (`classID == 12`) і речі з `sellPrice == 0` ніколи не продаються вендору, навіть через ручний override; ключі (`classID == 13` або `ключ`/`key`), багаторазові T0.5/призовні інструменти (`REUSABLE_QUEST_TOOLS`: `22115`, `21986`, `22056`), повторювані квести (`qm.rep`), активні квести в журналі, реагенти проф і їжа ніколи не потрапляють у `TAILS`.
4. **Buyback-ліміт:** максимум `12` позицій за клік (`Actions.lua`), односторонні перекладання (без свопів) і розділені `Bag 5` (`ReagentBag`) та Банк (`Init.lua`).
5. **Гліфи `FRIZQT__.TTF`:** жодних `✓`, `►`, `▼`, `▶`, `◀`, `✕`, `➔`, `★` у `.lua` файлах (вилітають як квадрати; ловляться через `validate`).

---

## 5. Перевірка в інтернеті (`search_web`)
Якщо в локальних базах немає відповіді або дані суперечливі (кастомні квести, свіжі патчі WoW Forever, координати входу в печери, білди/тактики) — **обов'язково роби веб-пошук (`search_web`) і звіряй факти перед відповіддю**.
