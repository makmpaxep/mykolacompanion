#!/usr/bin/env python3
"""Generate Data/QuestRouteDB.lua from installed WoW Forever addons:
  - DonData (Extra_Quests QUEST_ENDS, ATT_Quests starts/objectives/dungeons, Dungeon_Entrances, Quest_Texts NPCs)
  - OpenMap (Forever FlightData nodes/edges, Forever Places transports & dungeon entrances, Forever Levels)
  - Spoken_Places (ruRU / enUS Azeroth zone names)
  - OpenXP_ruRU (N.taxi & N.npc localized Russian client strings)
  - OpenXP/Data/Travel.lua (Deeprun Tram & classic dock map coords)
"""

from __future__ import annotations

import math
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

OUT_PATH = ADDON_DIR / "Data" / "QuestRouteDB.lua"

ZONE_MAP_HINTS = {
    "Elwynn": 1429,
    "Westfall": 1436,
    "Redridge": 1433,
    "Dun Morogh": 1426,
    "Wetlands": 1437,
    "Loch Modan": 1432,
    "Silverpine Forest": 1421,
    "Tirisfal": 1420,
    "Duskwood": 1431,
    "Hillsbrad": 1424,
    "Arathi": 1417,
    "Stranglethorn": 1434,
    "Badlands": 1418,
    "Mulgore": 1412,
    "Durotar": 1411,
    "The Barrens": 1413,
    "Darkshore": 1439,
    "Teldrassil": 1438,
    "Ashenvale": 1440,
    "Stonetalon Mountains": 1442,
    "Thousand Needles": 1441,
    "Feralas": 1444,
    "Dustwallow Marsh": 1445,
    "Desolace": 1443,
    "Tanaris": 1446,
    "The Hinterlands": 1425,
    "Azshara": 1447,
    "Blasted Lands": 1419,
    "Felwood": 1448,
    "Moonglade": 1450,
    "Winterspring": 1452,
    "Swamp of Sorrows": 1435,
    "Western Plaguelands": 1422,
    "Eastern Plaguelands": 1423,
    "Burning Steppes": 1428,
    "Silithus": 1451,
    "Searing Gorge": 1427,
    "Un'Goro Crater": 1449,
    "Riverglades": 2548,
    "Mount Hyjal": 2482,
    "Stormwind": 1453,
    "Ironforge": 1455,
    "Orgrimmar": 1454,
    "Thunder Bluff": 1456,
    "Undercity": 1458,
    "Alterac Valley": 1459,
}

EXTRA_ZONES = {
    1414: (1, "Kalimdor", "Калимдор", "Калімдор"),
    1415: (0, "Eastern Kingdoms", "Восточные королевства", "Східні Королівства"),
    2482: (1, "Mount Hyjal", "Гора Хиджал", "Гора Гіджал"),
    2521: (1, "Zephras Isle", "Остров Зефрас", "Острів Зефрас"),
    2524: (-1, "Darkspear Islands", "Острова Черного Копья", "Острови Чорного Списа"),
    2548: (0, "Riverglades", "Лесоречье", "Лісоріччя"),
    2652: (1, "Desolace (Magram)", "Пустоши", "Пустоші"),
    2991: (1, "Zephras Isle", "Остров Зефрас", "Острів Зефрас"),
}

ZONE_UK = {
    1411: "Дуротар",
    1412: "Мулгор",
    1413: "Степи",
    1416: "Альтеракські гори",
    1417: "Нагір'я Араті",
    1418: "Безплідні землі",
    1419: "Випалені землі",
    1420: "Тірісфальські ліси",
    1421: "Срібний бір",
    1422: "Західні Чумні землі",
    1423: "Східні Чумні землі",
    1424: "Передгір'я Хілсбрада",
    1425: "Внутрішні землі",
    1426: "Дун Морог",
    1427: "Тліюча ущелина",
    1428: "Палаючі степи",
    1429: "Елвіннський ліс",
    1430: "Перевал Мертвого Вітру",
    1431: "Сутінковий ліс",
    1432: "Лок Модан",
    1433: "Красногір'я",
    1434: "Терниста долина",
    1435: "Болото Печалі",
    1436: "Західний Край",
    1437: "Болотина",
    1438: "Тельдрассіл",
    1439: "Темні береги",
    1440: "Ясеневий ліс",
    1441: "Тисяча Голок",
    1442: "Кігтисті гори",
    1443: "Пустоші",
    1444: "Фералас",
    1445: "Пилові топи",
    1446: "Танаріс",
    1447: "Азшара",
    1448: "Осквернений ліс",
    1449: "Кратер Ун'Ґоро",
    1450: "Місячна поляна",
    1451: "Сілітус",
    1452: "Зимові Ключі",
    1453: "Штормград",
    1454: "Оргріммар",
    1455: "Стальґорн",
    1456: "Громова Скеля",
    1457: "Дарнасс",
    1458: "Підмісто",
}

