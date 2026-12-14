# Mykola Companion (`v5.1.0`)

> **100% Standalone QoL Suite for World of Warcraft: Forever (`Interface 16001` — Blizzard Classic+)** — smart reagent sorter, Forever secrets & camp encyclopedia tooltips, spec-aware vendor & bag recipe markers, quest leftover guard, 1–300 profession leveling & Auctionator shopping list calculator, logistics route planner, action bar rank guard, 30 audited Forever talent builds, 22-spec Pre-Raid & Phase 1 Raids BiS tracker, UI settings & zero-dependency AI telemetry bridge.

Languages built into the live **Settings** tab switcher (`Українська / Русский / English`, `766` synchronized keys, instant switching without `/reload`): **Ukrainian**, **Russian**, **English**.

---

## ✨ Key Features

### 1. 🎒 Smart Reagent Sorter, Quest Tails (`TAILS`) & Auctionator Engine
* Splits bags (including WoW Forever's **5th Reagent Bag**) and bank into a clean **2-row, 8-tab window**: Row 1 (**Bags v** dropdown consolidating Vendor/Auction/Keep, **Tails**, **Profs**, **Settings**) and Row 2 (**Route**, **Bars**, **Builds**, **BiS**), topped with a compact localized professions bar (full skills on hover) and right-aligned character gold.
* Respects **WoW Forever custom professions & cooking up to 300+**, **`38` Stormwind Library books**, quest-protected items (`classID == 12` & active quest triggers), Enchanting reagents, Tailoring cloth, pearls/silks, herbs, ores, bars, stones, gems, elementals, and 13+ Forever Raid Food staples.
* **Quest Leftovers & Forgotten Quest Items (`TAILS` / `QuestEngine`):** detects completed-quest leftovers (**Red** bottom-left square — safe to drop) and forgotten unaccepted/abandoned non-repeatable quest items (**Yellow** bottom-left square) across `3,093` item links / `2,857` quests (`QuestItemsDB.lua`). Never touches active log quests, repeatable quests, keys (`classID == 13`), craft reagents, food, or gear — and **never** auto-vendors `TAILS`.
* Integrates with **Auctionator** (`Auctionator.API.v1`) and `C_AuctionHouse` deposit estimation to compare real net profit (after the **5% AH cut** and deposit risk) instead of blindly sending penny stacks to the Auction House.
* **Strictly safe actions:**
  * One-way bank transfers into verified empty slots (prefers Reagent Bag for crafting mats, never swaps).
  * Vendor sell hard-capped at **`12` slots per click** (`Buyback` safe).
  * Right-click **Override `[★]`** lets you pin any item permanently to Vendor, Auction, or Keep (blocks accidental `VENDOR` override on quest/no-sell items).

### 2. 🎨 Skill-Up Borders, Food Tiers & Unified `16001` Bank Overlays
* **Border-only profession skill-up highlights** & **subtle specialty-bag slot tinting** (`ReagentBag`, Enchanting, Herb, Mining, etc.) across Bags, Reagent Bag (`5`), Bagnon, and WoW Forever's unified `16001` `BankFrame` / `BankPanel` / `AccountBankPanel`:
  * **Orange-Red:** Optimal skill-up (`+1`) for your current profession ranks (`478` reagents in `RecipesDB.lua` + live `C_TradeSkillUI` cache).
  * **Yellow / Green:** Medium / Easy crafting skill-ups.
  * **Soft Orange:** Needed soon at upcoming skill ranks (< `300`).
* **Top-Left Class/Spec Food & Cooking Corner Marker** (`174` entries in `FOOD_EFFECTS`): **Cyan** (best stat for active spec), **Violet** (top stat for an alt spec of your class), **Gold** (`FEAST` group/raid dishes & mats), **Soft Blue** (helpful utility stat; Stamina restricted to tank specs).
* **Top-Left Recipe Spec Markers (Vendors, Bags, Bank & Tooltips):** highlights unlearned useful recipes for all 9 classes/specs (**Cyan** = Main Spec, **Violet** = Off-Spec, **Gold** = Raid/Group, **Soft Blue** = Useful Class/Bag utility), filters out wrong armor/weapons and `"Already known"` recipes, and defaults to **Only my professions** (toggleable in `SETTINGS`).
* **Bottom-Left Quest Corner Marker:** **Red** (completed quest leftover) / **Yellow** (forgotten quest item not in log).
* **WoW Forever Secrets, Camp & Starter Encyclopedia (`ForeverItemsDB.lua` — `601` entries):** hover any Forever secret puzzle item (e.g., 4 Echoes → *Scarlet Banner*, *Cozy Sleeping Bag*, *Student Fodder*), **Camping 101** profession campfire objects & blueprints (`39` + `26`), *Tarnished Undermine Real* / *Blackmaw Pouch* / dungeon keys, **Merchant Favor** recipes (`315`), or custom item-started quests (`209`, with bright red opposite-faction warnings on AH/bags and clean neutral *Craftsman's Writ* handling) to see what it is, where it turns in, and whether it's already completed (toggle `/mykola forever`, guarded from `VENDOR`).
* Live **`Bags` / `Bank`** reagent craft-count badges **plus spec-colored highlighting** inside Blizzard's Professions recipe list (right-side **Cyan / Violet / Gold / Blue** spec square on all useful recipes + matching tinted recipe name for grey/trivial 300/300 entries without touching orange/yellow/green skill-up colors, toggleable in `SETTINGS`), gold turn-in hints on Stormwind Library books, **Disenchant vs Auction vs Vendor** tooltip verdicts + min–max DE range & top material `%` on Uncommon/Rare/Epic gear (`Auctionator.API.v1` + 5% AH cut & Soulbound awareness), and an optional cursor-anchored default tooltip (`/mykola cursor`: `RIGHT` / `LEFT` / `OFF`).

### 3. ⚔️ Action Bar Spell Rank Guard (`BARS`)
* Scans action bars (`1..180`) on Blizzard default bars, **Bartender4**, **ElvUI**, and **Dominos** — including **macros** (`#showtooltip`, `/cast`, `/use`).
* Highlights outdated spell ranks on bars with crisp red-orange borders & up-arrows (or purple **`M`** badges for outdated macros), prints trainer notifications, and lets you upgrade all outdated buttons out of combat in **1 click** (or whitelist intentional downranks via Right-Click).

### 4. 🌟 Forever Talent Builds Advisor (`BUILDS` & `N` Talent Frame)
* Includes **30 curated 51-point builds across all 9 classes** tuned for **WoW Forever** (`C_Traits` trees, synced per Dual Spec).
* Embeds a compact advisor bar inside `PlayerSpellsFrame`, a high-readability right-side drawer (`MykolaTalentSidePanel`) with real spell/spec icons and tooltips, and `cur/target` + **`NEXT`** overlays directly on talent nodes.
* Full support for **Forever `v2` talent strings & talent-calculator URL import/export**.

### 5. 🗺️ Logistics Quest Route Planner (`ROUTE`)
* Groups ready turn-ins (`[READY]`) and active quest objectives (`[PROG]`) by location, sorted from **nearest to furthest** (`From me` or step-by-step `Chain route`).
* Accounts for **discovered vs undiscovered Flight Masters** (via `TAXIMAP_OPENED` + `OpenMap`/`OpenXP` bootstrap), WoW Forever ships/airships/tram, and your **Hearthstone** cooldown/bind location using `QuestRouteDB.lua` (`55` zones, `33` dungeons, `67` flights, `23` transports, `4,772` quest ends, `5,154` quest spots).
* Highlights **Crafting Orders (`[WRIT]`)**, **Weeklies (`[WEEKLY]`)**, **Dailies (`[DAILY]`)**, and **Dungeons (`[DUNGEON]`)** with distinct icons/colors and a 1-click category filter (`All / Writs+Wkly / Writs / Weeklies`). **Left-click** any row to place Blizzard's waypoint/arrow AND open the World Map directly on `[X, Y]` (**Right-click** sets pin only, or toggle **Pin** via `/mykola pin`).

### 6. 🧪 1–300 Profession Leveling & Auctionator Cost Calculator (`PROFS`)
* Covers all **8 crafting professions** (`134` reagents, `149` Forever leveling steps in `ProfLevelingDB.lua`) starting from your current skill (`cur -> 300`) or full `1 -> 300`, deducting reagents already in your bags and cached bank, factoring `"made along the way"` intermediates, and adding an optional `+20%` RNG buffer.
* Live **Auctionator** pricing vs NPC vendor supplies, **Shopping / Steps** views, Markdown export, and **1-click Send to Auctionator** (`CreateShoppingList`) directly into Auctionator's Shopping tab.

### 7. 🏆 Pre-Raid & Phase 1 Raids BiS Tracker (`BIS`) & Dressing Room (`Ctrl-Click`)
* Standalone `PreBisDB.lua` covering **22 WoW Forever PvE specs** (splitting Arms and Fury Warriors) across all 9 classes (`1,120` items across `16` equipment slots) with a **Phase selector (`Pre-Raid BiS` / `Phase 1: Raids + T1` for *Onyxia's Lair*, *Barrow Deeps*, *Hyjal Summit* & Tier 1 sets)**, `#1 BiS` + alternatives, bosses/dungeons/quests/Reals tags, live `[EQUIPPED]` / `[BAG]` / `[BANK]` ownership badges, phase-tagged tooltip hints, and **`Ctrl-Click`** Dressing Room previews.

### 8. ⚙️ Settings, Typography & Cheatsheet (`SETTINGS`)
* Live **Language (`UA / RU / EN`)** & **Font (`Noto Sans (L)` / `Arial Narrow` / `WoW Default`)** switchers, cursor-tooltip placement, minimap visibility, overlay/recipe/alert toggles, configurable **Auctionator net-profit thresholds**, and an inline hotkeys/commands cheatsheet.

### 9. 🤖 AI Telemetry Bridge (`ExportModal`)
* Zero-dependency in-game export! Click **Copy Prompt for AI** (or `Shift + Right-Click` the minimap button) to generate a **Compact** or **Detailed** Markdown briefing ready to paste into ChatGPT, Claude, or Gemini — no Python required. Includes WoW Forever `16001` server rules (`40`-slot quest log, custom boats/airships/dungeons), turn-in `NPC [Zone X, Y]` & known flight paths, `Action Bar Rank Guard` status, `#1 Pre-BiS` targets, sub-300 profession leveling steps, `Quest Tails`, aggregated `Reagent Sorter` buckets, and non-reagent bag/bank highlights annotated from `ForeverItemsDB`, `LIBRARY_BOOKS`, quest links, and live item tooltips.

---

## ⌨️ Slash Commands

| Command | Action |
|---|---|
| `/mykola`, `/микола`, `/коля` | Toggle main window (args: `route`, `bars`, `builds`, `bis`, `profs`, `settings`, `font`, `pin`, `forever`, `cursor`, `bankdebug`) |
| `/mykolaprofs`, `/профи`, `/профы`, `/прокачка` | Open 1–300 Profession Leveling & AH Cost Calculator |
| `/mykolabis`, `/біс`, `/бис`, `/пребис` | Open Pre-Raid BiS Gear Tracker |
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
1. Copy `MykolaCompanion` into `World of Warcraft\_forever_\Interface\AddOns\`.
2. Optional companions: **`Auctionator`** (live market & disenchant pricing — recommended), **`Mealbook`** / **`OpenMap`** / **`OpenXP`** (optional flight & cooking skill bootstrap). All Forever item/quest/route/build databases are **bundled standalone inside `MykolaCompanion`**.
3. CurseForge `.pkgmeta` automatically strips local dev tools (`docs/`, `tools/`, `.agents/`, `AGENTS.md`, `GEMINI.md`, `README.md`, `.gitignore`) when building release ZIPs.

---

## 💻 Local AI CLI & IDE Setup (GitHub Edition: Antigravity / VS Code / Cursor)

**Why does the GitHub repository include extra tools?**
The CurseForge ZIP gives you the clean, standalone in-game addon (including **Copy Prompt for AI** for browser chats). The **GitHub edition** adds offline Python CLI utilities (`tools/mykola_cli.py`), database rebuilders (`tools/build_*_db.py`), and universal AI instructions (`AGENTS.md` + `.agents/skills/`) so an AI coding assistant can inspect your `SavedVariables` directly—no copy-pasting needed.

### What You Need
* **Python 3.10+** — [python.org/downloads](https://www.python.org/downloads/) *(standard library only — zero external `pip` packages required)*.
* **An AI IDE / Coding Agent** (any one):
  * [Google Antigravity](https://antigravity.google/) *(reads `AGENTS.md` and `.agents/skills/` natively)*
  * [Visual Studio Code](https://code.visualstudio.com/) *(with GitHub Copilot, Codex, or Claude Code)*
  * [Cursor](https://cursor.com/)

### Quick 4-Step Setup
1. Clone [github.com/makmpaxep/mykolacompanion](https://github.com/makmpaxep/mykolacompanion) directly into `World of Warcraft\_forever_\Interface\AddOns\MykolaCompanion\`.
2. Open the `MykolaCompanion` folder in **Antigravity**, **VS Code**, or **Cursor**.
3. In WoW Forever, click **Save + Reload** (or run `/mykolasync`) so your live state is flushed to `SavedVariables`.
4. Ask your AI anything, or run the CLI helpers directly:
   ```powershell
   python tools/mykola_cli.py status
   python tools/mykola_cli.py audit
   python tools/mykola_cli.py lookup "<item, quest, or ID>"
   python tools/mykola_cli.py sync --apply --web
   python tools/mykola_cli.py validate
   ```

---

## 📄 Documentation
* CurseForge Release Listing (EN): [docs/CURSEFORGE.md](docs/CURSEFORGE.md)
* Player Guide (UA): [docs/USER_GUIDE.md](docs/USER_GUIDE.md)
* Technical Architecture (`v5.1.0`): [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
* Roadmap & Changelog: [docs/ROADMAP.md](docs/ROADMAP.md)
* AI Contributors Guide: [AGENTS.md](AGENTS.md)

## 💬 Feedback, Bug Reports & Ideas
WoW Forever is an actively evolving Classic+ realm, and this addon is maintained right alongside it. If you spot any inaccuracy (a quest coordinate, BiS item, talent build, translation, or class-specific edge case) or have an idea for a new feature — please leave a comment on CurseForge or open an issue on [GitHub Issues](https://github.com/makmpaxep/mykolacompanion/issues). I read every message, and we'll refine it together!

## ❤️ Support Development (Optional)

**Mykola Companion is 100% free and will always remain free** with no paywalls or locked features.

I live and develop this addon in **Ukraine**, where ongoing wartime power outages and blackouts happen frequently. If the addon helps you save time, sort bags, track BiS, or level professions and you would like to support its maintenance, I am currently saving up for a **portable power station** so I can keep working, playing, and releasing updates regularly even during blackouts.

Any contribution — or even just kind feedback — is genuinely appreciated!

* **Support via Donatello:** [donatello.to/mykolacompanion](https://donatello.to/mykolacompanion) *(Cards / Monobank / Crypto)*
* **Source Repository & AI CLI Tools:** [github.com/makmpaxep/mykolacompanion](https://github.com/makmpaxep/mykolacompanion)

**License:** All Rights Reserved (see [LICENSE](LICENSE))
