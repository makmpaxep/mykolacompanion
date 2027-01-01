#!/usr/bin/env python3
"""Generate Data/ForeverItemsDB.lua: Standalone WoW Forever Secrets, Camp Utilities,
Dungeon Keys, Currencies, Merchant Favor Recipes & Custom Item-Started Quests DB.
"""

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
ADDONS_ROOT = cli.ADDONS_ROOT

OUT_PATH = ADDON_DIR / "Data" / "ForeverItemsDB.lua"

PROF_FILE_IDS = {
    "Alchemy": 171,
    "Blacksmithing": 164,
    "Cooking": 185,
    "Enchanting": 333,
    "Engineering": 202,
    "FirstAid": 129,
    "Fishing": 356,
    "Herbalism": 182,
    "Leatherworking": 165,
    "Mining": 186,
    "Skinning": 393,
    "Tailoring": 197,
}

CAMP_EFFECT_MAP = {
    279981: (1, "FI_CAMP_COOK_KIT"),
    279961: (2, "FI_CAMP_COOK_UPG"),
    279974: (3, "FI_CAMP_COOK_UPG"),
    279957: (2, "FI_CAMP_UPG_STATION"),
    279982: (3, "FI_CAMP_UPG_STATION"),
    279956: (1, "FI_CAMP_ALCH_WELL"),
    279970: (2, "FI_CAMP_UPG_STATION"),
    279990: (3, "FI_CAMP_UPG_STATION"),
    279944: (1, "FI_CAMP_BS_WHEEL"),
    279988: (2, "FI_CAMP_UPG_STATION"),
    279955: (3, "FI_CAMP_UPG_STATION"),
    279976: (1, "FI_CAMP_ENCH_LUTE"),
    279985: (2, "FI_CAMP_UPG_STATION"),
    279987: (3, "FI_CAMP_UPG_STATION"),
    279950: (1, "FI_CAMP_ENG_BOT"),
    279949: (2, "FI_CAMP_ENG_REPAIR"),
    279989: (3, "FI_CAMP_UPG_STATION"),
    279968: (1, "FI_CAMP_FA_KIT"),
    279940: (2, "FI_CAMP_UPG_STATION"),
    279951: (3, "FI_CAMP_UPG_STATION"),
    279967: (1, "FI_CAMP_FISH_BOWL"),
    279965: (2, "FI_CAMP_UPG_STATION"),
    279966: (3, "FI_CAMP_UPG_STATION"),
    279962: (1, "FI_CAMP_HERB_CANDLE"),
    279964: (2, "FI_CAMP_UPG_STATION"),
    279947: (3, "FI_CAMP_UPG_STATION"),
    279978: (1, "FI_CAMP_LW_TENT"),
    279941: (2, "FI_CAMP_UPG_STATION"),
    279945: (3, "FI_CAMP_UPG_STATION"),
    279960: (1, "FI_CAMP_MINE_LODESTONE"),
    279948: (2, "FI_CAMP_UPG_STATION"),
    279952: (3, "FI_CAMP_UPG_STATION"),
    279979: (1, "FI_CAMP_SKIN_CHAIR"),
    279969: (2, "FI_CAMP_UPG_STATION"),
    279938: (3, "FI_CAMP_UPG_STATION"),
    279972: (1, "FI_CAMP_TAILOR_BANNER"),
    279973: (1, "FI_CAMP_TAILOR_BANNER"),
    279943: (2, "FI_CAMP_UPG_STATION"),
    279959: (3, "FI_CAMP_UPG_STATION"),
}

