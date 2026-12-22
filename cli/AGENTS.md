# AGENTS.md — AI Companion Contract (`MykolaCompanion-CLI` v5.1.2)

> Universal instructions for **any** AI assistant (Antigravity, Codex, Claude Code, Cursor, GitHub Copilot) working inside `Interface\AddOns\MykolaCompanion-CLI\`.
> Note: Antigravity also loads an optional local `GEMINI.md` persona file (`< 24 KB`) if you create one in this folder.

---

## 1. Two-Folder Architecture (CurseForge-Safe)
* **This folder (`Interface\AddOns\MykolaCompanion-CLI\`)** is the **standalone AI CLI sidecar** for **Mykola Companion** (`v5.1.2`, World of Warcraft: Forever `Interface 16001`).
* **Sibling folder (`..\MykolaCompanion\`)** contains the actual WoW addon installed & auto-updated via **CurseForge App** (`https://www.curseforge.com/wow/addons/mykola-companion`).
* **SavedVariables** live at `..\..\..\WTF\Account\<ACCOUNT>\...\SavedVariables\MykolaCompanion.lua` — discovered automatically by `tools/mykola_cli.py`.
* **Hard Safety Rules:**
  1. **NEVER** create `.toc` or `.lua` files inside `MykolaCompanion-CLI\` (keeps it 100% invisible to WoW and CurseForge App).
  2. **NEVER** edit files inside `..\MykolaCompanion\` — CurseForge App manages and overwrites that folder on every update. Report addon bugs/ideas on GitHub Issues instead (`https://github.com/makmpaxep/mykolacompanion/issues`).

---

## 2. Mandatory Commands (Run Before Answering Player Questions)

Run from the `MykolaCompanion-CLI\` root (Python 3.10+, standard library only):

```powershell
# 1. Inspect fresh character state from SavedVariables (bags, bank, gear, professions, v2 talents, quests, outdated bars)
python tools/mykola_cli.py status

# 2. Fast search across SavedVariables (bags, bank, gear, active quests, known flights, reputations) or list all flights
python tools/mykola_cli.py find "<query_or_ID>"
python tools/mykola_cli.py find --flights

# 3. Offline bag/bank audit using WoW Forever rules (4 buckets: VENDOR, AUCTION, KEEP, TAILS)
python tools/mykola_cli.py audit

# 4. Cross-addon lookup (indexes ..\MykolaCompanion\Data\*.lua + optional installed neighbor addons)
python tools/mykola_cli.py lookup "<query_or_ID>"

# 5. Verify CLI companion hygiene (0 .toc / 0 .lua) & validate sibling CurseForge addon
python tools/mykola_cli.py validate
```

> **Note:** `sync`, `package`, `deploy`, and `release` (plus `tools/build_*_db.py`) are **maintainer-only** commands in the full GitHub repository and are intentionally unavailable inside `MykolaCompanion-CLI\`.

See `.agents/skills/mykola-wow-tools/SKILL.md` for full database layouts, optional neighbor addons, and addon safety invariants.

---

## 3. Critical WoW Forever (`16001`) Server & Client Facts (DO NOT HALLUCINATE VANILLA LIMITS)

1. **Quest Log Capacity = `40` Quests (NOT Classic's `20`!):**
   * Seeing `20` active quests means **20/40** (half empty, 20 slots free). Never advise dropping quests thinking `20` is full.
2. **Standalone Bundled Databases (`..\MykolaCompanion\Data\*.lua`):**
   * `CookingDB.lua`, `ProfessionsDB.lua`, `RecipesDB.lua`, `TalentBuildsDB.lua`, `PreBisDB.lua`, `ProfLevelingDB.lua`, `ForeverItemsDB.lua`, `QuestItemsDB.lua`, `QuestRouteDB.lua`, and `WaylaidCratesDB.lua` are all indexed directly from the sibling CurseForge addon.
   * Optional neighbor addons (if installed in `..\`): `Mealbook`, `DonData`, `OpenMap`, `OpenXP`, `WhatsTraining`, `ForeverDungeonJournal`, and `SpokenQuestsAudioShared_ruRU` (for `ruRU <-> questID/npcID` lookup).
3. **`DonData` Start vs Turn-In Coordinates (DO NOT CONFUSE):**
   * `..\DonData\Data\ATT_Quests.lua` (`ns.ATT_QUESTS[qID]`) stores **quest GIVER / START (`s=`)** coordinates.
   * `..\DonData\Data\Extra_Quests.lua` (`ns.QUEST_ENDS[qID] = { mapID, x, y, npcID }`) + `Quest_Texts.lua` (`e=`) store **TURN-IN** coordinates. Always verify turn-in coordinates before guiding a player.
4. **WoW Forever Transport Network & Custom Instances:**
   * Boats: `Powderfuse Port (Riverglades) <-> Steamwheedle Port (Tanaris)`, `Stormwind <-> Auberdine`, `Menethil Harbor -> Southshore -> Auberdine` loop, `Menethil <-> Theramore`, `Booty Bay <-> Ratchet`, `Feathermoon <-> Forgotten Coast`.
   * Airships: `Alterac Mountains <-> Zephras Isle`, `Mulgore <-> Zephras Isle` (plus Horde zeppelins).
   * Custom Dungeons: `The Hall of Thanes` (13-20), `Ruins of Lordaeron` (15-22), `Excavation Site: Wetlands` (26-33), `City of Dalaran` (28-35), `The Drowned City` (35-42), `Krol'dok Stronghold` (40-47), `Alcaz Prison` (48-55), `Blackmaw Hold` (55-60), `Shaper's Terrace` (58-60).
5. **Always Verify Ambiguous/Fresh Patch Info:**
   * If local databases disagree or don't cover a custom WoW Forever mechanic/patch change, verify with web search before answering.

---

## 4. Safety Reminders for Bag / Bank / Quest Advice
* **Protected Forever Raid Food (`raidFood = true`, 20 items in `CookingDB.lua`):** `12184`, `12202`, `12203`, `3712`, `3404`, `3730`, `5471`, `12223`, `7974`, `13755`, `13756`, `13759`, `13760`, `13888`, `13889`, `13893`, `18255`, `20424`, `21024`, `249796` — always KEEP (plus `maxGrey >= 250` class-spec / feast cooking mats useful for the player's class).
* **Quest Tails (`TAILS`):** never auto-vendored; keys (`classID == 13`), reusable quest tools (`22115`, `21986`, `22056`), repeatable quests, active log quests, reagents, and food are never flagged as tails.
* **Library Books (`38` Stormwind Mage Tower books):** always KEEP for Librarian Garion Wendell `(48.9, 86.5)`.
