# 🏗️ Архітектура системи `MykolaCompanion` v5.2.3

> Технічний устрій модульного WoW-аддона (**43** Lua-модулі + фірмова текстура `MykolaIcon.tga` + `8` ілюстрованих банерів вкладок, **100% standalone**) та містка «WoW Forever `16001` ↔ ШІ-штурман Коля» для публічного релізу на CurseForge.

---

## 1. Потік даних

```mermaid
flowchart TD
    Game["Клієнт WoW Forever (Interface 16001)"] --> Core["43 Lua-модулі MykolaCompanion v5.2.3"]
    Core -->|"/reload, логаут, /mykolasync"| SV["WTF/.../SavedVariables/MykolaCompanion.lua + MykolaAccountData"]
    Core -->|"У грі: Оверлеї (Сумки / Уніфікований Банк / Персонаж / Торговець / Профи / Бари / Таланти N)"| PlayerUI["Підсвітка слотів, кутові мітки Шмоту/Їжі/Рецептів/Квестів, тултіпи ForeverItemsDB, MykolaTalentSidePanel"]
    Core -->|"Події TAXIMAP_OPENED + позиція гравця"| RouteEng["Core/RouteEngine.lua + Data/QuestRouteDB.lua"]
    Core -->|"Кнопка «Копіювати промпт для ШІ»"| Modal["ExportModal (Ctrl+C -> будь-який ШІ)"]
    SV --> CLI["tools/mykola_cli.py (status / find / audit / lookup / sync / validate / package / deploy / release)"]
    ForeverDB["Сусідні аддони (dev-only) + foreverchanges.pro"] --> Builders["tools/build_*_db.py + sync_forever_db.py"]
    ForeverDB --> CLI
    Builders --> DataLua["Data/*.lua (Recipes, QuestItems, QuestRoute, ForeverItems, PreBis, ProfLeveling)"]
    Web["Веб-пошук (перевірка кастомних механік Forever)"] --> Kolya["ШІ-штурман Коля (GEMINI.md / AGENTS.md / SKILL.md)"]
    CLI --> Kolya
    Kolya --> Player["Маршрути, аудит банку, білди, квести, патчі"]
```

---

## 2. Структура файлів (`43` модулі у `.toc` + `Media/` + `tools/` + `docs/`)

Усі Lua-модулі завантажуються у строгому порядку з [MykolaCompanion.toc](../MykolaCompanion.toc) через спільний неймспейс `local _, ns = ...` (це утримує кількість top-level `local` у межах `< 150`, глибоко нижче ліміту Lua 5.1 у `200`).

### Ядро, медіа і локалізація
| Файл | Призначення |
|---|---|
| `Init.lua` | Версія `5.2.3`, іконка `Media\Textures\MykolaIcon`, типографіка `NotoSans-Regular.ttf` ("L") + `ApplyFont`, **`IsSecretValue` / `SafeString` / `SafeNumber`** (`16001` combat safety), `Utf8Lower` / `Utf8Sub`, константи `SKILL`, `DIFF`, `FOOD_TIER`, `GEAR_SPEC_COLORS`, `QUEST_TAIL_TIER`, `REAGENT_BAG = 5`, `BUYBACK_LIMIT = 12`, `DEFAULT_SETTINGS` (вкл. `bisPhase = "P0"`, `routeShowIncomplete = true`, `rememberLastTab = true`, `showGearSpecMarkers`, `useFLBScoring`, `hideQuestTrackerInRaid = "OFF"`, `gearOffSpec = "AUTO"`, `showSpecBagTint`, `hideBagnonUpgradeArrows`, `showRecipeMarkers`, `recipeOnlyOwnProfs`), `GetLang()` / `SetLang()` |
| `Media\Textures\MykolaIcon.tga`, `Media\Textures\Tabs\Tab*.tga`, `Media\Fonts\NotoSans-Regular.ttf` | Фірмова сапфірово-золота емблема `MC` (`256x256` RGBA `.tga`), `8` ілюстрованих банерів вкладок (`256x128` 32-bit RGBA) та кириличний шрифт `Noto Sans` |
| `Locale/enUS.lua`, `ukUA.lua`, `ruRU.lua` | Синхронізована локалізація UI, підказок, баз предметів, квест-хвостів, бази Forever, маркерів шмоту/рецептів, КД, Waylaid Crates, авто-логера, опційної інтеграції FLB, авто-приховування трекера в рейді, FAQ, маршрутів, білдів, BiS (`P0` + `P1`) і калькулятора проф (**991 ключ**) |
| `MykolaCompanion.lua` | Дебаунсена та бойова (`InCombatLockdown()`) оркестрація подій (вкл. `MERCHANT_SHOW`/`MERCHANT_UPDATE`, `PLAYER_EQUIPMENT_CHANGED`, `UPDATE_INSTANCE_INFO`, `ZONE_CHANGED_NEW_AREA`, `TRADE_SKILL_LIST_UPDATE`, `QUEST_TURNED_IN`) і реєстрація 15 груп слеш-команд (`/mykola`, `/mykolaprofs`, `/mykolacrates`, `/mykolabis`, `/mykolacd`, `/mykolafaq`, `/mykolasettings`, `/mykolaroute`, `/mykolabars`, `/mykolabuilds`, `/mykolaexport`, `/mykolasync`, `/mykolapull`, `/mykolasell`, `/mykolaah`) |

