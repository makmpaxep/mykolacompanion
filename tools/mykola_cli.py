#!/usr/bin/env python3
"""Unified CLI toolbox for MykolaCompanion (status, find, audit, lookup, validate)."""

from __future__ import annotations

import argparse
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.error
import urllib.request
import uuid
import zipfile
from pathlib import Path
from typing import Any

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ADDON_SLUG = "MykolaCompanion"
TOOLS_DIR = Path(__file__).resolve().parent
WORKSPACE_DIR = TOOLS_DIR.parent  # MykolaCompanion-Dev/ OR MykolaCompanion/ OR MykolaCompanion-CLI/


def detect_wow_paths(workspace_dir: Path) -> tuple[Path, Path]:
    """Resolve (WOW_ROOT, ADDONS_ROOT) cleanly for AddOns\\*, _forever_\\*-Dev, or external dev folders (.wow_root / MYKOLA_WOW_ROOT)."""
    env_root = os.environ.get("MYKOLA_WOW_ROOT", "").strip()
    if env_root:
        er = Path(env_root)
        if er.is_dir():
            return er, er / "Interface" / "AddOns"
    wow_root_file = workspace_dir / ".wow_root"
    if wow_root_file.exists():
        for raw in wow_root_file.read_text(encoding="utf-8", errors="ignore").splitlines():
            cand_str = raw.strip()
            if cand_str and not cand_str.startswith("#"):
                cand_path = Path(cand_str)
                if cand_path.is_dir():
                    return cand_path, cand_path / "Interface" / "AddOns"
                break
    if workspace_dir.parent.name.lower() == "addons" and workspace_dir.parent.parent.name.lower() == "interface":
        addons_root = workspace_dir.parent
        return addons_root.parent.parent, addons_root
    for parent in [workspace_dir.parent, *workspace_dir.parent.parents]:
        cand = parent / "Interface" / "AddOns"
        if cand.is_dir():
            return parent, cand
    return workspace_dir.parent.parent.parent, workspace_dir.parent


WOW_ROOT, ADDONS_ROOT = detect_wow_paths(WORKSPACE_DIR)
IS_CLI_COMPANION = not (WORKSPACE_DIR / "MykolaCompanion.toc").exists()
if (WORKSPACE_DIR / "MykolaCompanion.toc").exists():
    ADDON_DIR = WORKSPACE_DIR
elif (ADDONS_ROOT / ADDON_SLUG / "MykolaCompanion.toc").exists():
    ADDON_DIR = ADDONS_ROOT / ADDON_SLUG
else:
    ADDON_DIR = WORKSPACE_DIR
DEFAULT_WTF_ACCOUNT = WOW_ROOT / "WTF" / "Account"
CURSEFORGE_URL = "https://www.curseforge.com/wow/addons/mykola-companion"
CURSEFORGE_PROJECT_ID = 1893799


# ---------------------------------------------------------------------------
# Lightweight Lua Data / SavedVariables Parser
# ---------------------------------------------------------------------------

_NUM_RE = re.compile(r"-?(?:\d+\.\d+|\d+)")
_ID_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
_CHAR_DATA_RE = re.compile(r"MykolaCharacterData\s*=\s*\{")


def _tokenize_lua_value(text: str) -> list[tuple[str, Any]]:
    tokens: list[tuple[str, Any]] = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch in " \t\r\n":
            i += 1
        elif ch == "-" and text[i:i + 2] == "--":
            end = text.find("\n", i + 2)
            i = n if end == -1 else end + 1
        elif ch in "{}[]=,":
            tokens.append((ch, ch))
            i += 1
        elif ch in ('"', "'"):
            q = ch
            i += 1
            buf = []
            while i < n:
                c = text[i]
                if c == "\\":
                    i += 1
                    if i < n:
                        esc = text[i]
                        mapping = {"n": "\n", "r": "\r", "t": "\t", "\\": "\\", '"': '"', "'": "'"}
                        buf.append(mapping.get(esc, esc))
                        i += 1
                elif c == q:
                    i += 1
                    break
                else:
                    buf.append(c)
                    i += 1
            tokens.append(("STR", "".join(buf)))
        else:
            m = _NUM_RE.match(text, i)
            if m:
                raw = m.group(0)
                val: Any = float(raw) if "." in raw else int(raw)
                tokens.append(("NUM", val))
                i = m.end()
            else:
                m_id = _ID_RE.match(text, i)
                if m_id:
                    tokens.append(("ID", m_id.group(0)))
                    i = m_id.end()
                else:
                    i += 1
    return tokens


def parse_lua_table(text: str, start_brace_pos: int | None = None) -> Any:
    if start_brace_pos is not None:
        text = text[start_brace_pos:]
    tokens = _tokenize_lua_value(text)
    pos = 0

    def parse_val() -> Any:
        nonlocal pos
        if pos >= len(tokens):
            return None
        kind, val = tokens[pos]
        if kind in ("STR", "NUM"):
            pos += 1
            return val
        if kind == "ID":
            pos += 1
            if val == "true":
                return True
            if val == "false":
                return False
            if val == "nil":
                return None
            # Dotted/indexed identifier expression (e.g. ns.SKILL.COOKING) -> return symbol string
            parts = [val]
            while pos + 1 < len(tokens) and tokens[pos][0] in (".",):
                pos += 2
            return ".".join(parts)
        if kind == "{":
            return parse_table()
        pos += 1
        return None

    def parse_table() -> Any:
        nonlocal pos
        pos += 1  # consume '{'
        is_dict = False
        entries: list[tuple[Any, Any]] = []
        seq: list[Any] = []

        while pos < len(tokens):
            kind, _ = tokens[pos]
            if kind == "}":
                pos += 1
                break
            if kind == ",":
                pos += 1
                continue

            if kind == "[":
                is_dict = True
                pos += 1  # '['
                k = parse_val()
                if pos < len(tokens) and tokens[pos][0] == "]":
                    pos += 1
                if pos < len(tokens) and tokens[pos][0] == "=":
                    pos += 1
                v = parse_val()
                entries.append((k, v))
            elif (
                kind == "ID"
                and pos + 1 < len(tokens)
                and tokens[pos + 1][0] == "="
            ):
                is_dict = True
                k = tokens[pos][1]
                pos += 2  # ID, '='
                v = parse_val()
                entries.append((k, v))
            else:
                v = parse_val()
                seq.append(v)

        if is_dict:
            d: dict[Any, Any] = {}
            for k, v in entries:
                d[k] = v
            return d
        return seq

    return parse_val()


def find_newest_save() -> Path | None:
    if not DEFAULT_WTF_ACCOUNT.exists():
        return None
    candidates: list[tuple[float, Path]] = []
    for root, _, files in os.walk(DEFAULT_WTF_ACCOUNT):
        if "MykolaCompanion.lua" in files:
            p = Path(root) / "MykolaCompanion.lua"
            # Skip account-wide SavedVariables (MykolaAccountData only, no per-char data)
            try:
                head = p.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                continue
            if not _CHAR_DATA_RE.search(head):
                continue
            candidates.append((p.stat().st_mtime, p))
    if not candidates:
        return None
    candidates.sort(key=lambda x: x[0], reverse=True)
    return candidates[0][1]


def load_character_data() -> tuple[dict[str, Any], Path | None]:
    save_path = find_newest_save()
    if not save_path:
        return {}, None
    text = save_path.read_text(encoding="utf-8", errors="ignore")
    m = re.search(r"MykolaCharacterData\s*=\s*\{", text)
    if not m:
        return {}, save_path
    data = parse_lua_table(text, m.end() - 1)
    return (data if isinstance(data, dict) else {}), save_path


def fmt_copper(copper: int | float) -> str:
    c = int(copper or 0)
    if c <= 0:
        return "0с"
    g, rem = divmod(c, 10000)
    s, c_rem = divmod(rem, 100)
    parts = []
    if g:
        parts.append(f"{g}з")
    if s or (g and c_rem):
        parts.append(f"{s}с")
    if c_rem and not g:
        parts.append(f"{c_rem}м")
    return " ".join(parts)


# ---------------------------------------------------------------------------
# Subcommand: status
# ---------------------------------------------------------------------------

def cmd_status(_args: argparse.Namespace) -> int:
    data, save_path = load_character_data()
    if not save_path:
        print(f"[ПОМИЛКА] Файл SavedVariables MykolaCompanion.lua не знайдено у {DEFAULT_WTF_ACCOUNT}")
        return 1

    ts = int(data.get("timestamp") or 0)
    ts_str = datetime.datetime.fromtimestamp(ts).strftime("%Y-%m-%d %H:%M:%S") if ts else "невідомо"
    xp = int(data.get("xp") or 0)
    xp_max = int(data.get("xpMax") or 0)
    xp_pct = f"{(xp / xp_max) * 100:.1f}%" if xp_max > 0 else "н/д"

    print(f"=== СТАТУС ПЕРСОНАЖА ({save_path.parent.parent.name}) ===")
    print(f"Персонаж : {data.get('name', '?')} ({data.get('race', '?')} {data.get('class', '?')}, {data.get('faction', '?')})")
    print(f"Рівень   : {data.get('level', '?')}  |  XP: {xp}/{xp_max} ({xp_pct})")
    print(f"Локація  : {data.get('zone', '?')} / {data.get('subZone', '?')} [{data.get('coordX', 0)}, {data.get('coordY', 0)}]")
    print(f"Голда    : {fmt_copper(data.get('gold', 0))}  |  Камінь: {data.get('hearthstone', 'н/д')}")
    print(f"Оновлено : {ts_str}")

    # Professions (merge profByLine and skills so logout partial saves never drop profs)
    merged_profs: dict[int, dict[str, Any]] = {}
    prof_by_line = data.get("profByLine") or {}
    if isinstance(prof_by_line, dict):
        for k, v in prof_by_line.items():
            if isinstance(v, dict):
                merged_profs[int(k)] = v
    skills_tbl = data.get("skills") or {}
    if isinstance(skills_tbl, dict):
        for sname, v in skills_tbl.items():
            if isinstance(v, dict) and v.get("line") and int(v["line"]) not in merged_profs:
                merged_profs[int(v["line"])] = {"name": sname, "rank": v.get("rank", 0), "max": v.get("max", 0)}
    if merged_profs:
        profs = ", ".join(
            f"{v.get('name', k)}: {v.get('rank', 0)}/{v.get('max', 0)}"
            for k, v in merged_profs.items()
        )
        print(f"Професії : {profs}")
    else:
        cr = data.get("cookingRank", 0)
        cm = data.get("cookingMax", 0)
        print(f"Професії : Кулінарія {cr}/{cm} (повні професії оновляться після /reload у грі)")

    # Talents
    talents = data.get("talents") or {}
    if isinstance(talents, dict) and talents.get("tabs"):
        tabs_str = " / ".join(f"{t.get('name')} ({t.get('points', 0)})" for t in talents["tabs"])
        code = talents.get("wowheadCode") or ""
        spec = talents.get("specGroup")
        spec_tag = f" [Спек {spec}]" if spec else ""
        code_tag = f" | {code}" if code else ""
        print(f"Таланти{spec_tag:8s}: {tabs_str}{code_tag}")
    tb_cfg = data.get("talentBuilds") or {}
    if isinstance(tb_cfg, dict) and isinstance(tb_cfg.get("selectedBySpec"), dict):
        sel_pairs = ", ".join(f"Спек {k}: {v}" for k, v in tb_cfg["selectedBySpec"].items())
        if sel_pairs:
            print(f"Білд-план: {sel_pairs}")
    bis_sum = data.get("bisSummary") or {}
    if isinstance(bis_sum, dict) and bis_sum.get("specKey"):
        print(
            f"Пре-BiS  : {bis_sum.get('specKey')} — {bis_sum.get('bisOwnedSlots', 0)}/{bis_sum.get('totalSlots', 16)} "
            f"(+{bis_sum.get('altOwnedSlots', 0)} альт-слотів)"
        )

    # Gear summary
    gear = data.get("gear") or []
    if gear:
        print(f"Шмот ({len(gear)} слотів):")
        for g in gear:
            ench = f" [ench:{g['enchantID']}]" if g.get("enchantID") else ""
            print(f"  {g.get('slotName', '?'):9s}: [{g.get('id')}] {g.get('name')} (iLvl {g.get('iLvl', 0)}){ench}")

    # Bags & Bank summary
    bags = data.get("bagItems") or []
    bank = data.get("bankItems") or []
    print(f"Інвентар : у сумках {len(bags)} слотів  |  у банку (кеш) {len(bank)} слотів")

    # Outdated Action Bar Spells (if any)
    outdated_bars = data.get("outdatedBarSpells") or []
    if outdated_bars:
        summary = ", ".join(
            f"{b.get('name', '?')} [{b.get('bar', '?')} #{b.get('slotInBar', b.get('slot', 0))}: R{b.get('currentRank', 0)}->R{b.get('maxRank', 0)}]"
            for b in outdated_bars[:6] if isinstance(b, dict)
        )
        extra_n = f" (+{len(outdated_bars) - 6})" if len(outdated_bars) > 6 else ""
        print(f"Панелі   : {len(outdated_bars)} застарілих скілів -> {summary}{extra_n}")

    # Active quests (WoW Forever quest log cap is 40, not Classic 20!)
    quests = data.get("activeQuests") or []
    ready = [q for q in quests if isinstance(q, dict) and q.get("isComplete")]
    print(f"Квести   : активних {len(quests)}/40 (ліміт Forever: 40), готових до здачі: {len(ready)}")
    for q in ready:
        print(f"  [ГОТОВ] [{q.get('id')}] {q.get('title')} (lvl {q.get('questLevel', 0)})")
    for q in quests:
        if isinstance(q, dict) and not q.get("isComplete"):
            print(f"  [ .... ] [{q.get('id')}] {q.get('title')} (lvl {q.get('questLevel', 0)})")

    return 0


