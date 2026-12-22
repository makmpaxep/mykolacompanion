#!/usr/bin/env python3
"""
build_bis_db.py — Standalone Data/PreBisDB.lua generator for MykolaCompanion.

Fetches Level 60 Pre-Raid BiS data (EN + RU) from https://foreverchanges.pro/bis/level-60/...
and cross-checks drop sources against local Dropdon (Drops.lua) & FDJ (UndermineReals.lua).
Output is 100% standalone Lua (Data/PreBisDB.lua) with zero runtime dependencies.
"""

from __future__ import annotations

import html as html_mod
import re
import time
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mykola_cli as cli

ROOT = Path(__file__).resolve().parent.parent
ADDONS_DIR = cli.ADDONS_ROOT
OUT_LUA = ROOT / "Data" / "PreBisDB.lua"

SPECS = [
    # (specKey, classFile, role, iconSpellID, pathSuffix, titleKey)
    ("PRIEST_SHADOW",   "PRIEST",  "DPS",  15473,   "priest",               "BIS_SPEC_PRIEST_SHADOW"),
    ("PRIEST_HOLY",     "PRIEST",  "HEAL", 401859,  "priest/holy",          "BIS_SPEC_PRIEST_HOLY"),
    ("WARRIOR_ARMS",    "WARRIOR", "DPS",  12294,   "warrior",              "BIS_SPEC_WARRIOR_ARMS"),
    ("WARRIOR_FURY",    "WARRIOR", "DPS",  23881,   "warrior/fury",         "BIS_SPEC_WARRIOR_FURY"),
    ("WARRIOR_TANK",    "WARRIOR", "TANK", 23922,   "warrior/tank",         "BIS_SPEC_WARRIOR_TANK"),
    ("PALADIN_RET",     "PALADIN", "DPS",  20375,   "paladin",              "BIS_SPEC_PALADIN_RET"),
    ("PALADIN_HOLY",    "PALADIN", "HEAL", 1311606, "paladin/holy",         "BIS_SPEC_PALADIN_HOLY"),
    ("PALADIN_TANK",    "PALADIN", "TANK", 20925,   "paladin/tank",         "BIS_SPEC_PALADIN_TANK"),
    ("HUNTER_PVE",      "HUNTER",  "DPS",  1299346, "hunter",               "BIS_SPEC_HUNTER_PVE"),
    ("ROGUE_COMBAT",    "ROGUE",   "DPS",  13877,   "rogue",                "BIS_SPEC_ROGUE_COMBAT"),
    ("ROGUE_ASSASSIN",  "ROGUE",   "DPS",  399956,  "rogue/assassination",  "BIS_SPEC_ROGUE_ASSASSIN"),
    ("SHAMAN_ELE",      "SHAMAN",  "DPS",  16166,   "shaman",               "BIS_SPEC_SHAMAN_ELE"),
    ("SHAMAN_ENH",      "SHAMAN",  "DPS",  17364,   "shaman/enhancement",   "BIS_SPEC_SHAMAN_ENH"),
    ("SHAMAN_RESTO",    "SHAMAN",  "HEAL", 408521,  "shaman/restoration",   "BIS_SPEC_SHAMAN_RESTO"),
    ("MAGE_FROST",      "MAGE",    "DPS",  11426,   "mage",                 "BIS_SPEC_MAGE_FROST"),
    ("MAGE_ARCANE",     "MAGE",    "DPS",  12042,   "mage/arcane",          "BIS_SPEC_MAGE_ARCANE"),
    ("MAGE_FIRE",       "MAGE",    "DPS",  11129,   "mage/fire",            "BIS_SPEC_MAGE_FIRE"),
    ("WARLOCK_PVE",     "WARLOCK", "DPS",  412758,  "warlock",              "BIS_SPEC_WARLOCK_PVE"),
    ("DRUID_FERAL",     "DRUID",   "DPS",  17007,   "druid",                "BIS_SPEC_DRUID_FERAL"),
    ("DRUID_BALANCE",   "DRUID",   "DPS",  24858,   "druid/balance",        "BIS_SPEC_DRUID_BALANCE"),
    ("DRUID_RESTO",     "DRUID",   "HEAL", 408120,  "druid/restoration",    "BIS_SPEC_DRUID_RESTO"),
    ("DRUID_TANK",      "DRUID",   "TANK", 407995,  "druid/tank",           "BIS_SPEC_DRUID_TANK"),
]

SLOT_ORDER = [
    "head", "neck", "shoulder", "back", "chest", "wrist",
    "hands", "waist", "legs", "feet", "finger", "trinket",
    "two-hand", "main-hand", "held", "ranged",
]

SLOT_KEY_MAP = {
    "head": "HEAD",
    "neck": "NECK",
    "shoulder": "SHOULDER",
    "back": "BACK",
    "chest": "CHEST",
    "wrist": "WRIST",
    "hands": "HANDS",
    "waist": "WAIST",
    "legs": "LEGS",
    "feet": "FEET",
    "finger": "FINGER",
    "trinket": "TRINKET",
    "two-hand": "TWOHAND",
    "main-hand": "MAINHAND",
    "held": "OFFHAND",
    "off-hand": "OFFHAND",
    "shield": "OFFHAND",
    "ranged": "RANGED",
    "relic": "RANGED",
}

BUILD_TO_BIS = {
    "PRIEST_SHADOW_LVL":   "PRIEST_SHADOW",
    "PRIEST_SHADOW_RAID":  "PRIEST_SHADOW",
    "PRIEST_DISC_DUNGEON": "PRIEST_HOLY",
    "PRIEST_DISC_RAID":    "PRIEST_HOLY",
    "PRIEST_HOLY_PENANCE": "PRIEST_HOLY",
    "PRIEST_HOLY_RAID":    "PRIEST_HOLY",
    "WARRIOR_ARMS_LVL":    "WARRIOR_ARMS",
    "WARRIOR_FURY_RAID":   "WARRIOR_FURY",
    "WARRIOR_PROT_TANK":   "WARRIOR_TANK",
    "PALADIN_RET_LVL":     "PALADIN_RET",
    "PALADIN_PROT_TANK":   "PALADIN_TANK",
    "PALADIN_HOLY_RAID":   "PALADIN_HOLY",
    "HUNTER_BM_LVL":       "HUNTER_PVE",
    "HUNTER_MM_RAID":      "HUNTER_PVE",
    "HUNTER_SV_MELEE":     "HUNTER_PVE",
    "ROGUE_COMBAT_LVL":    "ROGUE_COMBAT",
    "ROGUE_ASSASSIN_PVE":  "ROGUE_ASSASSIN",
    "ROGUE_SUB_PVP":       "ROGUE_COMBAT",
    "SHAMAN_ENH_LVL":      "SHAMAN_ENH",
    "SHAMAN_TANK":         "SHAMAN_ENH",
    "SHAMAN_ELE_RAID":     "SHAMAN_ELE",
    "SHAMAN_RESTO_RAID":   "SHAMAN_RESTO",
    "MAGE_FROST_LVL":      "MAGE_FROST",
    "MAGE_ARCANE_RAID":    "MAGE_ARCANE",
    "MAGE_FIRE_RAID":      "MAGE_FIRE",
    "WARLOCK_AFF_LVL":     "WARLOCK_PVE",
    "WARLOCK_DEMO_RAID":   "WARLOCK_PVE",
    "WARLOCK_DESTRO_RAID": "WARLOCK_PVE",
    "DRUID_FERAL_CAT":     "DRUID_FERAL",
    "DRUID_FERAL_BEAR":    "DRUID_TANK",
    "DRUID_BAL_RAID":      "DRUID_BALANCE",
    "DRUID_RESTO_RAID":    "DRUID_RESTO",
}

