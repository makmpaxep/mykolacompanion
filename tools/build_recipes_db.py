#!/usr/bin/env python3
"""Generate Data/RecipesDB.lua from installed WoW Forever addons:
  - AtlasLootClassic/Data/Profession.lua (PROFESSION_DATA.CLASSIC: 2,184 Classic + Forever recipes across all profs)
  - Mealbook/Recipes_Forever.lua (123 live verified WoW Forever Cooking recipes; 9 unobtainable SoD/unimplemented entries excluded)
  - ForeverFishing/MasterChefData.lua (Forever Camping recipes across all 12 professions)

Compiles exact per-(itemID, skillLine) skill-up color runs:
  3 = Optimal (orange-red)
  2 = Medium  (yellow)
  1 = Easy    (green)
"""

from __future__ import annotations

import re
import sys
from collections import defaultdict
from pathlib import Path

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mykola_cli as cli

TOOLS_DIR = Path(__file__).resolve().parent
ADDON_DIR = TOOLS_DIR.parent
ADDONS_ROOT = cli.ADDONS_ROOT

AL_PROF_PATH = ADDONS_ROOT / "AtlasLootClassic" / "Data" / "Profession.lua"
MEALBOOK_PATH = ADDONS_ROOT / "Mealbook" / "Recipes_Forever.lua"
FF_CHEF_PATH = ADDONS_ROOT / "ForeverFishing" / "MasterChefData.lua"
OUT_LUA_PATH = ADDON_DIR / "Data" / "RecipesDB.lua"

# AtlasLootClassic prof index -> WoW SkillLine ID
AL_TO_LINE = {
    1: 129,  # First Aid
    2: 164,  # Blacksmithing
    3: 165,  # Leatherworking
    4: 171,  # Alchemy
    6: 185,  # Cooking
    7: 186,  # Mining (Smelting)
    8: 197,  # Tailoring
    9: 202,  # Engineering
    10: 333, # Enchanting
}

# Cheap vendor-bought fillers (threads, dyes, vials, fluxes, salt, drinks, basic spices, wood, charcoal, parchment).
# These are excluded from skill-up bag borders & primary reagent badges so drinking water / vendor spices
# do not light up every slot or recipe falsely.
VENDOR_FILLERS = {
    # Vials
    3371,   # Empty Vial
    3372,   # Leaded Vial
    8925,   # Crystal Vial
    18256,  # Imbued Vial
    # Threads & Dyes
    2320,   # Coarse Thread
    2321,   # Fine Thread
    4291,   # Silken Thread
    8343,   # Heavy Silken Thread
    14341,  # Rune Thread
    2324,   # Bleach
    2325,   # Black Dye
    2604,   # Red Dye
    2605,   # Green Dye
    4340,   # Gray Dye
    4341,   # Yellow Dye
    4342,   # Purple Dye
    6260,   # Blue Dye
    6261,   # Orange Dye
    10290,  # Pink Dye
    # Spices, Flour, Salt, Wood, Charcoal, Flux
    2678,   # Mild Spices
    2692,   # Hot Spices
    3713,   # Soothing Spices
    10284,  # Simple Flour (vendor)
    4289,   # Salt
    4470,   # Simple Wood
    11291,  # Star Wood / Journeyman Wood
    3857,   # Coal
    2880,   # Weak Flux
    3466,   # Strong Flux
    18567,  # Elemental Flux
    # Vendor drinks / fruits / water used in cooking & camping
    159,    # Refreshing Spring Water
    1179,   # Ice Cold Milk
    1205,   # Melon Juice
    1645,   # Moonberry Juice
    1708,   # Sweet Nectar
    8766,   # Morning Glory Dew
    2596,   # Skin of Dwarven Stout
    2894,   # Rhapsody Malt
    4536,   # Shiny Red Apple
    4537,   # Tel'Abim Banana
    4538,   # Snapvine Watermelon
    4539,   # Goldenbark Apple
    17194,  # Holiday Spices
    17196,  # Holiday Spirits
    # Misc cheap vendor tools / parts / rods
    4471,   # Flint and Tinder
    6217,   # Copper Rod
    4399,   # Wooden Stock
    4400,   # Heavy Stock
    6262,   # Engineer vendor parts? (check: 6262 is healthstone, skip)
    15992,  # Volatile Blasting Trigger (crafted) -> keep out of filler
}
VENDOR_FILLERS.discard(6262)
VENDOR_FILLERS.discard(15992)