# ---------------------------------------------------------------------------
# Subcommand: find (fast search across SavedVariables + --flights)
# ---------------------------------------------------------------------------

def _normalize_flight_key(text: str) -> str:
    return re.sub(r"[^a-z0-9а-яёіїєґ]+", " ", text.lower()).strip()


def _load_route_flight_nodes() -> dict[int, dict[str, Any]]:
    route_path = ADDON_DIR / "Data" / "QuestRouteDB.lua"
    if not route_path.exists():
        return {}
    try:
        txt = route_path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return {}
    m = re.search(r"ns\.ROUTE_FLIGHT_NODES\s*=\s*\{", txt)
    if not m:
        return {}
    tbl = parse_lua_table(txt, m.end() - 1)
    if not isinstance(tbl, dict):
        return {}
    return {int(k): v for k, v in tbl.items() if isinstance(k, int) and isinstance(v, dict)}


def _collect_known_flights(data: dict[str, Any]) -> list[dict[str, Any]]:
    known_ids = {
        int(k)
        for k, v in (data.get("knownFlightIDs") or {}).items()
        if v and str(k).isdigit()
    }
    known_names = {
        str(k).strip().lower()
        for k, v in (data.get("knownFlights") or {}).items()
        if v
    }
    fac_raw = str(data.get("faction") or "")
    my_fac = "H" if fac_raw == "Horde" else ("A" if fac_raw == "Alliance" else None)
    player_class = str(data.get("class") or "").upper()
    route_nodes = _load_route_flight_nodes()

    resolved: list[dict[str, Any]] = []
    seen_ids: set[int] = set()

    if route_nodes:
        for nid, node in route_nodes.items():
            if my_fac and node.get("fac") not in (my_fac, "B") and nid not in known_ids:
                continue
            cls = node.get("cls")
            if cls and cls != player_class and nid not in known_ids:
                continue

            matched = nid in known_ids
            en = str(node.get("en") or "")
            ru = str(node.get("ru") or "")
            if not matched and known_names:
                en_base = en.split(",", 1)[0]
                ru_base = ru.split(",", 1)[0]
                candidates = {
                    _normalize_flight_key(en),
                    _normalize_flight_key(en_base),
                    _normalize_flight_key(ru),
                    _normalize_flight_key(ru_base),
                    _normalize_flight_key(ru.replace("р", "")),
                    _normalize_flight_key(ru_base.replace("р", "")),
                }
                matched = any(c and c in known_names for c in candidates)

            if matched:
                resolved.append({
                    "id": nid,
                    "en": en,
                    "ru": ru,
                    "cont": int(node.get("cont", -1)),
                    "map": int(node.get("map", 0)),
                })
                seen_ids.add(nid)

        for nid in sorted(known_ids - seen_ids):
            resolved.append({
                "id": nid,
                "en": f"Flight #{nid}",
                "ru": "",
                "cont": -1,
                "map": 0,
            })
    else:
        for nid in sorted(known_ids):
            resolved.append({
                "id": nid,
                "en": f"Flight #{nid}",
                "ru": "",
                "cont": -1,
                "map": 0,
            })
        if not resolved and known_names:
            for k in sorted(known_names):
                resolved.append({
                    "id": None,
                    "en": k,
                    "ru": "",
                    "cont": -1,
                    "map": 0,
                })

    resolved.sort(key=lambda item: (item["cont"], item["en"].lower()))
    return resolved


def cmd_find(args: argparse.Namespace) -> int:
    data, save_path = load_character_data()
    if not save_path:
        print(f"[ПОМИЛКА] Файл SavedVariables MykolaCompanion.lua не знайдено у {DEFAULT_WTF_ACCOUNT}")
        return 1

    q = (getattr(args, "query", "") or "").strip()
    show_flights = bool(getattr(args, "flights", False))
    if not q and not show_flights:
        print("Вкажи ID/назву для пошуку або прапорець --flights.")
        return 1

    cont_labels = {0: "Східні Королівства", 1: "Калімдор"}

    if show_flights:
        flights = _collect_known_flights(data)
        if q:
            ql = q.lower()
            qid = int(q) if q.isdigit() else None
            flights = [
                f for f in flights
                if (qid is not None and f["id"] == qid)
                or (ql in f["en"].lower())
                or (ql in f["ru"].lower())
            ]
        filt_note = f' (фільтр: "{q}")' if q else ""
        print(f"=== ВІДКРИТІ ПЕРЕЛЬОТИ ({data.get('name', '?')}, {data.get('faction', '?')}): {len(flights)}{filt_note} ===")
        if not flights:
            print("  (нічого не знайдено)")
            return 0
        groups: dict[int, list[dict[str, Any]]] = {}
        for f in flights:
            key = f["cont"] if f["cont"] in cont_labels else -1
            groups.setdefault(key, []).append(f)
        for cont_key in (0, 1, -1):
            items = groups.get(cont_key)
            if not items:
                continue
            label = cont_labels.get(cont_key, "Інші")
            print(f"\n[{label}] ({len(items)}):")
            for f in items:
                ru_part = f" — {f['ru']}" if f["ru"] else ""
                if f["id"] is not None:
                    print(f"  [{f['id']}] {f['en']}{ru_part}")
                else:
                    print(f"  {f['en']}{ru_part}")
        return 0

    q_lower = q.lower()
    q_id = int(q) if q.isdigit() else None
    ts = int(data.get("timestamp") or 0)
    ts_str = datetime.datetime.fromtimestamp(ts).strftime("%Y-%m-%d %H:%M:%S") if ts else "невідомо"
    print(f"=== ПОШУК У SAVEDVARIABLES ({data.get('name', '?')} / {save_path.parent.parent.name}, оновлено {ts_str}) ===")
    print(f'Запит: "{q}"')

    # 1. Bags & Bank (bagItems, bankItems)
    inv_agg: dict[tuple[str, int, str], dict[str, int]] = {}
    for loc_tag, src_list in (("СУМКА", data.get("bagItems") or []), ("БАНК", data.get("bankItems") or [])):
        for it in src_list:
            if not isinstance(it, dict):
                continue
            iid = int(it.get("id") or 0)
            iname = str(it.get("name") or "")
            if (q_id is not None and iid == q_id) or (q_lower in iname.lower()):
                cnt = int(it.get("count") or 1)
                k = (loc_tag, iid, iname)
                rec = inv_agg.get(k)
                if rec:
                    rec["count"] += cnt
                    rec["stacks"] += 1
                else:
                    inv_agg[k] = {"count": cnt, "stacks": 1}
    inv_hits = sorted(inv_agg.items(), key=lambda kv: (0 if kv[0][0] == "СУМКА" else 1, kv[0][2].lower(), kv[0][1]))

    # 2. Equipped Gear (gear)
    gear_hits: list[dict[str, Any]] = []
    for g in (data.get("gear") or []):
        if not isinstance(g, dict):
            continue
        gid = int(g.get("id") or 0)
        gname = str(g.get("name") or "")
        slot_name = str(g.get("slotName") or "")
        if (q_id is not None and gid == q_id) or (q_lower in gname.lower()) or (q_lower in slot_name.lower()):
            gear_hits.append(g)

    # 3. Active Quests (activeQuests)
    quest_hits: list[dict[str, Any]] = []
    for aq in (data.get("activeQuests") or []):
        if not isinstance(aq, dict):
            continue
        qid = int(aq.get("id") or 0)
        title = str(aq.get("title") or "")
        if (q_id is not None and qid == q_id) or (q_lower in title.lower()):
            quest_hits.append(aq)

    # 4. Known Flights (knownFlights + knownFlightIDs)
    resolved_flights = _collect_known_flights(data)
    flight_hits = [
        f for f in resolved_flights
        if (q_id is not None and f["id"] == q_id)
        or (q_lower in f["en"].lower())
        or (q_lower in f["ru"].lower())
    ]
    raw_flight_hits: list[str] = []
    if not flight_hits and q_id is None:
        raw_kf = data.get("knownFlights") or {}
        if isinstance(raw_kf, dict):
            raw_flight_hits = sorted(str(k) for k, v in raw_kf.items() if v and q_lower in str(k).lower())[:10]

    # 5. Reputations (reputations)
    rep_hits: list[dict[str, Any]] = []
    for r in (data.get("reputations") or []):
        if not isinstance(r, dict):
            continue
        rid = int(r.get("id") or 0)
        rname = str(r.get("name") or "")
        standing = str(r.get("standing") or "")
        if (q_id is not None and rid == q_id) or (q_lower in rname.lower()) or (q_lower in standing.lower()):
            rep_hits.append(r)

    total_hits = len(inv_hits) + len(gear_hits) + len(quest_hits) + len(flight_hits) + len(raw_flight_hits) + len(rep_hits)
    if total_hits == 0:
        print(f'\nНічого не знайдено у SavedVariables за запитом: "{q}"')
        return 0

    if inv_hits:
        total_qty = sum(rec["count"] for _, rec in inv_hits)
        print(f"\nСумки та Банк ({len(inv_hits)} поз., разом {total_qty} шт.):")
        for (loc_tag, iid, iname), rec in inv_hits:
            stack_note = f" ({rec['stacks']} стак.)" if rec["stacks"] > 1 else ""
            print(f"  [{loc_tag}] [{iid}] {iname} x{rec['count']}{stack_note}")

    if gear_hits:
        print(f"\nНадітий шмот ({len(gear_hits)}):")
        for g in gear_hits:
            ench = f" [ench:{g['enchantID']}]" if g.get("enchantID") else ""
            gname = str(g.get("name") or "")
            name_part = f" {gname}" if gname else ""
            print(f"  [НАДІТО] {g.get('slotName', '?')}: [{g.get('id')}]{name_part} (iLvl {g.get('iLvl', 0)}){ench}")

    if quest_hits:
        print(f"\nАктивні квести ({len(quest_hits)}):")
        for aq in quest_hits:
            status = "ГОТОВ" if aq.get("isComplete") else "У ПРОЦЕСІ"
            print(f"  [{status}] [{aq.get('id')}] {aq.get('title', '?')} (lvl {aq.get('questLevel', 0)})")

    if flight_hits or raw_flight_hits:
        f_total = len(flight_hits) + len(raw_flight_hits)
        print(f"\nВідкриті перельоти ({f_total}):")
        for f in flight_hits:
            parts = []
            if f["id"] is not None:
                parts.append(f"[{f['id']}]")
            parts.append(f["en"])
            if f["ru"]:
                parts.append(f"— {f['ru']}")
            cont_name = cont_labels.get(f["cont"])
            cont_part = f" ({cont_name})" if cont_name else ""
            print(f"  [ПЕРЕЛІТ] {' '.join(parts)}{cont_part}")
        for raw_name in raw_flight_hits:
            print(f"  [ПЕРЕЛІТ] {raw_name}")

    if rep_hits:
        print(f"\nРепутації ({len(rep_hits)}):")
        for r in rep_hits:
            print(
                f"  [РЕПУТАЦІЯ] [{r.get('id', '?')}] {r.get('name', '?')}: "
                f"{r.get('standing', '?')} ({r.get('value', 0)}/{r.get('max', 0)})"
            )

    return 0


# ---------------------------------------------------------------------------
# Subcommand: audit (mirrors Core/Classifier.lua rules from Data/*.lua)
# ---------------------------------------------------------------------------

