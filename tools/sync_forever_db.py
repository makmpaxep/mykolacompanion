#!/usr/bin/env python3
"""Compare MykolaCompanion Data/CookingDB.lua & ProfessionsDB.lua against Mealbook/Recipes_Forever.lua."""

from __future__ import annotations

import re
import sys
from pathlib import Path

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mykola_cli as cli

TOOLS_DIR = Path(__file__).resolve().parent
ADDON_DIR = TOOLS_DIR.parent
MEALBOOK_PATH = cli.ADDONS_ROOT / "Mealbook" / "Recipes_Forever.lua"


# Unobtainable Season of Discovery (P6 AQ / P8 New Avalon) & unimplemented Mealbook entries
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


def _extract_ids(lua_src: str, var_name: str) -> set[int]:
    m = re.search(rf"ns\.{var_name}\s*=\s*\{{(.*?)\n\}}", lua_src, re.S)
    if not m:
        return set()
    return {int(x) for x in re.findall(r"\[(\d+)\]\s*=", m.group(1))}


def main() -> int:
    if not MEALBOOK_PATH.exists():
        print(f"[ПОМИЛКА] Не знайдено {MEALBOOK_PATH}")
        return 1

    mb_txt = MEALBOOK_PATH.read_text(encoding="utf-8")
    rec_block = mb_txt[mb_txt.find("recipes = {"):mb_txt.find("recipeItems = {")]
    ing_block = mb_txt[mb_txt.find("ingredients = {"):mb_txt.find("zones = {")]

    sold_items: set[int] = set()
    for m in re.finditer(r"\[(\d+)\]\s*=\s*\{([^\n]+)\}", ing_block):
        if "sold =" in m.group(2):
            sold_items.add(int(m.group(1)))

    forever_ings: dict[int, tuple[int, str, bool]] = {}
    recipe_count = 0
    for m in re.finditer(r"\[(\d+)\]\s*=\s*\{([^\n]+)\},\s*--\s*(.+)", rec_block):
        if int(m.group(1)) in UNOBTAINABLE_COOKING_SPELLS:
            continue
        recipe_count += 1
        body = m.group(2)
        rname = m.group(3).strip()
        grey = int(re.search(r"grey\s*=\s*(\d+)", body).group(1))
        unk = "unknown = true" in body
        rm = re.search(r"reagents\s*=\s*\{([^}]+)\}", body)
        if not rm:
            continue
        nums = [int(x) for x in re.findall(r"\d+", rm.group(1))]
        for i in range(0, len(nums), 2):
            iid = nums[i]
            prev_grey, prev_name, prev_unk = forever_ings.get(iid, (-1, rname, True))
            if grey >= prev_grey:
                forever_ings[iid] = (grey, rname, unk and prev_unk)

    cook_src = (ADDON_DIR / "Data" / "CookingDB.lua").read_text(encoding="utf-8")
    prof_src = (ADDON_DIR / "Data" / "ProfessionsDB.lua").read_text(encoding="utf-8")

    in_cook = _extract_ids(cook_src, "COOKING_DB")
    in_spice = _extract_ids(cook_src, "VENDOR_SPICES")
    in_auc = _extract_ids(prof_src, "ALWAYS_AUCTION_DB")

    covered = in_cook | in_spice | in_auc
    missing_non_vendor = []
    vendor_drinks_wood = []

    for iid, (grey, rname, unk) in sorted(forever_ings.items()):
        if iid in covered:
            continue
        if iid in sold_items:
            vendor_drinks_wood.append((iid, grey, rname))
        else:
            missing_non_vendor.append((iid, grey, rname, unk))

    print(f"Mealbook Forever: {recipe_count} рецептів, {len(forever_ings)} унікальних інгредієнтів")
    print(f"Покрито в MykolaCompanion: COOKING_DB={len(in_cook)}, VENDOR_SPICES={len(in_spice)}, ALWAYS_AUCTION_DB={len(in_auc)}")
    print(f"Ігноровано (безпечні напої/фрукти/дрова у вендорів, які гравець п'є): {len(vendor_drinks_wood)}")

    # Ignore known quest/special non-meat reagents: 1475 (Small Venom Sac), 8959 (unknown halibut)
    known_special = {1475, 8959}
    unexpected = [x for x in missing_non_vendor if x[0] not in known_special]
    print(f"Спец-інгредієнти поза авто-списком ({len(missing_non_vendor)}): {[x[:3] for x in missing_non_vendor]}")
    if unexpected:
        print("[УВАГА] Знайдено непокриті інгредієнти Forever:", unexpected)
        return 1

    # Also verify maxGrey in CookingDB never underrates obtainable Mealbook recipes
    for m in re.finditer(r"\[(\d+)\]\s*=\s*\{([^\}]+)\}", cook_src):
        iid = int(m.group(1))
        mg = int(re.search(r"maxGrey\s*=\s*(\d+)", m.group(2)).group(1))
        if iid in forever_ings and forever_ings[iid][0] > mg:
            print(f"[ПОМИЛКА] ID {iid} має maxGrey={mg}, а у Mealbook={forever_ings[iid][0]} ({forever_ings[iid][1]})!")
            return 1

    print("[OK] Усі 100% кулінарних м'ясних/рибних інгредієнтів WoW Forever синхронізовано й без заниження maxGrey!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