DUNGEON_RU_SHORT = {
    "Верхняя часть пика Черной горы": "ВЧПЧГ",
    "Нижняя часть пика Черной горы": "НЧПЧГ",
    "Глубины Черной горы": "ГЧГ",
    "Забытый город (запад)": "ЗГ (Запад)",
    "Забытый город (восток)": "ЗГ (Восток)",
    "Забытый город (север)": "ЗГ (Север)",
    "Забытый город: Королевские покои (север)": "ЗГ (Север)",
    "Забытый город (подношения)": "ЗГ (Трибьют)",
    "Стратхольм (главные врата)": "Стратхольм (Live)",
    "Стратхольм (боковые врата)": "Стратхольм (UD)",
    "Затонувший храм": "Храм Атал'Хаккар",
    "Храм Атал'Хаккара": "Храм Атал'Хаккар",
    "Крепость Блэкмау": "Крепость Чёрной Пасти",
    "Терраса Ваятеля": "Терраса Творцов",
    "Тюрьма Альказ": "Alcaz Prison",
    "Некроситет": "Некроситет",
    "Даларан": "Даларан",
    "Руины Лордерона": "Руины Лордерона",
    "Мародон": "Мародон",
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
                    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) MykolaCompanion/4.3",
                    "Accept-Language": "en-US,en;q=0.9",
                },
            )
            with urllib.request.urlopen(req, timeout=20) as resp:
                return resp.read().decode("utf-8", errors="replace")
        except Exception as e:
            last_err = e
            time.sleep(0.6 * (attempt + 1))
    raise RuntimeError(f"Failed fetching {url}: {last_err}")


def load_local_dropdon_index() -> dict[int, tuple[str, str]]:
    """Map itemID -> (dungeon, boss) from local Dropdon/Data/Drops.lua if installed."""
    drops_path = ADDONS_DIR / "Dropdon" / "Data" / "Drops.lua"
    out: dict[int, tuple[str, str]] = {}
    if not drops_path.exists():
        return out
    txt = drops_path.read_text(encoding="utf-8", errors="ignore")
    cur_inst = ""
    for line in txt.splitlines():
        m_inst = re.match(r'^\s*\[\d+\]\s*=\s*\{\s*name\s*=\s*"([^"]+)"', line)
        if m_inst:
            cur_inst = m_inst.group(1)
            continue
        m_boss = re.search(r'\{\s*name\s*=\s*"([^"]+)",\s*id\s*=.*items\s*=\s*\{([^}]*)\}', line)
        if m_boss and cur_inst:
            boss = re.sub(r"\s*<[^>]+>", "", m_boss.group(1)).strip()
            for num in re.findall(r"\d+", m_boss.group(2)):
                iid = int(num)
                out.setdefault(iid, (cur_inst, boss))
    return out


def load_local_reals_index() -> dict[int, int]:
    """Map itemID -> cost in Tarnished Undermine Reals from FDJ/Systems/UndermineReals.lua."""
    reals_path = ADDONS_DIR / "ForeverDungeonJournal" / "Systems" / "UndermineReals.lua"
    out: dict[int, int] = {}
    if not reals_path.exists():
        return out
    txt = reals_path.read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"local REWARDS\s*=\s*\{(.*?)\n\}", txt, re.S)
    if m:
        for iid, cost in re.findall(r"\{\s*(\d+)\s*,\s*(\d+)\s*\}", m.group(1)):
            out[int(iid)] = int(cost)
    return out


def strip_html(fragment: str) -> str:
    txt = re.sub(r"<[^>]+>", " ", fragment)
    return sanitize_text(txt)


def parse_source_block(from_html: str, lang: str, local_drop: tuple[str, str] | None, real_cost: int | None) -> tuple[str, str, bool]:
    """Return (srcType, compactSourceText, unfoundRecipe)."""
    p_blocks = re.findall(r"<p[^>]*>(.*?)</p>", from_html, re.S)
    if not p_blocks:
        p_blocks = [from_html]

    parts_clean: list[str] = []
    unfound = False
    for pb in p_blocks:
        t = strip_html(pb)
        if not t:
            continue
        if re.search(r"nobody has found|в игре пока никто не нашел", t, re.I):
            unfound = True
        # Strip noisy suffixes
        t = re.sub(r"\s*It drops with one of (\d+) random suffixes.*$", r" (1/\1 random suffix)", t, flags=re.I)
        t = re.sub(r"\s*Выпадает с одним из (\d+) случайных суффиксов.*$", r" (случ. суффикс 1/\1)", t, flags=re.I)
        t = re.sub(r"Search the auction house for the full name.*$", "", t, flags=re.I)
        t = re.sub(r"Ищи полное название на аукционе.*$", "", t, flags=re.I)
        t = re.sub(r"Random suffix,\s*one of (\d+)", r"1/\1 suffix", t, flags=re.I)
        t = re.sub(r"Случайный суффикс,\s*один из (\d+)", r"1/\1 суфф.", t, flags=re.I)
        t = re.sub(r"Nobody has found its blueprint yet\.?", "Blueprint drop unconfirmed", t, flags=re.I)
        t = re.sub(r"Pattern:\s*nobody has found it yet\.?", "Pattern drop unconfirmed", t, flags=re.I)
        t = re.sub(r"Черт[её]ж в игре пока никто не находит\.?|Черт[её]ж в игре пока никто не нашел\.?", "Чертёж в мире/данжах (источник уточн.)", t, flags=re.I)
        t = re.sub(r"Выкройка:\s*в игре пока никто не нашел\.?", "Выкройка: источник уточн.", t, flags=re.I)
        t = re.sub(r"\s*,?\s*(?:Seen in game|Замечено в игре|not checked|не проверено|reported|по сообщениям)\b", "", t, flags=re.I)
        t = re.sub(r"\s*(?:in Classic|в Classic)\b", "", t, flags=re.I)
        t = re.sub(r"\s*,\s*$", "", t).strip()
        if t and t not in parts_clean:
            parts_clean.append(t)

    # Deduplicate quest lines differing only by Alliance/Horde
    deduped: list[str] = []
    seen_base = set()
    for p in parts_clean:
        base = re.sub(r"\b(?:Alliance|Horde|Альянс|Орда)\b,?\s*", "", p).strip()
        if base in seen_base:
            continue
        seen_base.add(base)
        deduped.append(p)

    # If drop from 1st <p> already mentions a clean Boss, Dungeon, keep just top source cleanly
    if len(deduped) > 1 and not any(k in deduped[1] for k in ("Real", "Реал", "suffix", "суфф", "Blueprint", "Pattern", "Черт", "Выкр")):
        deduped = deduped[:1]
    raw = " | ".join(deduped[:2])

    # Classify source type
    src_type = "drop"
    if real_cost or re.search(r"Undermine Real|Pix Xizzix|Пикс Ксиззикс", raw, re.I):
        src_type = "vendor"
    elif re.search(r"^(?:Quest|Dungeon quest|Задание|Подземелье, задание)[:\s]|(?:Quest|Задание):", raw, re.I):
        src_type = "quest"
    elif re.search(r"(?:Tailoring|Blacksmithing|Leatherworking|Engineering|Alchemy|Enchanting|Портняжное дело|Кузнечное дело|Кожевничество|Инженерное дело|Алхимия|Наложение чар)\s*\(", raw, re.I):
        src_type = "craft"
    elif re.search(r"World drop|auction house|Мировая добыча|аукционе|BOE", raw, re.I):
        src_type = "world"
    elif re.search(r"Sold by|Vendor|Продавец:|Reputation|Репутация|Уважение|Почтение|Превознесение", raw, re.I):
        src_type = "vendor"

    # Compact common verbose strings
    if lang == "ru":
        raw = raw.replace("Tarnished Undermine Real x", "Реал x")
        raw = re.sub(r"(\d+)\s*Tarnished Undermine Real", r"\1 Реал", raw)
        raw = raw.replace("Продавец: Пикс Ксиззикс, Тернистая долина", "Пиратская Бухта (Пикс)")
        raw = raw.replace("Мировая добыча, продаётся на аукционе", "Мировой дроп / Аукцион")
        raw = raw.replace("Задание подземелья:", "Квест (данж):")
        raw = raw.replace("Задание:", "Квест:")
        raw = raw.replace("Требуется: ", "Тр: ")
        raw = raw.replace("Выпадает: ", "")
        for full_d, short_d in DUNGEON_RU_SHORT.items():
            raw = raw.replace(full_d, short_d)
    else:
        raw = re.sub(r"Sold by Pix Xizzix,\s*Stranglethorn Vale", "Booty Bay (Pix Xizzix)", raw)
        raw = raw.replace("Tarnished Undermine Real", "Real")
        raw = raw.replace("World drop, sold at the auction house", "World drop / AH")
        raw = raw.replace("Dungeon quest:", "D-Quest:")
        raw = raw.replace("Upper Blackrock Spire", "UBRS")
        raw = raw.replace("Lower Blackrock Spire", "LBRS")
        raw = raw.replace("Blackrock Depths", "BRD")
        raw = raw.replace("Dire Maul ", "DM ")
        raw = raw.replace("Stratholme Main Gate", "Strat Live")
        raw = raw.replace("Stratholme Service Gate", "Strat UD")

    if real_cost and "Real" not in raw and "Реал" not in raw:
        tag = f"Booty Bay ({real_cost} Real)" if lang == "en" else f"Пиратская Бухта ({real_cost} Реал)"
        raw = f"{raw} ({tag})" if raw else tag

    if (not raw or re.search(r"not known|неизвестно|nobody has found", raw, re.I)) and local_drop:
        d_name, b_name = local_drop
        raw = f"{b_name}, {d_name}"
        src_type = "drop"

    if len(raw) > 105:
        raw = raw[:102].rstrip() + "..."
    return src_type, raw or ("Unknown" if lang == "en" else "Неизвестно"), unfound


