#!/usr/bin/env python3
"""
build_prof_calc_db.py — Standalone Data/ProfLevelingDB.lua generator for MykolaCompanion.

Fetches WoW Forever 1-300 Profession Leveling paths & Shopping Lists (EN + RU) from
https://foreverchanges.pro/professions/* and cross-checks crafting yields with AtlasLootClassic.
Output is 100% standalone Lua (Data/ProfLevelingDB.lua).
"""

from __future__ import annotations

import argparse
import html as html_mod
import re
import sys
import time
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mykola_cli as cli

ROOT = Path(__file__).resolve().parent.parent
ADDONS_DIR = cli.ADDONS_ROOT
OUT_LUA = ROOT / "Data" / "ProfLevelingDB.lua"

PROFS = [
    # (key, skillLineID, slug, iconTex, titleKey)
    ("ENCHANTING",     333, "enchanting",     "Interface\\Icons\\Trade_Engraving",        "PROF_CALC_ENCHANTING"),
    ("TAILORING",      197, "tailoring",      "Interface\\Icons\\Trade_Tailoring",        "PROF_CALC_TAILORING"),
    ("ALCHEMY",        171, "alchemy",        "Interface\\Icons\\Trade_Alchemy",          "PROF_CALC_ALCHEMY"),
    ("BLACKSMITHING",  164, "blacksmithing",  "Interface\\Icons\\Trade_Blacksmithing",    "PROF_CALC_BLACKSMITHING"),
    ("LEATHERWORKING", 165, "leatherworking", "Interface\\Icons\\Trade_LeatherWorking",   "PROF_CALC_LEATHERWORKING"),
    ("ENGINEERING",    202, "engineering",    "Interface\\Icons\\Trade_Engineering",      "PROF_CALC_ENGINEERING"),
    ("COOKING",        185, "cooking",        "Interface\\Icons\\INV_Misc_Food_15",       "PROF_CALC_COOKING"),
    ("FIRSTAID",       129, "first-aid",      "Interface\\Icons\\Spell_Holy_SealOfSacrifice", "PROF_CALC_FIRSTAID"),
]

# Basic vendor prices (copper per 1 unit) for common trade-goods NPC items
# (fallback when GetItemInfo buyPrice is unavailable or AH shows inflated prices for NPC goods)
KNOWN_VENDOR_COPPER = {
    159: 5,       # Refreshing Spring Water
    1179: 25,     # Ice Cold Milk
    2320: 10,     # Coarse Thread
    2321: 100,    # Fine Thread
    2324: 25,     # Bleach
    2325: 100,    # Black Dye
    2596: 50,     # Skin of Dwarven Stout
    2604: 50,     # Red Dye
    2605: 100,    # Green Dye
    2678: 10,     # Mild Spices
    2692: 40,     # Hot Spices
    2723: 250,    # Bottle of Dalaran Noir
    2880: 100,    # Weak Flux
    3371: 5,      # Empty Vial
    3372: 40,     # Leaded Vial
    3466: 2000,   # Strong Flux
    3713: 160,    # Soothing Spices
    3857: 500,    # Coal
    4289: 50,     # Salt
    4291: 500,    # Silken Thread
    4340: 350,    # Gray Dye
    4341: 500,    # Yellow Dye
    4342: 2500,   # Purple Dye
    4399: 200,    # Wooden Stock
    4400: 2000,   # Heavy Stock
    4470: 38,     # Simple Wood
    4536: 5,      # Shiny Red Apple
    4537: 25,     # Tel'Abim Banana
    6217: 124,    # Copper Rod
    6260: 50,     # Blue Dye
    6261: 1000,   # Orange Dye
    6338: 500,    # Silver Rod (rare/limited/AH often)
    6530: 100,    # Nightcrawlers
    8343: 2000,   # Heavy Silken Thread
    8925: 500,    # Crystal Vial
    10290: 2500,  # Pink Dye
    11291: 4500,  # Star Wood
    14341: 5000,  # Rune Thread
    18256: 4000,  # Imbued Vial
    18567: 15000, # Elemental Flux
}