# Verified curated WoW Forever secrets, camp utility chains, currencies & dungeon keys
CURATED_ITEMS = {
    215425: {"kind": "SECRET",   "key": "FI_SECRET_ECHO_SWAMP",     "protect": True},
    215426: {"kind": "SECRET",   "key": "FI_SECRET_ECHO_GY",        "protect": True},
    215427: {"kind": "SECRET",   "key": "FI_SECRET_ECHO_ARATHI",    "protect": True},
    215428: {"kind": "SECRET",   "key": "FI_SECRET_ECHO_THERAMORE", "protect": True},
    278030: {"kind": "SECRET",   "key": "FI_SECRET_SCARLET_BANNER", "protect": True},
    211527: {"kind": "SECRET",   "key": "FI_SECRET_SLEEPING_BAG",   "protect": True},
    216619: {"kind": "SECRET",   "key": "FI_SECRET_STUDENT_FODDER", "protect": True},
    226404: {"kind": "CURRENCY", "key": "FI_CURR_UNDERMINE_REAL",   "protect": True},
    273050: {"kind": "CURRENCY", "key": "FI_CURR_BLACKMAW_POUCH",   "protect": True},
    267089: {"kind": "KEY",      "key": "FI_KEY_KROLDOK_COMP",      "protect": True},
    271721: {"kind": "KEY",      "key": "FI_KEY_KROLDOK_OGRE",      "protect": True},
    263992: {"kind": "KEY",      "key": "FI_KEY_OVERSEER",          "protect": True},
}

_HOMOGLYPH_MAP = str.maketrans("aeopcxAEOPCXBMHKT", "аеорсхАЕОРСХВМНКТ")


def fix_cyrillic_homoglyphs(s: str) -> str:
    def _fix_word(m: re.Match[str]) -> str:
        w = m.group(0)
        if re.search(r"[А-Яа-яЁёІіЇїЄєҐґ]", w) and re.search(r"[A-Za-z]", w):
            return w.translate(_HOMOGLYPH_MAP)
        return w
    return re.sub(r"[A-Za-zА-Яа-яЁёІіЇїЄєҐґ]+", _fix_word, s)


def lua_escape(s: str) -> str:
    return (
        s.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\r", " ")
        .replace("\n", " ")
        .strip()
    )


def load_library_books() -> set[int]:
    prof_db = (ADDON_DIR / "Data" / "ProfessionsDB.lua").read_text(encoding="utf-8")
    m = re.search(r"ns\.LIBRARY_BOOKS\s*=\s*\{(.*?)\n\}", prof_db, re.S)
    if not m:
        return set()
    return {int(x) for x in re.findall(r"\[(\d+)\]\s*=\s*true", m.group(1))}


def parse_spoken_titles() -> dict[int, str]:
    path = ADDONS_ROOT / "SpokenQuestsAudioShared_ruRU" / "generated" / "title_table.lua"
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8", errors="ignore")
    out: dict[int, str] = {}
    for m in re.finditer(r'^\s*\[(\d+)\]\s*=\s*"((?:\\.|[^"])*)"', text, re.M):
        qid = int(m.group(1))
        out[qid] = fix_cyrillic_homoglyphs(m.group(2).replace('\\"', '"').replace("\\\\", "\\"))
    return out


def parse_att_meta() -> dict[int, dict]:
    path = ADDONS_ROOT / "DonData" / "Data" / "ATT_Quests.lua"
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8", errors="ignore")
    obj_pos = text.find("ns.ATT_OBJECTIVES = {")
    block = text[:obj_pos] if obj_pos != -1 else text
    out: dict[int, dict] = {}
    for m in re.finditer(r"^\[(\d+)\]=\{([^\n]+)\}", block, re.M):
        qid = int(m.group(1))
        body = m.group(2)
        parts = body.split(",")
        fac_m = re.match(r'\s*"([AH])"\s*', parts[3]) if len(parts) > 3 else None
        lvl = int(parts[4]) if len(parts) > 4 and re.fullmatch(r"\d+", parts[4].strip()) else 0
        nm_m = re.search(r'"([^"]+)"[^"]*$', body)
        out[qid] = {
            "fac": fac_m.group(1) if fac_m else None,
            "lvl": lvl,
            "en": nm_m.group(1) if nm_m else "",
        }
    return out