def parse_spec_page(html_text: str, lang: str) -> dict[str, list[dict]]:
    result: dict[str, list[dict]] = {}
    sections = re.findall(r'<section class="bis-slot" id="slot-([a-z-]+)">(.*?)</section>', html_text, re.S)
    for slot_slug, sec_body in sections:
        if slot_slug not in SLOT_KEY_MAP:
            continue
        s_key = SLOT_KEY_MAP[slot_slug]
        existing = result.setdefault(s_key, [])
        seen_uids = {r["uid"] for r in existing}
        lis = re.findall(r'<li class="bis-row"([^>]*)>(.*?)</li>', sec_body, re.S)
        for attrs, body in lis:
            m_link = re.search(r'class="bis-name\s+q(\d)"\s+href="/(?:ru/)?item/(\d+)/[^"]*">([^<]+)</a>', body)
            if not m_link:
                continue
            quality = int(m_link.group(1))
            item_id = int(m_link.group(2))
            name = sanitize_text(m_link.group(3))

            m_tip = re.search(r'data-tip="([^"]+)"', body)
            tip_raw = m_tip.group(1) if m_tip else str(item_id)
            suffix_uid = f"{item_id}:{tip_raw}" if tip_raw != str(item_id) else str(item_id)
            if suffix_uid in seen_uids:
                continue
            seen_uids.add(suffix_uid)

            side_m = re.search(r'data-item-side="([ah])"', attrs)
            side = side_m.group(1).upper() if side_m else ""
            unconf = 'data-unconfirmed="true"' in attrs
            rare = 'data-rare="true"' in attrs
            easy = "bis-easy" in body
            panel = 'aria-pressed="true"' in body

            from_m = re.search(r'<div class="bis-from">(.*?)</div>', body, re.S)
            from_html = from_m.group(1) if from_m else ""

            if not side and from_html:
                plain_from = strip_html(from_html)
                has_a = bool(re.search(r"\b(?:Alliance|Альянс)\b", plain_from))
                has_h = bool(re.search(r"\b(?:Horde|Орда)\b", plain_from))
                if has_a and not has_h:
                    side = "A"
                elif has_h and not has_a:
                    side = "H"

            existing.append({
                "uid": suffix_uid,
                "id": item_id,
                "q": quality,
                "name": name,
                "side": side,
                "unconf": unconf,
                "rare": rare,
                "easy": easy,
                "panel": panel,
                "from_html": from_html,
            })
    return result


def lua_str(s: str) -> str:
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ").replace("\r", "")
    return f'"{s}"'


# ---------------------------------------------------------------------------
# Phase 1: Raids (Onyxia's Lair, The Barrow Deeps, Hyjal Summit + Tier 1 Sets)
# ---------------------------------------------------------------------------

T1_SLOT_ORDER = ("HEAD", "SHOULDER", "CHEST", "HANDS", "LEGS", "FEET")
T1_SOURCES = {
    "HEAD":     ("Onyxia (Onyxia's Lair) -> T1 Quest",       "Ониксия (Логово Ониксии) -> Квест Т1"),
    "SHOULDER": ("Kathris (Hyjal Summit) -> T1 Quest",       "Катрис (Вершина Хиджала) -> Квест Т1"),
    "CHEST":    ("The Wild King (Hyjal Summit) -> T1 Quest", "Дикий Король (Вершина Хиджала) -> Квест Т1"),
    "HANDS":    ("Phase 1 Raids (T1 Gloves Token)",          "Рейды Фазы 1 (Токен Перчаток Т1)"),
    "LEGS":     ("Phase 1 Raids (T1 Leggings Token)",        "Рейды Фазы 1 (Токен Поножей Т1)"),
    "FEET":     ("Tracker Stillwind (Hyjal) -> T1 Quest",    "Следопыт Тиховетр (Хиджал) -> Квест Т1"),
}

RAID_PAGES = [
    ("onyxias-lair",  "Onyxia's Lair", "Логово Ониксии"),
    ("barrow-deeps",  "Barrow Deeps",  "Обитель"),
    ("hyjal-summit",  "Hyjal Summit",  "Вершина Хиджала"),
]

