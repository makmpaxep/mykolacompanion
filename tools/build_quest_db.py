#!/usr/bin/env python3
"""Build Data/QuestItemsDB.lua from DonData (ATT_Quests + Item_Starts) + Spoken ruRU title_table."""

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

ATT_PATH = ADDONS_ROOT / "DonData" / "Data" / "ATT_Quests.lua"
EXTRA_PATH = ADDONS_ROOT / "DonData" / "Data" / "Extra_Quests.lua"
ITEM_STARTS_PATH = ADDONS_ROOT / "DonData" / "Data" / "Item_Starts.lua"
SPOKEN_TITLES_PATH = ADDONS_ROOT / "SpokenQuestsAudioShared_ruRU" / "generated" / "title_table.lua"
OUT_PATH = ADDON_DIR / "Data" / "QuestItemsDB.lua"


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


def parse_quest_rows(block: str) -> dict[int, dict]:
    """Parse ATT_QUESTS or EXTRA_QUESTS formatted rows into quest metadata."""
    quests: dict[int, dict] = {}
    row_re = re.compile(r"^\[(\d+)\]=\{([^\n]+)\},?\s*$", re.MULTILINE)
    for m in row_re.finditer(block):
        qid = int(m.group(1))
        body = m.group(2)

        fields: list[str] = []
        cur: list[str] = []
        depth = 0
        in_str = False
        esc = False
        for ch in body:
            if esc:
                cur.append(ch)
                esc = False
                continue
            if ch == "\\" and in_str:
                cur.append(ch)
                esc = True
                continue
            if ch == '"':
                in_str = not in_str
                cur.append(ch)
                continue
            if not in_str:
                if ch == "{":
                    depth += 1
                elif ch == "}":
                    depth -= 1
                elif ch == "," and depth == 0:
                    fields.append("".join(cur).strip())
                    cur = []
                    continue
            cur.append(ch)
        if cur:
            fields.append("".join(cur).strip())

        def unquote(idx: int) -> str | None:
            if idx >= len(fields):
                return None
            v = fields[idx]
            if v == "nil" or not v:
                return None
            if len(v) >= 2 and v[0] == '"' and v[-1] == '"':
                return v[1:-1].replace('\\"', '"').replace("\\\\", "\\")
            return None

        def to_int(idx: int) -> int:
            if idx >= len(fields):
                return 0
            v = fields[idx]
            return int(v) if re.fullmatch(r"-?\d+", v) else 0

        side = unquote(3)
        lvl = to_int(4)
        flags = unquote(7) or ""
        name = unquote(12) or ""
        rep = ("r" in flags)
        quests[qid] = {
            "fac": side if side in ("A", "H") else None,
            "lvl": lvl,
            "rep": rep,
            "en": name,
        }
    return quests


def parse_att_quests(att_text: str) -> tuple[dict[int, dict], dict[int, list[int]]]:
    """Parse ns.ATT_QUESTS metadata and ns.ATT_QUESTITEMS item->quest list."""
    obj_pos = att_text.find("ns.ATT_OBJECTIVES = {")
    qi_pos = att_text.find("ns.ATT_QUESTITEMS = {")
    q_block = att_text[: obj_pos if obj_pos != -1 else qi_pos]

    quests = parse_quest_rows(q_block)

    qi_end = att_text.find("\n}", qi_pos)
    qi_block = att_text[qi_pos : qi_end if qi_end != -1 else len(att_text)]
    item_links: dict[int, list[int]] = {}
    for m in re.finditer(r"\[(\d+)\]=\{([^\}]+)\}", qi_block):
        iid = int(m.group(1))
        qids = [int(x) for x in re.findall(r"\d+", m.group(2))]
        if qids:
            item_links[iid] = qids

    return quests, item_links


def parse_item_starts(path: Path) -> tuple[dict[int, list[int]], set[int]]:
    text = path.read_text(encoding="utf-8", errors="ignore")
    starts_by_item: dict[int, list[int]] = {}
    start_qids: set[int] = set()
    for m in re.finditer(r'^\[(\d+)\]=\{"i",(\d+),"([^"]*)"', text, re.MULTILINE):
        qid = int(m.group(1))
        iid = int(m.group(2))
        starts_by_item.setdefault(iid, []).append(qid)
        start_qids.add(qid)
    return starts_by_item, start_qids