# 1-hop raw -> refined intermediate propagation ONLY within matching professions
# Format: raw_item_id: [(refined_item_id, allowed_skill_lines_tuple), ...]
RAW_TO_REFINED = {
    # Cloth -> Bolts (Tailoring)
    2589: [(2996, (197,))],                  # Linen Cloth -> Bolt of Linen Cloth
    2592: [(2997, (197,))],                  # Wool Cloth -> Bolt of Woolen Cloth
    4306: [(4305, (197,))],                  # Silk Cloth -> Bolt of Silk Cloth
    4338: [(4339, (197,))],                  # Mageweave Cloth -> Bolt of Mageweave
    14047: [(14048, (197,))],                # Runecloth -> Bolt of Runecloth
    # Ores -> Bars (Mining/BS/Eng — propagated for Mining/BS/Eng; runtime checks if player owns Mining or smelting)
    2770: [(2840, (164, 202)), (2841, (164, 202))],  # Copper Ore -> Copper/Bronze Bar
    2771: [(3576, (164, 202)), (2841, (164, 202))],  # Tin Ore -> Tin/Bronze Bar
    2775: [(2842, (164, 202))],              # Silver Ore -> Silver Bar
    2772: [(3575, (164, 202)), (3859, (164, 202))],  # Iron Ore -> Iron/Steel Bar
    2776: [(3577, (164, 202))],              # Gold Ore -> Gold Bar
    3858: [(3860, (164, 202))],              # Mithril Ore -> Mithril Bar
    7911: [(6037, (164, 202))],              # Truesilver Ore -> Truesilver Bar
    10620: [(12359, (164, 202))],            # Thorium Ore -> Thorium Bar
    11370: [(11371, (164, 202))],            # Dark Iron Ore -> Dark Iron Bar
    # Stones -> Blasting Powder & Grinding Stones (BS / Eng)
    2835: [(4357, (202,)), (3470, (164,))],  # Rough Stone -> Rough Blasting Powder / Rough Grinding Stone
    2836: [(4364, (202,)), (3478, (164,))],  # Coarse Stone -> Coarse Blasting Powder / Coarse Grinding Stone
    2838: [(4377, (202,)), (3486, (164,))],  # Heavy Stone -> Heavy Blasting Powder / Heavy Grinding Stone
    7912: [(10505, (202,)), (7966, (164,))], # Solid Stone -> Solid Blasting Powder / Solid Grinding Stone
    12365: [(15992, (202,)), (12644, (164,))], # Dense Stone -> Dense Blasting Powder / Dense Grinding Stone
    # Hides -> Cured Hides (Leatherworking)
    783: [(4231, (165,))],                   # Light Hide -> Cured Light Hide
    4232: [(4233, (165,))],                  # Medium Hide -> Cured Medium Hide
    4235: [(4236, (165,))],                  # Heavy Hide -> Cured Heavy Hide
    8169: [(8172, (165,))],                  # Thick Hide -> Cured Thick Hide
    8171: [(15407, (165,))],                 # Rugged Hide -> Cured Rugged Hide
    # Alchemy Fish -> Oils (Alchemy)
    6358: [(6370, (171,))],                  # Oily Blackmouth -> Blackmouth Oil
    6359: [(6371, (171,))],                  # Firefin Snapper -> Fire Oil
    13422: [(13423, (171,))],                # Stonescale Eel -> Stonescale Oil
}


NON_FOOD_CRAFT_REAGS = {
    1475,   # Small Venom Sac
    785,    # Mageroyal
    2447,   # Peacebloom
    3357,   # Liferoot
    3818,   # Fadeleaf
    3821,   # Goldthorn
    8838,   # Sungrass
    13465,  # Mountain Silversage
    8150,   # Deeprock Salt
    9061,   # Goblin Rocket Fuel
}