# Spec combat profile for Phase 1 Raid drop matching
# archetype: "CASTER" | "HEAL" | "MELEE_STR" | "MELEE_AGI" | "HUNTER" | "TANK_PLATE" | "TANK_BEAR" | "SHAMAN_ENH"
SPEC_ARCHETYPE = {
    "PRIEST_SHADOW":  ("CASTER",     "Cloth",   {"Staff", "Mace1H", "Dagger", "OffHand", "Wand"}),
    "PRIEST_HOLY":    ("HEAL",       "Cloth",   {"Staff", "Mace1H", "Dagger", "OffHand", "Wand"}),
    "WARRIOR_ARMS":   ("MELEE_STR",  "Plate",   {"Axe2H", "Sword2H", "Mace2H", "Polearm", "Bow", "Gun", "Crossbow", "Thrown"}),
    "WARRIOR_FURY":   ("MELEE_STR",  "Plate",   {"Sword1H", "Axe1H", "Mace1H", "Dagger", "Fist", "Bow", "Gun", "Crossbow", "Thrown"}),
    "WARRIOR_TANK":   ("TANK_PLATE", "Plate",   {"Sword1H", "Axe1H", "Mace1H", "Dagger", "Shield", "Bow", "Gun", "Crossbow"}),
    "PALADIN_RET":    ("MELEE_STR",  "Plate",   {"Sword2H", "Axe2H", "Mace2H", "Polearm", "Libram"}),
    "PALADIN_HOLY":   ("HEAL",       "Plate",   {"Mace1H", "Sword1H", "Shield", "OffHand", "Libram"}),
    "PALADIN_TANK":   ("TANK_PLATE", "Plate",   {"Sword1H", "Mace1H", "Axe1H", "Shield", "Libram"}),
    "HUNTER_PVE":     ("HUNTER",     "Mail",    {"Bow", "Crossbow", "Gun", "Polearm", "Staff", "Sword2H", "Axe2H", "Sword1H", "Axe1H", "Dagger", "Fist"}),
    "ROGUE_COMBAT":   ("MELEE_AGI",  "Leather", {"Sword1H", "Mace1H", "Fist", "Dagger", "Bow", "Gun", "Crossbow", "Thrown"}),
    "ROGUE_ASSASSIN": ("MELEE_AGI",  "Leather", {"Dagger", "Bow", "Gun", "Crossbow", "Thrown"}),
    "SHAMAN_ELE":     ("CASTER",     "Mail",    {"Staff", "Mace1H", "Dagger", "Fist", "Shield", "OffHand", "Totem"}),
    "SHAMAN_ENH":     ("SHAMAN_ENH", "Mail",    {"Axe2H", "Mace2H", "Staff", "Axe1H", "Mace1H", "Fist", "Dagger", "Shield", "Totem"}),
    "SHAMAN_RESTO":   ("HEAL",       "Mail",    {"Staff", "Mace1H", "Dagger", "Shield", "OffHand", "Totem"}),
    "MAGE_FROST":     ("CASTER",     "Cloth",   {"Staff", "Sword1H", "Dagger", "OffHand", "Wand"}),
    "MAGE_ARCANE":    ("CASTER",     "Cloth",   {"Staff", "Sword1H", "Dagger", "OffHand", "Wand"}),
    "MAGE_FIRE":      ("CASTER",     "Cloth",   {"Staff", "Sword1H", "Dagger", "OffHand", "Wand"}),
    "WARLOCK_PVE":    ("CASTER",     "Cloth",   {"Staff", "Sword1H", "Dagger", "OffHand", "Wand"}),
    "DRUID_FERAL":    ("MELEE_AGI",  "Leather", {"Staff", "Mace2H", "Polearm", "Idol"}),
    "DRUID_BALANCE":  ("CASTER",     "Leather", {"Staff", "Mace1H", "Dagger", "OffHand", "Idol"}),
    "DRUID_RESTO":    ("HEAL",       "Leather", {"Staff", "Mace1H", "Dagger", "OffHand", "Idol"}),
    "DRUID_TANK":     ("TANK_BEAR",  "Leather", {"Staff", "Mace2H", "Polearm", "Idol"}),
}

SPEC_TIER1_ROLE = {
    "PRIEST_SHADOW": "CASTER",  "PRIEST_HOLY": "HEALER",
    "WARRIOR_ARMS": "MELEE",    "WARRIOR_FURY": "MELEE", "WARRIOR_TANK": "TANK",
    "PALADIN_RET": "MELEE",     "PALADIN_HOLY": "HEALER", "PALADIN_TANK": "TANK",
    "HUNTER_PVE": "",           "ROGUE_COMBAT": "",       "ROGUE_ASSASSIN": "",
    "SHAMAN_ELE": "CASTER",     "SHAMAN_ENH": "MELEE",    "SHAMAN_RESTO": "HEALER",
    "MAGE_FROST": "",           "MAGE_ARCANE": "",        "MAGE_FIRE": "",
    "WARLOCK_PVE": "",
    "DRUID_FERAL": "MELEE",     "DRUID_BALANCE": "CASTER", "DRUID_RESTO": "HEALER", "DRUID_TANK": "TANK",
}

ARMOR_RANK = {"Cloth": 1, "Leather": 2, "Mail": 3, "Plate": 4}

# Map item ID -> override faction side when known from WoW Classic/Forever
KNOWN_RAID_SIDE = {18423: "A", 18422: "H"}


def load_tier1_sets_from_fdj() -> dict[tuple[str, str], list[int]]:
    """Parse SETS3 from ForeverDungeonJournal/Systems/TierSets.lua -> {(classFile, role): [6 itemIDs]}."""
    ts_path = ADDONS_DIR / "ForeverDungeonJournal" / "Systems" / "TierSets.lua"
    out: dict[tuple[str, str], list[int]] = {}
    if not ts_path.exists():
        return out
    txt = ts_path.read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"local SETS3\s*=\s*\{(.*?)\n\}", txt, re.S)
    if not m:
        return out
    for cm in re.finditer(r"^\s*([A-Z]+)\s*=\s*\{(.*?)\n\s*\},", m.group(1), re.M | re.S):
        cls = cm.group(1)
        for line in cm.group(2).splitlines():
            if "name =" not in line:
                continue
            rm = re.search(r'role\s*=\s*"([^"]+)"', line)
            role = rm.group(1) if rm else ""
            ids = [int(x) for x in re.findall(r"\b(\d{5,7})\b", line)]
            if len(ids) >= 6:
                out[(cls, role)] = ids[:6]
    return out