FORBIDDEN_GLYPHS = ("\u25b6", "\u25ba", "\u25bc", "\u25c0", "\u2605", "\u2713", "\u2715", "\u2794")


def sanitize_text(s: str) -> str:
    s = html_mod.unescape(s or "")
    s = s.replace("\u00d7", "x").replace("\u2014", "-").replace("\u2013", "-").replace("\u00a0", " ")
    for g in FORBIDDEN_GLYPHS:
        s = s.replace(g, "")
    return re.sub(r"\s+", " ", s).strip()


def fetch_page(url: str) -> str:
    last_err = None
    for attempt in range(3):
        try:
            req = urllib.request.Request(
                url,
                headers={
                    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) MykolaCompanion/4.4",
                    "Accept-Language": "en-US,en;q=0.9",
                },
            )
            with urllib.request.urlopen(req, timeout=20) as resp:
                return resp.read().decode("utf-8", errors="replace")
        except Exception as e:
            last_err = e
            time.sleep(0.6 * (attempt + 1))
    raise RuntimeError(f"Failed fetching {url}: {last_err}")


def load_atlasloot_yields() -> dict[int, int]:
    """Map crafted itemID -> numCreatedItems from AtlasLootClassic/Data/Profession.lua."""
    al_path = ADDONS_DIR / "AtlasLootClassic" / "Data" / "Profession.lua"
    out: dict[int, int] = {}
    if not al_path.exists():
        return out
    al = al_path.read_text(encoding="utf-8", errors="ignore")
    s = al.find("PROFESSION_DATA.CLASSIC = {")
    e = al.find("PROFESSION_DATA.BCC = {", s)
    chunk = al[s:e] if (s != -1 and e != -1) else ""
    for m in re.finditer(
        r"\[\d+\]\s*=\s*\{\s*(\d+)\s*,\s*\d+\s*,\s*\d+\s*,\s*\d+\s*,\s*\d+\s*,\s*\{[^}]*\}\s*,\s*\{[^}]*\}(?:,\s*(\d+))?",
        chunk,
    ):
        oid, y = int(m.group(1)), int(m.group(2) or 1)
        if y > out.get(oid, 1):
            out[oid] = y
    return out


def compact_source(raw: str, lang: str) -> str:
    t = sanitize_text(raw)
    if lang == "ru":
        t = t.replace("Изучается у наставника", "Тренер")
        t = t.replace("Дальше он нужен в сумках для всех чар.", "Нужен в сумках")
        t = t.replace("Формула продаётся у ", "Вендор: ")
        t = t.replace("Рецепт продаётся у ", "Вендор: ")
        t = t.replace("Выкройка продаётся у ", "Вендор: ")
        t = t.replace("Чертёж продаётся у ", "Вендор: ")
        t = t.replace("Схема продаётся у ", "Вендор: ")
        t = t.replace(" (Альянс)", " (А)").replace(" (Орда)", " (О)")
    else:
        t = t.replace("Learned from the trainer", "Trainer")
        t = t.replace("Every enchant from here on needs it in your bags.", "Keep in bags")
        t = t.replace("Formula sold by ", "Vendor: ")
        t = t.replace("Recipe sold by ", "Vendor: ")
        t = t.replace("Pattern sold by ", "Vendor: ")
        t = t.replace("Plans sold by ", "Vendor: ")
        t = t.replace("Schematic sold by ", "Vendor: ")
        t = t.replace(" (Alliance)", " (A)").replace(" (Horde)", " (H)")
    if len(t) > 72:
        t = t[:69].rstrip() + "..."
    return t or ("Trainer" if lang == "en" else "Тренер")