def _load_addon_dbs() -> dict[str, dict[Any, Any]]:
    cook_txt = (ADDON_DIR / "Data" / "CookingDB.lua").read_text(encoding="utf-8")
    prof_txt = (ADDON_DIR / "Data" / "ProfessionsDB.lua").read_text(encoding="utf-8")
    rec_path = ADDON_DIR / "Data" / "RecipesDB.lua"
    rec_txt = rec_path.read_text(encoding="utf-8") if rec_path.exists() else ""
    q_path = ADDON_DIR / "Data" / "QuestItemsDB.lua"
    q_txt = q_path.read_text(encoding="utf-8") if q_path.exists() else ""
    wc_path = ADDON_DIR / "Data" / "WaylaidCratesDB.lua"
    wc_txt = wc_path.read_text(encoding="utf-8") if wc_path.exists() else ""
    fi_path = ADDON_DIR / "Data" / "ForeverItemsDB.lua"
    fi_txt = fi_path.read_text(encoding="utf-8") if fi_path.exists() else ""
    combined = cook_txt + "\n" + prof_txt + "\n" + rec_txt + "\n" + q_txt

    def extract(var: str) -> dict[Any, Any]:
        m = re.search(rf"ns\.{var}\s*=\s*\{{", combined)
        if not m:
            return {}
        tbl = parse_lua_table(combined, m.end() - 1)
        return tbl if isinstance(tbl, dict) else {}

    waylaid_ids: set[int] = set()
    if wc_txt:
        m_wc = re.search(r"ns\.WAYLAID_CRATES\s*=\s*\{", wc_txt)
        if m_wc:
            wc_tbl = parse_lua_table(wc_txt, m_wc.end() - 1)
            if isinstance(wc_tbl, list):
                for entry in wc_tbl:
                    if isinstance(entry, dict) and isinstance(entry.get("id"), int):
                        waylaid_ids.add(entry["id"])

    forever_protected: set[int] = set()
    if fi_txt:
        m_fi = re.search(r"ns\.FOREVER_ITEMS\s*=\s*\{", fi_txt)
        if m_fi:
            fi_tbl = parse_lua_table(fi_txt, m_fi.end() - 1)
            if isinstance(fi_tbl, dict):
                for fid, meta in fi_tbl.items():
                    if isinstance(fid, int) and isinstance(meta, dict) and meta.get("protect") and meta.get("kind") != "STARTER":
                        forever_protected.add(fid)

    return {
        "COOKING_DB": extract("COOKING_DB"),
        "VENDOR_SPICES": extract("VENDOR_SPICES"),
        "VENDOR_FILLERS": extract("VENDOR_FILLERS"),
        "ORE_TO_BARS": extract("ORE_TO_BARS"),
        "REAGENT_SKILLS": extract("REAGENT_SKILLS"),
        "LIBRARY_BOOKS": extract("LIBRARY_BOOKS"),
        "QUEST_PROTECTED": extract("QUEST_PROTECTED"),
        "ENCHANTING_DB": extract("ENCHANTING_DB"),
        "TAILORING_CLOTH_DB": extract("TAILORING_CLOTH_DB"),
        "PROTECTED_CRAFT_MATS": extract("PROTECTED_CRAFT_MATS"),
        "ALWAYS_AUCTION_DB": extract("ALWAYS_AUCTION_DB"),
        "FOOD_EFFECTS": extract("FOOD_EFFECTS"),
        "QUEST_ITEM_LINKS": extract("QUEST_ITEM_LINKS"),
        "QUEST_META": extract("QUEST_META"),
        "WAYLAID_CRATES": waylaid_ids,
        "FOREVER_PROTECTED": forever_protected,
    }


def _load_locale_table(filename: str, lang_key: str) -> dict[str, str]:
    path = ADDON_DIR / "Locale" / filename
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8")
    m = re.search(rf"ns\.Locales\.{re.escape(lang_key)}\s*=\s*\{{", text)
    if not m:
        return {}
    tbl = parse_lua_table(text, m.end() - 1)
    if not isinstance(tbl, dict):
        return {}
    return {str(k): str(v) for k, v in tbl.items()}


def _loc(loc_tbl: dict[str, str], key: str, *args: Any) -> str:
    tmpl = loc_tbl.get(key, key)
    if args:
        try:
            return tmpl % args
        except (TypeError, ValueError):
            return tmpl
    return tmpl


def _resolve_db_text(
    loc_tbl: dict[str, str],
    entry: dict[str, Any],
    key_field: str,
    arg_field: str | None = None,
    fallback_key: str | None = None,
    *fallback_args: Any,
) -> str:
    k = entry.get(key_field)
    if k:
        arg = entry.get(arg_field) if arg_field else None
        return _loc(loc_tbl, str(k), arg) if arg is not None else _loc(loc_tbl, str(k))
    if entry.get("reason"):
        return str(entry["reason"])
    if fallback_key:
        return _loc(loc_tbl, fallback_key, *fallback_args)
    return ""


def _eval_skillup_offline(item_id: int, dbs: dict[str, Any], ranks: dict[int, int]) -> tuple[int, int, int, int]:
    """Return (diff, best_line, next_learn, max_grey) matching Core/ProfessionEngine.lua."""
    if item_id in dbs.get("VENDOR_FILLERS", {}):
        return 0, 0, 0, 0
    prof_map = dbs.get("REAGENT_SKILLS", {}).get(item_id)
    if not isinstance(prof_map, dict):
        return 0, 0, 0, 0

    prio = {0: 0, 4: 1, 1: 2, 2: 3, 3: 4}
    best = (0, 0, 0, 0)  # (diff, line, next_learn, max_grey)

    def eval_runs(line_id: int, runs: list[int], rank: int) -> None:
        nonlocal best
        if not isinstance(runs, list) or len(runs) < 5 or rank <= 0 or rank >= 300:
            return
        max_g = int(runs[1])
        if rank >= max_g:
            return
        diff, next_l = 0, 0
        for i in range(2, len(runs) - 2, 3):
            s, e, c = int(runs[i]), int(runs[i + 1]), int(runs[i + 2])
            if s <= rank <= e:
                diff = c
                break
        if diff == 0:
            starts = [int(runs[i]) for i in range(2, len(runs) - 2, 3) if int(runs[i]) > rank and int(runs[i]) <= 300]
            if starts:
                diff = 4
                next_l = min(starts)
        if prio[diff] > prio[best[0]] or (prio[diff] == prio[best[0]] and max_g > best[3]):
            best = (diff, line_id, next_l, max_g)

    for line_id, runs in prof_map.items():
        if isinstance(line_id, int):
            eval_runs(line_id, runs, ranks.get(line_id, 0))

    bars = dbs.get("ORE_TO_BARS", {}).get(item_id)
    if isinstance(bars, list) and ranks.get(186, 0) > 0:
        for bar_id in bars:
            bar_map = dbs.get("REAGENT_SKILLS", {}).get(bar_id)
            if isinstance(bar_map, dict):
                for target_line in (164, 202):
                    if target_line in bar_map:
                        eval_runs(target_line, bar_map[target_line], ranks.get(target_line, 0))
    return best


def _eval_quest_offline(
    item_id: int,
    item_name: str,
    dbs: dict[str, Any],
    done_q: set[int],
    active_q: set[int],
    my_fac: str | None,
    loc: dict[str, str],
) -> tuple[str | None, str]:
    if item_id in (22115, 21986, 22056, 22049, 22050, 22051, 22052, 22057, 22014, 21984, 22046, 22047, 22048, 17333, 22754, 17191, 19931, 10589):
        return None, ""
    if item_id in dbs.get("FOOD_EFFECTS", {}) or item_id in dbs.get("VENDOR_FILLERS", {}):
        return None, ""
    low = item_name.lower()
    if "ключ" in low or re.search(r"\bkeys?\b", low):
        return None, ""
    raw = dbs.get("QUEST_ITEM_LINKS", {}).get(item_id)
    if not raw:
        return None, ""
    qids = [raw] if isinstance(raw, int) else [int(x) for x in raw if isinstance(x, int)]
    qmeta = dbs.get("QUEST_META", {})
    done_list: list[tuple[int, dict[str, Any]]] = []
    open_list: list[tuple[int, dict[str, Any]]] = []
    for qid in qids:
        qm = qmeta.get(qid) if isinstance(qmeta.get(qid), dict) else {}
        fac = qm.get("fac")
        if my_fac and fac and fac != my_fac:
            continue
        if qm.get("rep") or qid in active_q:
            return None, ""
        if qid in done_q:
            done_list.append((qid, qm))
        else:
            open_list.append((qid, qm))
    if done_list and not open_list:
        qid, qm = done_list[0]
        title = qm.get("ru") or qm.get("en") or f"#{qid}"
        return "TAILS", _loc(loc, "REASON_QUEST_TAIL", title, qid)
    if open_list:
        qid, qm = open_list[0]
        title = qm.get("ru") or qm.get("en") or f"#{qid}"
        lvl = int(qm.get("lvl") or 0)
        if lvl > 0:
            return "TAILS", _loc(loc, "REASON_QUEST_FORGOTTEN_LVL", title, qid, lvl)
        return "TAILS", _loc(loc, "REASON_QUEST_FORGOTTEN", title, qid)
    return None, ""


_CLASS_TOP_FOOD_STATS: dict[str, set[str]] = {
    "PRIEST": {"healing", "spell", "feast"},
    "MAGE": {"spell", "feast"},
    "WARLOCK": {"spell", "feast"},
    "WARRIOR": {"attack", "strength", "stamina", "armor", "feast"},
    "ROGUE": {"attack", "agility", "feast"},
    "HUNTER": {"attack", "agility", "feast"},
    "DRUID": {"healing", "spell", "attack", "agility", "strength", "stamina", "armor", "feast"},
    "PALADIN": {"healing", "spell", "attack", "strength", "stamina", "armor", "feast"},
    "SHAMAN": {"healing", "spell", "attack", "strength", "agility", "feast"},
}


def _classify_offline(
    item_id: int,
    item_name: str,
    dbs: dict[str, Any],
    ranks: dict[int, int],
    done_q: set[int],
    active_q: set[int],
    my_fac: str | None,
    overrides: dict[Any, str],
    loc: dict[str, str],
    player_class: str = "",
    item_class_id: int | None = None,
    sell_price: int | None = None,
) -> tuple[str | None, str]:
    ovr = overrides.get(item_id) or overrides.get(str(item_id))
    if ovr in ("KEEP", "AUCTION", "VENDOR"):
        if ovr == "VENDOR" and (item_class_id == 12 or (sell_price is not None and sell_price <= 0)):
            return "KEEP", "Захист: квестовий або непродажний предмет (override VENDOR заблоковано)"
        return ovr, _loc(loc, "REASON_OVERRIDE")
    if item_id in dbs["LIBRARY_BOOKS"]:
        return "KEEP", _loc(loc, "REASON_BOOK")
    qp = dbs["QUEST_PROTECTED"].get(item_id)
    if isinstance(qp, dict) and qp.get("q") not in done_q:
        return "KEEP", _resolve_db_text(loc, qp, "rKey", "rArg")

    diff, line_id, next_l, max_g = _eval_skillup_offline(item_id, dbs, ranks)
    is_known_curated = (
        item_id in dbs["COOKING_DB"]
        or item_id in dbs["ENCHANTING_DB"]
        or item_id in dbs["TAILORING_CLOTH_DB"]
        or item_id in dbs["PROTECTED_CRAFT_MATS"]
        or item_id in dbs["ALWAYS_AUCTION_DB"]
    )
    if diff > 0 and is_known_curated:
        ench = dbs["ENCHANTING_DB"].get(item_id)
        if isinstance(ench, dict) and "vendorAfter" in ench and (ranks.get(333, 0) == 0 or ranks.get(333, 0) >= ench["vendorAfter"]):
            return "VENDOR", _resolve_db_text(loc, ench, "vendorKey")
        pname = _loc(loc, f"PROF_NAME_{line_id}")
        dtag = {3: "ОРАНЖ", 2: "ЖОВТ", 1: "ЗЕЛ", 4: f"з {next_l}"}.get(diff, "")
        return "KEEP", f"{pname}: [{dtag}] (до {max_g})"

    cook_rank = ranks.get(185, 0)
    ench_rank = ranks.get(333, 0)
    tail_rank = ranks.get(197, 0)
    fa_rank = ranks.get(129, 0)

    ench = dbs["ENCHANTING_DB"].get(item_id)
    if isinstance(ench, dict):
        if "vendorAfter" in ench:
            if ench_rank == 0 or ench_rank >= ench["vendorAfter"]:
                return "VENDOR", _resolve_db_text(loc, ench, "vendorKey")
            return "KEEP", _resolve_db_text(loc, ench, "keepKey")
        if ench.get("alwaysKeep") and ench_rank > 0:
            return "KEEP", _resolve_db_text(loc, ench, "tierKey")
        return "AUCTION", _loc(loc, "REASON_NO_ENCH") if ench_rank == 0 else _loc(loc, "REASON_ENCH_OLD", ench_rank)

    cloth = dbs["TAILORING_CLOTH_DB"].get(item_id)
    if isinstance(cloth, dict):
        cloth_label = _resolve_db_text(loc, cloth, "labelKey") or str(cloth.get("label", ""))
        if cloth.get("alwaysKeep") and (tail_rank > 0 or fa_rank > 0):
            return "KEEP", cloth_label
        return "AUCTION", _loc(loc, "REASON_OLD_CLOTH", cloth_label)

    if item_id in dbs["PROTECTED_CRAFT_MATS"]:
        lbl = _loc(loc, str(dbs["PROTECTED_CRAFT_MATS"][item_id]))
        return ("KEEP" if (tail_rank > 0 or ench_rank > 0) else "AUCTION"), lbl

    if item_id in dbs["VENDOR_SPICES"]:
        return "KEEP", _loc(loc, "REASON_SPICE_KEEP")

    cook = dbs["COOKING_DB"].get(item_id)
    if isinstance(cook, dict):
        max_grey = int(cook.get("maxGrey", 0) or 0)
        if cook.get("raidFood") and cook_rank > 0:
            return "KEEP", _resolve_db_text(loc, cook, "rKey", "rArg")
        # Mirror Core/Classifier.lua: protect 250+ cooking mats useful for player's class specs or group FEASTs
        if cook_rank > 0 and max_grey >= 250:
            effs = dbs.get("FOOD_EFFECTS", {}).get(item_id)
            if isinstance(effs, list):
                eff_set = {str(e).lower() for e in effs}
                want = _CLASS_TOP_FOOD_STATS.get(player_class.upper(), {"feast"})
                matched = sorted(eff_set & want)
                if matched:
                    base = _resolve_db_text(loc, cook, "rKey", "rArg", "REASON_COOK_AH")
                    return "KEEP", f"{base} [клас/feast: {', '.join(matched)}]"
        if cook.get("raidFood") or cook.get("alwaysAH"):
            return "AUCTION", _resolve_db_text(loc, cook, "rKey", "rArg", "REASON_COOK_AH")
        if cook_rank == 0:
            return "VENDOR", _loc(loc, "REASON_NO_COOK")
        if max_grey >= cook_rank:
            return "VENDOR", f"Макс. кулінарія ({cook_rank}), без спец-бонусу/захисту"
        return "VENDOR", _loc(loc, "REASON_COOK_OLD", max_grey)

    auc = dbs["ALWAYS_AUCTION_DB"].get(item_id)
    if isinstance(auc, dict):
        return "AUCTION", _resolve_db_text(loc, auc, "rKey", "rArg")

    if item_id in dbs.get("WAYLAID_CRATES", set()):
        return "KEEP", "Waylaid Crate (Merchant's Favor — не вендорити!)"

    if item_id in dbs.get("FOREVER_PROTECTED", set()):
        return None, ""

    if item_id not in dbs.get("REAGENT_SKILLS", {}):
        q_bucket, q_reason = _eval_quest_offline(item_id, item_name, dbs, done_q, active_q, my_fac, loc)
        if q_bucket:
            return q_bucket, q_reason

    return None, ""