VALID_FOOD_EFFECTS = {
    "agility",
    "attack",
    "crit",
    "healing",
    "intellect",
    "spell",
    "spirit",
    "stamina",
    "strength",
}

# Unobtainable Season of Discovery (P6 AQ / P8 New Avalon) & unimplemented Mealbook entries
# verified absent from SkillData_Cooking.lua, Dropdon, and live WoW Forever AH:
UNOBTAINABLE_COOKING_SPELLS = {
    1255241,  # Cleansing Stew (requires missing #252948)
    1270632,  # Critter Cookie (unobtainable)
    1225758,  # Prowler Steak (SoD P8, requires missing #239016 Holy Salts)
    1225759,  # Filet o' Flank (SoD P8, requires missing #239016 Holy Salts)
    1225760,  # Sunrise Omelette (SoD P8, requires missing #239016 Holy Salts)
    1225762,  # Specklefin Feast (SoD P8, requires missing #239017 Exquisite Spices)
    1225763,  # Grand Lobster Banquet (SoD P8, requires missing #239017 Exquisite Spices)
    470359,   # Darkclaw Bisque (SoD P6 AQ, requires missing #227813)
    470370,   # Smoked Redgill (SoD P6 AQ)
}

# Verified WoW Forever food buff fixes where Mealbook has "none" or "other":
COOKING_EFFECT_OVERRIDES = {
    250081: {"stamina"},  # Clam Linguine (sk 275, +20 Stamina; Mealbook had "none")
    13928:  {"crit"},     # Grilled Squid (sk 240, +1% Crit; Mealbook had "other")
    13929:  {"crit"},     # Hot Smoked Bass (sk 240, +1% Crit; Mealbook had "other")
    286152: {"armor"},    # Plated Armorfish (sk 225, +Armor; Mealbook had "other")
}


def compress_exact(recipes: list[tuple[int, int, int, int]]) -> tuple[int, int, list[tuple[int, int, int]]]:
    """Compute exact piecewise-constant best difficulty color at every skill point 1..maxGrey.
    Returns (minLearn, maxGrey, [(start, end, color), ...]) where color: 3=orange, 2=yellow, 1=green.
    """
    max_tr = max(r[3] for r in recipes)
    min_o = min(r[0] for r in recipes)
    runs: list[tuple[int, int, int]] = []
    cur_c = 0
    cur_start = 1
    for rk in range(1, max_tr + 2):
        best = 0
        for o, y, g, tr in recipes:
            if o <= rk < tr:
                if rk < y:
                    c = 3
                elif rk < g:
                    c = 2
                else:
                    c = 1
                if c > best:
                    best = c
        if best != cur_c:
            if cur_c > 0:
                runs.append((cur_start, rk - 1, cur_c))
            cur_c = best
            cur_start = rk
    return min_o, max_tr, runs