def parse_prof_html(html_text: str, lang: str) -> tuple[list[dict], dict[int, dict], dict[str, tuple[int, str]]]:
    idx = html_text.find('class="en3-lv"')
    ol_end = html_text.find("</ol>", idx)
    ol_chunk = html_text[idx:ol_end] if (idx != -1 and ol_end != -1) else ""

    steps = []
    step_mat_names: dict[int, tuple[str, int]] = {}
    lis = re.findall(r'<li class="([^"]*)">(.*?)</li>', ol_chunk, re.S)
    for li_cls, body in lis:
        if "en3-lv-step" not in li_cls:
            continue
        is_rod = "en3-lv-rod" in li_cls
        m_rng = re.search(r'<span class="en3-lv-range"><b>([^<]+)</b>', body)
        if not m_rng:
            continue
        rng_txt = sanitize_text(m_rng.group(1))
        nums = [int(x) for x in re.findall(r"\d+", rng_txt)]
        if not nums:
            continue
        s_skill = nums[0]
        e_skill = nums[1] if len(nums) >= 2 else s_skill

        m_what = re.search(r'<span class="en3-lv-what">(.*?)</span>', body, re.S)
        what_html = m_what.group(1) if m_what else ""
        m_name = re.search(r'<strong>(.*?)</strong>', what_html, re.S)
        rec_name = sanitize_text(re.sub(r"<[^>]+>", "", m_name.group(1))) if m_name else "?"
        smalls = [sanitize_text(re.sub(r"<[^>]+>", "", x)) for x in re.findall(r'<small>(.*?)</small>', what_html, re.S)]
        src_txt = compact_source(" ".join(smalls), lang)

        m_cnt = re.search(r'<span class="en3-lv-count">~?(\d+)', body)
        crafts = int(m_cnt.group(1)) if m_cnt else 1

        mats = []
        m_mats = re.search(r'<span class="cr-mats">(.*?)</span>\s*$', body, re.S)
        mats_html = m_mats.group(1) if m_mats else ""
        for ma in re.finditer(
            r'<a href="/(?:ru/)?item/(\d+)/[^"]*"[^>]*aria-label="([^"]*)"[^>]*>.*?class="en3-q(\d)"[^>]*/>(?:<b>(\d+)</b>)?</a>',
            mats_html,
            re.S,
        ):
            iid = int(ma.group(1))
            aria = sanitize_text(ma.group(2))
            q = int(ma.group(3))
            qty = int(ma.group(4) or 1)
            # aria-label can be "6 Dream Dust" when qty > 1; strip leading number
            clean_aria = re.sub(r"^\d+\s+", "", aria) if ma.group(4) else aria
            step_mat_names[iid] = (clean_aria, q)
            mats.append({"id": iid, "q": qty})

        steps.append({
            "s": s_skill,
            "e": e_skill,
            "rod": is_rod,
            "name": rec_name,
            "src": src_txt,
            "crafts": crafts,
            "mats": mats,
        })

    # Parse Shopping List groups
    shop_items: dict[int, dict] = {}
    made_by_name: dict[str, tuple[int, str]] = {}
    shop_idx = html_text.find('id="shopping"', ol_end if ol_end != -1 else 0)
    shop_end = html_text.find("</section>", shop_idx) if shop_idx != -1 else -1
    if shop_idx != -1 and shop_end != -1:
        shop_chunk = html_text[shop_idx:shop_end]
        groups = re.findall(r'<div class="lv-group"><h4>(.*?)</h4>\s*<ul class="lv-rows">(.*?)</ul>', shop_chunk, re.S)
        for ghdr, rows_html in groups:
            ghdr_clean = sanitize_text(re.sub(r"<[^>]+>", " ", ghdr)).lower()
            if "vendor" in ghdr_clean or "торговц" in ghdr_clean or "припасов" in ghdr_clean:
                kind = "vendor"
            elif "made along" in ghdr_clean or "изготавлива" in ghdr_clean or "по пути" in ghdr_clean:
                kind = "made"
            else:
                kind = "ah"
            for mi in re.finditer(
                r'href="/(?:ru/)?item/(\d+)/[^"]*"[^>]*>.*?<span class="lv-name q(\d)">([^<]+)</span><b class="lv-count">(\d+)</b>',
                rows_html,
                re.S,
            ):
                iid = int(mi.group(1))
                q = int(mi.group(2))
                nm = sanitize_text(mi.group(3))
                shop_items[iid] = {"id": iid, "q": q, "name": nm, "kind": kind}
                if kind == "made":
                    made_by_name[nm.lower()] = (iid, nm)

    # Ensure step-only reagents (e.g. Enchanting Mote 247786) are also in catalog
    for iid, (nm, q) in step_mat_names.items():
        if iid not in shop_items:
            kind = "vendor" if iid in KNOWN_VENDOR_COPPER else "ah"
            shop_items[iid] = {"id": iid, "q": q, "name": nm, "kind": kind}

    return steps, shop_items, made_by_name


