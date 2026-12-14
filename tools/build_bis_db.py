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
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ADDONS_DIR = ROOT.parent
OUT_LUA = ROOT / "Data" / "PreBisDB.lua"

SPECS = [
    # (specKey, classFile, role, iconSpellID, pathSuffix, titleKey)
    ("PRIEST_SHADOW",   "PRIEST",  "DPS",  15473,   "priest",               "BIS_SPEC_PRIEST_SHADOW"),
    ("PRIEST_HOLY",     "PRIEST",  "HEAL", 401859,  "priest/holy",          "BIS_SPEC_PRIEST_HOLY"),
    ("WARRIOR_DPS",     "WARRIOR", "DPS",  23881,   "warrior",              "BIS_SPEC_WARRIOR_DPS"),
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
    "ranged": "RANGED",
}

BUILD_TO_BIS = {
    "PRIEST_SHADOW_LVL":   "PRIEST_SHADOW",
    "PRIEST_SHADOW_RAID":  "PRIEST_SHADOW",
    "PRIEST_DISC_RAID":    "PRIEST_HOLY",
    "PRIEST_HOLY_RAID":    "PRIEST_HOLY",
    "WARRIOR_ARMS_LVL":    "WARRIOR_DPS",
    "WARRIOR_FURY_RAID":   "WARRIOR_DPS",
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
    "Крепость Блэкмау": "Blackmaw Hold",
    "Терраса Ваятеля": "Shaper's Terrace",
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
        rows = []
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

            side_m = re.search(r'data-item-side="([ah])"', attrs)
            side = side_m.group(1).upper() if side_m else ""
            unconf = 'data-unconfirmed="true"' in attrs
            rare = 'data-rare="true"' in attrs
            easy = "bis-easy" in body
            panel = 'aria-pressed="true"' in body

            from_m = re.search(r'<div class="bis-from">(.*?)</div>', body, re.S)
            from_html = from_m.group(1) if from_m else ""

            rows.append({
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
        result[SLOT_KEY_MAP[slot_slug]] = rows
    return result


def lua_str(s: str) -> str:
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ").replace("\r", "")
    return f'"{s}"'


def main() -> None:
    drops_idx = load_local_dropdon_index()
    reals_idx = load_local_reals_index()
    print(f"Loaded local Dropdon items: {len(drops_idx)}, UndermineReals items: {len(reals_idx)}")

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

                # Prefer already cataloged entry, merge faction-neutral visibility if needed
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
                        "srcType": src_type_en,
                        "srcEn": src_en,
                        "srcRu": src_ru,
                    }
                else:
                    # If an item has rare/easy flags on one spec keep them helpful
                    if er["easy"]:
                        items_catalog[uid]["easy"] = True

                slot_entries.append({
                    "uid": uid,
                    "rank": rank_idx,
                    "panel": er["panel"],
                })
            spec_slots[spec_key][s_key] = slot_entries

    # Validate zero forbidden glyphs before emitting
    lines = [
        "-- AUTO-GENERATED by tools/build_bis_db.py from ForeverChanges (WoW Forever Level 60 BiS)",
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

    out_text = "\n".join(lines)
    for g in FORBIDDEN_GLYPHS:
        assert g not in out_text, f"Forbidden glyph {g!r} found!"

    OUT_LUA.write_text(out_text, encoding="utf-8")
    print(f"Wrote {OUT_LUA} ({len(items_catalog)} unique items, {len(SPECS)} specs, {OUT_LUA.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