def parse_sources() -> tuple[
    dict[int, dict[int, list[tuple[int, int, int, int]]]],
    dict[int, set[str]],
    dict[int, dict[str, int]],
    set[int],
]:
    by_item: dict[int, dict[int, list[tuple[int, int, int, int]]]] = defaultdict(lambda: defaultdict(list))
    food_effects: dict[int, set[str]] = defaultdict(set)
    food_skill: dict[int, dict[str, int]] = defaultdict(dict)
    cooked_foods: set[int] = set()

    missing = [str(p) for p in (AL_PROF_PATH, MEALBOOK_PATH) if not p.exists()]
    if missing:
        print("[ПОМИЛКА] Відсутні dev-only сусідні аддони для перезбірки RecipesDB.lua:")
        for mp in missing:
            print(f"  - {mp}")
        print("Data/RecipesDB.lua НЕ змінено (готова автономна БД вже в репозиторії).")
        raise SystemExit(1)

    # 1. AtlasLootClassic PROFESSION_DATA.CLASSIC (all non-cooking profs)
    al_txt = AL_PROF_PATH.read_text(encoding="utf-8", errors="ignore")
    s = al_txt.find("PROFESSION_DATA.CLASSIC = {")
    e = al_txt.find("PROFESSION_DATA.BCC = {", s)
    classic_txt = al_txt[s:e]

    al_count = 0
    for m in re.finditer(
        r"\[(\d+)\]\s*=\s*\{\s*([^,\n]+),\s*(\d+),\s*(\d+),\s*(\d+),\s*(\d+),\s*\{([^}]*)\}",
        classic_txt,
    ):
        sid, _out, prof_s, min_s, low_s, high_s, reags_s = m.groups()
        prof = int(prof_s)
        if prof not in AL_TO_LINE or prof == 6:
            continue  # Cooking comes from Mealbook Forever (exact!)
        line = AL_TO_LINE[prof]
        o, y, tr = int(min_s), int(low_s), int(high_s)
        if y == 0 and tr == 0:
            # Forever custom recipe in AtlasLoot without explicit yellow/grey
            # Camp items at skill 20/140/300 have small skill windows; regular crafts have ~25/50
            if o >= 300:
                y = 315
                tr = 335
            else:
                y = min(o + 25, 315)
                tr = min(o + 50, 340)
        elif tr <= 1 and y <= 1:
            # Non-skillup utility recipe (marked low=1, high=1 in AtlasLoot)
            continue
        if y < o:
            y = o
        if tr <= y:
            tr = y + 10
        g = (y + tr) // 2
        reags = [int(x) for x in re.findall(r"\d+", reags_s)]
        if not reags:
            continue
        al_count += 1
        for r in reags:
            by_item[r][line].append((o, y, g, tr))

    # 2. Mealbook/Recipes_Forever.lua (123 live verified WoW Forever Cooking recipes!)
    mb_txt = MEALBOOK_PATH.read_text(encoding="utf-8", errors="ignore")
    rec_block = mb_txt[mb_txt.find("recipes = {"):mb_txt.find("recipeItems = {")]
    mb_count = 0
    for m in re.finditer(r"\[(\d+)\]\s*=\s*\{([^\n]+)\}", rec_block):
        spell_id = int(m.group(1))
        if spell_id in UNOBTAINABLE_COOKING_SPELLS:
            continue
        body = m.group(2)
        lm = re.search(r"learn\s*=\s*(\d+)", body)
        ym = re.search(r"yellow\s*=\s*(\d+)", body)
        gm = re.search(r"grey\s*=\s*(\d+)", body)
        rm = re.search(r"reagents\s*=\s*\{([^}]+)\}", body)
        im = re.search(r"item\s*=\s*(\d+)", body)
        em = re.search(r"effects\s*=\s*\{([^}]+)\}", body)
        chm = re.search(r'chapter\s*=\s*"([^"]+)"', body)

        # Collect food buff effects for both cooked dishes and raw cooking ingredients
        if im and em:
            cooked_id = int(im.group(1))
            effs = {e for e in re.findall(r'"([^"]+)"', em.group(1)) if e in VALID_FOOD_EFFECTS}
            if chm and chm.group(1) == "feast":
                effs.add("feast")
            if cooked_id in COOKING_EFFECT_OVERRIDES:
                effs.update(COOKING_EFFECT_OVERRIDES[cooked_id])
            if effs:
                rec_skill = int(lm.group(1)) if lm else 1
                cooked_foods.add(cooked_id)
                food_effects[cooked_id].update(effs)
                for eff in effs:
                    if rec_skill > food_skill[cooked_id].get(eff, 0):
                        food_skill[cooked_id][eff] = rec_skill
                if rm:
                    rnums = [int(x) for x in re.findall(r"\d+", rm.group(1))]
                    for i in range(0, len(rnums), 2):
                        rid = rnums[i]
                        if rid not in VENDOR_FILLERS and rid not in NON_FOOD_CRAFT_REAGS:
                            food_effects[rid].update(effs)
                            for eff in effs:
                                if rec_skill > food_skill[rid].get(eff, 0):
                                    food_skill[rid][eff] = rec_skill

        if not (lm and ym and gm and rm):
            continue
        o, y, tr = int(lm.group(1)), int(ym.group(1)), int(gm.group(1))
        if tr == 0:
            continue
        if y < o:
            y = o
        if tr <= y:
            tr = y + 1
        g = (y + tr) // 2
        nums = [int(x) for x in re.findall(r"\d+", rm.group(1))]
        mb_count += 1
        for i in range(0, len(nums), 2):
            by_item[nums[i]][185].append((o, y, g, tr))

    # 3. ForeverFishing/MasterChefData.lua (Forever Camp items across gathering & secondary profs)
    if FF_CHEF_PATH.exists():
        ff_txt = FF_CHEF_PATH.read_text(encoding="utf-8", errors="ignore")
        c_start = ff_txt.find("FF.masterChefCamps = {")
        c_end = ff_txt.find("local campEffects = {", c_start)
        camp_txt = ff_txt[c_start:c_end]
        for m in re.finditer(
            r'CampItem\(\d+,\s*"[^"]+",\s*(\d+),\s*"[^"]+",\s*(\d+),\s*\d+,\s*\{([^;]+?)\}\s*(?:,\s*"[^"]+"\s*)?\)',
            camp_txt,
        ):
            line = int(m.group(1))
            skill = int(m.group(2))
            reags_raw = m.group(3)
            # Only add for gathering/fishing lines not already covered heavily (182, 356, 393)
            if line in (182, 356, 393):
                o = skill
                y = min(o + 15, 310)
                tr = min(o + 30, 325)
                g = (y + tr) // 2
                for rm in re.finditer(r"\{\s*(\d+),\s*\d+\s*\}", reags_raw):
                    by_item[int(rm.group(1))][line].append((o, y, g, tr))

    # 4. Add Forever Enchanting starter mote (247786) explicitly (Enchanting 1-100)
    by_item[247786][333].append((1, 50, 75, 100))

    # 5. Propagate 1-hop raw -> refined mats (e.g. Silk Cloth -> Bolt of Silk Cloth in Tailoring)
    # Note: for Ores -> BS/Eng, we store them separately in ns.ORE_REFINED_MAP so runtime ONLY
    # propagates Ore -> BS/Eng if player ALSO has Mining (can smelt it), while Cloth/Hides/Stones/Fish
    # are smelted/converted directly by the same crafting profession!
    for raw_id, targets in RAW_TO_REFINED.items():
        # Ores (2770..11370) need Mining to smelt into bars; handle ore->BS/Eng at runtime!
        if raw_id in (2770, 2771, 2775, 2772, 2776, 3858, 7911, 10620, 11370):
            continue
        for ref_id, lines in targets:
            for line in lines:
                if ref_id in by_item and line in by_item[ref_id]:
                    by_item[raw_id][line].extend(by_item[ref_id][line])

    print(f"Parsed AtlasLootClassic non-cooking: {al_count}, Mealbook Forever cooking: {mb_count}, Food effect items: {len(food_effects)}")
    return by_item, food_effects, food_skill, cooked_foods


