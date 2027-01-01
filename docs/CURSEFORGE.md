# Mykola Companion — Forever Classic+ QoL Suite

> **100% Standalone Quality-of-Life Companion for Official World of Warcraft: Forever (`Interface 16001`)** — Smart Reagent Sorter, Forever Secrets & Camp Encyclopedia Tooltips, Spec-Aware Recipe & Dual-Spec Best-Owned Gear Markers, Quest Tail Guard, 1–300 Profession Leveling & Auctionator Shopping List Calculator, Account-Wide Lockouts & Undermine Reals Tracker, Logistics Route Planner, Action Bar Rank Guard, 32 Audited Forever Talent Builds, 22-Spec Pre-Raid & Phase 1 Raids BiS Tracker, Visual Color-Legend FAQ & Zero-Dependency AI Telemetry Bridge.

**Built-in Live Language & Typography Switcher (`SETTINGS` tab):** Ukrainian, Russian, and English (`991` synchronized keys + `Noto Sans (L)` / `Arial Narrow` / `WoW Default`, instant 100% switching including header professions and reagent names without `/reload`).

---

## 📦 Dependencies & Addon Compatibility

**`MykolaCompanion` works completely standalone out of the box.** All core databases (professions, WoW Forever cooking, quest metadata, travel routes, talent builds, and Forever secrets) are pre-compiled inside the addon — **you do NOT need to install** `DonData`, `Dropdon`, `Mealbook`, `WhatsTraining`, `AtlasLootClassic`, `OpenMap`, `OpenXP`, or `ForeverDungeonJournal`.

| Addon | Requirement | Role in `MykolaCompanion` |
|---|---|---|
| *(None)* | **100% Standalone** | Full reagent sorting, Forever secret/camp/starter tooltips, dual-spec best-owned gear markers, quest tails, profession step plans, account-wide lockouts & Reals, Pre-Raid & Phase 1 BiS tracker, route planner, action bar rank guard, 32 talent builds, visual FAQ, settings & AI export work with zero external addons (and zero Python required!). |
| **`Auctionator`** | **Optional (Recommended)** | Enables live Auction House net-profit calculations (`-5%` AH cut + deposit risk), **Disenchant vs Auction vs Vendor** gear verdicts, live prices in the 1–300 Profession Calculator, and **1-click Shopping List creation** (`CreateShoppingList`). |
| **`Forever Leveling BiS`** | **Optional (Public API)** | Read-only runtime integration via `_G.ForeverLevelingBiS_API` — protects your FLB **Wish List** items from vendoring, enables optional FLB Dual-Spec gear scoring (toggleable in `SETTINGS`), and shows live **`+gain FLB`** upgrade badges in the `BiS` tab. *Special thanks to **Thunder** for the clean public API!* |
| **`Mealbook` / `OpenMap` / `OpenXP`** | **Optional (Silent Fallback)** | Automatically bootstraps already-discovered flight paths (`OpenMapCharDB` / `OpenXPCharDB`) and fallback cooking rank (`MealbookChar`) if installed. |

Compatible with **Blizzard default bags/bars**, **Bagnon / Combuctor (`BagBrother`)**, **Baganator** (official API), **ElvUI Bags**, **Bartender4**, **Dominos**, and WoW Forever's unified `16001` Bank & **5th Reagent Bag** (isolated adapters — offline/cached alt banks stay clean). If using **TipTac / ElvUI Tooltip**, leave **Cursor Tooltip** off in Settings; Pawn & talent overlays can be toggled individually.

---

## ✨ Complete Feature Breakdown