### Бази даних (`Data/`)
| Файл | Призначення |
|---|---|
| `Data/CookingDB.lua` | **79** кулінарних інгредієнтів WoW Forever у `COOKING_DB` (`maxGrey` до `365`, `raidFood = true` для `240–300+`, `alwaysAH`) + **5** `VENDOR_SPICES` (очищено від SoD) |
| `Data/ProfessionsDB.lua` | **38** книг бібліотеки Штормграду (`LIBRARY_BOOKS`), **6** квестових тригерів (`QUEST_PROTECTED`), **25** реагентів Інчанту (Тир 1–5 + `247786`), **12** позицій тканини (`TAILORING_CLOTH_DB`), **8** шовків/перлів (`PROTECTED_CRAFT_MATS`), **98** `ALWAYS_AUCTION_DB` (трава, руда, зливки, камені, шкіра, стихії, самоцвіти, риба) |
| `Data/WaylaidCratesDB.lua` | Автономна база **30** ящиків *Waylaid Crates* (`Merchant's Favor`), усіх матеріалів та точок здачі `A`/`H` |
| `Data/RecipesDB.lua` | **475** позицій реагентів (`REAGENT_SKILLS`) із точними проміжками кольорів для всіх професій, **166** `FOOD_EFFECTS` + **`FOOD_SKILL`** (мінімальний тир рецепта їжі, включно з `crit` 240+, без 9 SoD-рецептів), **48** `VENDOR_FILLERS` та **9** `ORE_TO_BARS` (згенеровані через `build_recipes_db.py`) |
| `Data/TalentBuildsDB.lua` | Точні Forever `16001` дерева (`FOREVER_CLASS_TREE_IDS`, `FOREVER_CLASS_NODES` з `spellByNode`/`maxByNode`) і **32 куровані 51-очкові білди** для всіх **9 класів** |
| `Data/QuestItemsDB.lua` | Автогенерована карта зв'язків предметів і квестів: **3,096** `QUEST_ITEM_LINKS` + **2,866** `QUEST_META` (фракція, рівень, повторюваність, RU/EN назва, ознака стартера), зібрана через `build_quest_db.py` (разом із `EXTRA_QUESTS` / `EXTRA_REPEATABLE` / `EXTRA_OBJECTIVES` / `LEARNED_OBJECTIVES`) |
| `Data/QuestRouteDB.lua` | Карта логістики квестів WoW Forever: **55** зон, **35** данжів (`en/ru/uk`), **67** перельотів, **23** морських/повітряних транспортів (`en/ru/uk`), **1,681** НПС, **4,860** точок здачі (`ENDS`) та **5,193** стартові/квестові точки (`SPOTS`), зібрана через `build_route_db.py` |
| `Data/ForeverItemsDB.lua` | Автономна база знань WoW Forever (`601` предмет, `ns.FOREVER_ITEMS`): **12** курованих секретів/ключів/валют (*Эхо*→*Алое знамя*, *Спальний мішок*, *Tarnished Undermine Real*, ключі Крол'дока, *Blackmaw Pouch*), **39** об'єктів табору `Camping 101`, **26** креслень табору, **315** рецептів `Merchant Favor` та **209** кастомних стартерів квестів (вкл. **`req`/`qty`** для `150` *Craftsman's Writ* — жива ціна готового предмету на аукціоні), зібрана через `build_forever_items_db.py` |
| `Data/PreBisDB.lua` | Автономна база Пре-Рейд (`P0`) та Фаза 1: Рейди + Т1 (`P1`) BiS (`22` спеки Forever на `9` класів, `1,241` унікальний предмет, `16` слотів), згенерована через `build_bis_db.py` |
| `Data/ProfLevelingDB.lua` | База прокачки 1–300 для `8` крафт-проф (`117` реагентів, `152` кроки з точними проміжними виробами та джерелами рецептів), згенерована через `build_prof_calc_db.py` |

### Бізнес-логіка (`Core/`)
| Файл | Призначення |
|---|---|
| `Core/Professions.lua` | Зчитування живих професій через Forever `16001` API `GetProfessions()` / `GetProfessionInfo()` із фолбеком на `GetSkillLineInfo` і `MealbookChar` + локалізація `GetLocalizedProfName` / `GetProfTooltipLines` для компактної шапки |
| `Core/ProfessionEngine.lua` | Оцінювач кольору скіл-апу (`EvalRuns`: `ORANGE > YELLOW > GREEN > FUTURE > NONE`), live-кеш `CaptureLiveProfessionRecipes()` (`C_TradeSkillUI`), профіль їжі (`CLASS_FOOD_PROFILES`, `EvaluateFoodForPlayer` з фільтром тиру `FOOD_SKILL` за рівнем гравця `GetMinFoodSkillForLevel`) і **аналізатор рецептів для всіх 9 класів/спеків/проф** (`EvaluateRecipeForPlayer`, `InvalidateRecipeCache` з перевіркою типу броні/зброї, магічних шкіл, `"Уже известно"` і фільтра `recipeOnlyOwnProfs`) |
| `Core/ProfCalcEngine.lua` | Динамічний калькулятор прокачки 1–300 (`cur -> 300` або `1 -> 300`), вирахування проміжних заготовок і залишків у сумках+банку, `+20%` буфер, ціни `Auctionator` vs NPC, UA/RU/EN текстовий звіт (без кирилиці в EN) і 1-клік експорт в **`Auctionator.API.v1.CreateShoppingList`** |
| `Core/WaylaidCratesEngine.lua` | Рейтинг **30** *Waylaid Crates* за ціною за 1 `Merchant's Favor` через живі ціни `Auctionator`, облік сумок+банку, текстовий план і експорт списку покупок в `Auctionator` |
| `Core/CombatLogger.lua` | Безпечний авто-логер боїв (`LoggingCombat` + `advancedCombatLogging=1` із відкладенням під час бою) для `classic.warcraftlogs.com` і `foreverlogs.gg` |
| `Core/QuestTrackerGuard.lua` | Taint-free та combat-safe авто-приховування списку квестів Blizzard (`ObjectiveTrackerFrame` / `QuestWatchFrame` / `WatchFrame`) та кастомних трекерів (`Questdon`, `Kaliel's Tracker`, `Questie`, `MonkeyQuest`) у рейді (3 режими: `OFF` / `RAID_BG` / `RAID_ONLY`, лише `SetAlpha(0)` + `SetScale(0.001)` поза боєм, команда `/mykola tracker`) |
| `Core/FLBBridge.lua` | Ізольований read-only адаптер до публічного runtime API `_G.ForeverLevelingBiS_API` (`v2–v9`, без копіювання чи читання файлів `ForeverLevelingBiS\Data\*.lua`): кешований індекс `GetFLBWishEntry` (захист Wish List від вендора, `itemString` суфікси й `by`-альти), `GetFLBSpecLines`, `ScoreItemWithFLB`, `GetFLBGain` (з `{ later = true }` до 60 рів.), дебаунс-підписки `OnChanged` / `OnWishListChanged` із захистом `InCombatLockdown()` |
| `Core/BisEngine.lua` | Трекер Пре-Рейд (`P0`) та Фаза 1: Рейди + Т1 (`P1`) BiS (22 спеки з поділом Arms/Fury, автовизначення активного спеку + збереження вибору, перевірка надітого/сумок/банку з точним суфіксним зіставленням `DoesItemMatchBisUid` / `ownedByName`, локалізація UA/RU/EN) |
| `Core/GearEngine.lua` | Оцінювач найкращої власної екіпіровки під Дуал-спек (`Active Spec` vs `Off-Spec`): сканує `CharacterFrame` (17 слотів), Сумки й Банк (варіант A: надіте+сумки конкурують напряму, банк підсвічується лише якщо кращий), розбирає Forever `ruRU`/`enUS` тултипи, враховує суфіксні BiS-бонуси, речі «на виріст» та дає `%` до надітого (`/mykola geardebug`) |
| `Core/LockoutEngine.lua` | Акаунт-трекер КД (`MykolaAccountData`): рейдові КД (`P1/P2/P3/All`), `12` данжів Реалу Нижньої шахти (Східні королівства та Калімдор), КД крафтів Forever (Місячна тканина 95г, Трансмут 23–47г + кеш `TradeSkillUI`, Сільничка 71г, Снігороб 9000 23г) і тижневі квести |
| `Core/QuestEngine.lua` | Безпечний детектор завершених квест-хвостів (`TAIL`) та забутих квестових речей поза журналом (`FORGOTTEN`); захищає ключі (`IsKeyItem` / `classID == 13`), багаторазові T0.5/призовні інструменти (`REUSABLE_QUEST_TOOLS`: `22115`, `21986`, `22056`), повторювані квести (`qm.rep`), активні квести (`GetActiveQuestSet`), реагенти проф, їжу та екіп |
| `Core/RouteEngine.lua` | Мультимодальний логістичний навігатор: трекінг відкритих перельотів (`TAXIMAP_OPENED` + імпорт із `OpenMapCharDB` / `OpenXPCharDB`), світова проєкція координат, Dijkstra-граф по відомих перельотах, кораблях/дирижаблях Forever і Каменю повернення, класифікатор категорій (`WRIT` / `WEEKLY` / `DAILY` / `DUNGEON`) + фільтр, сортування `From me` / `Chain route` і керування пінами (`SetRouteWaypoint` / `ClearRouteWaypoint`, опція `routeSetWaypoint`) |
| `Core/Scanner.lua` | Скан сумок (включно з `ReagentBag 5`), банку, живих цін `Auctionator.API.v1`, статусу квестів `C_QuestLog`, шмоту (1–18 слотів), талантів `C_Traits` (з `v2`-кодом і Дуал-спеком), репутацій, голди й каменя повернення |
| `Core/Snapshot.lua` | Захищене збереження `MykolaCharacterData` (ніколи не затирає `isComplete`/`questLevel` і нульові поля на `PLAYER_LOGOUT`), кешування `outdatedBarSpells` і генератор `BuildAIPromptText(detailedMode)` |
| `Core/Classifier.lua` | 11-кроковий класифікатор `ClassifyItem` (`0..10`: `Override [*]` → Книги → Захищені квести → Реагенти всіх проф → Інчант/Тканина/Перли → Спеції → Кулінарія → `ALWAYS_AUCTION` → Чужі ремесла → **Квест-хвости `TAILS` через `QuestEngine`** → **Захист квестів `classID == 12` і секретів/табору/незданих стартерів `ForeverItemsDB`** → Сірий мотлох) + `EvaluateAuctionProfit()` (5% комісія АХ, депозит, поріг +5с і ×1.25 від вендора) |
| `Core/Actions.lua` | Строго одностороннє перекладання `Банк ↔ Сумки` у перевірено порожні слоти (`VENDOR`, `AUCTION`, `KEEP`, `TAILS` — пріоритет під сумку реагентів, без свопів), продаж вендору з лімітом **12 слотів (`BUYBACK_LIMIT`)**, ручні override |
| `Core/SpellRanks.lua` | Індексація максимальних рангів у книзі заклинань, сканер слотів `1..180` (прямі спели + макроси `#showtooltip` / `/cast` / `/use`), безпечний апгрейдер поза боєм і білий список даунранків |
| `Core/TalentAdvisor.lua` | Менеджер білдів per-Dual-Spec (`selectedBySpec`), прев'ю інших класів, парсер/експортер Forever `v2` кодів і посилань, покроковий солвер `EvaluateTalentPlan` (`1..51`) + резолвер іконок (`SPEC_ICON_SPELL` → `GetSpellTexture`) |

### Інтерфейс та оверлеї (`UI/`)
| Файл | Призначення |
|---|---|
| `UI/ExportModal.lua` | Модальне вікно `MykolaExportModal` («Копіювати промпт для ШІ» та кастомні звіти `PROFS`, автовиділення для `Ctrl+C`) |
| `UI/SettingsPanel.lua` | Вкладка `SETTINGS`: перемикач мови (`Українська / Русский / English`), шрифту (`Noto Sans (L)` / `Arial Narrow` / `WoW`), відкриття на останній вкладці (`rememberLastTab`), тултип біля курсора, вибір офф-спеку шмоту (`AUTO`/`OFF`/спек), тумблери оверлеїв/мінікарти/маркерів рецептів (`showRecipeMarkers`, `recipeOnlyOwnProfs`), пороги `Auctionator`, рядок копіювання GitHub та скидання |
| `UI/FaqPanel.lua` | Вкладка `[?]` (`FAQ`, `/mykolafaq`): скролена довідка з живими `24x24` прев'ю усіх кутових квадратиків/рамок/підсвіток, розбором нюансів і перенесеною шпаргалкою кліків та слеш-команд |
| `UI/LockoutsPanel.lua` | Вкладка `LOCKOUTS` («КД», `/mykolacd`): акаунт-матриця твинків із перемикачем *Рейди* (фільтр фаз) / *Профи й Вікліки* / *Данжі (Реали Нижньої шахти по 2 материках)* + видалення твинків і ручне оновлення |
| `UI/MainWindow.lua` | Головне вікно у стилі FDJ (`674x712` / `648x591` інсет, `8px` симетрія, плоскі бронзові кнопки `CreateFlatButton`, завжди видимий скролбар `AttachForeverScrollBar`, фіксований `CloseButton`) із **2 рядами ілюстрованих банерів `152x58`** (Ряд 1: `ITEMS` меню `VENDOR`/`AUCTION`/`KEEP`, `TAILS`, `PROFS`, `LOCKOUTS`; Ряд 2: `ROUTE`, `BARS`, `BUILDS`, `BIS`) та футером (`SETTINGS`, `[?]`, підсумок, `ШІ`, `Reload`), компактною шапкою професій, `Ctrl+ЛКМ` приміркою в Гардеробній, пошуком, фільтрами та taint-free ПКМ-меню |
| `UI/MinimapButton.lua` | Перетягувана кнопка біля мінікарти з живим лічильником категорій і застарілих скілів у тултіпі |
| `UI/BagOverlays.lua` | Кольорові рамки-бордери крафту + підсвітка спец-сумок (`showSpecBagTint`) + **верхній кут (`markerCorner`: `TOPRIGHT` за замовчуванням / `TOPLEFT`) Найкращого Шмоту (`GearEngine`: Персонаж 17 слотів / Сумки / Банк, золота рамка «на виріст»), Їжі та Рецептів** + **нижній-лівий квадрат Квестів** у сумках, `ReagentBag 5`, `BankFrame`/`BankPanel` (`ScanBankChildren`, `/mykola bankdebug`), `MerchantFrame` та ізольованих адаптерах **Bagnon / Combuctor, Baganator, ElvUI Bags** + підказки в тултіпах (38 книг бібліотеки, енциклопедія `AppendForeverTooltip`, `AppendWaylaidCrateTooltip`, `AppendGearSpecTooltip` + тег `[Залишити]`, `AppendRecipeTooltip`, вердикт `Диз vs Аук vs Вендор`) та якір тултипів біля курсора `GameTooltip_SetDefaultAnchor` (`/mykola cursor`) |
| `UI/ProfessionBadges.lua` | Бейджі `Сумки` / `Банк` + кількість можливих крафтів і **квадратики спеку праворуч у найсильнішого рецепта категорії (`BuildSpecWinnerMap`, `showProfListSpecMarks`)** прямо в списку рецептів `Blizzard_Professions` |
| `UI/BarOverlays.lua` | Червоно-оранжеві рамки та стрілка апгрейду (і фіолетовий маркер `M` для макросів) на панелях Blizzard / Bartender4 / ElvUI / Dominos + поради в `TooltipDataProcessor` |
| `UI/TalentOverlays.lua` | Інтеграція в `Blizzard_PlayerSpells`: верхня смужка `MykolaTalentAdvisorBar`, права панель `MykolaTalentSidePanel` (`296px`, іконки білдів `30x30`, кроків `26x26`, шрифти `11–14pt`), меню білдів, модал імпорту `v2`, підсвітка рангів `cur/target` і тегів `NEXT` прямо на дереві |

### Інструменти та документація (ігноруються грою та `.pkgmeta`)
| Шлях | Призначення |
|---|---|
| `tools/mykola_cli.py` | Дворежимний CLI-комбайн (зовнішнє dev-репо `MykolaCompanion-Dev\` через `.wow_root`/`MYKOLA_WOW_ROOT` та безпечний sidecar `MykolaCompanion-CLI\`): `status` (з лімітом 40 квестів), **`find`** (миттєвий пошук по сумках, банку, шмоту, квестам, перельотам і репутаціям + `--flights`), `audit` (4 категорії разом із `ХВОСТИ`), `lookup` (пошук по `..\MykolaCompanion\Data\*` + опційних сусідах), **`sync`** (maintainer-only `--apply --web`), `validate` (у CLI-режимі перевіряє `0 .toc / 0 .lua`; у dev-репо — паритет версій і секретів), **`package`** (збірка обох ZIP у `dist/`), **`deploy`** (швидкий локальний тест у `AddOns\`), **`release`** (публікація на CurseForge API через `.curseforge_token`) |
| `tools/build_recipes_db.py` | Генератор `Data/RecipesDB.lua` (`475` реагентів, `48` філерів, `9` руд→зливків, `166` `FOOD_EFFECTS` + `FOOD_SKILL`) з `AtlasLootClassic`, `Mealbook` (`123` живих рецепти, 9 SoD виключено) і `ForeverFishing` |
| `tools/build_quest_db.py` | Генератор `Data/QuestItemsDB.lua` (`3,096` зв'язків, `2,866` квестів, вкл. `EXTRA_QUESTS`, `EXTRA_REPEATABLE`, `EXTRA_OBJECTIVES`, `LEARNED_OBJECTIVES`, `EXTRA_FLAGS` і чистку гомогліфів) з `DonData` та `Spoken ruRU` (з фолбеком збереження локалізації) |
| `tools/build_route_db.py` | Генератор `Data/QuestRouteDB.lua` (`55` зон, `35` данжів, `67` перельотів, `23` транспортів, `1,681` НПС, `4,860` точок здачі, `5,193` стартові/квестові точки) з `DonData`, `OpenMap`, `OpenXP_ruRU` і `Spoken ruRU` |
| `tools/build_forever_items_db.py` | Генератор `Data/ForeverItemsDB.lua` (`601` запис: куровані секрети, табір `Camping 101`, креслення, `Merchant Favor`, стартери квестів без помилкового `fac` на `Craftsman's Writ`) із `DonData`, `WhatsTraining/Camelot`, `Spoken ruRU` та `foreverchanges.pro` |
| `tools/build_bis_db.py` | Генератор `Data/PreBisDB.lua` (`22` спеки Forever, `1,241` предмет: Пре-Рейд `P0` + Фаза 1 Рейди `Onyxia / Barrow Deeps / Hyjal` і Т1 сети `SETS3`) з `foreverchanges.pro` та `Dropdon`/`FDJ` |
| `tools/build_prof_calc_db.py` | Генератор `Data/ProfLevelingDB.lua` (`8` крафт-проф 1–300, `117` реагентів/вендорів, `152` кроки) з `foreverchanges.pro` та `AtlasLootClassic` |
| `tools/sync_forever_db.py` | Контроль 100% покриття кулінарних інгредієнтів із `Mealbook/Recipes_Forever.lua` (123 живих рецепти, 9 SoD виключено) |
| `cli/AGENTS.md`, `cli/README.md`, `cli/SKILL.md` | Шаблони для окремого CurseForge-безпечного пакета `MykolaCompanion-CLI` (`0 .toc / 0 .lua`, монтується поруч у `Interface\AddOns\MykolaCompanion-CLI\`) |
| `GEMINI.md`, `AGENTS.md`, `.agents/` | Системні інструкції Колі та універсальний контракт для інших ШІ-асистентів |
| `README.md`, `docs/`, `docs/CURSEFORGE.md` | Документація для CurseForge (`X-Curse-Project-ID: 1893799`, готовий опис сторінки), гравців і розробників |
| `.pkgmeta` | Конфіг CurseForge Packager (вирізає `.curseforge_token`, `.wow_root`, `.env`, `cli/`, `docs/`, `tools/`, `.agents/`, `AGENTS.md`, `GEMINI.md`, `README.md`, `.gitignore`) |

---

## 3. Ключові інженерні рішення під WoW Forever (`16001`)

1. **Строге розділення `ReagentBag (5)` і Банку:** `Init.lua` гарантує відсутність перетину `GetBagIDs()` і `GetBankBagIDs()`, а `Core/Actions.lua` робить лише односторонні переноси у перевірено порожні слоти (`PopEmptySlot` з пріоритетом спец-сумок), що виключає випадкові свопи чи втрату предметів.
2. **Уніфікований `16001` Банк і не-перекривні кути слотів:** `BagOverlays.lua` обходить сучасні `BankFrame` / `BankPanel` / `AccountBankPanel` рекурсивно через `ScanBankChildren` та розводить індикатори по різних точках слоту: рамка = професії, **TOPRIGHT за замовчуванням (перемикається на TOPLEFT у налаштуваннях)** = шмот/їжа/рецепти, **BOTTOMLEFT** = квест-хвости (залишаючи `BOTTOMRIGHT` під лічильник стаку).
3. **Асинхронна безпека та `InCombatLockdown()`:** події групуються через `C_Timer.NewTimer`, а будь-які зміни панелей дій, зрізів `SavedVariables` або ребілди UI у бою автоматично чекають на `PLAYER_REGEN_ENABLED`.
4. **Захист від UI-taint:** жодних викликів застарілого `UIDropDownMenu` — усі випадаючі списки та контекстні меню побудовані на власних `BackdropTemplate`-фреймах; `TooltipDataProcessor` і `Auctionator.API.v1` обгорнуті в `pcall` і `hooksecurefunc`.
5. **Контроль кириличного шрифту `FRIZQT__.TTF`:** у клієнті `16001` символи на кшталт `✓`, `►`, `▼`, `▶`, `◀`, `✕`, `➔`, `★` малюються порожніми квадратами `[]`, тому у `.lua` дозволені лише ASCII (`v`, `>`, `X`, `[+]`) та вбудовані текстури WoW; `mykola_cli.py validate` блокує такі символи автоматично.
6. **Движок талантів `C_Traits`:** `Scanner.lua` і `TalentAdvisor.lua` читають дерева через `C_ClassTalents.GetActiveConfigID()` / `C_Traits.GetNodeInfo()` / `GenerateImportString()` і вміють працювати з `PlayerSpellsFrame.TalentsFrame`, який завантажується на вимогу разом із `Blizzard_PlayerSpells`.
7. **Чистий корінь клієнта та розділення CurseForge/CLI:** сам аддон живе у `Interface\AddOns\MykolaCompanion\` (`X-Curse-Project-ID: 1893799`), а безпечний AI CLI sidecar без `.toc`/`.lua` пакується окремо для `Interface\AddOns\MykolaCompanion-CLI\`. Після правок у `.toc` потрібен повний рестарт клієнта, а зміни всередині `.lua` підтягуються через `/reload`.
