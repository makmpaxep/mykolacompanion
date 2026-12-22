---
name: mykola-wow-tools
description: >-
  Guide to the MykolaCompanion-CLI utilities and WoW Forever databases (bundled
  Data/*.lua plus optional installed neighbor addons). Use when checking character
  state, looking up a quest/NPC/recipe/build/crate, running a bag/bank audit, or
  validating the addon setup.
---

# WoW Forever CLI Tools & Database Reference (`MykolaCompanion-CLI`)

## 1. CLI Commands (`tools/mykola_cli.py`)
Run from the `MykolaCompanion-CLI\` root directory (Python 3.10+, standard library only):

* **Live character status** (automatically finds the newest `..\..\..\WTF\Account\...\SavedVariables\MykolaCompanion.lua`; prints level, XP, location, gold, Hearthstone, professions, `v2` talents, Pre-BiS progress, gear, outdated action bar spells, and quests with the **40-quest** Forever limit):
  ```powershell
  python tools/mykola_cli.py status
  ```
* **Fast SavedVariables search & flight list** (searches bags, bank, equipped gear, active quests, known flights, and reputations in one call; `--flights` lists all known flight paths grouped by continent):
  ```powershell
  python tools/mykola_cli.py find "<ID_or_name>"
  python tools/mykola_cli.py find --flights
  ```
* **Offline 4-bucket bag & bank audit** (`VENDOR`, `AUCTION`, `KEEP`, `TAILS`) mirroring WoW Forever safety rules:
  ```powershell
  python tools/mykola_cli.py audit
  ```
* **Cross-addon lookup** across all bundled databases in `..\MykolaCompanion\Data\` (`CookingDB`, `ProfessionsDB`, `RecipesDB`, `TalentBuildsDB`, `PreBisDB`, `ProfLevelingDB`, `ForeverItemsDB`, `QuestItemsDB`, `QuestRouteDB`, `WaylaidCratesDB`) plus optional installed neighbor addons (`Mealbook`, `SpokenQuestsAudioShared_ruRU`, `DonData`, `WhatsTraining/Camelot`, `ForeverDungeonJournal`):
  ```powershell
  python tools/mykola_cli.py lookup "<ID_or_name_EN_or_RU>"
  ```
* **Hygiene & sibling addon validator** (verifies `MykolaCompanion-CLI\` has **0 `.toc` / 0 `.lua` files**, then runs the full validation suite against `..\MykolaCompanion\`: 41 `.toc` modules, UTF-8, Lua syntax, `<150` top-level locals, no forbidden `FRIZQT__.TTF` glyphs, `973` synced `EN/UK/RU` locale keys, `32` 51-pt talent builds, `PreBisDB`, `ProfLevelingDB`, `WaylaidCratesDB`, `ForeverItemsDB`, icons, and safety invariants):
  ```powershell
  python tools/mykola_cli.py validate
  ```

---

## 2. Optional Neighbor Addons (`..\` inside `Interface\AddOns\`)
> The addon is 100% standalone. Only check these folders when they happen to be installed alongside `MykolaCompanion\`.

* **`..\SpokenQuestsAudioShared_ruRU\generated\`** — `ruRU <-> ID` bridge (`title_table.lua`, `text_table.lua`, `npc_name_lookups.lua`).
* **`..\DonData\Data\`**:
  * `ATT_Quests.lua` (`ns.ATT_QUESTS`) — quest **START / GIVER (`s=`)** coordinates, faction, min level, prerequisites.
  * `Extra_Quests.lua` (`ns.QUEST_ENDS[qID] = { mapID, x, y, npcID }`) — **TURN-IN** coordinates!
  * `Quest_Texts.lua` — quest texts, starter NPC `s="..."`, turn-in NPC `e="..."`.
  * `Spawns.lua` — mob/NPC/object spawns.
* **`..\OpenMap\Data\Forever\`** — `CaveMinimap.lua`, `Places.lua`, `FlightData.lua`:
  * **Boats:** `Powderfuse Port (Riverglades) <-> Steamwheedle Port (Tanaris)`, `Stormwind <-> Auberdine`, `Menethil Harbor -> Southshore -> Auberdine` loop, `Menethil <-> Theramore`, `Booty Bay <-> Ratchet`, `Feathermoon <-> Forgotten Coast`.
  * **Airships (`Skyborne`):** `Alterac Mountains <-> Zephras Isle`, `Mulgore <-> Zephras Isle` (plus Horde zeppelins).
  * **New Flight Masters:** `Farholde Keep` (A) / `Rog'mar` (H) in Riverglades; `Tainted Foothills` / `Summit of Eternity` (Neutral) in Mount Hyjal.
  * **Custom Forever Dungeons:** *The Hall of Thanes* (13–20), *Ruins of Lordaeron* (15–22), *Excavation Site: Wetlands* (26–33), *City of Dalaran* (28–35), *The Drowned City* (35–42), *Krol'dok Stronghold* (40–47), *Alcaz Prison* (48–55), *Blackmaw Hold* (55–60), *Shaper's Terrace* (58–60).
* **`..\Mealbook\Recipes_Forever.lua`**, **`..\WhatsTraining\Crafting\Recipes\Camelot\`**, **`..\ForeverDungeonJournal\`**, **`..\ForeverFishing\`**, **`..\AtlasLootClassic\`** — additional reference databases if installed.
* **`..\..\..\WTF\Account\<ACCOUNT>\SavedVariables\`** — `MykolaCompanion.lua` (character snapshot & account lockouts), optional `Auctionator.lua` (AH price database), `Questdon.lua` / `DonData.lua`.

---

## 3. Quest Protocol (Common WoW Forever Traps)
1. **Quest Log Capacity = `40` (NOT `20`).** Seeing `20/40` means half the log is still free.
2. **Never confuse Start vs Turn-In coordinates:** always verify `Extra_Quests.lua` (`ns.QUEST_ENDS`) and `Quest_Texts.lua` (`e=`) before directing a player to turn in a ready quest.
3. **Underground / Escort NPCs:** flat `[X, Y]` pins don't show Z-axis caves, cellars, or moving escort paths — check `Quest_Texts.lua` and `CaveMinimap.lua` when an NPC appears missing.

---

## 4. Addon Safety Invariants
1. **Protected Forever Raid Food (`raidFood = true`, 20 items in `CookingDB.lua`):** `12184`, `12202`, `12203`, `3712`, `3404`, `3730`, `5471`, `12223`, `7974`, `13755`, `13756`, `13759`, `13760`, `13888`, `13889`, `13893`, `18255`, `20424`, `21024`, `249796` — NEVER vendor (plus `maxGrey >= 250` class-spec / feast cooking mats are protected when useful for the player's class).
2. **Enchanting / Cloth / Trade Goods:** `ENCHANTING_DB` (except starter mote `247786` at skill `100+`), `TAILORING_CLOTH_DB`, `PROTECTED_CRAFT_MATS`, `ALWAYS_AUCTION_DB`, `WAYLAID_CRATE_BY_ID`, and `38` Stormwind Library books (`LIBRARY_BOOKS`) NEVER classify as `VENDOR`.
3. **Quest Tails & Buyback:** quest items (`classID == 12`) and `sellPrice == 0` items are never vendored; keys (`classID == 13`), reusable quest tools (`22115`, `21986`, `22056`), repeatable quests (`qm.rep`), active log quests, reagents, and food are never placed in `TAILS`; merchant selling is hard-capped at `12` slots per click.
4. **CurseForge Safety:** NEVER place `.toc` or `.lua` files inside `MykolaCompanion-CLI\`, and NEVER edit files inside `..\MykolaCompanion\`.

---

## 5. External Verification
When local databases lack an answer or conflict (custom WoW Forever quests, fresh patch changes, dungeon mechanics, cave entrances, builds), search the web to confirm facts before answering.