def parse_extra_quests(path: Path) -> tuple[dict[int, dict], dict[int, list[int]], set[int], dict[int, str]]:
    """Parse DonData Extra_Quests.lua for extra quests, objective items, repeatable flags & flag fixes."""
    if not path.exists():
        return {}, {}, set(), {}
    text = path.read_text(encoding="utf-8", errors="ignore")

    eq_pos = text.find("ns.EXTRA_QUESTS = {")
    eq_end = text.find("\n}", eq_pos) if eq_pos != -1 else -1
    extra_quests = parse_quest_rows(text[eq_pos:eq_end]) if eq_pos != -1 and eq_end != -1 else {}

    extra_links: dict[int, list[int]] = {}
    for tbl_name in ("ns.EXTRA_OBJECTIVES = {", "ns.LEARNED_OBJECTIVES = {"):
        p1 = text.find(tbl_name)
        p2 = text.find("\n}", p1) if p1 != -1 else -1
        if p1 != -1 and p2 != -1:
            blk = text[p1:p2]
            for m in re.finditer(r"^\[(\d+)\]=\{([^\n]+)\}", blk, re.MULTILINE):
                qid = int(m.group(1))
                for im in re.finditer(r"\[\d+\]=\{\{[^\}]*\},\{([^\}]+)\}", m.group(2)):
                    for x in re.findall(r"\d+", im.group(1)):
                        iid = int(x)
                        cur = extra_links.setdefault(iid, [])
                        if qid not in cur:
                            cur.append(qid)

    rep_set: set[int] = set()
    rep_m = re.search(r"ns\.EXTRA_REPEATABLE\s*=\s*\{([^\}]+)\}", text)
    if rep_m:
        rep_set = {int(x) for x in re.findall(r"\[(\d+)\]=true", rep_m.group(1))}

    flag_overrides: dict[int, str] = {}
    flg_m = re.search(r"ns\.EXTRA_FLAGS\s*=\s*\{([^\}]+)\}", text)
    if flg_m:
        for fm in re.finditer(r'\[(\d+)\]="([^"]*)"', flg_m.group(1)):
            flag_overrides[int(fm.group(1))] = fm.group(2)

    return extra_quests, extra_links, rep_set, flag_overrides


def parse_spoken_titles(path: Path) -> dict[int, str]:
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8", errors="ignore")
    titles: dict[int, str] = {}
    # Entries look like: ["some title"] = { 123, ... } or [123] = "title"
    # Let's handle both common Spoken table shapes safely.
    for m in re.finditer(r'^\s*\[(\d+)\]\s*=\s*"((?:\\.|[^"])*)"', text, re.MULTILINE):
        qid = int(m.group(1))
        val = m.group(2).replace('\\"', '"').replace("\\\\", "\\")
        if val and qid not in titles:
            titles[qid] = val
    if not titles:
        for m in re.finditer(r'^\s*\["((?:\\.|[^"])*)"\]\s*=\s*\{([^\}]+)\}', text, re.MULTILINE):
            title = m.group(1).replace('\\"', '"').replace("\\\\", "\\")
            qids = [int(x) for x in re.findall(r"\d+", m.group(2))]
            for qid in qids:
                if qid not in titles:
                    titles[qid] = title
    return titles


def load_existing_ru_titles(path: Path) -> dict[int, str]:
    """Preserve existing ruRU quest titles from Data/QuestItemsDB.lua when Spoken is not installed."""
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8", errors="ignore")
    out: dict[int, str] = {}
    for m in re.finditer(r'^\s*\[(\d+)\]\s*=\s*\{[^\n]*?\bru="((?:\\.|[^"])*)"', text, re.MULTILINE):
        qid = int(m.group(1))
        val = m.group(2).replace('\\"', '"').replace("\\\\", "\\")
        if val:
            out[qid] = val
    return out