def parse_quest_ends() -> dict[int, tuple[int, float, float, int]]:
    path = ADDONS_ROOT / "DonData" / "Data" / "Extra_Quests.lua"
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8", errors="ignore")
    pos = text.find("ns.QUEST_ENDS = {")
    end = text.find("\n}", pos)
    if pos == -1:
        return {}
    out: dict[int, tuple[int, float, float, int]] = {}
    for m in re.finditer(r"\[(\d+)\]=\{(\d+),([\d.]+),([\d.]+),(\d+)\}", text[pos:end]):
        out[int(m.group(1))] = (int(m.group(2)), float(m.group(3)), float(m.group(4)), int(m.group(5)))
    return out


def parse_openxp_objectives() -> dict[int, list[tuple[int, int]]]:
    path = ADDONS_ROOT / "OpenXP" / "Data" / "QuestDB.lua"
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8", errors="ignore")
    out: dict[int, list[tuple[int, int]]] = {}
    for m in re.finditer(r"Q\[(\d+)\]\s*=\s*\{([^\n]+)\}", text):
        qid = int(m.group(1))
        om = re.search(r"o\s*=\s*\{(\{.*\})\}", m.group(2))
        if om:
            items = [(int(im.group(1)), int(im.group(2))) for im in re.finditer(r'\{"item",(\d+),(\d+)\}', om.group(1))]
            if items:
                out[qid] = items
    return out


def load_existing_ru_titles() -> dict[int, str]:
    """Preserve existing Russian quest titles from QuestItemsDB.lua and ForeverItemsDB.lua when Spoken is absent."""
    out: dict[int, str] = {}
    qdb = ADDON_DIR / "Data" / "QuestItemsDB.lua"
    if qdb.exists():
        text = qdb.read_text(encoding="utf-8", errors="ignore")
        for m in re.finditer(r'^\s*\[(\d+)\]\s*=\s*\{[^\n]*?\bru="((?:\\.|[^"])*)"', text, re.M):
            val = m.group(2).replace('\\"', '"').replace("\\\\", "\\")
            if val:
                out[int(m.group(1))] = val
    if OUT_PATH.exists():
        text = OUT_PATH.read_text(encoding="utf-8", errors="ignore")
        for m in re.finditer(
            r'^\s*\[\d+\]\s*=\s*\{[^\n]*?\bq\s*=\s*(\d+)[^\n]*?\bru\s*=\s*"((?:\\.|[^"])*)"',
            text,
            re.M,
        ):
            val = m.group(2).replace('\\"', '"').replace("\\\\", "\\")
            if val:
                out[int(m.group(1))] = val
    return out