def lua_str(s: str) -> str:
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ").replace("\r", "")
    return f'"{s}"'


def apply_budget_forever_overrides(
    prof_blocks: dict[str, dict],
    items_catalog: dict[int, dict],
) -> None:
    """Replace absurdly expensive 250-300 routes (Mooncloth Robe / Arcanite / Azerothium / Cured Hide)
    with verified budget WoW Forever recipes from AtlasLootClassic/Profession.lua."""
    ensure_items = {
        8170:  {"q": 1, "en": "Rugged Leather", "ru": "Грубая кожа", "kind": "ah", "vp": 0},
        12359: {"q": 1, "en": "Thorium Bar", "ru": "Ториевый слиток", "kind": "ah", "vp": 0},
        12365: {"q": 1, "en": "Dense Stone", "ru": "Массивный камень", "kind": "ah", "vp": 0},
        14047: {"q": 1, "en": "Runecloth", "ru": "Рунная ткань", "kind": "ah", "vp": 0},
        14048: {"q": 1, "en": "Bolt of Runecloth", "ru": "Рулон рунной ткани", "kind": "made", "vp": 0},
        14227: {"q": 1, "en": "Ironweb Spider Silk", "ru": "Железношелковая паутина", "kind": "ah", "vp": 0},
        14341: {"q": 1, "en": "Rune Thread", "ru": "Руническая нить", "kind": "vendor", "vp": 5000},
    }
    for iid, meta in ensure_items.items():
        if iid not in items_catalog:
            items_catalog[iid] = {"id": iid, **meta}

    # 1. Tailoring: replace 287-300 Mooncloth Robe (72 Mooncloth + 36 Golden Pearls) with Runecloth Boots
    tail_steps = prof_blocks.get("TAILORING", {}).get("steps", [])
    if tail_steps:
        new_tail = []
        for st in tail_steps:
            if st["s"] >= 287:
                continue
            if st["e"] > 287:
                orig_e = st["e"]
                st = dict(st)
                st["e"] = 287
                if orig_e > st["s"]:
                    st["crafts"] = max(1, round(st["crafts"] * (287 - st["s"]) / (orig_e - st["s"])))
            new_tail.append(st)
        new_tail.append({
            "s": 287, "e": 300, "rod": False, "crafts": 15,
            "en": "Runecloth Boots", "ru": "Сапоги из рунной ткани",
            "srcEn": "Pattern sold by Darnall (Moonglade)",
            "srcRu": "Выкройка, продавец: Darnall (Лунная поляна)",
            "mats": [{"id": 14048, "q": 4}, {"id": 14227, "q": 2}, {"id": 8170, "q": 4}, {"id": 14341, "q": 1}],
            "madeId": 13864, "madeYield": 1,
        })
        prof_blocks["TAILORING"]["steps"] = new_tail

    # 2. Blacksmithing: replace 250-300 Arcanite Skeleton Key / Huge Battleaxe / Bold Dirk (Azerothium)
    #    with Heavy Mithril Helm (241-250 gap) -> Dense Sharpening Stone -> Thorium Bracers -> Imperial Plate Bracers & Helm
    bs_steps = prof_blocks.get("BLACKSMITHING", {}).get("steps", [])
    if bs_steps:
        new_bs = [st for st in bs_steps if st["e"] <= 250]
        if new_bs and new_bs[-1]["e"] < 250:
            gap_s = new_bs[-1]["e"]
            new_bs.append({
                "s": gap_s, "e": 250, "rod": False, "crafts": 11,
                "en": "Heavy Mithril Helm", "ru": "Тяжелый мифриловый шлем",
                "srcEn": "Trainer", "srcRu": "Тренер",
                "mats": [{"id": 3860, "q": 14}],
                "madeId": 7931, "madeYield": 1,
            })
        new_bs.extend([
            {
                "s": 250, "e": 260, "rod": False, "crafts": 13,
                "en": "Dense Sharpening Stone", "ru": "Массивное точило",
                "srcEn": "Trainer", "srcRu": "Тренер",
                "mats": [{"id": 12365, "q": 1}],
                "madeId": 12404, "madeYield": 1,
            },
            {
                "s": 260, "e": 275, "rod": False, "crafts": 18,
                "en": "Thorium Bracers", "ru": "Ториевые наручи",
                "srcEn": "Plans: World drop / AH",
                "srcRu": "Чертеж: мир. дроп / Аукцион",
                "mats": [{"id": 12359, "q": 8}],
                "madeId": 12408, "madeYield": 1,
            },
            {
                "s": 275, "e": 295, "rod": False, "crafts": 24,
                "en": "Imperial Plate Bracers", "ru": "Императорские латные наручи",
                "srcEn": "Quest: Derotain Mudsipper (Tanaris)",
                "srcRu": "Квест: Derotain Mudsipper (Танарис)",
                "mats": [{"id": 12359, "q": 12}],
                "madeId": 12425, "madeYield": 1,
            },
            {
                "s": 295, "e": 300, "rod": False, "crafts": 6,
                "en": "Imperial Plate Helm", "ru": "Императорский латный шлем",
                "srcEn": "Quest: Derotain Mudsipper (Tanaris)",
                "srcRu": "Квест: Derotain Mudsipper (Танарис)",
                "mats": [{"id": 12359, "q": 18}],
                "madeId": 12426, "madeYield": 1,
            },
        ])
        prof_blocks["BLACKSMITHING"]["steps"] = new_bs

    # 3. Leatherworking: replace 280-300 Heavy Scorpid Helm (24 Cured Rugged Hide) with Wicked Leather Headband
    lw_steps = prof_blocks.get("LEATHERWORKING", {}).get("steps", [])
    if lw_steps:
        new_lw = []
        for st in lw_steps:
            if st["s"] >= 280:
                continue
            if st["e"] > 280:
                orig_e = st["e"]
                st = dict(st)
                st["e"] = 280
                if orig_e > st["s"]:
                    st["crafts"] = max(1, round(st["crafts"] * (280 - st["s"]) / (orig_e - st["s"])))
            new_lw.append(st)
        new_lw.append({
            "s": 280, "e": 300, "rod": False, "crafts": 22,
            "en": "Wicked Leather Headband", "ru": "Гибельная кожаная головная повязка",
            "srcEn": "Pattern: World drop / AH",
            "srcRu": "Выкройка: мир. дроп / Аукцион",
            "mats": [{"id": 8170, "q": 10}, {"id": 14047, "q": 10}, {"id": 14341, "q": 1}],
            "madeId": 15093, "madeYield": 1,
        })
        prof_blocks["LEATHERWORKING"]["steps"] = new_lw

    # 4. Special reagent kinds (BoP Enchanting starter mote & untracked intermediate Gold Power Core)
    if 247786 in items_catalog:
        items_catalog[247786]["kind"] = "bop"
    if 10558 in items_catalog:
        produced_ids = {
            st.get("madeId", 0)
            for pb in prof_blocks.values()
            for st in pb.get("steps", [])
        }
        if 10558 not in produced_ids:
            items_catalog[10558]["kind"] = "ah"


