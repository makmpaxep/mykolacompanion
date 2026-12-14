# 🚀 Дорожня карта `MykolaCompanion` (WoW Forever & CurseForge)

---

## Розвиток аддона `MykolaCompanion`

### ✅ Реалізовано
* [x] **v1.0:** Базовий логер координат, квестів і сумок у `SavedVariables`.
* [x] **v2.0:** База кулінарії WoW Forever (132 рецепти), GUI із 3 вкладками, кнопка мінікарти, інтеграція `Auctionator`.
* [x] **v3.0:** Повна модульна структура (`Init`, `Locale`, `Data`, `Core`, `UI`), локалізація `UA / RU / EN`, сканер шмоту/талантів/репутацій/голди, `ExportModal`, ручний Override `[★]`, 12-слотовий Buyback-запобіжник і `.pkgmeta`.
* [x] **v3.2 (All-Professions Engine):** Автогенерована база `Data/RecipesDB.lua` із `AtlasLootClassic`, `Mealbook`, `ForeverFishing` через `build_recipes_db.py`, живий кеш `C_TradeSkillUI`, кольорові рамки прокачки в сумках/банку (`BagOverlays.lua`), підтримка `ReagentBag 5`, бейджі `Сумки/Банк` у вікні професій (`ProfessionBadges.lua`), реальна математика прибутку Auctionator (5% комісія + депозит `C_AuctionHouse`).
* [x] **v4.0 (Action Bar Rank Guard):** Індексатор рангів книги заклинань, сканер панелей і макросів (`SpellRanks.lua`), оверлеї та підказки на барах Blizzard / Bartender4 / ElvUI / Dominos (`BarOverlays.lua`), вкладка `Панелі (BARS)` із безпечним апгрейдом поза боєм та ігнором даунранків.
* [x] **v4.2.0 (Forever Talent Builds Advisor):** Точна база вузлів `16001` і **30 курованих білдів** для всіх 9 класів (`TalentBuildsDB.lua`), прив'язка до Дуал-спеку (`TalentAdvisor.lua`), вкладка `Білди (BUILDS)`, інтеграція в `Blizzard_PlayerSpells` із верхньою смужкою, збільшеною боковою панеллю `MykolaTalentSidePanel` з іконками, імпортом/експортом `v2`-кодів і `NEXT`-оверлеями (`TalentOverlays.lua`), контроль гліфів `FRIZQT__.TTF` і валідація білдів у `mykola_cli.py`.
* [x] **v4.2.1 (Docs & CLI Upgrade):** Публічний `README.md`, універсальний контракт `AGENTS.md`, розширений `mykola_cli.py lookup` (із підтримкою російських баз `SpokenQuestsAudioShared_ruRU` + `DonData/Spawns.lua`), базові доки з урахуванням 40-слотового журналу квестів Forever і розрізненням `ATT_QUESTS` vs `QUEST_ENDS`.
* [x] **v4.3.0 (OpenXP RU, 16001 Bank, Food Tiers & Quest Tails — 29 модулів / 432 ключі):**
  * **Живий перекладач OpenXP (`OpenXPRuDB.lua`, `OpenXPTranslator.lua`, `OpenXPWidget.lua`, `build_openxp_ru_db.py`):** 1,981 назва квестів + 9,519 точних фраз у перетягуваному, масштабованому віджеті `/mykolaoxp`.
  * **Уніфіковані банківські оверлеї `16001`:** рекурсивне сканування `BankFrame`/`BankPanel`/`AccountBankPanel` (`ScanBankChildren`, `/mykola bankdebug`).
  * **4-рівневі кутові мітки Їжі (`FOOD_TIER` + `FEAST`):** Блакитний/Фіолетовий/Золотий/Синій квадрати (`174` `FOOD_EFFECTS`), прибрано зайву витривалість для не-танків.
  * **Детектор Квест-хвостів (`QuestItemsDB.lua`, `QuestEngine.lua`, `build_quest_db.py`, вкладка `Хвости` / `TAILS`):** `2,948` зв'язків / `2,743` квести, червоні/жовті нижні кутові квадрати, суворий захист ключів/повторюваних/активних квестів, повний аудит `UA/RU/EN` і документації.