def parse_raid_page(slug: str, raid_en: str, raid_ru: str) -> list[dict]:
    """Fetch EN+RU raid loot tables from foreverchanges.pro/raids/<slug>."""
    en_html = fetch_page(f"https://foreverchanges.pro/raids/{slug}")
    ru_html = fetch_page(f"https://foreverchanges.pro/ru/raids/{slug}")

    ru_by_id: dict[int, tuple[str, str]] = {}
    ru_secs = re.findall(r'<h2[^>]*>([^<]+)</h2>(?:\s*</header>)?\s*<ul class="lb-rows">(.*?)</ul>', ru_html, re.S)
    for boss_ru_raw, body in ru_secs:
        boss_ru = sanitize_text(boss_ru_raw)
        for iid_s, name_ru in re.findall(r'href="/ru/item/(\d+)/[^"]*".*?class="lb-name q\d">([^<]+)</span>', body, re.S):
            ru_by_id.setdefault(int(iid_s), (sanitize_text(name_ru), boss_ru))

    rows: list[dict] = []
    seen_ids: set[int] = set()
    en_secs = re.findall(r'<h2[^>]*>([^<]+)</h2>(?:\s*</header>)?\s*<ul class="lb-rows">(.*?)</ul>', en_html, re.S)
    for boss_en_raw, body in en_secs:
        boss_en = sanitize_text(boss_en_raw)
        if boss_en.lower().startswith("trash"):
            boss_en = "Trash"
        for m in re.finditer(r'<li class="lb-row"><a href="(/item/(\d+)/[^"]*)".*?class="lb-name q(\d)">([^<]+)</span>.*?class="lb-type">([^<]+)', body, re.S):
            iid = int(m.group(2))
            q = int(m.group(3))
            name_en = sanitize_text(m.group(4))
            typ = sanitize_text(m.group(5))
            if iid in seen_ids or q < 3:
                continue
            if any(skip in typ for skip in ("Other", "Quest", "Bag", "Recipe", "Spell", "Miscellaneous")):
                continue
            if "Corrupted " in name_en and " of the " in name_en:
                continue
            seen_ids.add(iid)
            name_ru, boss_ru = ru_by_id.get(iid, (name_en, boss_en))
            if boss_ru.lower() == "trash mobs" or boss_en == "Trash":
                boss_ru = "Трэш" if boss_en == "Trash" else boss_ru
            rows.append({
                "id": iid,
                "q": q,
                "en": name_en,
                "ru": name_ru,
                "typ": typ,
                "raid_en": raid_en,
                "raid_ru": raid_ru,
                "boss_en": boss_en,
                "boss_ru": boss_ru,
            })
    return rows


def fetch_item_meta(iid: int, need_ru_name: bool = False) -> dict:
    """Fetch full WoW Forever tooltip lines (+ optional RU title) from foreverchanges.pro/item/<id>."""
    out: dict = {"id": iid, "desc": "", "ru": ""}
    try:
        en_html = fetch_page(f"https://foreverchanges.pro/item/{iid}")
        bodies = re.findall(r'<div class="it-body"[^>]*>(.*?)</div></div>', en_html, re.S)
        if bodies:
            out["desc"] = strip_html(bodies[-1])
        else:
            dm = re.search(r'<meta name="description" content="([^"]+)"', en_html)
            if dm:
                out["desc"] = html_mod.unescape(dm.group(1))
        tm = re.search(r"<title>(.*?)</title>", en_html)
        if tm:
            out["en"] = sanitize_text(tm.group(1).split(":", 1)[0])
    except Exception:
        pass
    if need_ru_name:
        try:
            ru_html = fetch_page(f"https://foreverchanges.pro/ru/item/{iid}")
            tm = re.search(r"<title>(.*?)</title>", ru_html)
            if tm:
                out["ru"] = sanitize_text(tm.group(1).split(":", 1)[0])
        except Exception:
            pass
    return out


def parse_item_stats(typ: str, desc: str) -> dict:
    """Extract slot, weapon/armor subclass, class restriction, and numeric combat stats."""
    slot_key = None
    sub = ""
    t_low = typ.lower()
    if "head" in t_low: slot_key = "HEAD"
    elif "neck" in t_low: slot_key = "NECK"
    elif "shoulder" in t_low: slot_key = "SHOULDER"
    elif "back" in t_low: slot_key = "BACK"
    elif "chest" in t_low: slot_key = "CHEST"
    elif "wrist" in t_low: slot_key = "WRIST"
    elif "hands" in t_low: slot_key = "HANDS"
    elif "waist" in t_low: slot_key = "WAIST"
    elif "legs" in t_low: slot_key = "LEGS"
    elif "feet" in t_low: slot_key = "FEET"
    elif "finger" in t_low: slot_key = "FINGER"
    elif "trinket" in t_low: slot_key = "TRINKET"
    elif "two-hand" in t_low: slot_key = "TWOHAND"
    elif "main hand" in t_low or "one-hand" in t_low: slot_key = "MAINHAND"
    elif "held in off-hand" in t_low or "off hand" in t_low: slot_key = "OFFHAND"
    elif "ranged" in t_low or "thrown" in t_low or "relic" in t_low: slot_key = "RANGED"

    # Subclass normalization
    if "cloth" in t_low: sub = "Cloth"
    elif "leather" in t_low: sub = "Leather"
    elif "mail" in t_low: sub = "Mail"
    elif "plate" in t_low: sub = "Plate"
    elif "shield" in t_low: sub = "Shield"
    elif "held in off-hand" in t_low: sub = "OffHand"
    elif "staff" in t_low: sub = "Staff"
    elif "polearm" in t_low: sub = "Polearm"
    elif "dagger" in t_low: sub = "Dagger"
    elif "fist" in t_low: sub = "Fist"
    elif "wand" in t_low: sub = "Wand"
    elif "bow" in t_low and "crossbow" not in t_low: sub = "Bow"
    elif "crossbow" in t_low: sub = "Crossbow"
    elif "gun" in t_low: sub = "Gun"
    elif "thrown" in t_low: sub = "Thrown"
    elif "idol" in t_low: sub = "Idol"
    elif "libram" in t_low: sub = "Libram"
    elif "totem" in t_low: sub = "Totem"
    elif "sword" in t_low: sub = "Sword2H" if slot_key == "TWOHAND" else "Sword1H"
    elif "axe" in t_low: sub = "Axe2H" if slot_key == "TWOHAND" else "Axe1H"
    elif "mace" in t_low: sub = "Mace2H" if slot_key == "TWOHAND" else "Mace1H"

    def num(pattern: str) -> float:
        m = re.search(pattern, desc, re.I)
        return float(m.group(1)) if m else 0.0

    classes_m = re.search(r"Classes:\s*([A-Za-z,\s]+?)(?:\.|Requires)", desc)
    classes = set(c.strip().upper() for c in classes_m.group(1).split(",")) if classes_m else set()

    heal = num(r"healing done by up to (\d+)")
    if not heal:
        heal = num(r"healing spells by up to (\d+)")
    spell_dmg = num(r"damage and healing done by magical spells and effects by up to (\d+)")
    if not spell_dmg:
        spell_dmg = num(r"damage done by (?:Shadow|Fire|Frost|Arcane|Nature|Holy|magical) spells.*?by up to (\d+)")
    if not spell_dmg and heal:
        spell_dmg = num(r"and damage done by up to (\d+)")

    spell_crit = 1.0 if re.search(r"critical strike with spells|spell critical", desc, re.I) else 0.0
    crit = num(r"critical strike by (\d+(?:\.\d+)?)%")
    hit = num(r"chance to hit (?:with spells )?by (\d+(?:\.\d+)?)%")
    spell_hit = num(r"hit with spells by (\d+(?:\.\d+)?)%")
    mp5 = num(r"Restores (\d+) mana per 5 sec")
    ap = num(r"(?:attack power|ranged attack power) by (\d+)")
    feral_ap = num(r"attack power by (\d+) in Cat, Bear")
    feral_skill = num(r"Increased Feral Combat \+(\d+)")
    dps = num(r"\((\d+(?:\.\d+)?) damage per second\)")
    is_slow_1h = "speed " in desc.lower() and num(r"Speed (\d+\.\d+)") >= 2.4

    return {
        "slot": slot_key,
        "sub": sub,
        "classes": classes,
        "sta": num(r"\+(\d+) Stamina"),
        "int": num(r"\+(\d+) Intellect"),
        "spi": num(r"\+(\d+) Spirit"),
        "str": num(r"\+(\d+) Strength"),
        "agi": num(r"\+(\d+) Agility"),
        "armor": num(r"(\d+) Armor"),
        "def": num(r"Increased Defense \+(\d+)"),
        "dodge": num(r"chance to dodge an attack by (\d+)%"),
        "parry": num(r"chance to parry an attack by (\d+)%"),
        "block": num(r"block value.*?by (\d+)|chance to block.*?by (\d+)%"),
        "heal": heal,
        "sp": spell_dmg,
        "scrit": spell_crit or (crit if (spell_dmg > 0 or heal > 0) and ap == 0 and feral_ap == 0 else 0.0),
        "crit": crit,
        "shit": spell_hit or (hit if (spell_dmg > 0 or heal > 0) and ap == 0 else 0.0),
        "hit": hit,
        "mp5": mp5,
        "ap": ap,
        "feral_ap": feral_ap,
        "feral_skill": feral_skill,
        "dps": dps,
        "slow1h": is_slow_1h,
        "one_hand": "one-hand" in t_low,
    }