def load_local_prof_db() -> tuple[dict[int, dict], dict[str, dict]]:
    """Read existing Data/ProfLevelingDB.lua so budget overrides can be re-applied offline."""
    txt = OUT_LUA.read_text(encoding="utf-8")
    m_items = re.search(r"ns\.PROF_CALC_ITEMS\s*=\s*\{", txt)
    m_steps = re.search(r"ns\.PROF_CALC_STEPS\s*=\s*\{", txt)
    raw_items = cli.parse_lua_table(txt, m_items.end() - 1) if m_items else {}
    raw_steps = cli.parse_lua_table(txt, m_steps.end() - 1) if m_steps else {}

    items_catalog: dict[int, dict] = {}
    for k, v in (raw_items or {}).items():
        iid = int(k)
        items_catalog[iid] = {
            "id": iid,
            "q": int(v.get("q", 1)),
            "en": str(v.get("en", "")),
            "ru": str(v.get("ru", "")),
            "kind": str(v.get("kind", "ah")),
            "vp": int(v.get("vp", 0)),
        }

    prof_blocks: dict[str, dict] = {}
    for key, line_id, _slug, icon, title_key in PROFS:
        merged_steps = []
        for st in (raw_steps or {}).get(key, []):
            merged_steps.append({
                "s": int(st["s"]),
                "e": int(st["e"]),
                "rod": bool(st.get("rod", False)),
                "en": str(st.get("en", "")),
                "ru": str(st.get("ru", "")),
                "srcEn": str(st.get("srcEn", "")),
                "srcRu": str(st.get("srcRu", "")),
                "crafts": int(st["c"]),
                "mats": [{"id": int(m["id"]), "q": int(m["q"])} for m in st.get("mats", [])],
                "madeId": int(st.get("madeId", 0)),
                "madeYield": int(st.get("madeY", 1)),
            })
        prof_blocks[key] = {
            "key": key, "line": line_id, "icon": icon, "titleKey": title_key, "steps": merged_steps,
        }
    return items_catalog, prof_blocks