def main() -> int:
    wt_dir = ADDONS_ROOT / "WhatsTraining" / "Crafting" / "Recipes" / "Camelot"
    spoken_path = ADDONS_ROOT / "SpokenQuestsAudioShared_ruRU" / "generated" / "title_table.lua"
    required = [
        ADDONS_ROOT / "DonData" / "Data" / "ATT_Quests.lua",
        ADDONS_ROOT / "DonData" / "Data" / "Extra_Quests.lua",
        ADDONS_ROOT / "DonData" / "Data" / "Item_Starts.lua",
    ]
    if not OUT_PATH.exists():
        required.extend([spoken_path, wt_dir])
    missing = [str(p) for p in required if not p.exists()]
    if missing:
        print("[ПОМИЛКА] Відсутні dev-only сусідні аддони для перезбірки ForeverItemsDB.lua:")
        for mp in missing:
            print(f"  - {mp}")
        print("Data/ForeverItemsDB.lua НЕ змінено (готова автономна БД вже в репозиторії).")
        return 1

    books = load_library_books()
    ru_titles = load_existing_ru_titles()
    ru_titles.update(parse_spoken_titles())
    att_meta = parse_att_meta()
    q_ends = parse_quest_ends()
    oxp_objs = parse_openxp_objectives()

    entries: dict[int, dict] = {}

    # 1. Curated Forever secrets, currencies, keys
    for iid, info in CURATED_ITEMS.items():
        entries[iid] = dict(info)

    # 2. Camping 101 objects, Blueprints & Merchant Favor recipes from Camelot
    wt_dir = ADDONS_ROOT / "WhatsTraining" / "Crafting" / "Recipes" / "Camelot"
    camp_cnt = 0
    bp_cnt = 0
    favor_cnt = 0
    if wt_dir.exists():
        for f in sorted(wt_dir.glob("*.lua")):
            prof_id = PROF_FILE_IDS.get(f.stem)
            if not prof_id:
                continue
            txt = f.read_text(encoding="utf-8", errors="ignore")
            for line in txt.splitlines():
                cm = re.search(r"\bcreates\s*=\s*(\d+)", line)
                tm = re.search(r"\bteach\s*=\s*(\d+)", line)
                sm = re.search(r"\bskill\s*=\s*(\d+)", line)
                fm = re.search(r"\bmerchantFavor\s*=\s*(\d+)", line)

                creates_id = int(cm.group(1)) if cm else 0
                teach_id = int(tm.group(1)) if tm else 0
                skill_req = int(sm.group(1)) if sm else 0
                favor_req = int(fm.group(1)) if fm else 0

                if creates_id in CAMP_EFFECT_MAP and creates_id not in entries:
                    tier, ekey = CAMP_EFFECT_MAP[creates_id]
                    entries[creates_id] = {
                        "kind": "CAMP",
                        "prof": prof_id,
                        "tier": tier,
                        "key": ekey,
                        "protect": True,
                    }
                    camp_cnt += 1

                if teach_id > 0 and creates_id in CAMP_EFFECT_MAP and teach_id not in entries:
                    entries[teach_id] = {
                        "kind": "CAMP_BP",
                        "prof": prof_id,
                        "target": creates_id,
                        "skill": skill_req or 140,
                        "protect": True,
                    }
                    bp_cnt += 1
                elif teach_id > 0 and favor_req > 0 and teach_id not in entries:
                    entries[teach_id] = {
                        "kind": "FAVOR",
                        "prof": prof_id,
                        "favor": favor_req,
                        "skill": skill_req,
                    }
                    favor_cnt += 1
    elif OUT_PATH.exists():
        # Preserve existing standalone CAMP / CAMP_BP / FAVOR entries when WhatsTraining is uninstalled
        old_txt = OUT_PATH.read_text(encoding="utf-8", errors="ignore")
        for m in re.finditer(r"^\s*\[(\d+)\]\s*=\s*\{([^\n]+)\},", old_txt, re.M):
            iid = int(m.group(1))
            body = m.group(2)
            km = re.search(r'kind\s*=\s*"(CAMP|CAMP_BP|FAVOR)"', body)
            if not km or iid in entries:
                continue
            kind = km.group(1)
            rec: dict = {"kind": kind}
            for sfield in ("key",):
                sm = re.search(rf'{sfield}\s*=\s*"([^"]+)"', body)
                if sm:
                    rec[sfield] = sm.group(1)
            for nfield in ("prof", "tier", "target", "favor", "skill"):
                nm = re.search(rf"\b{nfield}\s*=\s*(\d+)", body)
                if nm:
                    rec[nfield] = int(nm.group(1))
            if "protect = true" in body:
                rec["protect"] = True
            entries[iid] = rec
            if kind == "CAMP":
                camp_cnt += 1
            elif kind == "CAMP_BP":
                bp_cnt += 1
            elif kind == "FAVOR":
                favor_cnt += 1

    # 3. Non-Library Forever custom item-started quests from DonData/Data/Item_Starts.lua
    ist_path = ADDONS_ROOT / "DonData" / "Data" / "Item_Starts.lua"
    starter_cnt = 0
    writ_req_cnt = 0
    if ist_path.exists():
        ist_txt = ist_path.read_text(encoding="utf-8", errors="ignore")
        for m in re.finditer(r'^\[(\d+)\]=\{"i",(\d+),"([^"]*)"', ist_txt, re.M):
            qid, iid, iname = int(m.group(1)), int(m.group(2)), m.group(3)
            if iid in books or iid in entries:
                continue
            if qid < 70000 and iid < 200000:
                continue
            am = att_meta.get(qid, {})
            en_title = am.get("en") or iname or f"Quest #{qid}"
            ru_title = ru_titles.get(qid, "")
            end_info = q_ends.get(qid)
            is_writ = en_title.startswith("Craftsman's Writ:")
            fac = None if is_writ else am.get("fac")
            entry = {
                "kind": "STARTER",
                "q": qid,
                "lvl": int(am.get("lvl") or 0),
                "fac": fac,
                "en": en_title,
                "ru": ru_title if ru_title and ru_title != en_title else "",
                "protect": True,
            }
            if is_writ:
                objs = [pair for pair in oxp_objs.get(qid, []) if pair[0] != iid]
                if objs:
                    entry["req"] = objs[0][0]
                    if objs[0][1] > 1:
                        entry["qty"] = objs[0][1]
                    writ_req_cnt += 1
            if end_info:
                entry["map"], entry["x"], entry["y"], entry["npc"] = end_info
            entries[iid] = entry
            starter_cnt += 1

    lines = [
        "-- Data/ForeverItemsDB.lua: Standalone WoW Forever Secrets, Camp Utilities, Keys & Item-Starts DB",
        "-- Generated by tools/build_forever_items_db.py from DonData, WhatsTraining/Camelot, Spoken ruRU & foreverchanges.pro.",
        "local _, ns = ...",
        "",
        "ns.FOREVER_ITEMS = {",
    ]
    for iid in sorted(entries):
        e = entries[iid]
        parts = [f'kind = "{e["kind"]}"']
        if e.get("key"):
            parts.append(f'key = "{e["key"]}"')
        if e.get("prof"):
            parts.append(f'prof = {e["prof"]}')
        if e.get("tier"):
            parts.append(f'tier = {e["tier"]}')
        if e.get("target"):
            parts.append(f'target = {e["target"]}')
        if e.get("favor"):
            parts.append(f'favor = {e["favor"]}')
        if e.get("skill"):
            parts.append(f'skill = {e["skill"]}')
        if e.get("q"):
            parts.append(f'q = {e["q"]}')
        if e.get("req"):
            parts.append(f'req = {e["req"]}')
        if e.get("qty") and e["qty"] > 1:
            parts.append(f'qty = {e["qty"]}')
        if e.get("lvl"):
            parts.append(f'lvl = {e["lvl"]}')
        if e.get("fac"):
            parts.append(f'fac = "{e["fac"]}"')
        if e.get("map"):
            parts.append(f'map = {e["map"]}, x = {e["x"]:.1f}, y = {e["y"]:.1f}, npc = {e["npc"]}')
        if e.get("en"):
            parts.append(f'en = "{lua_escape(e["en"])}"')
        if e.get("ru"):
            parts.append(f'ru = "{lua_escape(e["ru"])}"')
        if e.get("protect"):
            parts.append("protect = true")
        lines.append(f'    [{iid}] = {{ {", ".join(parts)} }},')
    lines.append("}")
    lines.append("")

    if len(entries) < 100 or camp_cnt == 0 or favor_cnt == 0 or starter_cnt == 0:
        print(
            f"[ПОМИЛКА] Підозріло мало записів (total={len(entries)}, camp={camp_cnt}, "
            f"favor={favor_cnt}, starters={starter_cnt}) — Data/ForeverItemsDB.lua НЕ перезаписано!"
        )
        return 1

    OUT_PATH.write_text("\n".join(lines), encoding="utf-8")
    print(
        f"[OK] Built {OUT_PATH.name} ({OUT_PATH.stat().st_size // 1024} KB): "
        f"total={len(entries)} (curated={len(CURATED_ITEMS)}, camp={camp_cnt}, bp={bp_cnt}, favor={favor_cnt}, starters={starter_cnt}, writs_req={writ_req_cnt})"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