ZONE_CONT = {
    1411: 1, 1412: 1, 1413: 1, 1414: 1, 1438: 1, 1439: 1, 1440: 1, 1441: 1, 1442: 1,
    1443: 1, 1444: 1, 1445: 1, 1446: 1, 1447: 1, 1448: 1, 1449: 1, 1450: 1, 1451: 1,
    1452: 1, 1454: 1, 1456: 1, 1457: 1, 2482: 1, 2521: 1, 2652: 1, 2991: 1,
    1415: 0, 1416: 0, 1417: 0, 1418: 0, 1419: 0, 1420: 0, 1421: 0, 1422: 0, 1423: 0,
    1424: 0, 1425: 0, 1426: 0, 1427: 0, 1428: 0, 1429: 0, 1430: 0, 1431: 0, 1432: 0,
    1433: 0, 1434: 0, 1435: 0, 1436: 0, 1437: 0, 1453: 0, 1455: 0, 1458: 0, 2548: 0,
}

DUNGEON_EN = {
    742: "Blackwing Lair",
    743: "Ruins of Ahn'Qiraj",
    744: "Temple of Ahn'Qiraj",
    754: "Naxxramas",
    2981: "Hyjal Summit",
    3052: "The Barrow Deeps",
}

DUNGEON_RU = {
    63: "Мертвые копи",
    64: "Крепость Темного Клыка",
    226: "Огненная Пропасть",
    227: "Непроглядная Пучина",
    228: "Глубины Черной горы",
    229: "Пик Черной горы",
    230: "Забытый Город",
    231: "Гномреган",
    232: "Мародон",
    233: "Курганы Иглошкурых",
    234: "Лабиринты Иглошкурых",
    236: "Стратхольм",
    237: "Храм Атал'Хаккара",
    238: "Тюрьма",
    239: "Ульдаман",
    240: "Пещеры Стенаний",
    241: "Зул'Фаррак",
    246: "Некроситет",
    316: "Монастырь Алого ордена",
    742: "Логово Крыла Тьмы",
    743: "Руины Ан'Киража",
    744: "Храм Ан'Киража",
    754: "Наксрамас",
    760: "Логово Ониксии",
    2959: "Даларан",
    2970: "Затопленный город",
    2974: "Цитадель Черночрева",
    2981: "Вершина Хиджала",
    2994: "Тюрьма Алькац",
    2998: "Раскопки в Болотине",
    2999: "Руины Лордерона",
    3001: "Терраса Творца",
    3039: "Крепость Крол'док",
    3052: "Курганные недра",
    3065: "Чертог Танов",
}

DUNGEON_UK = {
    63: "Мертві копальні",
    64: "Фортеця Темного Ікла",
    226: "Вогняна Прірва",
    227: "Непроглядна Безодня",
    228: "Глибини Чорної гори",
    229: "Пік Чорної гори",
    230: "Забуте Місто",
    231: "Гномреґан",
    232: "Мародон",
    233: "Кургани Голкошкірих",
    234: "Лабіринти Голкошкірих",
    236: "Стратгольм",
    237: "Храм Атал'Хаккара",
    238: "В'язниця",
    239: "Ульдаман",
    240: "Печери Стогону",
    241: "Зул'Фаррак",
    246: "Некроситет",
    316: "Монастир Багряного ордену",
    742: "Лігво Крила Темряви",
    743: "Руїни Ан'Кіражу",
    744: "Храм Ан'Кіражу",
    754: "Наксрамас",
    760: "Лігво Оніксії",
    2959: "Даларан",
    2970: "Затоплене місто",
    2974: "Цитадель Чорночерева",
    2981: "Вершина Гіджалу",
    2994: "В'язниця Алькац",
    2998: "Розкопки в Болотині",
    2999: "Руїни Лордерона",
    3001: "Тераса Творця",
    3039: "Фортеця Крол'док",
    3052: "Курганні нетрі",
    3065: "Чертог Танів",
}