def main() -> None:
    parser = argparse.ArgumentParser(description="Build Data/ProfLevelingDB.lua")
    parser.add_argument("--local", action="store_true", help="Rebuild from existing DB + budget Forever overrides without fetching web")
    args = parser.parse_args()

    if args.local and OUT_LUA.exists():
        items_catalog, prof_blocks = load_local_prof_db()
    else:
        al_yields = load_atlasloot_yields()
        items_catalog = {}
        prof_blocks = {}

        for key, line_id, slug, icon, title_key in PROFS:
            en_url = f"https://foreverchanges.pro/professions/{slug}"
            ru_url = f"https://foreverchanges.pro/ru/professions/{slug}"
            print(f"Fetching {key:<15} ...", flush=True)
            en_steps, en_shop, en_made = parse_prof_html(fetch_page(en_url), "en")
            ru_steps, ru_shop, _ = parse_prof_html(fetch_page(ru_url), "ru")

            # Merge item catalog
            for iid, ei in en_shop.items():
                ri = ru_shop.get(iid, {})
                prev = items_catalog.get(iid)
                kind = ei["kind"]
                if iid in KNOWN_VENDOR_COPPER:
                    kind = "vendor"
                if prev:
                    # Prefer "ah" or "vendor" over "made" if item appears as base reagent in another prof
                    if prev["kind"] == "made" and kind in ("ah", "vendor"):
                        prev["kind"] = kind
                else:
                    items_catalog[iid] = {
                        "id": iid,
                        "q": ei["q"],
                        "en": ei["name"],
                        "ru": ri.get("name") or ei["name"],
                        "kind": kind,
                        "vp": KNOWN_VENDOR_COPPER.get(iid, 0),
                    }

            merged_steps = []
            for idx, es in enumerate(en_steps):
                rs = ru_steps[idx] if idx < len(ru_steps) else es
                nm_low = es["name"].lower()
                made_id = 0
                made_yield = 1
                for mname_low, (mid, _) in en_made.items():
                    if mname_low == nm_low or nm_low == f"make {mname_low}" or nm_low.endswith(mname_low):
                        made_id = mid
                        made_yield = al_yields.get(mid, 1)
                        break

                merged_steps.append({
                    "s": es["s"],
                    "e": es["e"],
                    "rod": es["rod"],
                    "en": es["name"],
                    "ru": rs["name"],
                    "srcEn": es["src"],
                    "srcRu": rs["src"],
                    "crafts": es["crafts"],
                    "mats": es["mats"],
                    "madeId": made_id,
                    "madeYield": made_yield,
                })

            prof_blocks[key] = {
                "key": key,
                "line": line_id,
                "icon": icon,
                "titleKey": title_key,
                "steps": merged_steps,
            }

    apply_budget_forever_overrides(prof_blocks, items_catalog)

    lines = [
        "-- AUTO-GENERATED by tools/build_prof_calc_db.py from ForeverChanges (WoW Forever 1-300 Leveling)",
        "-- Cross-checked with local AtlasLootClassic crafting yields. Do not edit manually.",
        "local _, ns = ...",
        "",
        "ns.PROF_CALC_LIST = {",
    ]
    for key, line_id, slug, icon, title_key in PROFS:
        lines.append(
            f'    {{ key = "{key}", line = {line_id}, icon = {lua_str(icon)}, titleKey = "{title_key}" }},'
        )
    lines.append("}")
    lines.append("")
    lines.append("ns.PROF_CALC_ITEMS = {")
    for iid in sorted(items_catalog):
        it = items_catalog[iid]
        vp_part = f', vp={it["vp"]}' if it["vp"] > 0 else ""
        lines.append(
            f'    [{iid}] = {{ q={it["q"]}, en={lua_str(it["en"])}, ru={lua_str(it["ru"])}, kind={lua_str(it["kind"])}{vp_part} }},'
        )
    lines.append("}")
    lines.append("")
    lines.append("ns.PROF_CALC_STEPS = {")
    for key, *_ in PROFS:
        lines.append(f"    {key} = {{")
        for st in prof_blocks[key]["steps"]:
            mats_str = ", ".join(f'{{ id={m["id"]}, q={m["q"]} }}' for m in st["mats"])
            flags = []
            if st["rod"]:
                flags.append("rod=true")
            if st["madeId"] > 0:
                flags.append(f'madeId={st["madeId"]}, madeY={st["madeYield"]}')
            flag_str = (", " + ", ".join(flags)) if flags else ""
            lines.append(
                f'        {{ s={st["s"]}, e={st["e"]}, c={st["crafts"]}, en={lua_str(st["en"])}, ru={lua_str(st["ru"])}, '
                f'srcEn={lua_str(st["srcEn"])}, srcRu={lua_str(st["srcRu"])}, mats={{ {mats_str} }}{flag_str} }},'
            )
        lines.append("    },")
    lines.append("}")
    lines.append("")

    out_text = "\n".join(lines)
    for g in FORBIDDEN_GLYPHS:
        assert g not in out_text, f"Forbidden glyph {g!r} found!"

    OUT_LUA.write_text(out_text, encoding="utf-8")
    print(f"Wrote {OUT_LUA} ({len(items_catalog)} items, {len(PROFS)} profs, {OUT_LUA.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
