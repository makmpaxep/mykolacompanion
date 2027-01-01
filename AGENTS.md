# AGENTS.md — Technical Contract for AI Assistants (`MykolaCompanion` v5.2.3)

> Universal repository instructions for **any** coding/gaming AI assistant (Antigravity, Codex, Claude Code, Cursor, GitHub Copilot) working in the external dev repo (`MykolaCompanion-Dev\`).
> Note: Antigravity also loads `GEMINI.md` locally if present (optional gitignored persona file; `AGENTS.md` is the committed repository contract). Both are excluded from CurseForge release ZIPs via `.pkgmeta`.

---

## 0. Mandatory Versioning, 3-Folder Workflow & Secret Safety

1. **Three-Folder Clean Layout (NO CurseForge "Ignore" Needed):**
   * **`MykolaCompanion-Dev\`** (outside the WoW client folder, linked via gitignored `.wow_root` or `MYKOLA_WOW_ROOT`) — full GitHub dev repo (`.git/`, source code, `tools/`, `cli/`, `docs/`, `dist/`, gitignored `.curseforge_token`). Open AI coding chats here.
   * **`_forever_\Interface\AddOns\MykolaCompanion\`** — clean CurseForge-managed addon folder (auto-updated by CurseForge App). For fast local testing during development, run `python tools/mykola_cli.py deploy` (then `/reload` in WoW).
   * **`_forever_\Interface\AddOns\MykolaCompanion-CLI\`** — player AI chat sidecar (`0 .toc / 0 .lua`), untouched by CurseForge App auto-updates.
2. **Mandatory Version Bump Rule (ALWAYS Before Release):**
   * Whenever ANY `.lua`, `.toc`, `Data/*.lua`, or user-facing feature/fix changes in the addon, **ALWAYS bump the version** (`patch`: `5.2.3 -> 5.2.4`, `minor`: `5.3.0`, etc.) in **both** `MykolaCompanion.toc` (`## Version:`) AND `Init.lua` (`ns.VERSION = "..."`, enforced by `validate`).
   * Sync the version number in `README.md`, `cli/AGENTS.md`, `cli/README.md`, `docs/USER_GUIDE.md`, `docs/ARCHITECTURE.md`, and add a changelog entry in `docs/ROADMAP.md` (`docs/CURSEFORGE.md` stays intentionally version-free so the CurseForge page description stays evergreen across patches).
   * Run `python tools/mykola_cli.py validate`, `python tools/mykola_cli.py package`, commit & push to GitHub (plus tag `vX.Y.Z`), and publish the new ZIP to CurseForge via `python tools/mykola_cli.py release` (always preview with `--dry-run` first).
   * **DB Sync & Release Cycle Rule:** Before cutting a DB-sync patch, inspect `git diff --stat Data/` (never ship an empty or timestamp-only release), cross-check manually maintained tables (`Data/CookingDB.lua` via `sync_forever_db.py` & `Core/LockoutEngine.lua` Undermine Reals vs `ForeverDungeonJournal`), update any changed DB counts across all docs, and **NEVER** run `deploy` during release (let CurseForge App update `AddOns\MykolaCompanion\`).
3. **Secret Safety (HARD RULE):**
   * **NEVER** print, echo, commit, log, or package `.curseforge_token`, `.env`, or any API key into git, docs, or ZIP archives (`validate` and `package` strictly enforce this).

---

## 1. Project Identity & Goals
* **Name:** `MykolaCompanion` (`Version: 5.2.3`, `Interface: 16001`, CurseForge ID: `1893799`, All Rights Reserved)
* **Target Client / Mode:** **World of Warcraft: Forever** (official Blizzard Classic+ mode on **`Interface 16001`** client engine).
* **Dual Mission:**
  1. In-game smart companion (`Reagent Sorter`, `Forever Secrets & Camp Encyclopedia Tooltips`, `Quest Tails`, `Profs 1-300 + Auctionator Shopping List`, `Settings & Language Switcher`, `Logistics Quest Route Planner`, `Action Bar Rank Guard`, `Talent Builds Advisor`, `Pre-Raid & Phase 1 BiS`) & zero-dependency AI telemetry bridge (`ExportModal`) + dual-mode CLI (`tools/mykola_cli.py`, packaged separately as CurseForge-safe `MykolaCompanion-CLI-<version>.zip` from `cli/`).
  2. Clean, combat-safe, **100% standalone** multi-language (`UA / RU / EN`) public addon published on **CurseForge** (`https://www.curseforge.com/wow/addons/mykola-companion`; `Auctionator` is the only recommended optional companion).

---

## 2. Mandatory Commands (Run Before Answering or After Code Edits)

Run from the `MykolaCompanion-Dev\` repository root:

```powershell
# 1. Inspect fresh character state from SavedVariables (bags, bank, gear, professions, v2 talents, quests, outdated action bars)
python tools/mykola_cli.py status

# 2. Fast search across SavedVariables (bags, bank, gear, active quests, known flights, reputations) or list all flights
python tools/mykola_cli.py find "<query_or_ID>"
python tools/mykola_cli.py find --flights

# 3. Offline bag/bank audit using Forever rules (4 buckets: VENDOR, AUCTION, KEEP, TAILS)
python tools/mykola_cli.py audit

# 4. Cross-addon lookup (indexes CookingDB, ProfessionsDB, RecipesDB, TalentBuildsDB, PreBisDB, ProfLevelingDB, ForeverItemsDB, QuestItemsDB, QuestRouteDB, WaylaidCratesDB, Mealbook, Spoken ruRU tables, DonData, Camelot, ForeverDungeonJournal)
python tools/mykola_cli.py lookup "<query_or_ID>"

# 5. MANDATORY validator after ANY .lua / .toc / DB / doc edit
python tools/mykola_cli.py validate

# 6. Maintainer-only: check whether neighbor WoW Forever addons (DonData, OpenMap, Mealbook, AtlasLootClassic, Dropdon, etc.) updated vs standalone Data/*.lua
#    Requires local neighbor addons installed in Interface\AddOns\. Pass --apply (--web for foreverchanges.pro) to rebuild stale DBs + run validate automatically!
python tools/mykola_cli.py sync
python tools/mykola_cli.py sync --apply --web

# 7. Validate and build BOTH clean ZIPs into dist/ (CurseForge addon + CurseForge-safe MykolaCompanion-CLI sidecar)
python tools/mykola_cli.py package

# 8. Maintainer-only: copy clean runtime build into Interface\AddOns\MykolaCompanion\ for local /reload test
python tools/mykola_cli.py deploy

# 9. Maintainer-only: publish dist/MykolaCompanion-<ver>.zip to CurseForge API (reads gitignored .curseforge_token)
python tools/mykola_cli.py release --dry-run
python tools/mykola_cli.py release --changelog "### vX.Y.Z ..."

# Individual DB builders (if you need to rebuild a single database manually):

# Rebuild Data/RecipesDB.lua (475 REAGENT_SKILLS + 48 fillers + 166 FOOD_EFFECTS + FOOD_SKILL) from AtlasLootClassic + Mealbook + ForeverFishing
python tools/build_recipes_db.py

# Rebuild Data/QuestItemsDB.lua (3096 item links, 2866 quests, incl. Extra_Quests/EXTRA_REPEATABLE) from DonData + Spoken ruRU
python tools/build_quest_db.py

# Verify CookingDB & ProfessionsDB coverage against Mealbook/Recipes_Forever.lua (123 live recipes)
python tools/sync_forever_db.py

# Rebuild Data/QuestRouteDB.lua (55 zones, 35 dungeons, 67 flights, 23 transports, 1681 NPCs, 4860 ends, 5193 spots)
python tools/build_route_db.py

# Rebuild Data/ForeverItemsDB.lua (601 standalone Forever secrets, camp utilities, keys, currencies & custom item-starts)
python tools/build_forever_items_db.py

# Rebuild Data/PreBisDB.lua (22 WoW Forever specs, 1241 standalone Level 60 Pre-Raid + Phase 1 Raids/T1 BiS items from ForeverChanges & FDJ)
python tools/build_bis_db.py

# Rebuild Data/ProfLevelingDB.lua (8 crafting profs 1-300, 117 reagents/vendors, 152 steps, ForeverChanges + AtlasLootClassic)
python tools/build_prof_calc_db.py
```

---

## 3. Critical WoW Forever (`16001`) Server & Client Facts (DO NOT HALLUCINATE VANILLA LIMITS)

1. **Quest Log Capacity = `40` Quests (NOT Classic's `20`!):**
   * Seeing `20` active quests means **20/40** (half empty, 20 slots free). Never advise dumping quests thinking `20` is full.
2. **Localized Client (`ruRU`) vs English Neighbor Addons:**
   * The player's UI language in-game is Russian (`ruRU`), while `DonData`, `Leveldon*`, `OpenXP`, and `ForeverDungeonJournal` are English.
   * Use `..\SpokenQuestsAudioShared_ruRU\generated\{title_table.lua, text_table.lua, npc_name_lookups.lua}` (or `mykola_cli.py lookup`) as the exact `ruRU <-> questID/npcID` bridge (and `OpenXP_ruRU\Names.lua` / `OpenXPCharDB` for build-time route names and discovered flight bootstrap).
3. **`DonData` Start vs Turn-In Coordinates (DO NOT CONFUSE):**
   * `DonData\Data\ATT_Quests.lua` (`ns.ATT_QUESTS[qID]`) stores **quest GIVER / START (`s=`)** coordinates.
   * `DonData\Data\Extra_Quests.lua` (`ns.QUEST_ENDS[qID] = { mapID, x, y, npcID }`) + `Quest_Texts.lua` (`e=`) store **TURN-IN** coordinates. Always check `QUEST_ENDS` before guiding a player to turn in a completed quest.
4. **Surface Map Pin Traps (`Questdon`):**
   * `Questdon` plots flat `[X, Y]` pins from `ATT_QUESTS` without Z-axis / underground awareness or live escort state (`Доступно: только по данным, не подтверждено`). For missing NPCs, check `Quest_Texts.lua`, `DonData\Data\Spawns.lua`, `..\OpenMap\Data\Forever\CaveMinimap.lua`, and per-character caches in `WTF\Account\...\SavedVariables\{Questdon.lua, DonData.lua}`.
5. **WoW Forever Transport Network & New Instances (Source: `..\OpenMap\Data\Forever\{Places.lua,FlightData.lua}` & `..\DonData\Data\Services.lua`):**
   * **DO NOT give Vanilla-only travel routes!** WoW Forever adds direct sea/air connections:
     * **Boats:** `Powderfuse Port (Riverglades) <-> Steamwheedle Port (Tanaris)`, `Stormwind <-> Auberdine`, `Menethil Harbor -> Southshore -> Auberdine` loop, plus Classic `Menethil <-> Theramore`, `Booty Bay <-> Ratchet`, `Feathermoon <-> Forgotten Coast`.
     * **Airships (`Skyborne`):** `Alterac Mountains <-> Zephras Isle`, `Mulgore <-> Zephras Isle` (plus Horde `Orgrimmar / Undercity / Grom'gol` zeppelins).
     * **New Flight Masters:** `Farholde Keep` (A) & `Rog'mar` (H) in Riverglades; `Tainted Foothills` & `Summit of Eternity` (Neutral) in Mount Hyjal.
     * **Forever Dungeons (`Places.lua`):** `The Hall of Thanes` (13-20), `Ruins of Lordaeron` (15-22), `Excavation Site: Wetlands` (26-33), `City of Dalaran` (28-35), `The Drowned City` (35-42), `Krol'dok Stronghold` (40-47), `Alcaz Prison` (48-55), `Blackmaw Hold` (55-60), `Shaper's Terrace` (58-60).
6. **Client Engine (`16001`) API Surface:**
   * **Talents:** Modern `C_Traits`, `C_ClassTalents`, `PlayerSpellsFrame.TalentsFrame` (`Blizzard_PlayerSpells`), NOT Classic `GetTalentInfo`. Talent `v2` strings live in `Data/TalentBuildsDB.lua` (32 curated 51-pt builds across all 9 classes).
   * **Professions:** `GetProfessions()` / `GetProfessionInfo()` (fallback `GetSkillLineInfo`, `MealbookChar`) + live `C_TradeSkillUI` caching (`MykolaCharacterData.liveProfMats`).
   * **Containers & Bank UI:** `C_Container` everywhere; WoW Forever adds **`ReagentBag` (`bagID = 5`)**, which MUST remain strictly disjoint from `ns.GetBankBagIDs()` in `Init.lua`. Use `ns.IsBankOpen()` (event-backed via `BANKFRAME_OPENED`/`BANKFRAME_CLOSED`) instead of raw `BankFrame:IsShown()` so **Bagnon / Combuctor**, **Baganator** (official `RegisterCornerWidget` API), and **ElvUI Bags** isolated adapters work seamlessly without breaking Blizzard default bags/bank. `UI/BagOverlays.lua` inspects modern `16001` unified `BankFrame` / `BankPanel` / `AccountBankPanel` hierarchies via `EnsureBankOverlayHooks` + recursive `ScanBankChildren` (diagnose with `/mykola bankdebug`), plus hooks `CharacterFrame` paperdoll slots for Dual-Spec Best-Owned Gear Markers (`Core/GearEngine.lua`).
   * **Auction Prices:** `Auctionator.API.v1` wrapped in `pcall`; profit logic in `Core/Classifier.lua` accounts for 5% AH cut + `C_AuctionHouse.CalculateCommodityDeposit` risk.
   * **Tooltips & Menus:** `TooltipDataProcessor.AddTooltipPostCall` + `hooksecurefunc` (including `GameTooltip_SetDefaultAnchor` cursor tracking via `cursorTooltip` / `/mykola cursor`, `LIBRARY_BOOKS` turn-in hints, **`ForeverItemsDB` encyclopedia hints via `AppendForeverTooltip` / `/mykola forever` + red wrong-faction starter warnings + live Auctionator cost & owned count for `Craftsman's Writ` required items**, **`EvaluateRecipeForPlayer` / `RefreshMerchantOverlays` / `AppendRecipeTooltip` spec-aware recipe markers on `MerchantFrame`, Bags, Bank & Tooltips**, and Gear Disenchant range+`%` vs Auction vs Vendor verdicts via `Auctionator.API.v1.GetDisenchantPriceByItemLink`); use custom `BackdropTemplate` popups (NEVER Blizzard `UIDropDownMenu`, to prevent taint).
   * **Combat Lockdown & Secret Values (`16001`):** Defer `SaveSnapshot`, UI rebuilds, and bar spell/macro upgrades whenever `InCombatLockdown()` is true until `PLAYER_REGEN_ENABLED`. Always guard combat-tainted cooldowns, `UnitName("target")`, and `CHAT_MSG_*`/`UNIT_SPELLCAST_SUCCEEDED` payloads with `ns.IsSecretValue` / `ns.SafeString` / `ns.SafeNumber` (`Init.lua`) before comparing or lowercasing.

---

## 4. Coding & Safety Invariants (Checked by `validate`)

1. **Architecture:** **43** `.lua` modules in `MykolaCompanion.toc` sharing `local _, ns = ...` (plus `Core\FLBBridge.lua` optional read-only `_G.ForeverLevelingBiS_API` runtime adapter — never touch `ForeverLevelingBiS\Data\*.lua`!, `Core\QuestTrackerGuard.lua` taint-free raid tracker auto-hide using `SetAlpha(0)` + `SetScale(0.001)` outside combat, `Media\Textures\MykolaIcon.tga` referenced by `## IconTexture` / `ns.MINIMAP_ICON`, `Media\Textures\Tabs\Tab*.tga` 256x128 32-bit RGBA banners, and `MykolaAccountData` account-wide SavedVariables). Keep top-level `local` declarations **< 150** per file (Lua 5.1 hard cap is `200`). Main UI (`674x712` / `648x591` inset, `8px` visible symmetry everywhere) uses FDJ-inspired flat bronze buttons (`ns.CreateFlatButton`), always-visible bronze scrollbars (`AttachForeverScrollBar`), and **2 semantic rows** of wide illustrated banner cards (`152x58`, semi-transparent bottom plaque): Row 1 (`ITEMS` dropdown consolidating `VENDOR`/`AUCTION`/`KEEP`, `TAILS`, `PROFS`, `LOCKOUTS`) and Row 2 (`ROUTE`, `BARS`, `BUILDS`, `BIS`), plus aligned `21px`-rail footer buttons for `SETTINGS` (`UI\SettingsPanel.lua`: Language/Font switchers, `rememberLastTab`, overlays/tooltip toggles, Gear Off-Spec selector, optional `useFLBScoring` toggle, 3-mode `hideQuestTrackerInRaid` selector, specialty bag tint, **WCL/Forever auto-combat-log toggles**, Auctionator thresholds & selectable GitHub link) and `[?]` FAQ (`UI\FaqPanel.lua`, `/mykolafaq`: visual color legend with slot previews, nuances FAQ & controls cheatsheet). `Core\GearEngine.lua` evaluates best owned gear per slot across Character/Bags/Bank for Active Spec (Cyan) and Dual Spec / Off-Spec (Violet) + gold-rimmed future upgrades (optionally using FLB `ScoreItem` without ever mixing scales), backed by suffix-exact BiS matching (`DoesItemMatchBisUid` / `ownedByName` in `BisEngine.lua`). `LOCKOUTS` (`Core\LockoutEngine.lua` + `UI\LockoutsPanel.lua`, `/mykolacd`) tracks account-wide Raid Lockouts (P1/P2/P3/All dropdown), 12 Undermine Real dungeons split across Eastern Kingdoms & Kalimdor, Craft CDs (Mooncloth 95h, Transmute 23-47h, Salt Shaker 71h, Snowmaster 9000 23h + TradeSkillUI cooldown caching), Weekly Quests, and live manual/auto **Combat Log** (`Core\CombatLogger.lua`, `/mykola log`). `PROFS` (`1-300` + **Waylaid Crates (Merchant's Favor) calculator** sub-tab `Data\WaylaidCratesDB.lua` + `Core\WaylaidCratesEngine.lua`, `/mykolacrates`, protected from `VENDOR` + `Auctionator.API.v1.CreateShoppingList` export `/mykolaprofs`), `ROUTE` (`/mykola pin`), `BIS` (`/mykolabis`), and `FitCheckboxHitRect`.
2. **Forbidden `FRIZQT__.TTF` Unicode Glyphs:** NEVER put `✓`, `►`, `▼`, `▶`, `◀`, `✕`, `➔`, `★` (`U+25B6/BA/BC/C0, U+2605, U+2713, U+2715, U+2794`) inside `.lua` strings — WoW `16001` cyrillic font renders them as `[]` boxes! Use ASCII (`v`, `>`, `X`, `[+]`) or built-in textures (`Interface\RaidFrame\ReadyCheck-Ready`, `Interface\Buttons\UI-SortArrow`).
3. **Reagent, Food & Quest Safety:**
   * Enchanting mats (`ENCHANTING_DB`, except Forever starter mote `247786` when skill >= `100`), Tailoring cloth (`TAILORING_CLOTH_DB`), `PROTECTED_CRAFT_MATS` (pearls/spider silk), `ALWAYS_AUCTION_DB` (`98` gems, ores, bars, stones, herbs, leather, elementals, alchemy fish), **`38` Stormwind Library books (`LIBRARY_BOOKS`)**, Quest items (`classID == 12`, `QUEST_PROTECTED`), and Forever `240-300+` Raid Food (`raidFood = true`, `20` critical must-keep items) **NEVER** classify as `VENDOR`.
   * **Food, Recipe & Quest Corner Markers (`UI/BagOverlays.lua` & `Core/ProfessionEngine.lua`):** Top-Right (default, switchable to Top-Left via `markerCorner`) = level-aware (`ns.FOOD_SKILL` / `GetMinFoodSkillForLevel`) 4-tier Food/Cooking match & unlearned Spec/Off-Spec Recipe markers on Bags/Bank/`MerchantFrame` (`PRIMARY` Cyan / `ALT_SPEC` Violet / `FEAST` Gold / `SECONDARY` Blue; `stamina` only for tank specs; `recipeOnlyOwnProfs = true` default + armor/weapon filtering); Bottom-Left = Quest items (`TAIL` Red completed leftover vs `FORGOTTEN` Yellow unaccepted/abandoned).
   * **`Core/QuestEngine.lua` Guardrails:** Keys (`classID == 13` or `"ключ"`/`key`), reusable summon/T0.5 quest tools (`REUSABLE_QUEST_TOOLS`: `22115`, `21986`, `22056`), repeatable quests (`qm.rep`), active log quests, craft reagents, `FOOD_EFFECTS`, library books, and gear/sellable consumables are NEVER placed in `TAILS`; items in `TAILS` are **never** auto-vendored.
   * Merchant selling in `Core/Actions.lua` is hard-capped at **`12` slots per click** (`ns.BUYBACK_LIMIT = 12`).
   * Bank transfers are strictly one-way into verified empty slots (never swap).
4. **Locale & Build Parity:**
   * Keep `Locale/enUS.lua`, `Locale/ukUA.lua`, and `Locale/ruRU.lua` 100% key-synchronized (**`991`** keys).
   * Every preset in `Data/TalentBuildsDB.lua` must use valid `FOREVER_CLASS_NODES` IDs, stay within `maxByNode`, sum to `51` points matching `split`, and sync `order` steps.
5. **Clean Client Root & Three-Folder Workflow:** Dev repo lives completely outside the WoW client folder (linked via gitignored `.wow_root` or `MYKOLA_WOW_ROOT`, with gitignored `.curseforge_token` and excluded from CurseForge via `.pkgmeta`); `cli/` holds the player-facing sidecar templates packaged into `dist/MykolaCompanion-CLI-<version>.zip` (strictly zero `.toc`/`.lua` files, extracted next to the CurseForge addon as `Interface\AddOns\MykolaCompanion-CLI\`). Only `deploy` (and explicit CLI deployment) touch `Interface\AddOns\`.