def cmd_audit(_args: argparse.Namespace) -> int:
    data, save_path = load_character_data()
    if not save_path:
        print("[ПОМИЛКА] Файл SavedVariables MykolaCompanion.lua не знайдено.")
        return 1

    if not (ADDON_DIR / "Data" / "CookingDB.lua").exists():
        print(
            f"[ПОМИЛКА] Не знайдено аддон MykolaCompanion у {ADDONS_ROOT / 'MykolaCompanion'}.\n"
            f"  Встанови його через CurseForge App: {CURSEFORGE_URL}"
        )
        return 1

    dbs = _load_addon_dbs()
    loc = _load_locale_table("ukUA.lua", "uk")
    done_q = set(int(q) for q in (data.get("completedQuests") or []) if isinstance(q, int))
    active_q = set(int(q["id"]) for q in (data.get("activeQuests") or []) if isinstance(q, dict) and q.get("id"))
    fac_raw = str(data.get("faction") or "")
    my_fac = "H" if fac_raw == "Horde" else ("A" if fac_raw == "Alliance" else None)
    overrides = data.get("overrides") if isinstance(data.get("overrides"), dict) else {}

    ranks: dict[int, int] = {}
    prof_by_line = data.get("profByLine") or {}
    if isinstance(prof_by_line, dict):
        for k, v in prof_by_line.items():
            if isinstance(v, dict):
                ranks[int(k)] = int(v.get("rank") or 0)
    skills_tbl = data.get("skills") or {}
    if isinstance(skills_tbl, dict):
        for _sname, v in skills_tbl.items():
            if isinstance(v, dict) and v.get("line"):
                lid = int(v["line"])
                if lid not in ranks:
                    ranks[lid] = int(v.get("rank") or 0)
    if 185 not in ranks:
        ranks[185] = int(data.get("cookingRank") or 0)

    buckets: dict[str, list[str]] = {"VENDOR": [], "AUCTION": [], "KEEP": [], "TAILS": []}
    player_class = str(data.get("classFile") or data.get("class") or "")
    for loc_name, items in [("СУМКА", data.get("bagItems") or []), ("БАНК", data.get("bankItems") or [])]:
        for it in items:
            if not isinstance(it, dict) or "id" not in it:
                continue
            cid_raw = it.get("classID")
            sp_raw = it.get("sellPrice")
            b, reason = _classify_offline(
                int(it["id"]),
                str(it.get("name", "?")),
                dbs,
                ranks,
                done_q,
                active_q,
                my_fac,
                overrides,
                loc,
                player_class=player_class,
                item_class_id=int(cid_raw) if isinstance(cid_raw, int) else None,
                sell_price=int(sp_raw) if isinstance(sp_raw, int) else None,
            )
            if b:
                buckets[b].append(f"[{loc_name}] [{it['id']}] {it.get('name', '?')} x{it.get('count', 1)} — {reason}")

    print(f"=== АУДИТ ІНВЕНТАРЮ І БАНКУ ({data.get('name', '?')}, Кулінарія={ranks.get(185, 0)}) ===")
    for key, title in [("VENDOR", "ВЕНДОРУ"), ("AUCTION", "НА АУКЦІОН"), ("KEEP", "ЗАЛИШИТИ"), ("TAILS", "ХВОСТИ")]:
        print(f"\n[{title}] ({len(buckets[key])} поз.):")
        if not buckets[key]:
            print("  (порожньо)")
        for line in buckets[key]:
            print(" ", line)
    return 0


# ---------------------------------------------------------------------------
# Subcommand: lookup
# ---------------------------------------------------------------------------

def cmd_lookup(args: argparse.Namespace) -> int:
    q = args.query.strip()
    if not q:
        print("Вкажи ID або фрагмент назви для пошуку.")
        return 1

    q_lower = q.lower()
    if IS_CLI_COMPANION and not (ADDON_DIR / "MykolaCompanion.toc").exists():
        print(
            f"[УВАГА] Сусідній аддон MykolaCompanion не знайдено у {ADDONS_ROOT / 'MykolaCompanion'}. "
            f"Шукаю лише серед інших встановлених аддонів. Встановити: {CURSEFORGE_URL}"
        )
    targets: list[Path] = [
        ADDON_DIR / "Data" / "CookingDB.lua",
        ADDON_DIR / "Data" / "ProfessionsDB.lua",
        ADDON_DIR / "Data" / "RecipesDB.lua",
        ADDON_DIR / "Data" / "TalentBuildsDB.lua",
        ADDON_DIR / "Data" / "PreBisDB.lua",
        ADDON_DIR / "Data" / "ProfLevelingDB.lua",
        ADDON_DIR / "Data" / "ForeverItemsDB.lua",
        ADDON_DIR / "Data" / "QuestItemsDB.lua",
        ADDON_DIR / "Data" / "QuestRouteDB.lua",
        ADDON_DIR / "Data" / "WaylaidCratesDB.lua",
        ADDONS_ROOT / "Mealbook" / "Recipes_Forever.lua",
        ADDONS_ROOT / "SpokenQuestsAudioShared_ruRU" / "generated" / "title_table.lua",
        ADDONS_ROOT / "SpokenQuestsAudioShared_ruRU" / "generated" / "npc_name_lookups.lua",
        ADDONS_ROOT / "SpokenQuestsAudioShared_ruRU" / "generated" / "text_table.lua",
        ADDONS_ROOT / "DonData" / "Data" / "Quest_Texts.lua",
        ADDONS_ROOT / "DonData" / "Data" / "Extra_Quests.lua",
        ADDONS_ROOT / "DonData" / "Data" / "ATT_Quests.lua",
        ADDONS_ROOT / "DonData" / "Data" / "Spawns.lua",
    ]
    camelot_dir = ADDONS_ROOT / "WhatsTraining" / "Crafting" / "Recipes" / "Camelot"
    if camelot_dir.exists():
        targets.extend(sorted(camelot_dir.glob("*.lua")))
    fdj_dir = ADDONS_ROOT / "ForeverDungeonJournal"
    if fdj_dir.exists():
        targets.extend(sorted(fdj_dir.rglob("*.lua")))

    total_hits = 0
    for path in targets:
        if not path.exists():
            continue
        file_hits = []
        with path.open("r", encoding="utf-8", errors="ignore") as fp:
            for idx, line in enumerate(fp, 1):
                if q_lower in line.lower():
                    file_hits.append((idx, line.strip()[:160]))
                    if len(file_hits) >= 8:
                        break
        if file_hits:
            rel = path.relative_to(ADDONS_ROOT) if path.is_relative_to(ADDONS_ROOT) else path
            print(f"\n--- {rel} ---")
            for lno, snippet in file_hits:
                print(f"  L{lno}: {snippet}")
                total_hits += 1
    if total_hits == 0:
        print(f"Нічого не знайдено за запитом: {q}")
    return 0


# ---------------------------------------------------------------------------
# Subcommand: validate
# ---------------------------------------------------------------------------