* [x] **v4.4.0 (Logistics Quest Route Planner & 2-Row UI — 31 модуль / 497 ключів):**
  * **Вкладка `Маршрут` (`ROUTE` — `QuestRouteDB.lua`, `RouteEngine.lua`, `build_route_db.py`):** групує готові й активні квести за локаціями від найближчих до дальніх (`From me` або `Chain route`) з урахуванням відкритих і невідкритих перельотів (`TAXIMAP_OPENED` + `OpenMapCharDB` / `OpenXPCharDB`), кораблів/дирижаблів Forever, трамваю, Каменя повернення, клікабельних міток на мапі та перемикача **`Мітка`** (`cbRoutePin` / `routeSetWaypoint` / `ClearRouteWaypoint` / `/mykola pin` + `FitCheckboxHitRect`) (`/mykolaroute`, `/маршрут`).
  * **Дворядна шапка вкладок (`640x594`):** Ряд 1 (`VENDOR`, `AUCTION`, `KEEP`, `TAILS`) + Ряд 2 (`ROUTE`, `BARS`, `BUILDS` + запасний слот).
  * **Бібліотека Штормграду, Диз-вердикт & Підказки біля курсора:** розширено `LIBRARY_BOOKS` до всіх `38` книг із золотим тултипом здачі `(48.9, 86.5)`, додано тултип-порівняння `Диз vs Аук vs Вендор` на екіпіровці через `Auctionator.API.v1` та постійний якір підказок біля курсора `cursorTooltip` (`/mykola cursor`).
  * **Хардкорні фікси аудиту:** захист `Snapshot.lua` від затирання `isComplete`/`questLevel` на `PLAYER_LOGOUT` та квест-залежний захист витратників (наприклад, ракетниця `[10444]` при активному `[3449]`).
* [x] **v4.4.1 (Прибирання OpenXP-перекладача та тотальний мовний аудит — 28 модулів / 486 ключів):**
  * **Видалено перекладач OpenXP (`OpenXPRuDB.lua`, `OpenXPTranslator.lua`, `OpenXPWidget.lua`, `build_openxp_ru_db.py`, `/mykolaoxp`):** автор самого OpenXP переклав аддон, тож залишився лише легкий імпорт відкритих перельотів із `OpenXPCharDB` та статичних назв у `build_route_db.py`.
  * **Повний аудит граматики `UA / RU / EN` + БД:** виправлено росіянізми/суржик (`Професії:`, `бенкет`, `лляна`, `ШІ`, `Рів.`, `продажу`, `Твіст печаток`, `Громова Скеля`, `нужен инчантер`, `Другой материк`), додано українську локалізацію данжів і транспортів Forever у `QuestRouteDB.lua` (`DUNGEON_UK`, `TRANSPORT_UK`), очищено латинські гомогліфи (`c`→`с`, `X`→`Х`) у `QuestRouteDB` і `QuestItemsDB`.
* [x] **v4.5.0 (Standalone Енциклопедія WoW Forever у тултіпах & CurseForge Listing — 29 модулів / 526 ключів):**
  * **Автономна база `Data/ForeverItemsDB.lua` (`build_forever_items_db.py`, `569` записів):** секретні пасхалки (*Эхо* → *Алое знамя*, *Уютний спальний мішок*, *Student Fodder*), усі **39** об'єктів табору `Camping 101` + **26** креслень, валюти/ключі (*Tarnished Undermine Real*, *Blackmaw Pouch*, ключі Крол'дока), **312** рецептів `Merchant Favor` та **180** кастомних стартерів квестів із точкою здачі й live-статусом виконання (`/mykola forever`, захист від `VENDOR` у `Classifier.lua`).
  * **Готовий релізний опис CurseForge (`docs/CURSEFORGE.md`):** повний опис 100% standalone-архітектури (`Auctionator` — єдиний рекомендований опціональний компаньйон), усіх модулів, Forever-тултипів та ШІ-прослойки (`ExportModal` + `mykola_cli.py`).