TRANSPORT_RU = {
    "Booty Bay": "Пиратская бухта",
    "Ratchet": "Кабестан",
    "Menethil Harbor": "Гавань Менетилов",
    "Menethil": "Гавань Менетилов",
    "Theramore": "Терамор",
    "Rut'theran": "Деревня Рут'теран",
    "Auberdine": "Аубердин",
    "Southshore": "Южнобережье",
    "Stormwind": "Штормград",
    "Ironforge": "Стальгорн",
    "Steamwheedle Port": "Порт Хитрой Шестеренки",
    "Powderfuse Port": "Пороховой порт",
    "Feathermoon": "Крепость Оперенной Луны",
    "Feralas": "Фералас",
    "Grom'gol": "Гром'гол",
    "Orgrimmar": "Оргриммар",
    "Undercity": "Подгород",
    "Alterac Mountains": "Альтеракские горы",
    "Mulgore": "Мулгор",
    "Zephras Isle": "Остров Зефрас",
}

TRANSPORT_UK = {
    "Booty Bay": "Піратська бухта",
    "Ratchet": "Кабестан",
    "Menethil Harbor": "Гавань Менетілів",
    "Menethil": "Гавань Менетілів",
    "Theramore": "Терамор",
    "Rut'theran": "Селище Рут'теран",
    "Auberdine": "Аубердін",
    "Southshore": "Південнобережжя",
    "Stormwind": "Штормград",
    "Ironforge": "Стальґорн",
    "Steamwheedle Port": "Порт Хитрої Шестерні",
    "Powderfuse Port": "Пороховий порт",
    "Feathermoon": "Фортеця Опереного Місяця",
    "Feralas": "Фералас",
    "Grom'gol": "Ґром'ґол",
    "Orgrimmar": "Оргріммар",
    "Undercity": "Підмісто",
    "Alterac Mountains": "Альтеракські гори",
    "Mulgore": "Мулгор",
    "Zephras Isle": "Острів Зефрас",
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


def parse_spoken_zones(path: Path) -> dict[int, str]:
    out: dict[int, str] = {}
    if not path.exists():
        return out
    text = path.read_text(encoding="utf-8", errors="ignore")
    for m in re.finditer(r"^\s*\[(\d+)\]\s*=\s*\{\s*\n\s*name\s*=\s*\"([^\"]+)\"", text, re.M):
        out[int(m.group(1))] = m.group(2)
    return out


def load_existing_route_zones(path: Path) -> tuple[dict[int, str], dict[int, str]]:
    """Preserve existing zone names from Data/QuestRouteDB.lua when Spoken_Places is not installed."""
    zones_en: dict[int, str] = {}
    zones_ru: dict[int, str] = {}
    if not path.exists():
        return zones_en, zones_ru
    text = path.read_text(encoding="utf-8", errors="ignore")
    m_blk = re.search(r"ns\.ROUTE_ZONES\s*=\s*\{(.*?)\n\}", text, re.S)
    if not m_blk:
        return zones_en, zones_ru
    for row in re.finditer(
        r'^\s*\[(\d+)\]\s*=\s*\{[^\n]*?\ben\s*=\s*"((?:\\.|[^"])*)"[^\n]*?\bru\s*=\s*"((?:\\.|[^"])*)"',
        m_blk.group(1),
        re.M,
    ):
        zid = int(row.group(1))
        zones_en[zid] = row.group(2).replace('\\"', '"').replace("\\\\", "\\")
        zones_ru[zid] = row.group(3).replace('\\"', '"').replace("\\\\", "\\")
    return zones_en, zones_ru


def parse_openxp_ru_names(path: Path) -> tuple[dict[int, str], dict[str, str]]:
    taxi_ru: dict[int, str] = {}
    npc_ru: dict[str, str] = {}
    if not path.exists():
        return taxi_ru, npc_ru
    text = path.read_text(encoding="utf-8", errors="ignore")

    m_npc = re.search(r"N\.npc\s*=\s*\{(.*?)\n\}", text, re.S)
    if m_npc:
        for row in re.finditer(r'^\s*\["((?:\\.|[^"])*)"\]\s*=\s*"((?:\\.|[^"])*)"', m_npc.group(1), re.M):
            en = row.group(1).replace('\\"', '"').replace("\\\\", "\\")
            ru = row.group(2).replace('\\"', '"').replace("\\\\", "\\")
            if en and ru:
                npc_ru[en] = ru

    m_taxi = re.search(r"N\.taxi\s*=\s*\{(.*?)\n\}", text, re.S)
    if m_taxi:
        for row in re.finditer(r'^\s*\[(\d+)\]\s*=\s*"((?:\\.|[^"])*)"', m_taxi.group(1), re.M):
            taxi_ru[int(row.group(1))] = row.group(2).replace('\\"', '"').replace("\\\\", "\\")

    return taxi_ru, npc_ru


def parse_flight_data(path: Path, taxi_ru: dict[int, str]) -> tuple[dict[int, dict], dict[int, dict[int, int]]]:
    text = path.read_text(encoding="utf-8", errors="ignore")
    m_nodes = re.search(r"nodes\s*=\s*\{(.*?)\n\t\},", text, re.S)
    m_paths = re.search(r"paths\s*=\s*\{(.*?)\n\t\},", text, re.S)

    nodes: dict[int, dict] = {}
    if m_nodes:
        pat = re.compile(
            r'\[(\d+)\]\s*=\s*\{\s*"([^"]+)",\s*(\d+),\s*(-?[\d.]+),\s*(-?[\d.]+),\s*(\d+)(?:,\s*"([A-Z]+)")?\s*\}'
        )
        for m in pat.finditer(m_nodes.group(1)):
            nid = int(m.group(1))
            name_en = m.group(2)
            cont = int(m.group(3))
            wx = float(m.group(4))
            wy = float(m.group(5))
            fbit = int(m.group(6))
            cls = m.group(7)
            if cont not in (0, 1):
                continue
            fac = "B" if fbit == 3 else ("A" if fbit == 1 else "H")

            zmap = 0
            parts = [p.strip() for p in name_en.split(",", 1)]
            if parts[0] in ZONE_MAP_HINTS:
                zmap = ZONE_MAP_HINTS[parts[0]]
            elif len(parts) > 1 and parts[1] in ZONE_MAP_HINTS:
                zmap = ZONE_MAP_HINTS[parts[1]]

            nodes[nid] = {
                "en": name_en,
                "ru": fix_cyrillic_homoglyphs(taxi_ru.get(nid, name_en)),
                "cont": cont,
                "wx": wx,
                "wy": wy,
                "fac": fac,
                "map": zmap,
                "cls": cls,
            }

    edges: dict[int, dict[int, int]] = {}
    if m_paths:
        pat_p = re.compile(r"\{\s*(\d+),\s*(\d+),\s*(\d+),\s*\d+,")
        for m in pat_p.finditer(m_paths.group(1)):
            u, v, length = int(m.group(1)), int(m.group(2)), int(m.group(3))
            if u in nodes and v in nodes:
                secs = max(15, int(round(length / 30.0)) + 15)
                prev = edges.setdefault(u, {}).get(v)
                if prev is None or secs < prev:
                    edges[u][v] = secs
    return nodes, edges


def parse_transports(places_path: Path) -> list[dict]:
    text = places_path.read_text(encoding="utf-8", errors="ignore")
    m_tr = re.search(r"transports\s*=\s*\{(.*?)\n\t\},", text, re.S)
    out: list[dict] = []
    if not m_tr:
        return out

    # Match exact dock endpoints from OpenMap Places.lua
    # { "boat", "Booty Bay - Ratchet", 1, -1005.6, -3841.6, 0, -14277.7, 582.9 },
    pat = re.compile(
        r'\{\s*"(boat|zeppelin|airship)",\s*"([^"]+)",\s*(\d+),\s*(-?[\d.]+),\s*(-?[\d.]+),\s*(\d+),\s*(-?[\d.]+),\s*(-?[\d.]+)\s*\}'
    )
    pair_defs = []
    for m in pat.finditer(m_tr.group(1)):
        kind, route, c1, x1, y1, c2, x2, y2 = (
            m.group(1), m.group(2), int(m.group(3)), float(m.group(4)), float(m.group(5)),
            int(m.group(6)), float(m.group(7)), float(m.group(8)),
        )
        pair_defs.append((kind, route, c1, x1, y1, c2, x2, y2))

    # Determine factions using known route semantics
    for kind, route, c1, x1, y1, c2, x2, y2 in pair_defs:
        # Skip airships whose destination map 2991 is not a main Azeroth continent, or keep 0/1 only
        if c1 not in (0, 1) or c2 not in (0, 1):
            continue
        if c1 == c2 and math.hypot(x1 - x2, y1 - y2) < 400:
            continue
        fac = "B"
        if kind == "zeppelin":
            fac = "H"
        elif route in ("Stormwind - Auberdine", "Menethil Ships", "Menethil - Southshore - Auberdine", "Rut'theran - Auberdine", "Feathermoon - Feralas"):
            fac = "A"
        names = [p.strip() for p in route.split(" - ")]
        an = names[0] if names else route
        bn = names[-1] if len(names) > 1 else route
        # For Menethil - Southshore - Auberdine directional loop
        if route == "Menethil - Southshore - Auberdine":
            if c1 == 0 and x1 < -2500:
                an, bn = "Menethil", "Southshore"
            elif c1 == 0:
                an, bn = "Southshore", "Auberdine"
            else:
                an, bn = "Auberdine", "Menethil"
        elif route == "Orgrimmar Zepplins":
            an = "Grom'gol" if x1 < -5000 else ("Orgrimmar" if c1 == 1 else "Undercity")
            bn = "Grom'gol" if x2 < -5000 else ("Orgrimmar" if c2 == 1 else "Undercity")
        elif route == "Menethil Ships":
            an = "Menethil Harbor" if c1 == 0 else "Theramore"
            bn = "Theramore" if c1 == 0 else "Menethil Harbor"
        elif route == "Steamwheedle Port - Powderfuse Port":
            an = "Steamwheedle Port" if c1 == 1 else "Powderfuse Port"
            bn = "Powderfuse Port" if c1 == 1 else "Steamwheedle Port"
        elif route == "Booty Bay - Ratchet":
            an = "Ratchet" if c1 == 1 else "Booty Bay"
            bn = "Booty Bay" if c1 == 1 else "Ratchet"
        elif route == "Stormwind - Auberdine":
            an = "Auberdine" if c1 == 1 else "Stormwind"
            bn = "Stormwind" if c1 == 1 else "Auberdine"

        secs = 240 if c1 != c2 else 180
        out.append({
            "kind": kind,
            "fac": fac,
            "c1": c1, "wx1": x1, "wy1": y1, "en1": an, "ru1": TRANSPORT_RU.get(an, an),
            "c2": c2, "wx2": x2, "wy2": y2, "en2": bn, "ru2": TRANSPORT_RU.get(bn, bn),
            "secs": secs,
        })

    # Add Alliance Deeprun Tram (Stormwind <-> Ironforge, zero wait, ~150s)
    out.append({
        "kind": "tram",
        "fac": "A",
        "c1": 0, "wx1": -8832.8, "wy1": 478.6, "en1": "Stormwind", "ru1": "Штормград",
        "c2": 0, "wx2": -4821.8, "wy2": -1155.4, "en2": "Ironforge", "ru2": "Стальгорн",
        "secs": 150,
    })
    out.append({
        "kind": "tram",
        "fac": "A",
        "c2": 0, "wx2": -8832.8, "wy2": 478.6, "en2": "Stormwind", "ru2": "Штормград",
        "c1": 0, "wx1": -4821.8, "wy1": -1155.4, "en1": "Ironforge", "ru1": "Стальгорн",
        "secs": 150,
    })
    return out


def parse_dungeons(att_text: str, ent_path: Path, places_text: str) -> dict[int, dict]:
    dungeons: dict[int, dict] = {}
    m_att = re.search(r"ns\.ATT_DUNGEONS\s*=\s*\{(.*?)\n\}", att_text, re.S)
    if m_att:
        for row in re.finditer(r'^\[(\d+)\]=\{"([^"]+)",[^,]+,([^,]+),([^,]+),([^,]+)', m_att.group(1), re.M):
            did = int(row.group(1))
            name_en = row.group(2)
            emap = int(row.group(3)) if row.group(3).strip().isdigit() else 0
            ex = float(row.group(4)) if re.fullmatch(r"-?[\d.]+", row.group(4).strip()) else 0.0
            ey = float(row.group(5)) if re.fullmatch(r"-?[\d.]+", row.group(5).strip()) else 0.0
            dungeons[did] = {"en": name_en, "ru": DUNGEON_RU.get(did, name_en), "map": emap, "x": ex, "y": ey}

    # Override with hand-checked entrances from Dungeon_Entrances.lua
    if ent_path.exists():
        ent_txt = ent_path.read_text(encoding="utf-8", errors="ignore")
        for row in re.finditer(r"^\s*\[(\d+)\]\s*=\s*\{\s*\{\s*(\d+),\s*([\d.]+),\s*([\d.]+)\s*\}", ent_txt, re.M):
            did = int(row.group(1))
            emap, ex, ey = int(row.group(2)), float(row.group(3)), float(row.group(4))
            d = dungeons.setdefault(
                did,
                {
                    "en": DUNGEON_EN.get(did, f"Dungeon #{did}"),
                    "ru": DUNGEON_RU.get(did, DUNGEON_EN.get(did, f"Подземелье #{did}")),
                },
            )
            d["map"], d["x"], d["y"] = emap, ex, ey

    # Forever custom map-pinned entrances from Places.lua ({ nil, u, v, { { mapID, name, ... } }, map = uiMapID })
    for m in re.finditer(r"\{\s*nil,\s*([\d.]+),\s*([\d.]+),\s*\{\s*\{\s*(\d+),\s*\"([^\"]+)\".*?\},\s*map\s*=\s*(\d+)", places_text):
        ex, ey = round(float(m.group(1)) * 100, 1), round(float(m.group(2)) * 100, 1)
        did, dname, zmap = int(m.group(3)), m.group(4), int(m.group(5))
        d = dungeons.setdefault(did, {"en": dname, "ru": DUNGEON_RU.get(did, dname)})
        if not d.get("map"):
            d["map"], d["x"], d["y"] = zmap, ex, ey

    return {k: v for k, v in dungeons.items() if v.get("map", 0) > 0}


def split_top_fields(body: str) -> list[str]:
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
    return fields


def main() -> int:
    required = [
        ADDONS_ROOT / "OpenMap" / "Data" / "Forever" / "Places.lua",
        ADDONS_ROOT / "OpenMap" / "Data" / "Forever" / "FlightData.lua",
        ADDONS_ROOT / "DonData" / "Data" / "ATT_Quests.lua",
        ADDONS_ROOT / "DonData" / "Data" / "Extra_Quests.lua",
        ADDONS_ROOT / "DonData" / "Data" / "Quest_Texts.lua",
    ]
    if not OUT_PATH.exists():
        required.extend([
            ADDONS_ROOT / "Spoken_Places" / "Data" / "ruRU" / "Zones.lua",
            ADDONS_ROOT / "Spoken_Places" / "Data" / "enUS" / "Zones.lua",
        ])
    missing = [str(p) for p in required if not p.exists()]
    if missing:
        print("[ПОМИЛКА] Відсутні dev-only сусідні аддони для перезбірки QuestRouteDB.lua:")
        for mp in missing:
            print(f"  - {mp}")
        print("Data/QuestRouteDB.lua НЕ змінено (готова автономна БД вже в репозиторії).")
        return 1

    zones_en, zones_ru = load_existing_route_zones(OUT_PATH)
    zones_ru.update(parse_spoken_zones(ADDONS_ROOT / "Spoken_Places" / "Data" / "ruRU" / "Zones.lua"))
    zones_en.update(parse_spoken_zones(ADDONS_ROOT / "Spoken_Places" / "Data" / "enUS" / "Zones.lua"))
    taxi_ru, npc_ru = parse_openxp_ru_names(ADDONS_ROOT / "OpenXP_ruRU" / "Names.lua")

    places_path = ADDONS_ROOT / "OpenMap" / "Data" / "Forever" / "Places.lua"
    places_txt = places_path.read_text(encoding="utf-8", errors="ignore")
    flight_path = ADDONS_ROOT / "OpenMap" / "Data" / "Forever" / "FlightData.lua"
    flight_nodes, flight_edges = parse_flight_data(flight_path, taxi_ru)
    transports = parse_transports(places_path)

    att_txt = (ADDONS_ROOT / "DonData" / "Data" / "ATT_Quests.lua").read_text(encoding="utf-8", errors="ignore")
    extra_txt = (ADDONS_ROOT / "DonData" / "Data" / "Extra_Quests.lua").read_text(encoding="utf-8", errors="ignore")
    qtxt_txt = (ADDONS_ROOT / "DonData" / "Data" / "Quest_Texts.lua").read_text(encoding="utf-8", errors="ignore")
    dungeons = parse_dungeons(att_txt, ADDONS_ROOT / "DonData" / "Data" / "Dungeon_Entrances.lua", places_txt)

    # Parse QUEST_ENDS: [qID] = { mapID, x, y, npcID }
    qe_pos = extra_txt.find("ns.QUEST_ENDS = {")
    qe_end = extra_txt.find("\n}", qe_pos)
    quest_ends: dict[int, tuple[int, float, float, int]] = {}
    needed_npcs: set[int] = set()
    for m in re.finditer(r"\[(\d+)\]=\{(\d+),([\d.]+),([\d.]+),(\d+)\}", extra_txt[qe_pos:qe_end]):
        qid, mid, x, y, npc = int(m.group(1)), int(m.group(2)), float(m.group(3)), float(m.group(4)), int(m.group(5))
        quest_ends[qid] = (mid, x, y, npc)
        if npc > 0:
            needed_npcs.add(npc)

    # Parse ATT_OBJECTIVES + EXTRA_OBJECTIVES + LEARNED_OBJECTIVES primary coords per quest
    obj_pos = att_txt.find("ns.ATT_OBJECTIVES = {")
    qi_pos = att_txt.find("ns.ATT_QUESTITEMS = {")
    obj_spots: dict[int, tuple[int, float, float]] = {}
    for m in re.finditer(r"^\[(\d+)\]=\{([^\n]+)\}", att_txt[obj_pos:qi_pos], re.M):
        qid = int(m.group(1))
        mc = re.search(r"\{(\d{3,4}),([\d.]+),([\d.]+)\}", m.group(2))
        if mc:
            obj_spots[qid] = (int(mc.group(1)), float(mc.group(2)), float(mc.group(3)))
    for tbl_name in ("ns.EXTRA_OBJECTIVES = {", "ns.LEARNED_OBJECTIVES = {"):
        ep1 = extra_txt.find(tbl_name)
        ep2 = extra_txt.find("\n}", ep1) if ep1 != -1 else -1
        if ep1 != -1 and ep2 != -1:
            for m in re.finditer(r"^\[(\d+)\]=\{([^\n]+)\}", extra_txt[ep1:ep2], re.M):
                qid = int(m.group(1))
                if qid not in obj_spots:
                    mc = re.search(r"\{(\d{3,4}),([\d.]+),([\d.]+)[,\}]", m.group(2))
                    if mc:
                        obj_spots[qid] = (int(mc.group(1)), float(mc.group(2)), float(mc.group(3)))

    extra_dungeons: dict[int, int] = {}
    dq_m = re.search(r"ns\.DUNGEON_QUESTS\s*=\s*\{([^\}]+)\}", extra_txt)
    if dq_m:
        for dm in re.finditer(r"\[(\d+)\]=(\d+)", dq_m.group(1)):
            extra_dungeons[int(dm.group(1))] = int(dm.group(2))

    # Parse ATT_QUESTS + EXTRA_QUESTS starts & dungeon IDs
    q_spots: dict[int, tuple[int, float, float, int]] = {}
    eq_pos = extra_txt.find("ns.EXTRA_QUESTS = {")
    eq_end = extra_txt.find("\n}", eq_pos) if eq_pos != -1 else -1
    quest_sources = [att_txt[:obj_pos]]
    if eq_pos != -1 and eq_end != -1:
        quest_sources.append(extra_txt[eq_pos:eq_end])
    for q_blk in quest_sources:
        for m in re.finditer(r"^\[(\d+)\]=\{([^\n]+)\}", q_blk, re.M):
            qid = int(m.group(1))
            if qid in q_spots:
                continue
            fields = split_top_fields(m.group(2))
            sm = int(fields[0]) if len(fields) > 0 and fields[0].isdigit() else 0
            sx = float(fields[1]) if len(fields) > 1 and re.fullmatch(r"-?[\d.]+", fields[1]) else 0.0
            sy = float(fields[2]) if len(fields) > 2 and re.fullmatch(r"-?[\d.]+", fields[2]) else 0.0
            inst = int(fields[14]) if len(fields) > 14 and fields[14].isdigit() else extra_dungeons.get(qid, 0)

            if qid in obj_spots:
                om, ox, oy = obj_spots[qid]
                q_spots[qid] = (om, ox, oy, inst)
            elif sm > 0:
                q_spots[qid] = (sm, sx, sy, inst)
            elif inst > 0 and inst in dungeons:
                d = dungeons[inst]
                q_spots[qid] = (d["map"], d["x"], d["y"], inst)
            elif qid in quest_ends:
                em, ex, ey, _ = quest_ends[qid]
                q_spots[qid] = (em, ex, ey, inst)

    # Parse NPC English names -> resolve RU via OpenXP_ruRU N.npc
    npc_names: dict[int, tuple[str, str]] = {}
    for m in re.finditer(r"^n(\d+)=([^\r\n]+)", qtxt_txt, re.M):
        nid = int(m.group(1))
        if nid in needed_npcs:
            en = m.group(2).strip()
            ru = fix_cyrillic_homoglyphs(npc_ru.get(en, en))
            npc_names[nid] = (en, ru)

    # Build zone map
    zone_ids = sorted(set(zones_ru.keys()) | set(zones_en.keys()) | set(EXTRA_ZONES.keys()) | set(ZONE_CONT.keys()))
    lines = [
        "-- Data/QuestRouteDB.lua: Auto-generated Quest Turn-In, Dungeon & WoW Forever Travel Network DB",
        "-- Generated by tools/build_route_db.py from DonData, OpenMap (Forever), Spoken_Places & OpenXP.",
        "local _, ns = ...",
        "",
        "ns.ROUTE_ZONES = {",
    ]
    for zid in zone_ids:
        if zid in EXTRA_ZONES:
            cont, en, ru, uk = EXTRA_ZONES[zid]
        else:
            cont = ZONE_CONT.get(zid, -1)
            en = zones_en.get(zid, f"Zone #{zid}")
            ru = zones_ru.get(zid, en)
            uk = ZONE_UK.get(zid, ru)
        lines.append(f'    [{zid}] = {{ c = {cont}, en = "{lua_escape(en)}", ru = "{lua_escape(ru)}", uk = "{lua_escape(uk)}" }},')
    lines.append("}")
    lines.append("")

    lines.append("ns.ROUTE_DUNGEONS = {")
    for did in sorted(dungeons.keys()):
        d = dungeons[did]
        uk_name = lua_escape(DUNGEON_UK.get(did, d["ru"]))
        lines.append(
            f'    [{did}] = {{ map = {d["map"]}, x = {d["x"]:.1f}, y = {d["y"]:.1f}, en = "{lua_escape(d["en"])}", ru = "{lua_escape(d["ru"])}", uk = "{uk_name}" }},'
        )
    lines.append("}")
    lines.append("")

    lines.append("ns.ROUTE_FLIGHT_NODES = {")
    for nid in sorted(flight_nodes.keys()):
        n = flight_nodes[nid]
        cls_part = f', cls = "{n["cls"]}"' if n["cls"] else ""
        lines.append(
            f'    [{nid}] = {{ en = "{lua_escape(n["en"])}", ru = "{lua_escape(n["ru"])}", cont = {n["cont"]}, wx = {n["wx"]:.1f}, wy = {n["wy"]:.1f}, fac = "{n["fac"]}", map = {n["map"]}{cls_part} }},'
        )
    lines.append("}")
    lines.append("")

    lines.append("ns.ROUTE_FLIGHT_EDGES = {")
    for u in sorted(flight_edges.keys()):
        pairs = ", ".join(f"{v}, {flight_edges[u][v]}" for v in sorted(flight_edges[u].keys()))
        lines.append(f"    [{u}] = {{ {pairs} }},")
    lines.append("}")
    lines.append("")

    lines.append("ns.ROUTE_TRANSPORTS = {")
    for t in transports:
        uk1 = lua_escape(TRANSPORT_UK.get(t["en1"], t["ru1"]))
        uk2 = lua_escape(TRANSPORT_UK.get(t["en2"], t["ru2"]))
        lines.append(
            f'    {{ kind = "{t["kind"]}", fac = "{t["fac"]}", c1 = {t["c1"]}, wx1 = {t["wx1"]:.1f}, wy1 = {t["wy1"]:.1f}, '
            f'en1 = "{lua_escape(t["en1"])}", ru1 = "{lua_escape(t["ru1"])}", uk1 = "{uk1}", '
            f'c2 = {t["c2"]}, wx2 = {t["wx2"]:.1f}, wy2 = {t["wy2"]:.1f}, '
            f'en2 = "{lua_escape(t["en2"])}", ru2 = "{lua_escape(t["ru2"])}", uk2 = "{uk2}", secs = {t["secs"]} }},'
        )
    lines.append("}")
    lines.append("")

    lines.append("ns.ROUTE_NPCS = {")
    for nid in sorted(npc_names.keys()):
        en, ru = npc_names[nid]
        if ru != en:
            lines.append(f'    [{nid}] = {{ en = "{lua_escape(en)}", ru = "{lua_escape(ru)}" }},')
        else:
            lines.append(f'    [{nid}] = {{ en = "{lua_escape(en)}" }},')
    lines.append("}")
    lines.append("")

    lines.append("ns.ROUTE_ENDS = {")
    for qid in sorted(quest_ends.keys()):
        mid, x, y, npc = quest_ends[qid]
        lines.append(f"    [{qid}] = {{ {mid}, {x:.1f}, {y:.1f}, {npc} }},")
    lines.append("}")
    lines.append("")

    lines.append("ns.ROUTE_SPOTS = {")
    for qid in sorted(q_spots.keys()):
        mid, x, y, inst = q_spots[qid]
        if inst > 0:
            lines.append(f"    [{qid}] = {{ {mid}, {x:.1f}, {y:.1f}, {inst} }},")
        else:
            lines.append(f"    [{qid}] = {{ {mid}, {x:.1f}, {y:.1f} }},")
    lines.append("}")
    lines.append("")

    OUT_PATH.write_text("\n".join(lines), encoding="utf-8")
    print(
        f"Wrote {OUT_PATH.name} ({OUT_PATH.stat().st_size // 1024} KB): "
        f"zones={len(zone_ids)}, dungeons={len(dungeons)}, flights={len(flight_nodes)}, "
        f"transports={len(transports)}, npcs={len(npc_names)}, ends={len(quest_ends)}, spots={len(q_spots)}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