def _strip_lua(code: str) -> str:
    out = []
    i = 0
    n = len(code)
    while i < n:
        ch = code[i]
        if code[i:i + 4] == "--[[":
            end = code.find("]]", i + 4)
            i = n if end == -1 else end + 2
            out.append(" ")
        elif code[i:i + 2] == "--":
            end = code.find("\n", i + 2)
            i = n if end == -1 else end
        elif ch in ('"', "'"):
            quote = ch
            i += 1
            while i < n:
                if code[i] == "\\":
                    i += 2
                elif code[i] == quote:
                    i += 1
                    break
                else:
                    i += 1
            out.append(" STR ")
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def cmd_validate(_args: argparse.Namespace) -> int:
    errors: list[str] = []

    # 1. Check AGENTS.md (committed) and optional local GEMINI.md (< 24,000 bytes)
    agents_path = WORKSPACE_DIR / "AGENTS.md"
    if not agents_path.exists():
        errors.append(f"Відсутній AGENTS.md у корені {WORKSPACE_DIR.name}/")
    else:
        print(f"[OK] AGENTS.md знайдено ({agents_path.stat().st_size} байт)")

    gemini_path = WORKSPACE_DIR / "GEMINI.md"
    if gemini_path.exists():
        gsize = gemini_path.stat().st_size
        if gsize >= 24000:
            errors.append(f"GEMINI.md перевищує ліміт 24 КБ ({gsize} байт)")
        else:
            print(f"[OK] GEMINI.md знайдено ({gsize} байт < 24000)")
    else:
        print("[SKIP] GEMINI.md відсутній (локальний файл користувача, не входить у реліз)")

    # 1b. CLI companion vs dev repo hygiene checks
    if IS_CLI_COMPANION:
        forbidden_files = [
            p.relative_to(WORKSPACE_DIR).as_posix()
            for p in sorted(WORKSPACE_DIR.rglob("*"))
            if p.is_file()
            and p.suffix.lower() in (".toc", ".lua")
            and "__pycache__" not in p.parts
            and ".git" not in p.parts
        ]
        if forbidden_files:
            errors.append(
                f"{WORKSPACE_DIR.name}/ містить заборонені .toc/.lua файли: {forbidden_files[:10]}"
            )
        else:
            print(f"[OK] {WORKSPACE_DIR.name} чистий (0 .toc / 0 .lua файлів — безпечно для WoW і CurseForge App)")

        if not (ADDON_DIR / "MykolaCompanion.toc").exists():
            errors.append(
                f"Не знайдено сусідній аддон {ADDONS_ROOT / 'MykolaCompanion'} "
                f"(встанови через CurseForge App: {CURSEFORGE_URL})"
            )
            print("\nВАЛІДАЦІЯ НЕ ПРОЙДЕНА:")
            for e in errors:
                print(f"  [ERROR] {e}")
            return 1
        print(f"[OK] Сусідній аддон знайдено: {ADDON_DIR}")
    else:
        cli_dir = WORKSPACE_DIR / "cli"
        for req_name in ("AGENTS.md", "README.md", "SKILL.md"):
            req_path = cli_dir / req_name
            if not req_path.exists():
                errors.append(f"Відсутній cli/{req_name} (потрібен для збірки MykolaCompanion-CLI ZIP)")
            elif req_name == "AGENTS.md" and req_path.stat().st_size >= 24000:
                errors.append(f"cli/AGENTS.md перевищує ліміт 24 КБ ({req_path.stat().st_size} байт)")
            else:
                print(f"[OK] cli/{req_name} знайдено ({req_path.stat().st_size} байт)")
        if cli_dir.exists():
            cli_forbidden = [
                p.relative_to(WORKSPACE_DIR).as_posix()
                for p in sorted(cli_dir.rglob("*"))
                if p.is_file() and p.suffix.lower() in (".toc", ".lua")
            ]
            if cli_forbidden:
                errors.append(f"cli/ містить заборонені .toc/.lua файли: {cli_forbidden[:10]}")
        # Secret hygiene checks in dev repo
        gi_path = WORKSPACE_DIR / ".gitignore"
        pm_path = WORKSPACE_DIR / ".pkgmeta"
        gi_txt = gi_path.read_text(encoding="utf-8", errors="replace") if gi_path.exists() else ""
        pm_txt = pm_path.read_text(encoding="utf-8", errors="replace") if pm_path.exists() else ""
        if ".curseforge_token" not in gi_txt:
            errors.append(".gitignore має містити .curseforge_token")
        if ".curseforge_token" not in pm_txt:
            errors.append(".pkgmeta має містити .curseforge_token")
        if (WORKSPACE_DIR / ".git").exists():
            proc = subprocess.run(
                ["git", "-C", str(WORKSPACE_DIR), "ls-files", ".curseforge_token", ".env"],
                capture_output=True,
                text=True,
                check=False,
            )
            tracked_secrets = [ln.strip() for ln in (proc.stdout or "").splitlines() if ln.strip()]
            if tracked_secrets:
                errors.append(f"Секретні файли відстежуються Git: {tracked_secrets}")

    # 2. Check .toc files exist, version matches Init.lua, and parse Lua syntax per file
    init_path = ADDON_DIR / "Init.lua"
    toc_ver = None
    init_ver = None
    if (ADDON_DIR / "MykolaCompanion.toc").exists():
        m_tv = re.search(
            r"^##\s*Version:\s*(.+)$",
            (ADDON_DIR / "MykolaCompanion.toc").read_text(encoding="utf-8", errors="replace"),
            re.MULTILINE,
        )
        toc_ver = m_tv.group(1).strip() if m_tv else None
    if init_path.exists():
        m_iv = re.search(
            r'ns\.VERSION\s*=\s*"([^"]+)"',
            init_path.read_text(encoding="utf-8", errors="replace"),
        )
        init_ver = m_iv.group(1).strip() if m_iv else None
    if toc_ver and init_ver and toc_ver != init_ver:
        errors.append(f"Розбіжність версії: MykolaCompanion.toc ({toc_ver}) != Init.lua ({init_ver})")
    elif toc_ver and init_ver:
        print(f"[OK] Версія синхронізована: {toc_ver} (TOC == Init.lua)")
    toc_path = ADDON_DIR / "MykolaCompanion.toc"
    if not toc_path.exists():
        errors.append("Відсутній MykolaCompanion.toc")
        lua_files: list[Path] = []
    else:
        toc_lines = toc_path.read_text(encoding="utf-8").splitlines()
        lua_files = []
        for raw in toc_lines:
            s = raw.strip()
            if not s or s.startswith("#"):
                continue
            rel = Path(*s.replace("\\", "/").split("/"))
            full = ADDON_DIR / rel
            if not full.exists():
                errors.append(f".toc посилається на неіснуючий файл: {s}")
            else:
                lua_files.append(full)
        print(f"[OK] MykolaCompanion.toc перевірено ({len(lua_files)} модулів)")

    for lf in lua_files:
        rel = lf.relative_to(ADDON_DIR)
        try:
            src = lf.read_text(encoding="utf-8")
        except UnicodeDecodeError as e:
            errors.append(f"{rel}: невалідне UTF-8 кодування ({e})")
            continue

        top_locals = sum(1 for ln in src.splitlines() if ln.startswith("local "))
        if top_locals >= 150:
            errors.append(f"{rel}: забагато top-level local ({top_locals}, ліміт Lua 5.1 = 200)")

        bad_glyphs = sorted({ch for ch in src if ord(ch) in (0x25b6, 0x25ba, 0x25bc, 0x25c0, 0x2605, 0x2713, 0x2715, 0x2794)})
        if bad_glyphs:
            errors.append(f"{rel}: знайдено символи поза шрифтом WoW FRIZQT: {bad_glyphs}")

        clean = _strip_lua(src)
        for o, c in (("{", "}"), ("(", ")"), ("[", "]")):
            if clean.count(o) != clean.count(c):
                errors.append(f"{rel}: незбалансовані дужки {o}{c} ({clean.count(o)} vs {clean.count(c)})")

        tokens = re.findall(r"\b[A-Za-z_][A-Za-z0-9_]*\b", clean)
        depth = 0
        for idx, tok in enumerate(tokens):
            if tok in ("function", "if", "do"):
                depth += 1
            elif tok == "end":
                depth -= 1
                if depth < 0:
                    errors.append(f"{rel}: зайвий 'end' біля токена #{idx}")
                    break
        if depth != 0:
            errors.append(f"{rel}: незакриті блоки function/if/do (глибина={depth})")

    if not errors:
        print(f"[OK] Синтаксис Lua, UTF-8 і ліміт локалів у всіх {len(lua_files)} файлах: ПРОВОДКА ЧИСТА!")

    # 3. Verify Reagent Safety Invariants
    dbs = _load_addon_dbs()
    cook_keys = set(dbs["COOKING_DB"].keys())
    protected_keys = (
        set(dbs["ENCHANTING_DB"].keys())
        | set(dbs["TAILORING_CLOTH_DB"].keys())
        | set(dbs["PROTECTED_CRAFT_MATS"].keys())
        | set(dbs["ALWAYS_AUCTION_DB"].keys())
    )
    overlap = protected_keys & cook_keys
    if overlap:
        errors.append(f"Перетин між COOKING_DB та захищеними профами: {overlap}")

    for eid, body in dbs["ENCHANTING_DB"].items():
        if isinstance(body, dict) and "vendorAfter" in body and eid != 247786:
            errors.append(f"Неочікуваний vendorAfter у ENCHANTING_DB[{eid}]")

    must_keep = [
        12184, 12202, 12203, 3712, 3404, 3730, 5471, 12223, 7974,
        13755, 13756, 13759, 13760, 13888, 13889, 13893, 18255, 20424, 21024, 249796,
    ]
    for cid in must_keep:
        entry = dbs["COOKING_DB"].get(cid)
        if not isinstance(entry, dict):
            errors.append(f"Відсутній критичний реагент кулінарії Forever: {cid}")
        elif not entry.get("raidFood"):
            errors.append(f"Критичний рейд-реагент {cid} не має raidFood = true: {entry}")
    raid_food_count = sum(
        1 for v in dbs["COOKING_DB"].values() if isinstance(v, dict) and v.get("raidFood")
    )

    actions_src = (ADDON_DIR / "Core" / "Actions.lua").read_text(encoding="utf-8")
    clf_src = (ADDON_DIR / "Core" / "Classifier.lua").read_text(encoding="utf-8")
    qeng_src = (ADDON_DIR / "Core" / "QuestEngine.lua").read_text(encoding="utf-8")
    if "BUYBACK_LIMIT" not in actions_src:
        errors.append("У Core/Actions.lua відсутній ліміт Buyback (12 слотів)")
    if "classID == 12" not in clf_src:
        errors.append("У Core/Classifier.lua відсутній захист квестових речей (classID == 12)")
    if "IsKeyItem" not in qeng_src or "qm.rep" not in qeng_src:
        errors.append("У Core/QuestEngine.lua відсутній захист ключів або повторюваних квестів")
    if len(dbs.get("QUEST_ITEM_LINKS", {})) < 2500 or len(dbs.get("QUEST_META", {})) < 2000:
        errors.append("Data/QuestItemsDB.lua неповна або не згенерована")

    # 4. Verify Locale parity (enUS / ukUA / ruRU) and DB localization keys
    loc_en = _load_locale_table("enUS.lua", "en")
    loc_uk = _load_locale_table("ukUA.lua", "uk")
    loc_ru = _load_locale_table("ruRU.lua", "ru")
    if not loc_en or not loc_uk or not loc_ru:
        errors.append("Не вдалося завантажити одну з локалізацій Locale/*.lua")
    else:
        en_keys = set(loc_en.keys())
        for lname, ltbl in (("ukUA.lua", loc_uk), ("ruRU.lua", loc_ru)):
            lkeys = set(ltbl.keys())
            missing = sorted(en_keys - lkeys)
            extra = sorted(lkeys - en_keys)
            if missing:
                errors.append(f"{lname}: відсутні ключі локалізації: {missing[:10]}")
            if extra:
                errors.append(f"{lname}: зайві ключі локалізації: {extra[:10]}")

        key_fields_by_db = [
            ("COOKING_DB", ("rKey",)),
            ("QUEST_PROTECTED", ("rKey",)),
            ("ENCHANTING_DB", ("tierKey", "keepKey", "vendorKey")),
            ("TAILORING_CLOTH_DB", ("labelKey",)),
            ("ALWAYS_AUCTION_DB", ("rKey",)),
        ]
        for db_name, fields in key_fields_by_db:
            for iid, body in dbs[db_name].items():
                if not isinstance(body, dict):
                    continue
                for f in fields:
                    k = body.get(f)
                    if k is not None and k not in loc_en:
                        errors.append(f"{db_name}[{iid}].{f}='{k}' відсутній у Locale/enUS.lua")
        for iid, k in dbs["PROTECTED_CRAFT_MATS"].items():
            if k not in loc_en:
                errors.append(f"PROTECTED_CRAFT_MATS[{iid}]='{k}' відсутній у Locale/enUS.lua")

    # 4b. Verify ForeverItemsDB exists & all locale keys exist
    fdb_path = ADDON_DIR / "Data" / "ForeverItemsDB.lua"
    fdb_count = 0
    if not fdb_path.exists():
        errors.append("Відсутній Data/ForeverItemsDB.lua")
    else:
        fdb_src = fdb_path.read_text(encoding="utf-8")
        m_fi = re.search(r"ns\.FOREVER_ITEMS\s*=\s*\{", fdb_src)
        fdb_tbl = parse_lua_table(fdb_src, m_fi.end() - 1) if m_fi else {}
        if not isinstance(fdb_tbl, dict) or len(fdb_tbl) < 100:
            errors.append("Data/ForeverItemsDB.lua неповна або не парситься")
        else:
            fdb_count = len(fdb_tbl)
            if loc_en:
                for iid, body in fdb_tbl.items():
                    if isinstance(body, dict) and body.get("key") and body["key"] not in loc_en:
                        errors.append(f"FOREVER_ITEMS[{iid}].key='{body['key']}' відсутній у Locale/enUS.lua")

    # 5. Verify Forever Talent Builds DB (all 9 classes, exact nodeIDs, maxRanks, sum == 51, splits & locale keys)
    tdb_path = ADDON_DIR / "Data" / "TalentBuildsDB.lua"
    tdb_count = 0
    if not tdb_path.exists():
        errors.append("Відсутній Data/TalentBuildsDB.lua")
    else:
        tdb_src = tdb_path.read_text(encoding="utf-8")
        m_nodes = re.search(r"ns\.FOREVER_CLASS_NODES\s*=\s*\{", tdb_src)
        m_builds = re.search(r"ns\.TALENT_BUILDS\s*=\s*\{", tdb_src)
        fcn = parse_lua_table(tdb_src, m_nodes.end() - 1) if m_nodes else {}
        tbd = parse_lua_table(tdb_src, m_builds.end() - 1) if m_builds else {}
        if not isinstance(fcn, dict) or not isinstance(tbd, dict):
            errors.append("Не вдалося розпарсити FOREVER_CLASS_NODES / TALENT_BUILDS")
        else:
            expected_classes = {"PRIEST", "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "SHAMAN", "MAGE", "WARLOCK", "DRUID"}
            missing_cls = sorted(expected_classes - set(fcn.keys()))
            if missing_cls:
                errors.append(f"TalentBuildsDB: відсутні класи у FOREVER_CLASS_NODES: {missing_cls}")
            for cls in sorted(expected_classes):
                c_info = fcn.get(cls) or {}
                c_trees = c_info.get("trees") or {}
                c_max = c_info.get("maxByNode") or {}
                node_to_tree = {}
                for ti in (1, 2, 3):
                    for nid in (c_trees.get(ti) or []):
                        node_to_tree[nid] = ti
                builds = tbd.get(cls) or []
                if len(builds) < 3:
                    errors.append(f"TALENT_BUILDS[{cls}]: замало білдів ({len(builds)})")
                for b in builds:
                    tdb_count += 1
                    bid = b.get("id", "?")
                    nodes_map = b.get("nodes") or {}
                    order_list = b.get("order") or []
                    tree_sums = {1: 0, 2: 0, 3: 0}
                    for nid, rk in nodes_map.items():
                        if nid not in node_to_tree:
                            errors.append(f"{bid}: невідомий nodeID {nid} для {cls}")
                        else:
                            mr = int(c_max.get(nid, 1))
                            if not (1 <= int(rk) <= mr):
                                errors.append(f"{bid}: невалідний ранг {rk} для nodeID {nid} (max={mr})")
                            tree_sums[node_to_tree[nid]] += int(rk)
                    tot = sum(tree_sums.values())
                    if tot != 51:
                        errors.append(f"{bid}: сума очок {tot} != 51")
                    calc_split = f"{tree_sums[1]}/{tree_sums[2]}/{tree_sums[3]}"
                    if b.get("split") != calc_split:
                        errors.append(f"{bid}: split '{b.get('split')}' != '{calc_split}'")
                    seen_order = {}
                    for st in order_list:
                        snid = st.get("node")
                        stgt = int(st.get("target", 0))
                        if snid not in nodes_map:
                            errors.append(f"{bid}: крок order посилається на відсутній nodeID {snid}")
                        else:
                            seen_order[snid] = max(seen_order.get(snid, 0), stgt)
                    if seen_order != {k: int(v) for k, v in nodes_map.items()}:
                        errors.append(f"{bid}: order кроки не збігаються з nodes")
                    if loc_en:
                        for lk in (b.get("titleKey"), b.get("summaryKey")):
                            if not lk or lk not in loc_en:
                                errors.append(f"{bid}: ключ локалі '{lk}' відсутній у Locale/enUS.lua")

    # 5b. Verify PreBisDB.lua (specs, item catalog, slots & locale keys)
    bis_path = ADDON_DIR / "Data" / "PreBisDB.lua"
    bis_item_count = 0
    bis_spec_count = 0
    if not bis_path.exists():
        errors.append("Відсутній Data/PreBisDB.lua")
    else:
        bis_src = bis_path.read_text(encoding="utf-8")
        m_specs = re.search(r"ns\.PREBIS_SPECS\s*=\s*\{", bis_src)
        m_items = re.search(r"ns\.PREBIS_ITEMS\s*=\s*\{", bis_src)
        m_lists = re.search(r"ns\.PREBIS_LISTS\s*=\s*\{", bis_src)
        m_p1    = re.search(r"ns\.PREBIS_PHASE1\s*=\s*\{", bis_src)
        m_slots = re.search(r"ns\.PREBIS_SLOT_ORDER\s*=\s*\{", bis_src)
        bis_specs = parse_lua_table(bis_src, m_specs.end() - 1) if m_specs else []
        bis_items = parse_lua_table(bis_src, m_items.end() - 1) if m_items else {}
        bis_lists = parse_lua_table(bis_src, m_lists.end() - 1) if m_lists else {}
        bis_p1    = parse_lua_table(bis_src, m_p1.end() - 1) if m_p1 else {}
        bis_slots = parse_lua_table(bis_src, m_slots.end() - 1) if m_slots else []
        if not isinstance(bis_specs, list) or len(bis_specs) < 22 or not isinstance(bis_items, dict) or not isinstance(bis_lists, dict) or not isinstance(bis_p1, dict):
            errors.append("Data/PreBisDB.lua неповна або не парситься")
        else:
            bis_spec_count = len(bis_specs)
            bis_item_count = len(bis_items)
            if loc_en:
                for sk in bis_slots:
                    if f"BIS_SLOT_{sk}" not in loc_en:
                        errors.append(f"PreBisDB: відсутній ключ слота BIS_SLOT_{sk}")
            for sp in bis_specs:
                sk_name = sp.get("key")
                tk = sp.get("titleKey")
                if loc_en and (not tk or tk not in loc_en):
                    errors.append(f"PreBisDB[{sk_name}]: відсутній ключ локалі '{tk}'")
                for tbl_name, tbl in (("PREBIS_LISTS", bis_lists), ("PREBIS_PHASE1", bis_p1)):
                    sp_slots = tbl.get(sk_name) or {}
                    for slot_k, refs in sp_slots.items():
                        for ref in (refs or []):
                            uid = ref.get("u")
                            if uid not in bis_items:
                                errors.append(f"PreBisDB.{tbl_name}[{sk_name}][{slot_k}]: відсутній item uid '{uid}' у PREBIS_ITEMS")

    # 5c. Verify ProfLevelingDB.lua (8 professions, items, and step reagent IDs)
    pldb_path = ADDON_DIR / "Data" / "ProfLevelingDB.lua"
    pl_prof_count = 0
    pl_item_count = 0
    pl_step_count = 0
    if not pldb_path.exists():
        errors.append("Відсутня база Data/ProfLevelingDB.lua")
    else:
        pl_src = pldb_path.read_text(encoding="utf-8")
        m_list = re.search(r"ns\.PROF_CALC_LIST\s*=\s*\{", pl_src)
        m_items = re.search(r"ns\.PROF_CALC_ITEMS\s*=\s*\{", pl_src)
        m_steps = re.search(r"ns\.PROF_CALC_STEPS\s*=\s*\{", pl_src)
        pl_list = parse_lua_table(pl_src, m_list.end() - 1) if m_list else []
        pl_items = parse_lua_table(pl_src, m_items.end() - 1) if m_items else {}
        pl_steps = parse_lua_table(pl_src, m_steps.end() - 1) if m_steps else {}
        if not isinstance(pl_list, list) or len(pl_list) != 8 or not isinstance(pl_items, dict) or not isinstance(pl_steps, dict):
            errors.append("Data/ProfLevelingDB.lua неповна або не парситься")
        else:
            pl_prof_count = len(pl_list)
            pl_item_count = len(pl_items)
            for pr in pl_list:
                pk = pr.get("key")
                tk = pr.get("titleKey")
                if loc_en and (not tk or tk not in loc_en):
                    errors.append(f"ProfLevelingDB[{pk}]: відсутній ключ локалі '{tk}'")
                steps = pl_steps.get(pk) or []
                if not steps:
                    errors.append(f"ProfLevelingDB[{pk}]: порожній список кроків")
                pl_step_count += len(steps)
                for st in steps:
                    for mat in (st.get("mats") or []):
                        mid = mat.get("id")
                        if mid not in pl_items:
                            errors.append(f"ProfLevelingDB[{pk}]: відсутній item {mid} у PROF_CALC_ITEMS")

    # 5c2. Verify WaylaidCratesDB.lua, classifier protection & CombatLogger.lua
    wc_path = ADDON_DIR / "Data" / "WaylaidCratesDB.lua"
    wc_count = 0
    if not wc_path.exists():
        errors.append("Відсутня база Data/WaylaidCratesDB.lua")
    else:
        wc_src = wc_path.read_text(encoding="utf-8")
        m_wc = re.search(r"ns\.WAYLAID_CRATES\s*=\s*\{", wc_src)
        wc_list = parse_lua_table(wc_src, m_wc.end() - 1) if m_wc else []
        if not isinstance(wc_list, list) or len(wc_list) != 30:
            errors.append(f"WaylaidCratesDB.lua має містити 30 ящиків (знайдено {len(wc_list) if isinstance(wc_list, list) else 0})")
        else:
            wc_count = len(wc_list)
            for cr in wc_list:
                if int(cr.get("favor", 0)) <= 0 or not cr.get("opts"):
                    errors.append(f"WaylaidCratesDB[{cr.get('id')}]: некоректний favor або порожній opts")
    if "WAYLAID_CRATE_BY_ID" not in clf_src:
        errors.append("У Core/Classifier.lua відсутній захист ящиків WAYLAID_CRATE_BY_ID")
    cl_path = ADDON_DIR / "Core" / "CombatLogger.lua"
    if not cl_path.exists():
        errors.append("Відсутній Core/CombatLogger.lua")
    else:
        cl_src = cl_path.read_text(encoding="utf-8")
        if "LoggingCombat" not in cl_src or "GetInstanceInfo" not in cl_src:
            errors.append("Core/CombatLogger.lua має використовувати LoggingCombat та GetInstanceInfo")

    # 5d. Verify IconTexture asset exists if declared in .toc
    if toc_path.exists():
        m_icon = re.search(r"^##\s*IconTexture:\s*(.+)$", toc_path.read_text(encoding="utf-8"), re.M)
        if m_icon:
            tex_ref = m_icon.group(1).strip().replace("/", "\\")
            prefix = f"Interface\\AddOns\\{ADDON_SLUG}\\"
            if tex_ref.lower().startswith(prefix.lower()):
                rel_tex = tex_ref[len(prefix):]
                candidates = [
                    ADDON_DIR / Path(*rel_tex.split("\\")),
                    ADDON_DIR / Path(*(rel_tex + ".tga").split("\\")),
                    ADDON_DIR / Path(*(rel_tex + ".blp").split("\\")),
                ]
                if not any(c.exists() for c in candidates):
                    errors.append(f".toc IconTexture не знайдено на диску: {tex_ref}")
                else:
                    tga_f = ADDON_DIR / Path(*(rel_tex + ".tga").split("\\"))
                    if tga_f.exists():
                        hdr = tga_f.read_bytes()[:18]
                        if len(hdr) < 18 or hdr[2] != 2 or hdr[16] != 32:
                            errors.append(f"Іконка {tga_f.name} має бути 32-bit uncompressed RGBA TGA (type=2, bpp=32)")

    # 5e. Verify 8 wide tab banner TGA textures in Media/Textures/Tabs/
    tab_tgas = [
        "TabItems.tga", "TabTails.tga", "TabProfs.tga", "TabLockouts.tga",
        "TabRoute.tga", "TabBars.tga", "TabBuilds.tga", "TabBis.tga",
    ]
    tabs_dir = ADDON_DIR / "Media" / "Textures" / "Tabs"
    for fname in tab_tgas:
        tp = tabs_dir / fname
        if not tp.exists():
            errors.append(f"Відсутній банер вкладки: Media/Textures/Tabs/{fname}")
        else:
            hdr = tp.read_bytes()[:18]
            w = int.from_bytes(hdr[12:14], "little") if len(hdr) >= 18 else 0
            h = int.from_bytes(hdr[14:16], "little") if len(hdr) >= 18 else 0
            if len(hdr) < 18 or hdr[2] != 2 or hdr[16] != 32 or w != 256 or h != 128:
                errors.append(f"Банер {fname} має бути 256x128 32-bit uncompressed RGBA TGA (type=2, bpp=32)")

    if errors:
        print("\n[ПОМИЛКИ ВАЛІДАЦІЇ]:")
        for err in errors:
            print("  x", err)
        return 1

    print(f"[OK] Локалізація UA/RU/EN ({len(loc_en)} ключів) і всі DB-ключі синхронізовані!")
    print(f"[OK] База талантів Forever ({tdb_count} білдів на 9 класів, точні nodeID/maxRanks/51 очко): ПРОВОДКА ЧИСТА!")
    print(f"[OK] База Пре-Рейд BiS Forever ({bis_spec_count} спеків, {bis_item_count} предметів): ПРОВОДКА ЧИСТА!")
    print(f"[OK] Калькулятор проф Forever ({pl_prof_count} проф, {pl_item_count} рес., {pl_step_count} кроків): ПРОВОДКА ЧИСТА!")
    print(f"[OK] Іконка аддона MC (MykolaIcon.tga RGBA 32-bit + .toc IconTexture): ПЕРЕВІРЕНО!")
    print(f"[OK] База знань WoW Forever ({fdb_count} предметів: секрети, табір, ключі, валюта, стартери): ПРОЙДЕНО!")
    print(f"[OK] База реагентів і інваріанти безпеки (Інчант, Тканина, {raid_food_count} рейд-інгредієнтів Forever, Buyback=12): ПРОЙДЕНО!")
    return 0


DB_SYNC_SPECS = [
    {
        "out": "Data/RecipesDB.lua",
        "script": "build_recipes_db.py",
        "web": False,
        "sources": [
            "AtlasLootClassic/Data/Profession.lua",
            "Mealbook/Recipes_Forever.lua",
            "ForeverFishing/MasterChefData.lua",
        ],
    },
    {
        "out": "Data/CookingDB.lua",
        "script": "sync_forever_db.py",
        "web": False,
        "check_only": True,
        "sources": [
            "Mealbook/Recipes_Forever.lua",
        ],
    },
    {
        "out": "Data/QuestItemsDB.lua",
        "script": "build_quest_db.py",
        "web": False,
        "sources": [
            "DonData/Data/ATT_Quests.lua",
            "DonData/Data/Extra_Quests.lua",
            "DonData/Data/Item_Starts.lua",
            "SpokenQuestsAudioShared_ruRU/generated/title_table.lua",
        ],
    },
    {
        "out": "Data/QuestRouteDB.lua",
        "script": "build_route_db.py",
        "web": False,
        "sources": [
            "DonData/Data/ATT_Quests.lua",
            "DonData/Data/Extra_Quests.lua",
            "DonData/Data/Quest_Texts.lua",
            "DonData/Data/Dungeon_Entrances.lua",
            "OpenMap/Data/Forever/Places.lua",
            "OpenMap/Data/Forever/FlightData.lua",
            "Spoken_Places/Data/ruRU/Zones.lua",
            "Spoken_Places/Data/enUS/Zones.lua",
            "OpenXP_ruRU/Names.lua",
            "OpenXP/Data/Travel.lua",
        ],
    },
    {
        "out": "Data/ForeverItemsDB.lua",
        "script": "build_forever_items_db.py",
        "web": False,
        "sources": [
            "DonData/Data/Item_Starts.lua",
            "DonData/Data/ATT_Quests.lua",
            "DonData/Data/Extra_Quests.lua",
            "SpokenQuestsAudioShared_ruRU/generated/title_table.lua",
            "WhatsTraining/Crafting/Recipes/Camelot/*.lua",
        ],
    },
    {
        "out": "Data/PreBisDB.lua",
        "script": "build_bis_db.py",
        "web": True,
        "sources": [
            "Dropdon/Data/Drops.lua",
            "ForeverDungeonJournal/Systems/UndermineReals.lua",
        ],
    },
    {
        "out": "Data/ProfLevelingDB.lua",
        "script": "build_prof_calc_db.py",
        "web": True,
        "sources": [
            "AtlasLootClassic/Data/Profession.lua",
        ],
    },
]


def _resolve_sync_sources(patterns: list[str]) -> list[Path]:
    files: list[Path] = []
    for pat in patterns:
        if "*" in pat:
            files.extend(sorted(ADDONS_ROOT.glob(pat)))
        else:
            p = ADDONS_ROOT / pat
            if p.exists():
                files.append(p)
    return files


def cmd_sync(args: argparse.Namespace) -> int:
    if IS_CLI_COMPANION:
        print(
            "[ПОМИЛКА] Команда `sync` призначена лише для розробника у повному репозиторії MykolaCompanion "
            "(не в пакеті MykolaCompanion-CLI).\n"
            "  Для гравця використовуй: status, find, audit, lookup або validate."
        )
        return 1
    print("=== АУДИТ ОНОВЛЕНЬ СУСІДНІХ АДДОНІВ ТА АВТОНОМНИХ БД ===")
    stale_specs: list[dict] = []

    for spec in DB_SYNC_SPECS:
        out_path = ADDON_DIR / spec["out"]
        script_path = TOOLS_DIR / spec["script"]
        src_files = _resolve_sync_sources(spec["sources"])

        out_mtime = out_path.stat().st_mtime if out_path.exists() else 0.0
        newer_addons: list[str] = []
        max_src_mtime = 0.0
        for sf in src_files:
            mt = sf.stat().st_mtime
            if mt > max_src_mtime:
                max_src_mtime = mt
            if mt > out_mtime:
                addon_name = sf.relative_to(ADDONS_ROOT).parts[0]
                if addon_name not in newer_addons:
                    newer_addons.append(addon_name)

        # Only compare script mtime when upstream sources exist locally and drift > 60s
        # (prevents false [STALE] flags after a fresh `git checkout` writes Data/ before tools/)
        script_newer = (
            bool(src_files)
            and script_path.exists()
            and (script_path.stat().st_mtime - out_mtime) > 60.0
            and not spec.get("check_only")
        )
        is_missing = not out_path.exists()
        is_stale = is_missing or bool(newer_addons) or script_newer

        out_dt = datetime.datetime.fromtimestamp(out_mtime).strftime("%Y-%m-%d %H:%M") if out_mtime else "MISSING"
        if is_missing:
            tag = "[MISSING]"
            detail = "файл БД відсутній"
        elif not src_files:
            tag = "[NO SRC] "
            detail = "сусідні аддони-джерела не встановлені (потрібні лише розробнику)"
        elif newer_addons or script_newer:
            tag = "[STALE]  "
            reasons = list(newer_addons)
            if script_newer:
                reasons.append(spec["script"])
            detail = "новіші: " + ", ".join(reasons)
        else:
            tag = "[FRESH]  "
            src_dt = datetime.datetime.fromtimestamp(max_src_mtime).strftime("%Y-%m-%d %H:%M")
            detail = f"джерела до {src_dt}"

        web_note = " (також foreverchanges.pro з --web)" if spec.get("web") else ""
        print(f"  {tag} {spec['out']:24s} (збірка: {out_dt}) -> {detail}{web_note}")
        if is_stale or args.all:
            stale_specs.append(spec)

    # Upstream metadata snapshot for quick visibility
    att_file = ADDONS_ROOT / "DonData" / "Data" / "ATT_Quests.lua"
    if att_file.exists():
        head = "\n".join(att_file.read_text(encoding="utf-8", errors="ignore").splitlines()[:35])
        m_meta = re.search(r"ns\.ATT_META\s*=\s*\{([^\}]+)\}", head)
        if m_meta:
            print(f"  [DonData] {m_meta.group(1).strip()}")

    sync_script = TOOLS_DIR / "sync_forever_db.py"
    mealbook_src = ADDONS_ROOT / "Mealbook" / "Recipes_Forever.lua"
    if sync_script.exists() and mealbook_src.exists() and not args.apply:
        res_cook = subprocess.run([sys.executable, str(sync_script)], capture_output=True, text=True, encoding="utf-8", errors="replace")
        last_line = (res_cook.stdout or "").strip().splitlines()[-1:] or [""]
        print(f"  [Mealbook] {last_line[0]}")

    if args.apply:
        ran_any = False
        for spec in stale_specs:
            if spec.get("web") and not args.web:
                print(f"\n[SKIP] {spec['out']} потребує мережі (foreverchanges.pro) — додай --web для перезбірки.")
                continue
            print(f"\n[RUN] python tools/{spec['script']} ...")
            proc = subprocess.run([sys.executable, str(TOOLS_DIR / spec["script"])], check=False)
            if proc.returncode != 0:
                print(f"[ПОМИЛКА] {spec['script']} завершився з кодом {proc.returncode}")
                return proc.returncode
            ran_any = True
        if args.web and not any(s.get("web") for s in stale_specs):
            for spec in DB_SYNC_SPECS:
                if spec.get("web"):
                    print(f"\n[RUN --web] python tools/{spec['script']} ...")
                    proc = subprocess.run([sys.executable, str(TOOLS_DIR / spec["script"])], check=False)
                    if proc.returncode != 0:
                        return proc.returncode
                    ran_any = True
        if ran_any or args.all:
            print()
            return cmd_validate(args)
        print("\n[OK] Усі локальні БД актуальні, перезбірка не знадобилась.")
        return 0

    local_stale = [s for s in stale_specs if (not s.get("web") or args.web) and not s.get("check_only")]
    if local_stale:
        print("\nПідказка: запусти з --apply (або --apply --web для PreBis/ProfCalc), щоб перезібрати застарілі БД та прогнати validate.")
        if args.strict:
            return 2
    return 0


def _parse_pkgmeta(pkgmeta_path: Path) -> tuple[str, set[str]]:
    """Parse package-as name and ignore entries from .pkgmeta without external YAML deps."""
    package_as = ADDON_SLUG
    ignores: set[str] = set()
    if not pkgmeta_path.exists():
        return package_as, ignores

    in_ignore = False
    for raw in pkgmeta_path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("package-as:"):
            package_as = line.split(":", 1)[1].strip() or package_as
            in_ignore = False
            continue
        if line == "ignore:":
            in_ignore = True
            continue
        if in_ignore and line.startswith("-"):
            entry = line[1:].strip().strip("/").strip("'\"")
            if entry:
                ignores.add(entry)
        elif not raw.startswith((" ", "\t", "-")):
            in_ignore = False
    return package_as, ignores


def cmd_package(args: argparse.Namespace) -> int:
    """Валідувати аддон і зібрати чисті CurseForge та MykolaCompanion-CLI ZIP-архіви у dist/."""
    if IS_CLI_COMPANION:
        print(
            "[ПОМИЛКА] Команда `package` призначена лише для розробника у повному репозиторії MykolaCompanion "
            "(не в пакеті MykolaCompanion-CLI).\n"
            "  Для гравця використовуй: status, find, audit, lookup або validate."
        )
        return 1

    rc = cmd_validate(args)
    if rc != 0:
        print("Збірку зупинено: validate виявив помилки.", file=sys.stderr)
        return rc

    toc_path = ADDON_DIR / "MykolaCompanion.toc"
    toc_text = toc_path.read_text(encoding="utf-8", errors="replace")
    m_ver = re.search(r"^##\s*Version:\s*(.+)$", toc_text, re.MULTILINE)
    version = m_ver.group(1).strip() if m_ver else "0.0.0"

    package_as, pkg_ignores = _parse_pkgmeta(ADDON_DIR / ".pkgmeta")
    skip_names = pkg_ignores | {
        ".pkgmeta", ".gitignore", ".git", "dist", "__pycache__",
        ".DS_Store", "Thumbs.db", ".curseforge_token", ".wow_root", ".env",
    }
    skip_suffixes = {".pyc", ".pyo", ".bak"}

    files_to_pack: list[tuple[Path, str]] = []
    raw_bytes = 0
    for root, dirs, files in os.walk(ADDON_DIR):
        rel_root = Path(root).relative_to(ADDON_DIR)
        # Prune ignored directories early
        dirs[:] = sorted(
            d for d in dirs
            if d not in skip_names and (rel_root / d).as_posix() not in skip_names
        )
        for fname in sorted(files):
            fpath = Path(root) / fname
            rel_posix = (rel_root / fname).as_posix() if rel_root != Path(".") else fname
            if (
                fname in skip_names
                or rel_posix in skip_names
                or fpath.suffix.lower() in skip_suffixes
            ):
                continue
            if fname.lower().endswith(".env") or "token" in fname.lower():
                print(f"[ПОМИЛКА] Заборонений секретний файл у збірці: {rel_posix}", file=sys.stderr)
                return 1
            files_to_pack.append((fpath, f"{package_as}/{rel_posix}"))
            raw_bytes += fpath.stat().st_size

    out_dir = ADDON_DIR / "dist"
    out_dir.mkdir(parents=True, exist_ok=True)
    out_zip = out_dir / f"{package_as}-{version}.zip"

    with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for fpath, arcname in files_to_pack:
            zf.write(fpath, arcname)

    zip_bytes = out_zip.stat().st_size
    print(
        f"\nPACKAGED OK (CurseForge Addon): {out_zip}\n"
        f"  Root folder: {package_as}/\n"
        f"  Files: {len(files_to_pack)} | Uncompressed: {raw_bytes:,} B | ZIP: {zip_bytes:,} B"
    )

    # Also build the standalone CurseForge-safe AI CLI companion archive
    cli_root = f"{package_as}-CLI"
    cli_entries: list[tuple[Path, str]] = [
        (ADDON_DIR / "cli" / "AGENTS.md", f"{cli_root}/AGENTS.md"),
        (ADDON_DIR / "cli" / "README.md", f"{cli_root}/README.md"),
        (ADDON_DIR / "LICENSE", f"{cli_root}/LICENSE"),
        (
            ADDON_DIR / "cli" / "SKILL.md",
            f"{cli_root}/.agents/skills/mykola-wow-tools/SKILL.md",
        ),
        (ADDON_DIR / "tools" / "mykola_cli.py", f"{cli_root}/tools/mykola_cli.py"),
    ]
    for src_path, arcname in cli_entries:
        if not src_path.exists():
            print(f"[ПОМИЛКА] Відсутній файл для CLI-пакета: {src_path}", file=sys.stderr)
            return 1
        if Path(arcname).suffix.lower() in (".toc", ".lua"):
            print(f"[ПОМИЛКА] Заборонений .toc/.lua файл у CLI-пакеті: {arcname}", file=sys.stderr)
            return 1
        if arcname.lower().endswith(".env") or "token" in Path(arcname).name.lower():
            print(f"[ПОМИЛКА] Заборонений секретний файл у CLI-пакеті: {arcname}", file=sys.stderr)
            return 1

    cli_zip = out_dir / f"{cli_root}-{version}.zip"
    cli_raw_bytes = 0
    with zipfile.ZipFile(cli_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for src_path, arcname in cli_entries:
            zf.write(src_path, arcname)
            cli_raw_bytes += src_path.stat().st_size

    cli_zip_bytes = cli_zip.stat().st_size
    print(
        f"\nPACKAGED OK (AI CLI Companion): {cli_zip}\n"
        f"  Root folder: {cli_root}/ (0 .toc / 0 .lua — safe next to CurseForge addon)\n"
        f"  Files: {len(cli_entries)} | Uncompressed: {cli_raw_bytes:,} B | ZIP: {cli_zip_bytes:,} B"
    )
    return 0


def _collect_addon_runtime_files() -> list[tuple[Path, str]]:
    """Collect clean addon files matching .pkgmeta ignore rules."""
    _, pkg_ignores = _parse_pkgmeta(ADDON_DIR / ".pkgmeta")
    skip_names = pkg_ignores | {
        ".pkgmeta", ".gitignore", ".git", "dist", "__pycache__",
        ".DS_Store", "Thumbs.db", ".curseforge_token", ".wow_root", ".env",
    }
    skip_suffixes = {".pyc", ".pyo", ".bak"}
    items: list[tuple[Path, str]] = []
    for root, dirs, files in os.walk(ADDON_DIR):
        rel_root = Path(root).relative_to(ADDON_DIR)
        dirs[:] = sorted(
            d for d in dirs
            if d not in skip_names and (rel_root / d).as_posix() not in skip_names
        )
        for fname in sorted(files):
            fpath = Path(root) / fname
            rel_posix = (rel_root / fname).as_posix() if rel_root != Path(".") else fname
            if fname in skip_names or rel_posix in skip_names or fpath.suffix.lower() in skip_suffixes:
                continue
            if fname.lower().endswith(".env") or "token" in fname.lower():
                continue
            items.append((fpath, rel_posix))
    return items


def cmd_deploy(args: argparse.Namespace) -> int:
    """Швидко скопіювати чистий білд аддона у Interface\\AddOns\\MykolaCompanion для локального тесту (/reload)."""
    if IS_CLI_COMPANION:
        print("[ПОМИЛКА] Команда `deploy` призначена лише для розробника у MykolaCompanion-Dev.")
        return 1
    rc = cmd_validate(args)
    if rc != 0:
        print("Deploy зупинено: validate виявив помилки.", file=sys.stderr)
        return rc
    target = ADDONS_ROOT / ADDON_SLUG
    if WORKSPACE_DIR.resolve() == target.resolve():
        print(f"[SKIP] Ви вже всередині {target} — копіювання не потрібне.")
        return 0
    if not ADDONS_ROOT.is_dir():
        print(f"[ПОМИЛКА] Папка AddOns не знайдена: {ADDONS_ROOT}", file=sys.stderr)
        return 1
    files = _collect_addon_runtime_files()
    if target.exists():
        for child in list(target.iterdir()):
            if child.is_dir():
                shutil.rmtree(child)
            else:
                child.unlink()
    else:
        target.mkdir(parents=True, exist_ok=True)
    for src_path, rel_posix in files:
        dest = target / Path(*rel_posix.split("/"))
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src_path, dest)
    print(f"\nDEPLOY OK: {len(files)} файлів скопійовано у {target}")
    print("  У грі натисни /reload (після змін у .toc — перезапуск клієнта).")
    return 0


def _read_curseforge_token() -> str:
    env_tok = os.environ.get("CURSEFORGE_TOKEN", "").strip()
    if env_tok:
        return env_tok
    tok_path = WORKSPACE_DIR / ".curseforge_token"
    if tok_path.exists():
        return tok_path.read_text(encoding="utf-8", errors="ignore").strip()
    return ""


def _cf_api_get(url: str, token: str) -> Any:
    req = urllib.request.Request(url, headers={"X-Api-Token": token, "User-Agent": "MykolaCompanion-CLI"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _encode_multipart(fields: dict[str, str], file_field: str, file_path: Path) -> tuple[bytes, str]:
    boundary = f"----MykolaCF{uuid.uuid4().hex}"
    chunks: list[bytes] = []
    for k, v in fields.items():
        chunks.append(f"--{boundary}\r\n".encode("utf-8"))
        chunks.append(f'Content-Disposition: form-data; name="{k}"\r\n\r\n'.encode("utf-8"))
        chunks.append(v.encode("utf-8"))
        chunks.append(b"\r\n")
    chunks.append(f"--{boundary}\r\n".encode("utf-8"))
    chunks.append(
        f'Content-Disposition: form-data; name="{file_field}"; filename="{file_path.name}"\r\n'.encode("utf-8")
    )
    chunks.append(b"Content-Type: application/zip\r\n\r\n")
    chunks.append(file_path.read_bytes())
    chunks.append(b"\r\n")
    chunks.append(f"--{boundary}--\r\n".encode("utf-8"))
    return b"".join(chunks), f"multipart/form-data; boundary={boundary}"


def cmd_release(args: argparse.Namespace) -> int:
    """Залити чистий MykolaCompanion-<ver>.zip на CurseForge через Upload API (maintainer-only)."""
    if IS_CLI_COMPANION:
        print("[ПОМИЛКА] Команда `release` призначена лише для розробника у MykolaCompanion-Dev.")
        return 1

    token = _read_curseforge_token()
    if not token:
        print(
            "[ПОМИЛКА] Не знайдено CurseForge API токен.\n"
            f"  Поклади його у {WORKSPACE_DIR / '.curseforge_token'} (у .gitignore) або змінну CURSEFORGE_TOKEN.",
            file=sys.stderr,
        )
        return 1

    toc_text = (ADDON_DIR / "MykolaCompanion.toc").read_text(encoding="utf-8", errors="replace")
    m_ver = re.search(r"^##\s*Version:\s*(.+)$", toc_text, re.MULTILINE)
    version = m_ver.group(1).strip() if m_ver else "0.0.0"

    if not args.no_package:
        rc = cmd_package(args)
        if rc != 0:
            return rc

    zip_path = ADDON_DIR / "dist" / f"{ADDON_SLUG}-{version}.zip"
    if not zip_path.exists():
        print(f"[ПОМИЛКА] Архів не знайдено: {zip_path}", file=sys.stderr)
        return 1

    try:
        vtypes = _cf_api_get("https://wow.curseforge.com/api/game/version-types", token)
        versions = _cf_api_get("https://wow.curseforge.com/api/game/versions", token)
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")
        print(f"[ПОМИЛКА] CurseForge API HTTP {e.code}: {body}", file=sys.stderr)
        return 1

    forever_type_ids = {
        int(vt["id"])
        for vt in vtypes
        if isinstance(vt, dict)
        and ("forever" in str(vt.get("name", "")).lower() or "forever" in str(vt.get("slug", "")).lower())
    }
    forever_versions = [
        v for v in versions
        if isinstance(v, dict)
        and (
            int(v.get("gameVersionTypeID", -1)) in forever_type_ids
            or (not forever_type_ids and str(v.get("name", "")).startswith("1.60."))
        )
    ]
    wanted_names = [x.strip() for x in (args.versions or "1.60.1,1.60.2").split(",") if x.strip()]
    matched = [
        (str(v.get("name")), int(v["id"]))
        for v in forever_versions
        if str(v.get("name")) in wanted_names
    ]
    if not matched:
        avail = [(str(v.get("name")), v.get("id")) for v in forever_versions[:20]]
        print(
            f"[ПОМИЛКА] Не знайдено WoW Forever версії {wanted_names} на CurseForge.\n"
            f"  Знайдені Forever-типи: {forever_type_ids}\n"
            f"  Доступні версії Forever: {avail}",
            file=sys.stderr,
        )
        return 1

    changelog = ""
    if args.changelog_file:
        changelog = Path(args.changelog_file).read_text(encoding="utf-8")
    elif args.changelog:
        changelog = args.changelog
    else:
        changelog = f"### v{version}\n- Maintenance release for World of Warcraft: Forever (16001)."

    metadata = {
        "changelog": changelog,
        "changelogType": "markdown",
        "displayName": zip_path.name,
        "gameVersions": [vid for _, vid in matched],
        "releaseType": args.release_type,
        "relations": {
            "projects": [
                {"slug": "auctionator", "type": "optionalDependency"},
            ]
        },
    }

    print(f"\n=== CurseForge Release Plan (Project {CURSEFORGE_PROJECT_ID}) ===")
    print(f"  File         : {zip_path.name} ({zip_path.stat().st_size:,} B)")
    print(f"  GameVersions : {matched}")
    print(f"  ReleaseType  : {args.release_type}")
    print(f"  Metadata     : {json.dumps(metadata, ensure_ascii=False)}")

    if args.dry_run:
        print("\n[DRY-RUN] Завантаження пропущено.")
        return 0

    body, ctype = _encode_multipart({"metadata": json.dumps(metadata)}, "file", zip_path)
    upload_url = f"https://wow.curseforge.com/api/projects/{CURSEFORGE_PROJECT_ID}/upload-file"
    req = urllib.request.Request(
        upload_url,
        data=body,
        headers={
            "X-Api-Token": token,
            "Content-Type": ctype,
            "User-Agent": "MykolaCompanion-CLI",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            result = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        err_body = e.read().decode("utf-8", errors="replace")
        print(f"[ПОМИЛКА] Upload failed HTTP {e.code}: {err_body}", file=sys.stderr)
        return 1

    print(f"\nRELEASE UPLOADED OK: {result}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="MykolaCompanion CLI Toolbox")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("status", help="Показати статус активного персонажа зі SavedVariables")
    fp = sub.add_parser("find", help="Швидкий пошук по SavedVariables (сумки, банк, шмот, квести, перельоти, репутації)")
    fp.add_argument("query", nargs="?", default="", help="ID або фрагмент назви предмета/квесту/перельоту/репутації")
    fp.add_argument("--flights", action="store_true", help="Показати всі відкриті перельоти активного персонажа")
    sub.add_parser("audit", help="Аудит сумок і банку за правилами WoW Forever")
    lp = sub.add_parser("lookup", help="Пошук ID або назви у локальних базах WoW Forever")
    lp.add_argument("query", help="ID або назва квесту/предмета/рецепта")
    sub.add_parser("validate", help="Валідація .toc, синтаксису Lua, локалізацій, БД та інваріантів")
    sync_help = (
        "(maintainer-only) Перевірка оновлень сусідніх аддонів"
        if IS_CLI_COMPANION
        else "Перевірка оновлень сусідніх аддонів і перезбірка застарілих БД"
    )
    pkg_help = (
        "(maintainer-only) Збірка ZIP у dist/"
        if IS_CLI_COMPANION
        else "Запустити validate і запакувати CurseForge та CLI ZIP у dist/"
    )
    dep_help = (
        "(maintainer-only) Деплой у Interface\\AddOns\\"
        if IS_CLI_COMPANION
        else "Скопіювати чистий білд аддона у Interface\\AddOns\\MykolaCompanion для локального тесту"
    )
    rel_help = (
        "(maintainer-only) Публікація на CurseForge"
        if IS_CLI_COMPANION
        else "Запакувати й опублікувати MykolaCompanion-<ver>.zip на CurseForge через Upload API"
    )
    sp = sub.add_parser("sync", help=sync_help)
    sp.add_argument("--apply", action="store_true", help="Автоматично перезібрати застарілі локальні БД і запустити validate")
    sp.add_argument("--web", action="store_true", help="Також перевірити/перезібрати БД з foreverchanges.pro (PreBisDB, ProfLevelingDB)")
    sp.add_argument("--all", action="store_true", help="У поєднанні з --apply примусово перезібрати всі БД")
    sp.add_argument("--strict", action="store_true", help="Повернути код 2, якщо є застарілі БД")
    sub.add_parser("package", help=pkg_help)
    sub.add_parser("deploy", help=dep_help)
    rp = sub.add_parser("release", help=rel_help)
    rp.add_argument("--no-package", action="store_true", help="Використати вже зібраний dist/MykolaCompanion-<ver>.zip")
    rp.add_argument("--dry-run", action="store_true", help="Лише перевірити WoW Forever версії та metadata без завантаження")
    rp.add_argument("--versions", default="1.60.1,1.60.2", help="Список WoW Forever версій через кому (за замовч. 1.60.1,1.60.2)")
    rp.add_argument("--release-type", default="release", choices=("release", "beta", "alpha"))
    rp.add_argument("--changelog", default="", help="Markdown-текст changelog")
    rp.add_argument("--changelog-file", default="", help="Шлях до файлу з Markdown changelog")

    args = parser.parse_args()
    dispatch = {
        "status": cmd_status,
        "find": cmd_find,
        "audit": cmd_audit,
        "lookup": cmd_lookup,
        "validate": cmd_validate,
        "sync": cmd_sync,
        "package": cmd_package,
        "deploy": cmd_deploy,
        "release": cmd_release,
    }
    return dispatch[args.command](args)


if __name__ == "__main__":
    raise SystemExit(main())