def score_raid_item_for_spec(item: dict, stats: dict, spec_key: str, cls: str) -> float:
    """Return suitability score > 0 if Phase 1 raid drop genuinely fits spec_key, else 0."""
    if stats["classes"] and cls not in stats["classes"]:
        return 0.0
    arch, pref_armor, allowed_weapons = SPEC_ARCHETYPE[spec_key]
    slot = stats["slot"]
    sub = stats["sub"]
    if not slot:
        return 0.0

    # Weapon / shield / relic allow-list
    is_weapon_or_off = slot in ("TWOHAND", "MAINHAND", "OFFHAND", "RANGED")
    if is_weapon_or_off and sub and sub not in allowed_weapons:
        return 0.0
    if slot == "TWOHAND" and spec_key in ("WARRIOR_FURY", "WARRIOR_TANK", "PALADIN_HOLY", "PALADIN_TANK", "ROGUE_COMBAT", "ROGUE_ASSASSIN", "MAGE_FROST", "MAGE_ARCANE", "MAGE_FIRE", "WARLOCK_PVE", "PRIEST_SHADOW", "PRIEST_HOLY", "SHAMAN_ELE", "SHAMAN_RESTO"):
        if spec_key not in ("MAGE_FROST", "MAGE_ARCANE", "MAGE_FIRE", "WARLOCK_PVE", "PRIEST_SHADOW", "PRIEST_HOLY", "SHAMAN_ELE", "SHAMAN_RESTO"):
            return 0.0

    # Armor restriction by archetype
    if slot in ("HEAD", "SHOULDER", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET") and sub in ARMOR_RANK:
        if arch in ("MELEE_STR", "MELEE_AGI", "HUNTER", "TANK_PLATE", "TANK_BEAR", "SHAMAN_ENH"):
            if sub != pref_armor:
                return 0.0
        else:
            # Casters/Healers may wear <= own armor tier (e.g., Cloth on Paladin/Shaman/Druid healer) with preference bonus
            if ARMOR_RANK[sub] > ARMOR_RANK[pref_armor]:
                return 0.0

    # Feral-AP / Feral Combat skill items (e.g., Sorlandris) are strictly for Druid
    if (stats["feral_ap"] > 0 or stats.get("feral_skill", 0) > 0) and cls != "DRUID":
        return 0.0
    # Non-dual-wield Shaman cannot equip off-hand melee weapons (e.g., Eskhandar's Left Claw)
    if spec_key == "SHAMAN_ENH" and slot == "OFFHAND" and sub != "Shield":
        return 0.0

    is_tank_item = (stats["def"] > 0 or stats["dodge"] > 0 or stats["parry"] > 0 or stats["block"] > 0)
    is_pure_heal = (stats["heal"] > 12 and stats["sp"] < stats["heal"] * 0.5)

    score = 0.0
    if arch == "TANK_PLATE":
        if slot == "MAINHAND":
            if stats["dps"] <= 35 or stats["sp"] > 0 or stats["heal"] > 0:
                return 0.0
            score = stats["dps"] * 2.0 + stats["def"] * 5 + stats["dodge"] * 12 + stats["parry"] * 12 + stats["sta"] * 2.2 + stats["str"] * 1.4 + stats["agi"] * 1.2 + stats["hit"] * 10 + stats["crit"] * 8
        else:
            if not is_tank_item and stats["sta"] < 15 and stats["armor"] < 150:
                return 0.0
            score = stats["def"] * 5 + stats["dodge"] * 12 + stats["parry"] * 12 + stats["block"] * 4 + stats["sta"] * 2.2 + stats["str"] * 1.4 + stats["agi"] * 1.2 + stats["hit"] * 10 + stats["armor"] * 0.05
    elif arch == "TANK_BEAR":
        if stats["feral_ap"] == 0 and stats.get("feral_skill", 0) == 0 and not is_tank_item and stats["sta"] < 14 and stats["agi"] < 14:
            return 0.0
        score = stats["feral_ap"] * 1.2 + stats.get("feral_skill", 0) * 60 + stats["sta"] * 2.4 + stats["agi"] * 2.2 + stats["dodge"] * 12 + stats["def"] * 4 + stats["armor"] * 0.08 + stats["hit"] * 10 + stats["str"] * 1.0
    elif arch == "MELEE_STR":
        if is_tank_item or is_pure_heal or (stats["int"] > 0 and stats["str"] == 0 and stats["ap"] == 0 and stats["crit"] == 0):
            return 0.0
        score = stats["str"] * 2.4 + stats["ap"] * 1.0 + stats["crit"] * 22 + stats["hit"] * 24 + stats["agi"] * 1.6 + stats["sta"] * 0.4
        if slot in ("MAINHAND", "TWOHAND"):
            score += stats["dps"] * 2.0
    elif arch == "MELEE_AGI":
        if is_tank_item or is_pure_heal or (stats["int"] > 0 and stats["agi"] == 0 and stats["ap"] == 0 and stats["feral_ap"] == 0):
            return 0.0
        score = stats["agi"] * 2.4 + stats["str"] * 1.3 + stats["ap"] * 1.0 + stats["feral_ap"] * 0.9 + stats["crit"] * 22 + stats["hit"] * 22 + stats["sta"] * 0.3
        if slot == "MAINHAND":
            score += stats["dps"] * 2.0
        if spec_key == "ROGUE_COMBAT" and sub == "Dagger":
            score *= 0.75
    elif arch == "HUNTER":
        if is_tank_item or is_pure_heal or (stats["sp"] > 0 and stats["agi"] == 0 and stats["ap"] == 0):
            return 0.0
        score = stats["agi"] * 2.5 + stats["ap"] * 1.1 + stats["crit"] * 22 + stats["hit"] * 22 + stats["int"] * 0.5 + stats["sta"] * 0.3
        if slot == "RANGED":
            score += stats["dps"] * 3.0
    elif arch == "SHAMAN_ENH":
        if is_tank_item or is_pure_heal:
            return 0.0
        if stats["sp"] > 15 and stats["str"] == 0 and stats["agi"] == 0 and stats["ap"] == 0:
            return 0.0
        score = stats["str"] * 2.0 + stats["agi"] * 2.0 + stats["ap"] * 1.0 + stats["crit"] * 20 + stats["hit"] * 20 + stats["int"] * 0.7 + stats["sp"] * 0.4
        if slot in ("MAINHAND", "TWOHAND"):
            score += stats["dps"] * 2.0
    elif arch == "HEAL":
        if is_tank_item or stats["ap"] > 0 or stats["str"] > 0 or stats["agi"] > 0:
            return 0.0
        if stats["heal"] == 0 and stats["sp"] == 0 and stats["mp5"] == 0 and stats["spi"] == 0:
            return 0.0
        score = stats["heal"] * 1.3 + stats["sp"] * 0.8 + stats["mp5"] * 3.0 + stats["spi"] * 1.3 + stats["int"] * 1.1 + stats["scrit"] * 12 + stats["sta"] * 0.2
        if sub == pref_armor:
            score += 8
    elif arch == "CASTER":
        if is_tank_item or is_pure_heal or stats["ap"] > 0 or stats["str"] > 0 or stats["agi"] > 0:
            return 0.0
        if stats["sp"] == 0 and stats["shit"] == 0 and stats["scrit"] == 0:
            return 0.0
        score = stats["sp"] * 1.4 + stats["scrit"] * 16 + stats["shit"] * 18 + stats["int"] * 1.0 + stats["spi"] * 0.4 + stats["mp5"] * 0.8 + stats["sta"] * 0.2
        if sub == pref_armor:
            score += 8

    # Guard against negative/noise picks
    if score < 18:
        return 0.0
    if slot in ("HEAD", "SHOULDER", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET", "NECK", "BACK") and sub == "" and score < 25:
        return 0.0
    return score


def main() -> None:
    drops_idx = load_local_dropdon_index()
    reals_idx = load_local_reals_index()
    t1_sets = load_tier1_sets_from_fdj()
    print(f"Loaded local Dropdon items: {len(drops_idx)}, UndermineReals items: {len(reals_idx)}, T1 sets: {len(t1_sets)}")

    items_catalog: dict[str, dict] = {}
    spec_slots: dict[str, dict[str, list[dict]]] = {}

    for spec_key, cls, role, icon_id, path_slug, title_key in SPECS:
        en_url = f"https://foreverchanges.pro/bis/level-60/{path_slug}"
        ru_url = f"https://foreverchanges.pro/ru/bis/level-60/{path_slug}"
        print(f"Fetching {spec_key:<16} ...", flush=True)
        en_parsed = parse_spec_page(fetch_page(en_url), "en")
        ru_parsed = parse_spec_page(fetch_page(ru_url), "ru")

        spec_slots[spec_key] = {}
        for slug in SLOT_ORDER:
            s_key = SLOT_KEY_MAP[slug]
            en_rows = en_parsed.get(s_key, [])
            ru_by_uid = {r["uid"]: r for r in ru_parsed.get(s_key, [])}

            slot_entries = []
            for rank_idx, er in enumerate(en_rows[:6], 1):
                uid = er["uid"]
                rr = ru_by_uid.get(uid, {})
                iid = er["id"]
                local_drop = drops_idx.get(iid)
                real_cost = reals_idx.get(iid)

                src_type_en, src_en, _ = parse_source_block(er["from_html"], "en", local_drop, real_cost)
                _, src_ru, _ = parse_source_block(rr.get("from_html", er["from_html"]), "ru", local_drop, real_cost)
                is_unconf = bool(er["unconf"])

                if uid not in items_catalog:
                    items_catalog[uid] = {
                        "id": iid,
                        "q": er["q"],
                        "en": er["name"],
                        "ru": rr.get("name") or er["name"],
                        "side": er["side"],
                        "unconf": is_unconf,
                        "rare": er["rare"],
                        "easy": er["easy"],
                        "p1": False,
                        "srcType": src_type_en,
                        "srcEn": src_en,
                        "srcRu": src_ru,
                    }
                else:
                    if er["easy"]:
                        items_catalog[uid]["easy"] = True

                slot_entries.append({
                    "uid": uid,
                    "rank": rank_idx,
                    "panel": er["panel"],
                })
            spec_slots[spec_key][s_key] = slot_entries

    # Fetch Phase 1 raid drops + Tier 1 piece names/stats in parallel
    print("Fetching Phase 1 raid loot (Onyxia / Barrow Deeps / Hyjal Summit + Tier 1)...", flush=True)
    raid_drops: list[dict] = []
    for slug, r_en, r_ru in RAID_PAGES:
        raid_drops.extend(parse_raid_page(slug, r_en, r_ru))

    t1_all_ids = sorted({iid for ids in t1_sets.values() for iid in ids})
    raid_all_ids = [d["id"] for d in raid_drops]
    p1_item_ids = set(t1_all_ids) | set(raid_all_ids)

    # Strip any Phase 1 Raid/T1 items that leaked into Pre-Raid (P0) lists and re-rank
    for spec_key in list(spec_slots.keys()):
        for s_key in list(spec_slots[spec_key].keys()):
            kept = [
                e for e in spec_slots[spec_key][s_key]
                if int(e["uid"].split(":")[0]) not in p1_item_ids
            ]
            for new_rank, e in enumerate(kept, 1):
                e["rank"] = new_rank
                e["panel"] = (new_rank == 1) or (new_rank == 2 and s_key in ("FINGER", "TRINKET"))
            spec_slots[spec_key][s_key] = kept

    meta_by_id: dict[int, dict] = {}
    with ThreadPoolExecutor(max_workers=12) as pool:
        futs = {}
        for iid in t1_all_ids:
            futs[pool.submit(fetch_item_meta, iid, True)] = iid
        for iid in raid_all_ids:
            if iid not in t1_all_ids:
                futs[pool.submit(fetch_item_meta, iid, False)] = iid
        for fut in futs:
            res = fut.result()
            meta_by_id[res["id"]] = res

    # Register Tier 1 pieces into items_catalog (always overwrite stale P0 sources)
    for (cls, role_tag), ids in t1_sets.items():
        for slot_idx, iid in enumerate(ids):
            slot_k = T1_SLOT_ORDER[slot_idx]
            uid = str(iid)
            m = meta_by_id.get(iid, {})
            src_en, src_ru = T1_SOURCES[slot_k]
            prev = items_catalog.get(uid)
            items_catalog[uid] = {
                "id": iid,
                "q": 4,
                "en": (prev and prev.get("en")) or m.get("en") or f"Tier 1 {slot_k.title()}",
                "ru": (prev and prev.get("ru")) or m.get("ru") or m.get("en") or f"Тир 1 {slot_k}",
                "side": prev.get("side", "") if prev else "",
                "unconf": False,
                "rare": False,
                "easy": False,
                "p1": True,
                "srcType": "quest",
                "srcEn": src_en,
                "srcRu": src_ru,
            }

    # Score all raid drops & register matching drops into items_catalog
    parsed_drops = []
    for d in raid_drops:
        m = meta_by_id.get(d["id"], {})
        st = parse_item_stats(d["typ"], m.get("desc", ""))
        d["stats"] = st
        parsed_drops.append(d)

    p1_slots: dict[str, dict[str, list[dict]]] = {}
    for spec_key, cls, role, *_ in SPECS:
        p1_slots[spec_key] = {}
        t1_role = SPEC_TIER1_ROLE.get(spec_key, "")
        t1_ids = t1_sets.get((cls, t1_role)) or t1_sets.get((cls, "")) or []
        t1_by_slot = {T1_SLOT_ORDER[i]: str(t1_ids[i]) for i in range(min(6, len(t1_ids)))}

        for slug in SLOT_ORDER:
            s_key = SLOT_KEY_MAP[slug]
            chosen_uids: list[str] = []
            entries_p1: list[dict] = []

            # 1. Tier 1 piece at #1 for its 6 slots
            t1_uid = t1_by_slot.get(s_key)
            if t1_uid and t1_uid in items_catalog:
                chosen_uids.append(t1_uid)
                entries_p1.append({"uid": t1_uid, "rank": 1, "panel": True})

            # 2. Score matching Phase 1 raid drops for this spec & slot
            scored = []
            for d in parsed_drops:
                d_slot = d["stats"]["slot"]
                # Allow 1H weapon in OFFHAND for dual-wield specs (Fury, Combat, Assassin; Shaman is NOT DW in Forever)
                slot_ok = (d_slot == s_key) or (
                    s_key == "OFFHAND"
                    and d_slot == "MAINHAND"
                    and d["stats"]["one_hand"]
                    and spec_key in ("WARRIOR_FURY", "ROGUE_COMBAT", "ROGUE_ASSASSIN")
                )
                if not slot_ok:
                    continue
                sc = score_raid_item_for_spec(d, d["stats"], spec_key, cls)
                if sc > 0:
                    scored.append((sc, d))

            scored.sort(key=lambda x: (-x[0], -x[1]["q"], x[1]["id"]))
            max_raid = 3 if t1_uid else 4
            for _, d in scored[:max_raid]:
                uid = str(d["id"])
                if uid in chosen_uids:
                    continue
                chosen_uids.append(uid)
                prev = items_catalog.get(uid)
                items_catalog[uid] = {
                    "id": d["id"],
                    "q": d["q"],
                    "en": d["en"],
                    "ru": d["ru"],
                    "side": KNOWN_RAID_SIDE.get(d["id"], prev.get("side", "") if prev else ""),
                    "unconf": False,
                    "rare": False,
                    "easy": False,
                    "p1": True,
                    "srcType": "drop",
                    "srcEn": f'{d["boss_en"]}, {d["raid_en"]}',
                    "srcRu": f'{d["boss_ru"]}, {d["raid_ru"]}',
                }
                rank_n = len(entries_p1) + 1
                is_panel = (rank_n == 1) or (rank_n == 2 and s_key in ("FINGER", "TRINKET"))
                entries_p1.append({"uid": uid, "rank": rank_n, "panel": is_panel})

            # 3. Fill remaining slots (up to 6) with top Pre-Raid P0 items
            for p0_e in spec_slots[spec_key].get(s_key, []):
                if len(entries_p1) >= 6:
                    break
                if p0_e["uid"] in chosen_uids:
                    continue
                chosen_uids.append(p0_e["uid"])
                rank_n = len(entries_p1) + 1
                is_panel = (rank_n == 1) or (rank_n == 2 and s_key in ("FINGER", "TRINKET"))
                entries_p1.append({"uid": p0_e["uid"], "rank": rank_n, "panel": is_panel})

            p1_slots[spec_key][s_key] = entries_p1

    # Validate zero forbidden glyphs before emitting
    lines = [
        "-- AUTO-GENERATED by tools/build_bis_db.py from ForeverChanges (WoW Forever Level 60 Pre-Raid + Phase 1 Raids)",
        "-- Cross-checked with local Dropdon / ForeverDungeonJournal data. Do not edit manually.",
        "local _, ns = ...",
        "",
        "ns.PREBIS_SLOT_ORDER = {",
        '    "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST",',
        '    "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET",',
        '    "TWOHAND", "MAINHAND", "OFFHAND", "RANGED",',
        "}",
        "",
        "ns.PREBIS_BUILD_TO_SPEC = {",
    ]
    for b_id, s_key in BUILD_TO_BIS.items():
        lines.append(f'    {b_id} = "{s_key}",')
    lines.append("}")
    lines.append("")
    lines.append("ns.PREBIS_SPECS = {")
    for spec_key, cls, role, icon_id, path_slug, title_key in SPECS:
        lines.append(
            f'    {{ key = "{spec_key}", classFile = "{cls}", role = "{role}", icon = {icon_id}, titleKey = "{title_key}" }},'
        )
    lines.append("}")
    lines.append("")
    lines.append("ns.PREBIS_ITEMS = {")
    for uid, it in sorted(items_catalog.items(), key=lambda kv: (kv[1]["id"], kv[0])):
        flags = []
        if it["side"]:
            flags.append(f'side={lua_str(it["side"])}')
        if it["unconf"]:
            flags.append("unconf=true")
        if it["rare"]:
            flags.append("rare=true")
        if it["easy"]:
            flags.append("easy=true")
        if it.get("p1"):
            flags.append("p1=true")
        flag_str = (", " + ", ".join(flags)) if flags else ""
        lines.append(
            f'    [{lua_str(uid)}] = {{ id={it["id"]}, q={it["q"]}, en={lua_str(it["en"])}, ru={lua_str(it["ru"])}, '
            f'st={lua_str(it["srcType"])}, sEn={lua_str(it["srcEn"])}, sRu={lua_str(it["srcRu"])}{flag_str} }},'
        )
    lines.append("}")
    lines.append("")
    lines.append("ns.PREBIS_LISTS = {")
    for spec_key, *_ in SPECS:
        lines.append(f"    {spec_key} = {{")
        for slug in SLOT_ORDER:
            s_key = SLOT_KEY_MAP[slug]
            entries = spec_slots[spec_key].get(s_key, [])
            packed = ", ".join(
                f'{{ u={lua_str(e["uid"])}, r={e["rank"]}{", p=true" if e["panel"] else ""} }}'
                for e in entries
            )
            lines.append(f"        {s_key} = {{ {packed} }},")
        lines.append("    },")
    lines.append("}")
    lines.append("")
    lines.append("ns.PREBIS_PHASE1 = {")
    for spec_key, *_ in SPECS:
        lines.append(f"    {spec_key} = {{")
        for slug in SLOT_ORDER:
            s_key = SLOT_KEY_MAP[slug]
            entries = p1_slots[spec_key].get(s_key, [])
            packed = ", ".join(
                f'{{ u={lua_str(e["uid"])}, r={e["rank"]}{", p=true" if e["panel"] else ""} }}'
                for e in entries
            )
            lines.append(f"        {s_key} = {{ {packed} }},")
        lines.append("    },")
    lines.append("}")
    lines.append("")

    out_text = "\n".join(lines)
    for g in FORBIDDEN_GLYPHS:
        assert g not in out_text, f"Forbidden glyph {g!r} found!"

    OUT_LUA.write_text(out_text, encoding="utf-8")
    print(f"Wrote {OUT_LUA} ({len(items_catalog)} unique items, {len(SPECS)} specs P0+P1, {OUT_LUA.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