* [x] **v5.0.0 (CurseForge Public Release Suite — 34 модулі / 725 ключів):**
  * **Пре-Рейд BiS (`Data/PreBisDB.lua` + `Core/BisEngine.lua`):** `21` спек Forever, `861` предметів, `#1 BiS + альти`, `Ctrl+ЛКМ` примірка в Гардеробній та типографіка `NotoSans-Regular.ttf` ("L").
  * **Калькулятор прокачки проф 1–300 + Shopping List для Auctionator (`Data/ProfLevelingDB.lua` + `Core/ProfCalcEngine.lua`):** `8` крафт-проф (`134` реагентів, `148` кроків), динаміка від поточного скілу, `+20%` буфер, мінус сумки/банк та експорт у **`Auctionator.API.v1.CreateShoppingList`**.
  * **Вкладка `Налаштування` (`UI/SettingsPanel.lua`) та фірмова іконка `MC` (`Media/Textures/MykolaIcon.tga`):** об'єднане меню сумок `Сумки v`, перенесений із шапки вибір мови (`UA/RU/EN`), шрифти, якір тултипа біля курсора, пороги Auctionator, шпаргалка команд, єдина емблема для `.toc` / портрета / мінікарти / CurseForge та повний UA/RU/EN аудит (вкл. `BAR_BADGE_MACRO` і локалізацію кроків/експорту).
  * **Маркери рецептів для всіх класів/спеків/проф + Диз-діапазон + Фракційний захист стартерів (`ProfessionEngine.lua` + `BagOverlays.lua`):** квадратики в `TOPLEFT` на невивчених корисних рецептах у вікні торговця (`MerchantFrame`), у сумках/банку та тултипах (з урахуванням типу броні/зброї, магічних шкіл і тумблера **«Тільки мої профи»** в `SETTINGS`), очікуваний діапазон розпилу + `%` топ-матеріалу на шмоті, яскраве червоне попередження про чужу фракцію на стартерах (`ForeverItemsDB` — `601` предмет, без хибних фракцій на `Craftsman's Writ`), а також оновлені автономні БД (`QuestItemsDB`: `3,093`/`2,857` із `EXTRA_QUESTS`/`EXTRA_REPEATABLE`, `QuestRouteDB`: `5,154` точок).

---

### 📋 Наступні кроки після публікації на CurseForge (`v5.0+`)
* [x] **Перевірка крафтових реагентів Camelot (`WhatsTraining/Crafting/Recipes/Camelot/*.lua`):** підтверджено `0` невідомих інгредієнтів у `RecipesDB`/`ProfessionsDB`/`CookingDB`, а табірні предмети `Camping 101`, креслення та рецепти `Merchant Favor` винесено в `ForeverItemsDB.lua`.
* [x] **Auctionator Shopping List для закупівлі реагентів:** реалізовано експорт у 1 клік прямо з вкладки `PROFS`.
* [x] **Вкладка налаштувань та довідки в UI (`SETTINGS`):** винесено всі приховані слэш-опції, пороги Auctionator та мови у вікно аддона.
* [ ] **Скріншоти для CurseForge & перший релізний ZIP:** зробити живі скріншоти з клієнта (усі 8 вкладок + оверлеї + `MykolaTalentSidePanel`), зібрати релізний ZIP за `.pkgmeta` та завантажити на CurseForge під гілку **WoW Forever (`16001`)**.
* [ ] **Публічний GitHub-репозиторій (`Source URL` для CurseForge):** очистити публічні доки (`AGENTS.md` / `GEMINI.md`) від персонального контексту й локальних шляхів та залити повний код разом із CLI/AI-інструментами (`tools/mykola_cli.py`, `.agents/skills/`) на GitHub, прив'язавши його до сторінки CurseForge.