def emit_lua(
    by_item: dict[int, dict[int, list[tuple[int, int, int, int]]]],
    food_effects: dict[int, set[str]],
    food_skill: dict[int, dict[str, int]],
    cooked_foods: set[int],
) -> None:
    lines_out: list[str] = [
        "-- Data/RecipesDB.lua: Auto-generated Complete All-Professions WoW Forever Reagent Skill-Up DB",
        "-- Generated by tools/build_recipes_db.py from AtlasLootClassic (Forever), Mealbook (Forever) & ForeverFishing.",
        "-- Format per itemID: [itemID] = { [skillLine] = { minLearn, maxGrey, start1, end1, col1, ... } }",
        "--   color codes: 3 = Optimal (orange-red), 2 = Medium (yellow), 1 = Easy (green)",
        "local _, ns = ...",
        "",
        "-- Cheap vendor-bought fillers (vials, threads, dyes, spices, drinks, flux, wood)",
        "ns.VENDOR_FILLERS = {",
    ]
    filler_sorted = sorted(VENDOR_FILLERS)
    for i in range(0, len(filler_sorted), 10):
        chunk = ", ".join(f"[{x}]=true" for x in filler_sorted[i:i + 10])
        lines_out.append(f"    {chunk},")
    lines_out.append("}")
    lines_out.append("")

    # Ore -> Bar runtime map (only propagates to BS/Eng if player also knows Mining!)
    lines_out.append("-- Ore -> Bar IDs for conditional Mining + (BS/Eng) propagation")
    lines_out.append("ns.ORE_TO_BARS = {")
    for raw_id in (2770, 2771, 2775, 2772, 2776, 3858, 7911, 10620, 11370):
        bars = ", ".join(str(t[0]) for t in RAW_TO_REFINED[raw_id])
        lines_out.append(f"    [{raw_id}] = {{ {bars} }},")
    lines_out.append("}")
    lines_out.append("")

    lines_out.append("ns.REAGENT_SKILLS = {")
    item_count = 0
    pair_count = 0
    for item_id in sorted(by_item.keys()):
        if item_id in VENDOR_FILLERS:
            continue
        prof_map = by_item[item_id]
        parts = []
        for line in sorted(prof_map.keys()):
            recs = prof_map[line]
            if not recs:
                continue
            min_o, max_tr, runs = compress_exact(recs)
            if not runs:
                continue
            flat = [str(min_o), str(max_tr)]
            for r_s, r_e, r_c in runs:
                flat.extend((str(r_s), str(r_e), str(r_c)))
            parts.append(f"[{line}]={{{','.join(flat)}}}")
            pair_count += 1
        if parts:
            lines_out.append(f"    [{item_id}] = {{ {', '.join(parts)} }},")
            item_count += 1

    lines_out.append("}")
    lines_out.append("")

    # Cooked food output IDs (to distinguish finished buff meals vs raw ingredients)
    lines_out.append("-- Cooked buff food item IDs (Mealbook Forever)")
    lines_out.append("ns.FOOD_COOKED = {")
    cooked_sorted = sorted(cooked_foods)
    for i in range(0, len(cooked_sorted), 10):
        chunk = ", ".join(f"[{x}]=true" for x in cooked_sorted[i:i + 10])
        lines_out.append(f"    {chunk},")
    lines_out.append("}")
    lines_out.append("")

    # Food buff effects per cooked dish & raw ingredient
    lines_out.append("-- Food & cooking ingredient buff effects (Mealbook Forever)")
    lines_out.append("ns.FOOD_EFFECTS = {")
    for iid in sorted(food_effects.keys()):
        eff_str = ", ".join(f'"{e}"' for e in sorted(food_effects[iid]))
        lines_out.append(f"    [{iid}] = {{ {eff_str} }},")
    lines_out.append("}")
    lines_out.append("")

    # Minimum recipe skill tier per food item/effect (Mealbook Forever)
    lines_out.append("-- Minimum cooking skill tier per food item/effect (Mealbook Forever)")
    lines_out.append("ns.FOOD_SKILL = {")
    for iid in sorted(food_skill.keys()):
        eff_map = food_skill[iid]
        vals = set(eff_map.values())
        if len(vals) == 1:
            lines_out.append(f"    [{iid}] = {next(iter(vals))},")
        else:
            pairs = ", ".join(f"{e}={eff_map[e]}" for e in sorted(eff_map.keys()))
            lines_out.append(f"    [{iid}] = {{ {pairs} }},")
    lines_out.append("}")
    lines_out.append("")

    OUT_LUA_PATH.write_text("\n".join(lines_out), encoding="utf-8")
    print(f"Wrote {OUT_LUA_PATH} ({item_count} reagents, {pair_count} profession entries, {len(food_effects)} food items, {OUT_LUA_PATH.stat().st_size} bytes)")


if __name__ == "__main__":
    data, f_effects, f_skill, c_foods = parse_sources()
    emit_lua(data, f_effects, f_skill, c_foods)