def main() -> int:
    req = [ATT_PATH, EXTRA_PATH, ITEM_STARTS_PATH]
    if not OUT_PATH.exists():
        req.append(SPOKEN_TITLES_PATH)
    missing = [str(p) for p in req if not p.exists()]
    if missing:
        print("[ПОМИЛКА] Відсутні dev-only сусідні аддони для перезбірки QuestItemsDB.lua:")
        for mp in missing:
            print(f"  - {mp}")
        print("Data/QuestItemsDB.lua НЕ змінено (готова автономна БД вже в репозиторії).")
        return 1

    att_text = ATT_PATH.read_text(encoding="utf-8", errors="ignore")
    quests, item_links = parse_att_quests(att_text)
    extra_quests, extra_links, extra_rep, flag_overrides = parse_extra_quests(EXTRA_PATH)
    for qid, qm in extra_quests.items():
        if qid not in quests:
            quests[qid] = qm
    for qid in extra_rep:
        quests.setdefault(qid, {"fac": None, "lvl": 0, "rep": True, "en": ""})["rep"] = True
    for qid, fval in flag_overrides.items():
        quests.setdefault(qid, {"fac": None, "lvl": 0, "rep": False, "en": ""})["rep"] = ("r" in fval)

    starts_by_item, start_qids = parse_item_starts(ITEM_STARTS_PATH)
    for qid, fval in flag_overrides.items():
        if "i" in fval:
            start_qids.add(qid)
        elif qid in start_qids and fval == "":
            start_qids.discard(qid)

    ru_titles = load_existing_ru_titles(OUT_PATH)
    ru_titles.update(parse_spoken_titles(SPOKEN_TITLES_PATH))

    merged_links: dict[int, list[int]] = {}
    for iid, qids in item_links.items():
        merged_links[iid] = list(dict.fromkeys(qids))
    for iid, qids in extra_links.items():
        cur = merged_links.setdefault(iid, [])
        for q in qids:
            if q not in cur:
                cur.append(q)
    for iid, qids in starts_by_item.items():
        cur = merged_links.setdefault(iid, [])
        for q in qids:
            if q not in cur:
                cur.append(q)

    # Multi-step companion tools issued by an earlier quest but still required by a downstream active quest
    companion_links = {
        10444: [3451, 3449],  # Standard Issue Flare Gun -> still needed to summon Pilot Xiggs for Arcane Runes (3449)
        22115: [8929, 8930, 8945, 8960, 8977, 8994, 8995, 8996, 9032],  # Extra-Dimensional Ghost Revealer -> T0.5 Anthion & Bodley visibility through end of chain
    }
    for iid, extra_qids in companion_links.items():
        cur = merged_links.setdefault(iid, [])
        for q in extra_qids:
            if q not in cur:
                cur.append(q)

    referenced_qids = sorted({q for qids in merged_links.values() for q in qids})

    lines = [
        "-- Data/QuestItemsDB.lua: Auto-generated offline-safe Quest <-> Item map (Classic + WoW Forever)",
        "-- Generated by tools/build_quest_db.py from DonData + Spoken ruRU.",
        "local _, ns = ...",
        "",
        "ns.QUEST_ITEM_LINKS = {",
    ]
    for iid in sorted(merged_links):
        qids = merged_links[iid]
        if len(qids) == 1:
            lines.append(f"    [{iid}] = {qids[0]},")
        else:
            joined = ", ".join(str(q) for q in qids)
            lines.append(f"    [{iid}] = {{ {joined} }},")
    lines.append("}")
    lines.append("")
    lines.append("ns.QUEST_META = {")
    for qid in referenced_qids:
        meta = quests.get(qid, {})
        fac = meta.get("fac")
        lvl = int(meta.get("lvl") or 0)
        rep = bool(meta.get("rep"))
        en = lua_escape(meta.get("en") or "")
        ru = lua_escape(fix_cyrillic_homoglyphs(ru_titles.get(qid) or ""))
        parts = []
        if fac:
            parts.append(f'fac="{fac}"')
        if lvl > 0:
            parts.append(f"lvl={lvl}")
        if rep:
            parts.append("rep=true")
        if qid in start_qids:
            parts.append("st=true")
        if en:
            parts.append(f'en="{en}"')
        if ru and ru != en:
            parts.append(f'ru="{ru}"')
        if parts:
            lines.append(f"    [{qid}] = {{ {', '.join(parts)} }},")
    lines.append("}")
    lines.append("")

    OUT_PATH.write_text("\n".join(lines), encoding="utf-8")
    size_kb = OUT_PATH.stat().st_size / 1024.0
    print(f"[OK] Built Data/QuestItemsDB.lua: {len(merged_links)} items, {len(referenced_qids)} quests ({size_kb:.1f} KB), ru_titles={len(ru_titles)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
