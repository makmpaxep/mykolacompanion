# MykolaCompanion-CLI (`v5.1.2`) — AI Companion Sidecar

> **CurseForge-safe AI CLI companion** for **Mykola Companion** (World of Warcraft: Forever, `Interface 16001`).
> Zero `.toc` files. Zero `.lua` files. Completely invisible to WoW and **CurseForge App** so addon auto-updates **never** wipe your CLI tools or personal `GEMINI.md`.

---

## 🚀 Quick 4-Step Setup

1. **Install & auto-update the addon via CurseForge App:**
   * [Mykola Companion on CurseForge](https://www.curseforge.com/wow/addons/mykola-companion) *(Project ID: `1893799`)*
   * Destination: `World of Warcraft\_forever_\Interface\AddOns\MykolaCompanion\`
2. **Extract this folder right next to it (NOT inside `MykolaCompanion\`):**
   * Destination: `World of Warcraft\_forever_\Interface\AddOns\MykolaCompanion-CLI\`
   * Why here? It preserves automatic relative paths to `..\..\..\WTF\` (your `SavedVariables`) and `..\MykolaCompanion\Data\` (all standalone databases) with **zero configuration**.
3. **Open `MykolaCompanion-CLI` in your AI IDE** *(requires **Python 3.10+**, standard library only — no `pip install`)*:
   * [Google Antigravity](https://antigravity.google/) *(reads `AGENTS.md`, optional `GEMINI.md`, and `.agents/skills/` natively)*
   * [Cursor](https://cursor.com/)
   * [Visual Studio Code](https://code.visualstudio.com/) *(with Copilot, Codex, or Claude Code)*
4. **In WoW Forever**, click **Save + Reload** (or run `/mykolasync`), then ask your AI anything or run commands directly:

```powershell
# Inspect live character state (bags, bank, gear, professions, v2 talents, quests /40, action bars)
python tools/mykola_cli.py status

# Fast search in SavedVariables (bags, bank, gear, quests, flights, reputations)
python tools/mykola_cli.py find "<item, quest, flight, rep, or ID>"
python tools/mykola_cli.py find --flights

# Offline 4-bucket bag & bank audit (VENDOR / AUCTION / KEEP / TAILS)
python tools/mykola_cli.py audit

# Cross-addon lookup across bundled Data/*.lua (+ optional neighbor addons if installed)
python tools/mykola_cli.py lookup "<item, quest, or ID>"

# Verify CLI hygiene (0 .toc / 0 .lua) and validate sibling CurseForge addon
python tools/mykola_cli.py validate
```

---

## 📦 What's Included
* `tools/mykola_cli.py` — dual-mode Python CLI (`status`, `find`, `audit`, `lookup`, `validate`).
* `AGENTS.md` — universal AI contract for WoW Forever (`16001`) facts, rules, and paths.
* `.agents/skills/mykola-wow-tools/SKILL.md` — detailed database & safety reference skill.
* `LICENSE` — license notice.

*(Optional: you can add your own local `GEMINI.md` persona file `< 24 KB` inside `MykolaCompanion-CLI\` — updating the addon in CurseForge App will never touch it.)*

## ⚠️ What NOT to Put Here
* Do **not** place `.toc` or `.lua` files inside `MykolaCompanion-CLI\` (otherwise WoW/CurseForge will treat it as an addon).
* Do **not** edit files inside `..\MykolaCompanion\` — CurseForge App overwrites that folder on every update.
* Maintainer tools (`sync`, `package`, `deploy`, `release`, `tools/build_*_db.py`) live only in the full GitHub repository: [github.com/makmpaxep/mykolacompanion](https://github.com/makmpaxep/mykolacompanion).

## 🔗 Links
* **Addon Download (CurseForge):** [curseforge.com/wow/addons/mykola-companion](https://www.curseforge.com/wow/addons/mykola-companion)
* **Source & Releases (GitHub):** [github.com/makmpaxep/mykolacompanion](https://github.com/makmpaxep/mykolacompanion)
* **Bug Reports & Ideas:** [GitHub Issues](https://github.com/makmpaxep/mykolacompanion/issues)