### 1. 🎒 Smart Reagent Sorter (`Bags v` Dropdown) & `16001` Unified Bank
* Automatically sorts bags (including WoW Forever's **5th Reagent Bag**) and your Bank (`BankFrame` / `BankPanel` / `AccountBankPanel`) inside a clean FDJ-inspired **2-row, 8-illustrated-banner window** (`674x712`, always-visible bronze scrollbars): Row 1 (`Bags v` consolidating **Vendor / Auction / Keep**, **Tails**, **Profs**, **Lockouts**) and Row 2 (**Route**, **Bars**, **Builds**, **BiS**), plus **Settings** and **[?]** (Visual Color Legend & FAQ) aligned in the bottom-left footer, with a clean compact profession summary header (full skills on hover) and right-aligned gold:
  * **Vendor (`VENDOR`):** genuinely obsolete mats without AH demand, starter dust `247786` at Enchanting `100+`, and optional poor gray junk. Selling is hard-capped at **`12` slots per click** (`Buyback` safe).
  * **Auction (`AUCTION`):** profitable mats evaluated via **Auctionator** (`-5%` AH cut, `C_AuctionHouse` deposit risk, min stack profit & `>= 1.25x` vendor threshold) so you never waste deposits posting penny stacks.
  * **Keep (`KEEP`):** reagents for **any** of your professions (including upcoming tiers `< 300`), **`38` Stormwind Mage Tower Library books**, protected Enchanting/Tailoring/Pearl/Silk mats, and **20 protected Forever Raid Food staples (`250–300+`)**.
* **Strictly one-way transfers** into verified empty slots (prefers Reagent Bag for crafting mats, never swaps items).
* **Right-click Override `[*]`:** permanently pin any item to Keep, Auction, or Vendor (blocks accidental `VENDOR` overrides on quest or zero-price items).

### 2. 🔍 WoW Forever Encyclopedia Tooltips, Food Tiers & Gear Verdicts
Every item tooltip (bags, bank, merchant, loot, AH, chat links) provides instant decision support:
* **WoW Forever Secrets, Camp Utilities, Keys & Starters (`ForeverItemsDB` — `601` entries):**
  * **Secrets & Puzzles:** step-by-step guidance for hidden Forever chains such as the 4 regional Echoes → **Scarlet Banner** SM Library puzzle, **Cozy Sleeping Bag** (`+3%` rested XP buff), and **Student Fodder**.
  * **Camping 101 & Campfire Stations (`39` items + `26` Blueprints):** exact buff/utility explanation for every profession's campfire object (*Mana Well*, *Sharpening Wheel*, *Enchanted Lute*, *Camp Tent*, *Reagent Bot*, *Repair Bot*, *Incense Candle*, *Fish Bowl*, *Lodestone*, *Camp Chair*, *Faction Banner*, etc.) and shared `1h` cooldown notes.
  * **Currencies & Custom Dungeon Keys:** *Tarnished Undermine Real* (Booty Bay Pix Xizzix pre-raid BiS vendor), *Blackmaw Pouch*, *Krol'dok Compound/Ogre Keys*, and *Overseer's Keyring*.
  * **Merchant Favor Recipes (`315` items):** displays required skill and **Merchant Favor** standing right on vendor recipes.
  * **Custom Quest-Starter Drops (`209` items):** displays started quest name, level, live completion check (`[Already Completed]` vs pending), **turn-in NPC, zone & `[X, Y]`**, and a bright red **`[ONLY HORDE/ALLIANCE - wrong faction!]`** alert when hovering an opposite-faction starter on the Auction House or in bags (while keeping neutral *Craftsman's Writ* orders properly unmarked, **plus live Auctionator crafted-item cost & `[have: X/Y]` owned count on all `150/150` Writs**).
  * Protected secrets, camp items, keys, currencies, and uncompleted starters are guarded from accidental `VENDOR` classification (`Toggle: /mykola forever`).
* **`38` Stormwind Library Books:** gold tooltip reminder pointing to Librarian Garion Wendell `(48.9, 86.5)` + 1-click bank pull button.
* **Dual-Spec Best-Owned Gear Markers (`Core/GearEngine.lua`):** evaluates every weapon, armor piece, and accessory across your **Character (`17` paperdoll slots), Bags, and Bank**:
  * **Cyan:** Best owned piece for your **Active Spec**.
  * **Violet:** Best owned piece for your **Dual Spec / Off-Spec** (`AUTO`-detected from talents, manually selectable, or `OFF` in `Settings`).
  * **Two Side-by-Side Squares (Cyan + Violet):** Best owned piece for **both** specs at once.
  * **Gold 1px Rim:** Stronger **"future upgrade"** waiting for higher level (`reqLevel > playerLevel` or Mail/Plate before lvl `40`).
  * Equipped + Bag items compete directly; Bank items are highlighted only if they beat what you carry on-person, and tooltips show `%` vs equipped plus a `[Keep]` protection tag.
* **Spec-Aware Recipe Markers (Vendors, Bags, Bank & Tooltips):** scans unlearned crafting & cooking recipes across all **9 classes, all specs, and all professions** — places **Top-Right (configurable to Top-Left in Settings) corner squares** directly on Vendor slots (`MerchantFrame`, e.g. *Azeroth Commerce Authority*) and Bag/Bank slots (**Cyan** = Main Spec, **Violet** = Off-Spec, **Gold** = Group/Raid, **Soft Blue** = Useful Class/Bag utility), filters out incompatible armor/weapons and already-known recipes, adds a concise verdict line in tooltips, and defaults to **Only my professions (recipes)** (toggleable in `SETTINGS` for alts/guild crafting).
* **Profession Skill-Up Borders, Specialty Bag Slot Tints & Professions List Badges:** color-coded borders (Orange-Red / Yellow / Green / Soft Orange) across bags, Reagent Bag, Bagnon & `16001` Bank, subtle inner-slot background tints for `ReagentBag` & profession/ammo bags (Enchanting, Herb, Mining, etc.), live **`Bags` / `Bank`** craftable counts inside Blizzard's Professions UI, plus **Best-Rank Spec Squares in the Profession Recipe List** (right-side **Cyan / Violet / Gold / Blue** square marking the strongest known recipe per category/stat without altering Blizzard's text colors — toggleable in `SETTINGS`).
* **4-Tier Level-Aware Food Corner Markers (Top-Right, configurable to Top-Left in Settings, `166` items + `FOOD_SKILL`):** **Cyan** (best stat for active spec), **Violet** (top stat for alt spec), **Gold** (`FEAST` group/raid dishes), **Soft Blue** (helpful stat; Stamina restricted to tanks). Automatically respects player level so lvl 58–60 characters only highlight 250+ endgame food (+225 *Plated Armorfish*), while lower-level alts still see level-appropriate food.
* **Live Gear Disenchant vs Auction vs Vendor Verdict:** compares expected Disenchant net value (`Auctionator.API.v1`), AH net profit, and Vendor price (respects Soulbound + Enchanting skill), plus an expected **Disenchant min–max gold range & top material `%`** sub-line.
* **Optional Cursor Tooltip Anchor (`/mykola cursor`):** dock world/item tooltips right next to your mouse (`RIGHT`, `LEFT`, or `OFF`).

### 3. 🧹 Quest Leftovers & Forgotten Quest Guard (`TAILS`)
* Scans `3,096` quest-item links (`2,866` quests in `QuestItemsDB.lua`) to highlight dead weight in your bags and bank:
  * **Red Square (Bottom-Left):** item belongs to a quest you have **already completed** — safe to discard.
  * **Yellow Square (Bottom-Left):** non-repeatable quest item **not in your quest log** (abandoned or never accepted).
* Never flags keys (`classID == 13`), reusable summon/T0.5 quest tools (`22115`, `21986`, `22056`), repeatable quests, active log quests, crafting reagents, food, library books, or gear — and **never** auto-vendors `TAILS`.

### 4. 🗺️ Logistics Quest Route Planner (`ROUTE`)
* Groups `[READY]` turn-ins and `[PROG]` active objectives by zone, sorted from **nearest to furthest** (`From me` or greedy `Chain route`).
* Uses Dijkstra routing over your **actually discovered Flight Masters** (`TAXIMAP_OPENED` + `FLIGHTPATH_DISCOVERED` + optional `OpenMap`/`OpenXP` bootstrap), **WoW Forever ships & airships** (e.g. `Powderfuse Port <-> Steamwheedle Port`, `Stormwind <-> Auberdine`, `Zephras Isle` airships), Deeprun Tram, and your **Hearthstone** cooldown/bind location.
* **Visual Category Badges & Quick Filter (`[WRIT]`, `[WEEKLY]`, `[DAILY]`, `[DUNGEON]`):** highlights crafting orders (*Craftsman's Writ* / *Special Deliveries*), weekly/daily quests, and dungeon quests with distinct icons & color pills, plus a 1-click cycle filter (`All quests / Writs+Weeklies / Writs only / Weeklies`).
* **Click-to-Map & Toggleable Waypoint (`Map pin` / `/mykola pin`):** **Left-click** any location or quest row to drop Blizzard's map pin with 3D SuperTrack arrow AND open the World Map directly onto `[X, Y]` (**Right-click** sets pin/coords only; toggle `Map pin` off to clear the marker and open maps without a pin).

### 5. ⚔️ Action Bar Spell Rank Guard (`BARS`)
* Scans all bars (`1..180`) on Blizzard, **Bartender4**, **ElvUI**, and **Dominos** — including **macros** (`#showtooltip`, `/cast`, `/use`).
* Marks outdated spell ranks with red-orange borders & up-arrows (or purple **`M`** for outdated macros), alerts on newly trained ranks, upgrades all checked slots out of combat in **1 click**, and supports 1-click intentional downrank whitelisting via the **`Downrank`** / **`Restore`** button (or Right-Click).

### 6. 🌟 WoW Forever Talent Builds Advisor (`BUILDS` & `N`)
* Includes **32 curated 51-point builds across all 9 classes** built on WoW Forever's `C_Traits` trees and synced per Dual Spec.
* Adds an embedded top advisor bar in `PlayerSpellsFrame`, a high-readability right-side drawer (`MykolaTalentSidePanel`) with spell/spec icons and tooltips, `cur/target` + **`NEXT`** overlays directly on talent nodes, and **account-wide custom builds** (**Save My Build** / **Use Current**) with clean **Forever `v2` talent code import & export**.

### 7. 🧪 1–300 Profession Leveling, Waylaid Crates & Auctionator Shopping List (`PROFS`)
* Built-in Forever `1–300` leveling routes for all **8 crafting professions** (`Enchanting`, `Tailoring`, `Alchemy`, `Blacksmithing`, `Leatherworking`, `Engineering`, `Cooking`, `First Aid` — `117` reagents & `152` steps).
* Calculates dynamic needs from your current profession skill (`cur -> 300`) or `1 -> 300`, accounts for intermediate crafted materials (`made along the way`), subtracts bags/Reagent Bag/bank stock, toggles `+20%` RNG buffer, and separates NPC vendor costs from live **Auctionator** totals.
* **Waylaid Crates (Merchant's Favor) Sub-Tab (`/mykolacrates`):** ranks all **30** crates by live Auctionator cost per Favor (with material-first rows, `All / Large 30–40 / In Bags` filters, target Favor goal, bags/bank deduction, live crate tooltips, turn-in NPC coords, and full `VENDOR` protection).
* **Send to Auctionator (1 Click):** exports missing leveling reagents or the selected crate + best material directly into a dedicated **Auctionator Shopping List** with exact quantities, or copies a clean formatted plan via `ExportModal`.

### 8. 🔒 Account-Wide Lockouts, Undermine Reals, Craft CDs & Auto Combat Logger (`LOCKOUTS`)
* Cross-alt matrix saved in `MykolaAccountData` for every character you log in on:
  * **Raids tab:** tracks saved Raid lockouts across all alts with a **Phase filter (`P1 / P2 / P3 / All`)** + exact reset countdowns.
  * **Dungeons & Prof CDs / Weeklies:** tracks the **12 daily Undermine Real dungeons** split cleanly across **Eastern Kingdoms & Kalimdor** (*ForeverDungeonJournal*), Forever crafting cooldowns (**Mooncloth 95h**, **Transmute 23–47h**, **Salt Shaker 71h**, **Snowmaster 9000 23h**), and weekly quests.
  * **Auto Combat Logger (`classic.warcraftlogs.com` / `foreverlogs.gg`):** opt-in toggles in `SETTINGS` for **Raids** and **5-man Dungeons** (never battlegrounds/arenas), auto-enables `advancedCombatLogging=1` outside combat, and adds a live **`REC` manual toggle button** in `LOCKOUTS` (`/mykola log`).

### 9. 🏆 Pre-Raid & Phase 1 Raids BiS Gear Tracker (`BIS`) & Dressing Room (`Ctrl-Click`)
* Standalone `PreBisDB.lua` for **22 WoW Forever specs across all 9 classes** (`1,241` items across `16` gear slots, splitting Warrior **Arms** & **Fury**) with an in-tab **Phase selector (`Pre-Raid BiS` / `Phase 1: Raids + Tier 1` covering *Onyxia's Lair*, *Barrow Deeps*, *Hyjal Summit* & T1 sets)**, `#1 BiS` + alternatives, bosses/dungeons/quests/Tarnished Undermine Real sources, live `[EQUIPPED]` / `[BAG]` / `[BANK]` badges (with exact random-suffix name matching across all `126` suffixed BiS entries), and `[Pre-BiS]` / `[P1 BiS]` item tooltip tags.
* **`Ctrl-Click`** any item icon across `BIS`, `PROFS`, `Bags`, or `Tails` to preview it directly in Blizzard's **Dressing Room**.

### 10. ⚙️ Settings (`SETTINGS`) & Visual Color Legend (`[?]` FAQ)
* **Settings (`/mykolasettings`):** **Language (`Українська / Русский / English`)**, **UI Font (`Noto Sans (L)` / `Arial Narrow` / `WoW Default`)**, **Open on last used tab** (`rememberLastTab`), **Square Corner switcher** (`Top-Right` default / `Top-Left`, avoids Pawn arrows), **Raid Quest List Auto-Hide** (3-mode button: `Keep shown` / `Hide (Raid + BG)` / `Hide (Raid only)` — keeps VuhDo/raid frames click-free, `/mykola tracker`), **Auto Combat Log toggles** (Raids / 5-man Dungeons), cursor tooltip anchoring, Gear Off-Spec selector (`AUTO` / `OFF` / spec), minimap toggle, Forever/Disenchant/Overlay toggles, **Recipe marker & "Only my professions" toggles**, configurable **Auctionator minimum profit & vendor multiplier thresholds**, and a selectable **GitHub** copy-box.
* **Color Legend & FAQ (`[?]` / `/mykolafaq`):** live rendered slot swatches showing every corner marker, border, rim, and bag tint side-by-side, Q&A nuances, and the full hotkeys & slash-command cheatsheet.

### 11. 🤖 Zero-Dependency AI Telemetry Bridge (`ExportModal`)
* **Built-in In-Game Export (for any AI chat — no Python needed!):** click **Copy Prompt for AI** (or `Shift + Right-Click` the minimap button) to generate a **Compact** or **Detailed** Markdown briefing ready to paste into **ChatGPT, Claude, or Gemini**. It embeds WoW Forever `16001` context (40-quest cap, Forever transports/dungeons, Camping, Writs), exact turn-in `NPC (Zone [X, Y])` & flight paths, `v2` talents (grouped by tree), Action Bar Rank Guard status, missing `#1 Pre-BiS` targets, sub-300 profession leveling plans, `Quest Tails`, aggregated reagents, and annotated non-reagent bag/bank items (`ForeverItemsDB`, Library Books, Keys, quest links, and live tooltip hints).
* *(Optional Developer CLI in the GitHub repository: see **Optional: CurseForge-Safe AI CLI Companion (`MykolaCompanion-CLI`)** at the bottom of this page — automatically stripped from CurseForge release ZIPs via `.pkgmeta` so your `AddOns/` folder stays clean.)*

---

## ⌨️ Slash Commands

| Command | Action |
|---|---|
| `/mykola`, `/микола`, `/коля` | Toggle main window (args: `route`, `bars`, `builds`, `bis`, `profs`, `crates`, `cd`, `log`, `tracker`, `faq`, `settings`, `font`, `pin`, `forever`, `cursor`, `bankdebug`, `geardebug`) |
| `/mykolaprofs`, `/профи`, `/профы`, `/прокачка` | Open 1–300 Profession Leveling & Waylaid Crates (`PROFS`) |
| `/mykolacrates`, `/ящики`, `/скрині` | Open Waylaid Crates (Merchant's Favor) AH calculator (`PROFS`) |
| `/mykolabis`, `/біс`, `/бис`, `/пребис` | Open Pre-Raid & Phase 1 BiS Gear Tracker (`BIS`) |
| `/mykolacd`, `/кд`, `/локи` | Open Account-Wide Lockouts, Undermine Reals & Craft CDs (`LOCKOUTS`) |
| `/mykolafaq`, `/справка`, `/довідка` | Open Visual Color Legend, FAQ & Controls Cheatsheet (`[?]`) |
| `/mykolasettings`, `/mykolacfg`, `/настройки`, `/налаштування` | Open Settings, Language & Font Switcher (`SETTINGS`) |
| `/mykolaroute`, `/маршрут` | Open Logistics Quest Route Planner (`ROUTE`) |
| `/mykolabars`, `/панели`, `/панелі` | Open Action Bar Rank Guard (`BARS`) |
| `/mykolabuilds`, `/білди`, `/билды`, `/таланти` | Open Forever Talent Builds Advisor (`BUILDS`) |
| `/mykolaexport`, `/коляекспорт` | Open **Copy Prompt for AI** window |
| `/mykolasync` | Save full character snapshot to disk and run `/reload` |
| `/mykolapull`, `/mykolajunk`, `/мусор`, `/банк` | One-way pull of **Vendor** items from open bank |
| `/mykolasell`, `/продать` | Sell up to `12` checked **Vendor** stacks at open merchant |
| `/mykolaah`, `/аук` | One-way pull of **Auction** items from open bank |

---

## 📥 Installation
1. Install **`Mykola Companion`** via **CurseForge App** (recommended for automatic updates) or extract the ZIP into `World of Warcraft\_forever_\Interface\AddOns\MykolaCompanion\`.
2. *(Optional)* Install **`Auctionator`** for live AH pricing and gear Disenchant verdicts.
3. Launch or restart the game client and open **`/mykola`** (or click the minimap icon).

---

## 💻 Optional: CurseForge-Safe AI CLI Companion (`MykolaCompanion-CLI`)

### Two-Folder Setup (Auto-Updates Never Wipe Your CLI Tools)
* **CurseForge Download (`AddOns\MykolaCompanion\`):** Installs only the clean, standalone in-game addon (including **Copy Prompt for AI** for browser chats — zero Python needed).
* **AI CLI Sidecar (`AddOns\MykolaCompanion-CLI\`):** Optional companion package from GitHub Releases containing **only** `tools/mykola_cli.py`, `AGENTS.md`, and `.agents/skills/` — **zero `.toc` and zero `.lua` files**, so WoW and CurseForge App completely ignore it when updating `Mykola Companion`. All relative paths to `SavedVariables` and bundled `Data/*.lua` work automatically with zero config.

### Required Software for the CLI / IDE Mode
1. **Python 3.10+** — [python.org/downloads](https://www.python.org/downloads/) *(standard library only — no `pip install` needed)*.
2. **An AI IDE / Coding Assistant** (pick any one):
   * [Google Antigravity](https://antigravity.google/) *(native support for `.agents/skills/` & `AGENTS.md`)*
   * [Visual Studio Code](https://code.visualstudio.com/) *(with GitHub Copilot, Codex, or Claude Code extensions)*
   * [Cursor](https://cursor.com/)

### Quick 4-Step Setup
1. Keep **Mykola Companion** installed via CurseForge App in `World of Warcraft\_forever_\Interface\AddOns\MykolaCompanion\`.
2. Download **`MykolaCompanion-CLI-*.zip`** from the **Assets** section on [GitHub Releases](https://github.com/makmpaxep/mykolacompanion/releases/latest) and extract it **next to** the addon as `World of Warcraft\_forever_\Interface\AddOns\MykolaCompanion-CLI\`. *(**Important:** do **NOT** click `<> Code -> Download ZIP` and do **NOT** download `Source code (zip)`!)*
3. Open `MykolaCompanion-CLI` in **Antigravity**, **VS Code**, or **Cursor** (your AI assistant reads `AGENTS.md` automatically).
4. In WoW Forever, click **Save + Reload** (or type `/mykolasync`), then ask your AI anything or run commands directly:
   ```powershell
   python tools/mykola_cli.py status
   python tools/mykola_cli.py find "<item, quest, flight, rep, or ID>"
   python tools/mykola_cli.py find --flights
   python tools/mykola_cli.py audit
   python tools/mykola_cli.py lookup "<item, quest, or ID>"
   python tools/mykola_cli.py validate
   ```

---

## 💬 Feedback, Bug Reports & Ideas
WoW Forever is an actively evolving Classic+ realm, and this addon is maintained right alongside it. If you spot any inaccuracy (a quest coordinate, BiS item, talent build, translation, or class-specific edge case) or have an idea for a new feature — please leave a comment on CurseForge or open an issue on GitHub. I read every message, and we'll refine it together!

---

## ❤️ Support Development (Optional) & Links

**Mykola Companion is 100% free and will always remain free** — no paywalls, no ads, and zero locked features.

I live and build this addon in **Ukraine**, where wartime power outages and blackouts happen frequently. If Mykola Companion saves you time in WoW Forever and you would like to support its ongoing development, I am currently raising funds for a **portable power station** so I can keep working, playing, and shipping updates regularly even when the grid goes down.

Any contribution — or even just kind words and feedback — is sincerely appreciated!

* **Support via Donatello:** [donatello.to/mykolacompanion](https://donatello.to/mykolacompanion) *(Cards / Monobank / Crypto)*
* **GitHub Repository (Source Code & AI CLI Tools):** [github.com/makmpaxep/mykolacompanion](https://github.com/makmpaxep/mykolacompanion)

**License:** All Rights Reserved (see [LICENSE](https://github.com/makmpaxep/mykolacompanion/blob/main/LICENSE) — free for in-game use under Blizzard's Add-On Policy; no unauthorized re-uploads or asset reuse).
