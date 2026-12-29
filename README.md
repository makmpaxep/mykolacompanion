# Mykola Companion (`v5.2.2`)

[![Download on CurseForge](https://img.shields.io/badge/CurseForge-Download%20Addon-orange?logo=curseforge&logoColor=white)](https://www.curseforge.com/wow/addons/mykola-companion) [![Download AI CLI (.zip)](https://img.shields.io/badge/Download-AI%20CLI%20(.zip)-brightgreen?logo=github&logoColor=white)](https://github.com/makmpaxep/mykolacompanion/releases/latest) ![WoW Forever](https://img.shields.io/badge/WoW%20Forever-16001-blue) ![Languages](https://img.shields.io/badge/UI-EN%20%7C%20UK%20%7C%20RU-green)

> **100% Standalone QoL Suite for World of Warcraft: Forever (`Interface 16001` — Blizzard Classic+)** — smart reagent sorter, Forever secrets & camp encyclopedia tooltips, spec-aware vendor/bag recipe & dual-spec best-owned gear markers, quest leftover guard, 1–300 profession leveling & Auctionator shopping list calculator, account-wide lockouts & Undermine Reals tracker, logistics route planner, action bar rank guard, 32 audited Forever talent builds, 22-spec Pre-Raid & Phase 1 Raids BiS tracker, visual color-legend FAQ & zero-dependency AI telemetry bridge.

Languages built into the live **Settings** tab switcher (`Українська / Русский / English`, `991` synchronized keys, instant switching without `/reload`): **Ukrainian**, **Russian**, **English**.

---

## ✨ Key Features

### 1. 🎒 Smart Reagent Sorter, Quest Tails (`TAILS`) & Auctionator Engine
* Splits bags (including WoW Forever's **5th Reagent Bag**) and bank into a clean FDJ-inspired **2-row, 8-illustrated-banner window** (`674x712`, always-visible bronze scrollbars): Row 1 (**Bags v** dropdown consolidating Vendor/Auction/Keep, **Tails**, **Profs**, **Lockouts**) and Row 2 (**Route**, **Bars**, **Builds**, **BiS**), plus **Settings** and **[?]** (Visual Color Legend & FAQ) aligned in the bottom-left footer, topped with a compact localized professions bar (full skills on hover) and right-aligned character gold.
* Respects **WoW Forever custom professions & cooking up to 300+**, **`38` Stormwind Library books**, quest-protected items (`classID == 12` & active quest triggers), Enchanting reagents, Tailoring cloth, pearls/silks, herbs, ores, bars, stones, gems, elementals, and 20 protected Forever Raid Food staples.
* **Quest Leftovers & Forgotten Quest Items (`TAILS` / `QuestEngine`):** detects completed-quest leftovers (**Red** bottom-left square — safe to drop) and forgotten unaccepted/abandoned non-repeatable quest items (**Yellow** bottom-left square) across `3,095` item links / `2,864` quests (`QuestItemsDB.lua`). Never touches active log quests, repeatable quests, keys (`classID == 13`), reusable summon/T0.5 quest tools (`22115`, `21986`, `22056`), craft reagents, food, or gear — and **never** auto-vendors `TAILS`.
* Integrates with **Auctionator** (`Auctionator.API.v1`) and `C_AuctionHouse` deposit estimation to compare real net profit (after the **5% AH cut** and deposit risk) instead of blindly sending penny stacks to the Auction House.
* **Strictly safe actions:**
  * One-way bank transfers into verified empty slots (prefers Reagent Bag for crafting mats, never swaps).
  * Vendor sell hard-capped at **`12` slots per click** (`Buyback` safe).
  * Right-click **Override `[*]`** lets you pin any item permanently to Vendor, Auction, or Keep (blocks accidental `VENDOR` override on quest/no-sell items).

### 2. 🎨 Skill-Up Borders, Dual-Spec Gear Markers, Food Tiers & Unified `16001` Bank Overlays
* **Border-only profession skill-up highlights** & **subtle specialty-bag slot tinting** (`ReagentBag`, Enchanting, Herb, Mining, etc.) across Bags, Reagent Bag (`5`), Bagnon, and WoW Forever's unified `16001` `BankFrame` / `BankPanel` / `AccountBankPanel`:
  * **Orange-Red:** Optimal skill-up (`+1`) for your current profession ranks (`475` reagents in `RecipesDB.lua` + live `C_TradeSkillUI` cache).
  * **Yellow / Green:** Medium / Easy crafting skill-ups.
  * **Soft Orange:** Needed soon at upcoming skill ranks (< `300`).
* **Top-Right (configurable to Top-Left in Settings) Dual-Spec Best-Owned Gear Markers (`Core/GearEngine.lua`):** evaluates every armor/weapon/accessory across your **Character (`17` paperdoll slots), Bags, and Bank**:
  * **Cyan:** Best owned piece for your **Active Spec**.
  * **Violet:** Best owned piece for your **Dual Spec / Off-Spec** (`AUTO`-detected from talents, manually selectable, or `OFF` in `Settings`).
  * **Two Side-by-Side Squares (Cyan + Violet):** Best owned piece for **both** specs at once.
  * **Gold 1px Rim:** Stronger **"future upgrade"** waiting for higher level (`reqLevel > playerLevel` or Mail/Plate before lvl `40`).
  * Equipped + Bag items compete directly; Bank items are highlighted only if they beat what you carry on-person; tooltips display `%` vs equipped and a `[Keep]` protection tag.
* **Top-Right (configurable to Top-Left in Settings) Level-Aware Food & Cooking Corner Marker** (`166` entries in `FOOD_EFFECTS` + `FOOD_SKILL` tier filter): **Cyan** (best stat for active spec), **Violet** (top stat for an alt spec of your class), **Gold** (`FEAST` group/raid dishes & mats), **Soft Blue** (helpful utility stat; Stamina restricted to tank specs). Automatically filters by player level so lvl 58–60 characters only highlight 250+ endgame food (+225 *Plated Armorfish*), while lower-level alts still see level-appropriate dishes.
* **Top-Right (configurable to Top-Left in Settings) Recipe Spec Markers (Vendors, Bags, Bank & Tooltips):** highlights unlearned useful recipes for all 9 classes/specs (**Cyan** = Main Spec, **Violet** = Off-Spec, **Gold** = Raid/Group, **Soft Blue** = Useful Class/Bag utility), filters out wrong armor/weapons and `"Already known"` recipes, and defaults to **Only my professions** (toggleable in `SETTINGS`).
* **Bottom-Left Quest Corner Marker:** **Red** (completed quest leftover) / **Yellow** (forgotten quest item not in log).
* **WoW Forever Secrets, Camp & Starter Encyclopedia (`ForeverItemsDB.lua` — `602` entries):** hover any Forever secret puzzle item (e.g., 4 Echoes → *Scarlet Banner*, *Cozy Sleeping Bag*, *Student Fodder*), **Camping 101** profession campfire objects & blueprints (`39` + `26`), *Tarnished Undermine Real* / *Blackmaw Pouch* / dungeon keys, **Merchant Favor** recipes (`315`), or custom item-started quests (`210`, with bright red opposite-faction warnings on AH/bags and clean neutral *Craftsman's Writ* handling **plus live Auctionator crafted-item cost & `[have: X/Y]` owned count on all `150/150` Writs**) to see what it is, where it turns in, and whether it's already completed (toggle `/mykola forever`, guarded from `VENDOR`).
* Live **`Bags` / `Bank`** reagent craft-count badges **plus spec-colored squares** inside Blizzard's Professions recipe list (right-side **Cyan / Violet / Gold / Blue** square on the **strongest known rank** per category/stat without touching text colors, toggleable in `SETTINGS`), gold turn-in hints on Stormwind Library books, **Disenchant vs Auction vs Vendor** tooltip verdicts + min–max DE range & top material `%` on Uncommon/Rare/Epic gear (`Auctionator.API.v1` + 5% AH cut & Soulbound awareness), and an optional cursor-anchored default tooltip (`/mykola cursor`: `RIGHT` / `LEFT` / `OFF`).

### 3. ⚔️ Action Bar Spell Rank Guard (`BARS`)
* Scans action bars (`1..180`) on Blizzard default bars, **Bartender4**, **ElvUI**, and **Dominos** — including **macros** (`#showtooltip`, `/cast`, `/use`).
* Highlights outdated spell ranks on bars with crisp red-orange borders & up-arrows (or purple **`M`** badges for outdated macros), prints trainer notifications, and lets you upgrade all outdated buttons out of combat in **1 click** (or whitelist intentional downranks via the **`Downrank`** / **`Restore`** button or Right-Click).

### 4. 🌟 Forever Talent Builds Advisor (`BUILDS` & `N` Talent Frame)
* Includes **32 curated 51-point builds across all 9 classes** built on WoW Forever's `C_Traits` trees and synced per Dual Spec.
* Embeds a compact advisor bar inside `PlayerSpellsFrame`, a high-readability right-side drawer (`MykolaTalentSidePanel`) with real spell/spec icons and tooltips, and `cur/target` + **`NEXT`** overlays directly on talent nodes.
* Full support for **account-wide custom builds** (**Save My Build** in 1 click / **Use Current** in the Import modal) and clean **Forever `v2` talent code import/export** (legacy URLs still accepted).

### 5. 🗺️ Logistics Quest Route Planner (`ROUTE`)
* Groups ready turn-ins (`[READY]`) and active quest objectives (`[PROG]`) by location, sorted from **nearest to furthest** (`From me` or step-by-step `Chain route`).
* Accounts for **discovered vs undiscovered Flight Masters** (via `TAXIMAP_OPENED` + `OpenMap`/`OpenXP` bootstrap), WoW Forever ships/airships/tram, and your **Hearthstone** cooldown/bind location using `QuestRouteDB.lua` (`55` zones, `35` dungeons, `67` flights, `23` transports, `4,804` quest ends, `5,171` quest spots).
* Highlights **Crafting Orders (`[WRIT]`)**, **Weeklies (`[WEEKLY]`)**, **Dailies (`[DAILY]`)**, and **Dungeons (`[DUNGEON]`)** with distinct icons/colors and a 1-click category filter (`All / Writs+Wkly / Writs / Weeklies`). **Left-click** any row to place Blizzard's waypoint/arrow AND open the World Map directly on `[X, Y]` (**Right-click** sets pin only, or toggle **Pin** via `/mykola pin`).

### 6. 🧪 1–300 Profession Leveling, Waylaid Crates & Auctionator Calculator (`PROFS`)
* Includes both **Leveling 1–300** and a dedicated **Waylaid Crates (Merchant's Favor)** sub-tab (`/mykolacrates`): ranks all **30** crates by live Auctionator cost per Favor, shows all material alternatives, accounts for bags/bank, protects crates from `VENDOR`, adds live tooltips, and exports **Auctionator Shopping Lists** in 1 click.
* Covers all **8 crafting professions** (`134` reagents, `149` Forever leveling steps in `ProfLevelingDB.lua`) starting from your current skill (`cur -> 300`) or full `1 -> 300`, deducting reagents already in your bags and cached bank, factoring `"made along the way"` intermediates, and adding an optional `+20%` RNG buffer.
* Live **Auctionator** pricing vs NPC vendor supplies, **Shopping / Steps** views, Markdown export, and **1-click Send to Auctionator** (`CreateShoppingList`) directly into Auctionator's Shopping tab.

### 7. 🔒 Account-Wide Lockouts, Undermine Reals, Craft CDs & Auto Combat Logger (`LOCKOUTS`)
* Also includes a lightweight **Auto Combat Logger** (`classic.warcraftlogs.com` / `foreverlogs.gg`): opt-in toggles in `SETTINGS` for Raids and 5-man Dungeons, auto-enables `advancedCombatLogging=1`, plus a live `REC` manual toggle button in `LOCKOUTS` (`/mykola log`).
* Cross-alt **Account Matrix** saved automatically in `MykolaAccountData` across every character you log in on:
  * **Raids tab:** tracks saved Raid lockouts across all alts with a **Phase filter (`P1 / P2 / P3 / All`)** + exact reset countdowns.
  * **Dungeons (12 Undermine Real dungeons) & Prof CDs / Weeklies:** tracks the **12 daily Undermine Real dungeons** split cleanly across **Eastern Kingdoms & Kalimdor** (*ForeverDungeonJournal*), live Forever crafting cooldowns (**Mooncloth 95h**, **Transmute 23–47h** with TradeSkillUI caching, **Salt Shaker 71h**, **Snowmaster 9000 23h**), and weekly quests.

### 8. 🏆 Pre-Raid & Phase 1 Raids BiS Tracker (`BIS`) & Dressing Room (`Ctrl-Click`)
* Standalone `PreBisDB.lua` covering **22 WoW Forever PvE specs** (splitting Arms and Fury Warriors) across all 9 classes (`1,227` items across `16` equipment slots) with a **Phase selector (`Pre-Raid BiS` / `Phase 1: Raids + T1` for *Onyxia's Lair*, *Barrow Deeps*, *Hyjal Summit* & Tier 1 sets)**, `#1 BiS` + alternatives, bosses/dungeons/quests/Reals tags, live `[EQUIPPED]` / `[BAG]` / `[BANK]` ownership badges (with exact random-suffix name matching across all `126` suffixed BiS entries), phase-tagged tooltip hints, and **`Ctrl-Click`** Dressing Room previews.

### 9. ⚙️ Settings (`SETTINGS`) & Visual Color Legend (`[?]` FAQ)
* **Settings (`/mykolasettings`):** Live **Language (`UA / RU / EN`)** & **Font (`Noto Sans (L)` / `Arial Narrow` / `WoW Default`)** switchers, **Open on last used tab** (`rememberLastTab`), **Square Corner switcher** (`Top-Right` default / `Top-Left`, avoids Pawn arrows), **Auto Combat Log toggles** (Raids / 5-man Dungeons), optional **Bagnon Pawn-arrow hiding**, cursor-tooltip placement, Gear Off-Spec selector (`AUTO` / `OFF` / spec), minimap visibility, overlay/recipe/alert toggles, configurable **Auctionator net-profit thresholds**, and a selectable **GitHub** copy-box.
* **Color Legend & FAQ (`[?]` / `/mykolafaq`):** live rendered `24x24` slot swatches explaining every corner marker, border, rim, and bag tint at a glance, common Q&A nuances, and the full quick controls & slash-command cheatsheet.

### 10. 🤖 AI Telemetry Bridge (`ExportModal`)
* Zero-dependency in-game export! Click **Copy Prompt for AI** (or `Shift + Right-Click` the minimap button) to generate a **Compact** or **Detailed** Markdown briefing ready to paste into ChatGPT, Claude, or Gemini — no Python required. Includes WoW Forever `16001` server rules (`40`-slot quest log, custom boats/airships/dungeons), turn-in `NPC [Zone X, Y]` & known flight paths, `Action Bar Rank Guard` status, `#1 Pre-BiS` targets, sub-300 profession leveling steps, `Quest Tails`, aggregated `Reagent Sorter` buckets, and non-reagent bag/bank highlights annotated from `ForeverItemsDB`, `LIBRARY_BOOKS`, quest links, and live item tooltips.

---

## ⌨️ Slash Commands

| Command | Action |
|---|---|
| `/mykola`, `/микола`, `/коля` | Toggle main window (args: `route`, `bars`, `builds`, `bis`, `profs`, `crates`, `cd`, `log`, `tracker`, `faq`, `settings`, `font`, `pin`, `forever`, `cursor`, `bankdebug`, `geardebug`) |
| `/mykolaprofs`, `/профи`, `/профы`, `/прокачка` | Open 1–300 Profession Leveling & Waylaid Crates (`PROFS`) |
| `/mykolacrates`, `/ящики`, `/скрині` | Open Waylaid Crates (Merchant's Favor) AH calculator (`PROFS`) |
| `/mykolabis`, `/біс`, `/бис`, `/пребис` | Open Pre-Raid & Phase 1 BiS Gear Tracker |
| `/mykolacd`, `/кд`, `/локи` | Open Account-Wide Lockouts, Undermine Reals & Craft CDs |
| `/mykolafaq`, `/справка`, `/довідка` | Open Visual Color Legend, FAQ & Controls Cheatsheet |
| `/mykolasettings`, `/mykolacfg`, `/настройки`, `/налаштування` | Open Settings, Language & Font Switcher tab |
| `/mykolaroute`, `/маршрут` | Open Logistics Quest Route Planner tab |
| `/mykolabars`, `/панели`, `/панелі` | Open Action Bar Rank Guard tab |
| `/mykolabuilds`, `/білди`, `/билды`, `/таланти` | Open Talent Builds Roadmap tab |
| `/mykolaexport`, `/коляекспорт` | Open "Copy Prompt for AI" window |
| `/mykolasync` | Save full snapshot to disk and run `/reload` |
| `/mykolapull`, `/mykolajunk`, `/мусор`, `/банк` | Pull **Vendor** items from open bank |
| `/mykolasell`, `/продать` | Sell up to `12` **Vendor** stacks at open merchant |
| `/mykolaah`, `/аук` | Pull **Auction** items from open bank |

---

## 📦 Installation & Packaging
1. **Recommended (CurseForge App):** Install [**Mykola Companion on CurseForge**](https://www.curseforge.com/wow/addons/mykola-companion) *(Project ID: `1893799`)* into `World of Warcraft\_forever_\Interface\AddOns\MykolaCompanion\` for automatic 1-click updates.
2. **Optional companions:** **`Auctionator`** (live market & disenchant pricing — recommended), **`Forever Leveling BiS`** (optional read-only runtime integration via public `_G.ForeverLevelingBiS_API` for Wish List vendor protection, dual-spec gear scoring & `+gain` badges in the BiS tab — big thanks to **Thunder** for the public API!), **`Mealbook`** / **`OpenMap`** / **`OpenXP`** (optional flight & cooking skill bootstrap). All Forever item/quest/route/build databases are **bundled standalone inside `MykolaCompanion`**.
3. **Bag & UI Addon Compatibility:** Isolated adapters support **Bagnon / Combuctor (`BagBrother`)**, **Baganator** (official corner-widget API), and **ElvUI Bags** without affecting Blizzard default bags/bank (offline/cached alt banks stay clean). If using **TipTac / ElvUI Tooltip**, leave **Cursor Tooltip** disabled in Settings; Pawn / custom talent overlays can be toggled individually.
4. CurseForge `.pkgmeta` automatically strips local dev tools (`cli/`, `docs/`, `tools/`, `.agents/`, `AGENTS.md`, `GEMINI.md`, `README.md`, `.gitignore`) when building release ZIPs, while `python tools/mykola_cli.py package` builds **both** `dist/MykolaCompanion-<version>.zip` and `dist/MykolaCompanion-CLI-<version>.zip`.

---

## 💻 Local AI CLI & IDE Setup (`MykolaCompanion-CLI` Sidecar — CurseForge-Safe)

**Why a separate sibling folder?**
CurseForge App deletes and replaces `Interface\AddOns\MykolaCompanion\` on every addon update. Keeping the AI CLI inside a **sibling** folder **`Interface\AddOns\MykolaCompanion-CLI\`** (containing **zero `.toc` and zero `.lua` files**) guarantees:
* WoW and CurseForge App completely ignore `MykolaCompanion-CLI\` — addon auto-updates **never** wipe your CLI tools or personal `GEMINI.md`.
* All relative paths (`..\..\..\WTF\` for `SavedVariables` and `..\MykolaCompanion\Data\` for standalone databases) work automatically with zero configuration.

### What You Need
* **Python 3.10+** — [python.org/downloads](https://www.python.org/downloads/) *(standard library only — zero external `pip` packages required)*.
* **An AI IDE / Coding Agent** (any one):
  * [Google Antigravity](https://antigravity.google/) *(reads `AGENTS.md`, optional `GEMINI.md`, and `.agents/skills/` natively)*
  * [Visual Studio Code](https://code.visualstudio.com/) *(with GitHub Copilot, Codex, or Claude Code)*
  * [Cursor](https://cursor.com/)

### Players (Recommended — Two-Folder CurseForge-Safe Setup)
1. Install **Mykola Companion** via **CurseForge App** → `World of Warcraft\_forever_\Interface\AddOns\MykolaCompanion\`.
2. Download **`MykolaCompanion-CLI-5.2.2.zip`** (`MykolaCompanion-CLI-*.zip`) from the **Assets** section on [GitHub Releases](https://github.com/makmpaxep/mykolacompanion/releases/latest) and extract the `MykolaCompanion-CLI` folder **next to** it: `World of Warcraft\_forever_\Interface\AddOns\MykolaCompanion-CLI\`. *(**Important:** do **NOT** click `<> Code -> Download ZIP` and do **NOT** download `Source code (zip)`!)*
3. Open `MykolaCompanion-CLI` in **Antigravity**, **VS Code**, or **Cursor**.
4. In WoW Forever, click **Save + Reload** (or run `/mykolasync`), then ask your AI anything or run the CLI helpers:
   ```powershell
   python tools/mykola_cli.py status
   python tools/mykola_cli.py find "<item, quest, flight, rep, or ID>"
   python tools/mykola_cli.py find --flights
   python tools/mykola_cli.py audit
   python tools/mykola_cli.py lookup "<item, quest, or ID>"
   python tools/mykola_cli.py validate
   ```

### Contributors / Maintainers (Three-Folder Dev Repo)
Clone [github.com/makmpaxep/mykolacompanion](https://github.com/makmpaxep/mykolacompanion) **outside** your WoW folder (e.g. `C:\Dev\MykolaCompanion-Dev\`) and put your WoW Forever client path in a local gitignored `.wow_root` file (or `MYKOLA_WOW_ROOT` env var) so the game directory stays spotless and CurseForge App never overwrites your `.git` or tools. Use `python tools/mykola_cli.py deploy` to copy clean builds into `AddOns\MykolaCompanion\` for `/reload` testing, `package` to build both ZIPs into `dist/`, and `release` to publish to CurseForge API.
*(Note: `build_*_db.py` and `sync --apply` are maintainer-only rebuilders requiring optional WoW Forever neighbor addons such as `DonData`, `Mealbook`, `OpenMap`, `AtlasLootClassic`, and `SpokenQuestsAudioShared_ruRU`. All pre-built standalone `Data/*.lua` databases are already included.)*

---

## 📄 Documentation
* CurseForge Release Listing (EN): [docs/CURSEFORGE.md](docs/CURSEFORGE.md)
* Player Guide (UA): [docs/USER_GUIDE.md](docs/USER_GUIDE.md)
* Technical Architecture (`v5.2.2`): [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
* Roadmap & Changelog: [docs/ROADMAP.md](docs/ROADMAP.md)
* AI Contributors Guide: [AGENTS.md](AGENTS.md)

## 💬 Feedback, Bug Reports & Ideas
WoW Forever is an actively evolving Classic+ realm, and this addon is maintained right alongside it. If you spot any inaccuracy (a quest coordinate, BiS item, talent build, translation, or class-specific edge case) or have an idea for a new feature — please leave a comment on CurseForge or open an issue on [GitHub Issues](https://github.com/makmpaxep/mykolacompanion/issues). I read every message, and we'll refine it together!

## ❤️ Support Development (Optional)

**Mykola Companion is 100% free and will always remain free** with no paywalls or locked features.

I live and develop this addon in **Ukraine**, where ongoing wartime power outages and blackouts happen frequently. If the addon helps you save time, sort bags, track BiS, or level professions and you would like to support its maintenance, I am currently saving up for a **portable power station** so I can keep working, playing, and releasing updates regularly even during blackouts.

Any contribution — or even just kind feedback — is genuinely appreciated!

* **Download on CurseForge (Auto-Updates):** [curseforge.com/wow/addons/mykola-companion](https://www.curseforge.com/wow/addons/mykola-companion) *(Project ID: `1893799`)*
* **Support via Donatello:** [donatello.to/mykolacompanion](https://donatello.to/mykolacompanion) *(Cards / Monobank / Crypto)*
* **Source Repository & AI CLI Sidecar:** [github.com/makmpaxep/mykolacompanion](https://github.com/makmpaxep/mykolacompanion)

**License:** All Rights Reserved (see [LICENSE](LICENSE))
