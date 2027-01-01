-- Core/RouteEngine.lua: Flight Master Tracker, Multi-Modal Travel Solver & Quest Turn-In Route Planner
local _, ns = ...

local RIDE_YDS_PER_SEC = 10.5 -- Realistic mount speed + terrain bend factor (~37 yd/s raw * terrain ~1.2-1.4)
local HEARTH_ITEM_ID   = 6948
local HEARTH_CAST_SECS = 20

local ZONE_HUB_MAP = {
    [1457] = 1438, -- Darnassus uses Rut'theran Village (1438) flight hub
    [1429] = 1453, -- Elwynn Forest uses Stormwind (1453)
    [1426] = 1455, -- Dun Morogh uses Ironforge (1455)
    [1420] = 1458, -- Tirisfal Glades uses Undercity (1458)
    [1411] = 1454, -- Durotar uses Orgrimmar (1454)
    [1412] = 1456, -- Mulgore uses Thunder Bluff (1456)
}

local ZONE_FALLBACK_WORLD = {
    [1457] = { 1, 9950, 2500 },    -- Darnassus city center (Teldrassil north-west)
    [1453] = { 0, -8832.8, 478.6 }, -- Stormwind
    [1455] = { 0, -4821.8, -1155.4 }, -- Ironforge
    [1454] = { 1, 1677.6, -4315.7 },  -- Orgrimmar
    [1456] = { 1, -1197.2, 29.7 },    -- Thunder Bluff
    [1458] = { 0, 1568.6, 268.0 },    -- Undercity
}

local LEARNED_TAXI_TYPES = { CURRENT = true, REACHABLE = true, UNREACHABLE = true }

-- Instance MapID (GetInstanceInfo 8th return) -> ns.ROUTE_DUNGEONS JournalInstanceID
-- Classic dungeons use JournalInstanceID keys in DonData/QuestRouteDB (e.g. BRD MapID 230 -> key 228;
-- key 230 in ROUTE_DUNGEONS is Dire Maul!), while Forever dungeons use their Instance MapID directly.
local INSTANCE_MAP_TO_ROUTE_DUNGEON = {
    [36]  = 63,   -- Deadmines
    [33]  = 64,   -- Shadowfang Keep
    [389] = 226,  -- Ragefire Chasm
    [48]  = 227,  -- Blackfathom Deeps
    [230] = 228,  -- Blackrock Depths
    [229] = 229,  -- Blackrock Spire
    [429] = 230,  -- Dire Maul
    [90]  = 231,  -- Gnomeregan
    [349] = 232,  -- Maraudon
    [129] = 233,  -- Razorfen Downs
    [47]  = 234,  -- Razorfen Kraul
    [329] = 236,  -- Stratholme
    [109] = 237,  -- The Temple of Atal'Hakkar
    [34]  = 238,  -- The Stockade
    [70]  = 239,  -- Uldaman
    [43]  = 240,  -- Wailing Caverns
    [209] = 241,  -- Zul'Farrak
    [289] = 246,  -- Scholomance
    [189] = 316,  -- Scarlet Monastery
    [469] = 742,  -- Blackwing Lair
    [509] = 743,  -- Ruins of Ahn'Qiraj
    [531] = 744,  -- Temple of Ahn'Qiraj
    [533] = 754,  -- Naxxramas
    [249] = 760,  -- Onyxia's Lair
}

local cachedTransforms = {}
local cachedFlightLookup = nil
local flightsSanitized = false

local function NormalizeName(s)
    if type(s) ~= "string" then return "" end
    local low = (ns.Utf8Lower and ns.Utf8Lower(s)) or string.lower(s)
    if low:find("[\208\209]") and not low:find("[b-df-hj-np-tv-z]") then
        low = low:gsub("a", "а"):gsub("e", "е"):gsub("o", "о"):gsub("p", "р"):gsub("c", "с"):gsub("x", "х")
    end
    low = low:gsub("’", ""):gsub("‘", ""):gsub("[`'\"]", "")
    low = low:gsub("%s+", " ")
    low = low:match("^%s*(.-)%s*$") or ""
    return low
end

local function ShortNodeName(s)
    if type(s) ~= "string" then return "" end
    local head = s:match("^([^,]+)") or s
    return head:match("^%s*(.-)%s*$") or head
end

local function GetPlayerFaction()
    if UnitFactionGroup then
        local ok, fac = pcall(UnitFactionGroup, "player")
        if ok and fac == "Horde" then return "H", "Horde" end
        if ok and fac == "Alliance" then return "A", "Alliance" end
    end
    local saved = MykolaCharacterData and MykolaCharacterData.faction
    if saved == "Horde" then return "H", "Horde" end
    if saved == "Alliance" then return "A", "Alliance" end
    return "A", "Alliance"
end

local function GetPlayerClass()
    if UnitClass then
        local ok, _, cls = pcall(UnitClass, "player")
        if ok and type(cls) == "string" and cls ~= "" then return cls end
    end
    return nil
end

local function IsNodeUsable(node, facCode, clsCode)
    if not node then return false end
    if node.fac ~= "B" and node.fac ~= facCode then return false end
    if node.cls and clsCode and node.cls ~= clsCode then return false end
    if node.cls and not clsCode then return false end
    return true
end

local function EnsureKnownFlightStore()
    ns.EnsureSettings()
    if type(MykolaCharacterData.knownFlights) ~= "table" then
        MykolaCharacterData.knownFlights = {}
    end
    if type(MykolaCharacterData.knownFlightIDs) ~= "table" then
        MykolaCharacterData.knownFlightIDs = {}
    end
    if not flightsSanitized then
        flightsSanitized = true
        local namesTbl = MykolaCharacterData.knownFlights
        local idsTbl   = MykolaCharacterData.knownFlightIDs
        local toFix    = {}
        for k in pairs(namesTbl) do
            if type(k) == "string" then
                local hasBrokenLead = k:find("[\208\209]$") or k:find("[\208\209][%z\1-\127\192-\255]")
                local norm = NormalizeName(k)
                if hasBrokenLead or norm ~= k then
                    table.insert(toFix, { old = k, broken = hasBrokenLead and true or false, norm = norm })
                end
            end
        end
        for _, item in ipairs(toFix) do
            namesTbl[item.old] = nil
            if (not item.broken) and item.norm ~= "" then
                namesTbl[item.norm] = true
            end
        end
        -- Backfill clean normalized names from authoritative knownFlightIDs
        for nid, flag in pairs(idsTbl) do
            local node = flag and ns.ROUTE_FLIGHT_NODES and ns.ROUTE_FLIGHT_NODES[nid]
            if node then
                local rn = NormalizeName(node.ru or node.en)
                if rn ~= "" then namesTbl[rn] = true end
            end
        end
    end
    return MykolaCharacterData.knownFlights, MykolaCharacterData.knownFlightIDs
end

local function BuildFlightNameLookup()
    if cachedFlightLookup then return cachedFlightLookup end
    local byName = {}
    for nid, n in pairs(ns.ROUTE_FLIGHT_NODES or {}) do
        for _, raw in ipairs({ n.en, n.ru, ShortNodeName(n.en), ShortNodeName(n.ru) }) do
            local key = NormalizeName(raw)
            if key ~= "" then
                byName[key] = byName[key] or {}
                table.insert(byName[key], nid)
            end
        end
    end
    cachedFlightLookup = byName
    return byName
end

local function RecordFlightByName(rawName, facCode, clsCode)
    local key = NormalizeName(rawName)
    if key == "" then return 0 end
    local namesTbl, idsTbl = EnsureKnownFlightStore()
    namesTbl[key] = true

    local lookup = BuildFlightNameLookup()
    local ids = lookup[key]
    local added = 0
    if not ids then
        local shortKey = NormalizeName(ShortNodeName(rawName))
        ids = lookup[shortKey]
    end
    if ids then
        for _, nid in ipairs(ids) do
            local node = ns.ROUTE_FLIGHT_NODES and ns.ROUTE_FLIGHT_NODES[nid]
            if IsNodeUsable(node, facCode, clsCode) and not idsTbl[nid] then
                idsTbl[nid] = true
                added = added + 1
            end
        end
    end
    return added
end

-- Pull already-discovered flights from OpenMap / OpenXP SavedVariables & safe C_TaxiMap checks
function ns.ImportExternalKnownFlights()
    local facCode, _ = GetPlayerFaction()
    local clsCode = GetPlayerClass()
    local _, idsTbl = EnsureKnownFlightStore()
    local added = 0

    local om = rawget(_G, "OpenMapCharDB")
    local omKnown = om and om.worldmap and om.worldmap.flightsKnown
    if type(omKnown) == "table" then
        for rawName, flag in pairs(omKnown) do
            if flag then
                added = added + RecordFlightByName(rawName, facCode, clsCode)
            end
        end
    end

    local oxp = rawget(_G, "OpenXPCharDB")
    local oxpKnown = oxp and oxp.flightPaths
    if type(oxpKnown) == "table" then
        for rawName, flag in pairs(oxpKnown) do
            if flag then
                added = added + RecordFlightByName(rawName, facCode, clsCode)
            end
        end
    end

    -- Respect OpenMap finding: only trust C_TaxiMap if the server actually reports undiscovered > 0
    if C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap then
        local seenIDs = {}
        local hiddenCount = 0
        for _, contMap in ipairs({ 1414, 1415 }) do
            local ok, list = pcall(C_TaxiMap.GetTaxiNodesForMap, contMap)
            if ok and type(list) == "table" then
                for _, info in ipairs(list) do
                    if type(info) == "table" and info.nodeID then
                        if info.isUndiscovered == false then
                            seenIDs[info.nodeID] = info.name or true
                        elseif info.isUndiscovered == true then
                            hiddenCount = hiddenCount + 1
                        end
                    end
                end
            end
        end
        if hiddenCount > 0 then
            local namesTbl = EnsureKnownFlightStore()
            for nid, nm in pairs(seenIDs) do
                local node = ns.ROUTE_FLIGHT_NODES and ns.ROUTE_FLIGHT_NODES[nid]
                if IsNodeUsable(node, facCode, clsCode) then
                    if not idsTbl[nid] then
                        idsTbl[nid] = true
                        added = added + 1
                    end
                    if type(nm) == "string" and nm ~= "" then
                        namesTbl[NormalizeName(nm)] = true
                    end
                end
            end
        end
    end

    return added
end

-- Live authoritative scan when player talks to a Flight Master (TAXIMAP_OPENED)
function ns.ScanOpenTaxiMap()
    if not (NumTaxiNodes and TaxiNodeName and TaxiNodeGetType) then return 0 end
    local facCode = GetPlayerFaction()
    local clsCode = GetPlayerClass()
    local okN, num = pcall(NumTaxiNodes)
    if not okN or type(num) ~= "number" or num <= 0 then return 0 end

    local added = 0
    for i = 1, num do
        local okT, kind = pcall(TaxiNodeGetType, i)
        local okNm, nm  = pcall(TaxiNodeName, i)
        if okT and okNm and LEARNED_TAXI_TYPES[kind] and type(nm) == "string" and nm ~= "" then
            added = added + RecordFlightByName(nm, facCode, clsCode)
        end
    end
    return added
end

local function WorldPosFromMap(mapID, x01, y01)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D and mapID and x01 and y01) then
        return nil
    end
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x01, y01))
    if not ok or type(cont) ~= "number" or type(pos) ~= "table" or not pos.GetXY then
        return nil
    end
    local ok2, wx, wy = pcall(pos.GetXY, pos)
    if not ok2 or type(wx) ~= "number" or type(wy) ~= "number" then
        return nil
    end
    return cont, wx, wy
end

function ns.ToWorldPos(mapID, xPct, yPct)
    if type(mapID) ~= "number" or type(xPct) ~= "number" or type(yPct) ~= "number" then
        return nil
    end
    local x01, y01 = xPct / 100.0, yPct / 100.0
    local t = cachedTransforms[mapID]
    if t == nil then
        local c0, x0, y0 = WorldPosFromMap(mapID, 0, 0)
        local c1, x1, y1 = WorldPosFromMap(mapID, 1, 0)
        local c2, x2, y2 = WorldPosFromMap(mapID, 0, 1)
        if c0 and c1 and c2 and c0 == c1 and c0 == c2 then
            t = { c = c0, x0 = x0, y0 = y0, xx = x1 - x0, yx = y1 - y0, xy = x2 - x0, yy = y2 - y0 }
            cachedTransforms[mapID] = t
        else
            cachedTransforms[mapID] = false
            t = false
        end
    end
    if type(t) == "table" then
        return t.c, t.x0 + x01 * t.xx + y01 * t.xy, t.y0 + x01 * t.yx + y01 * t.yy
    end
    local c, wx, wy = WorldPosFromMap(mapID, x01, y01)
    if c then return c, wx, wy end

    local fb = ZONE_FALLBACK_WORLD[mapID]
    if fb then return fb[1], fb[2], fb[3] end
    for _, node in pairs(ns.ROUTE_FLIGHT_NODES or {}) do
        if node.map == mapID then
            return node.cont, node.wx, node.wy
        end
    end
    return nil
end

function ns.GetPlayerWorldPosition()
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")

    -- Inside a dungeon/raid instance, resolve outdoor entrance from ROUTE_DUNGEONS
    -- so Dijkstra runs on continent 0 (EK) or 1 (Kalimdor) instead of instance cont ID.
    local inInst, instType = false, nil
    if IsInInstance then
        local okIn, flag, kind = pcall(IsInInstance)
        if okIn then
            inInst = flag and true or false
            instType = kind
        end
    end
    if inInst and (instType == "party" or instType == "raid") and GetInstanceInfo then
        local okInst, _, _, _, _, _, _, _, rawInstID = pcall(GetInstanceInfo)
        local instID = okInst and (ns.SafeNumber and ns.SafeNumber(rawInstID, nil) or tonumber(rawInstID)) or nil
        local dungKey = instID and (INSTANCE_MAP_TO_ROUTE_DUNGEON[instID] or instID) or nil
        local dung = dungKey and ns.ROUTE_DUNGEONS and ns.ROUTE_DUNGEONS[dungKey]
        if dung and dung.map and dung.x and dung.y then
            local c, wx, wy = ns.ToWorldPos(dung.map, dung.x, dung.y)
            if c and (c == 0 or c == 1) then
                return dung.map, c, wx, wy
            end
        end
    end

    if mapID and C_Map.GetPlayerMapPosition then
        local pos = C_Map.GetPlayerMapPosition(mapID, "player")
        if pos and pos.GetXY then
            local x, y = pos:GetXY()
            if x and y and (x > 0 or y > 0) then
                local c, wx, wy = ns.ToWorldPos(mapID, x * 100, y * 100)
                if c and (c == 0 or c == 1) then
                    return mapID, c, wx, wy
                end
            end
        end
        -- Micro/dungeon fallback: check parent map
        if C_Map.GetMapInfo then
            local info = C_Map.GetMapInfo(mapID)
            local parent = info and info.parentMapID
            if type(parent) == "number" and parent > 0 and parent ~= 947 and parent ~= 1414 and parent ~= 1415 then
                local pPos = C_Map.GetPlayerMapPosition(parent, "player")
                if pPos and pPos.GetXY then
                    local px, py = pPos:GetXY()
                    if px and py and (px > 0 or py > 0) then
                        local c, wx, wy = ns.ToWorldPos(parent, px * 100, py * 100)
                        if c and (c == 0 or c == 1) then return parent, c, wx, wy end
                    end
                end
            end
        end
    end

    local d = MykolaCharacterData
    if d and d.mapID and d.coordX and d.coordY then
        local c, wx, wy = ns.ToWorldPos(d.mapID, d.coordX, d.coordY)
        if c and (c == 0 or c == 1) then return d.mapID, c, wx, wy end
    end
    return mapID, nil, nil, nil
end

function ns.OnFlightPathDiscovered()
    local _, cont, wx, wy = ns.GetPlayerWorldPosition()
    if not (cont and wx and wy) then return end
    local facCode = GetPlayerFaction()
    local clsCode = GetPlayerClass()
    local namesTbl, idsTbl = EnsureKnownFlightStore()
    local bestID, bestD = nil, 250 * 250
    for nid, n in pairs(ns.ROUTE_FLIGHT_NODES or {}) do
        if n.cont == cont and IsNodeUsable(n, facCode, clsCode) then
            local d2 = (n.wx - wx) * (n.wx - wx) + (n.wy - wy) * (n.wy - wy)
            if d2 <= bestD then
                bestD = d2
                bestID = nid
            end
        end
    end
    if bestID and not idsTbl[bestID] then
        idsTbl[bestID] = true
        local node = ns.ROUTE_FLIGHT_NODES[bestID]
        if node.ru then namesTbl[NormalizeName(node.ru)] = true end
        if node.en then namesTbl[NormalizeName(node.en)] = true end
    end
end

function ns.GetFlightNodeDisplayName(nodeOrID, shortOnly)
    local node = type(nodeOrID) == "table" and nodeOrID or (ns.ROUTE_FLIGHT_NODES and ns.ROUTE_FLIGHT_NODES[nodeOrID])
    if not node then return "?" end
    local lang = ns.GetLang and ns.GetLang() or "en"
    local full = (lang == "en") and (node.en or node.ru) or (node.ru or node.en) or "?"
    return shortOnly and ShortNodeName(full) or full
end

function ns.GetRouteZoneDisplayName(mapID)
    if not mapID then return "?" end
    local lang = ns.GetLang and ns.GetLang() or "en"
    local zr = ns.ROUTE_ZONES and ns.ROUTE_ZONES[mapID]
    if zr then
        if lang == "uk" and zr.uk then return zr.uk end
        if lang == "ru" and zr.ru then return zr.ru end
        if lang == "en" and zr.en then return zr.en end
    end
    if C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, mapID)
        if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
            return info.name
        end
    end
    return zr and ((lang == "en" and (zr.en or zr.ru)) or zr.uk or zr.ru or zr.en) or ("Zone #" .. tostring(mapID))
end

local function GetNpcDisplayName(npcID)
    if not npcID or npcID <= 0 then return nil end
    local lang = ns.GetLang and ns.GetLang() or "en"
    local entry = ns.ROUTE_NPCS and ns.ROUTE_NPCS[npcID]
    if entry then
        if lang == "en" then return entry.en or entry.ru end
        return entry.ru or entry.en
    end
    return nil
end

local function GetDungeonDisplayName(instID)
    local d = instID and ns.ROUTE_DUNGEONS and ns.ROUTE_DUNGEONS[instID]
    if not d then return nil end
    local lang = ns.GetLang and ns.GetLang() or "en"
    if lang == "en" then return d.en or d.ru end
    if lang == "uk" then return d.uk or d.ru or d.en end
    return d.ru or d.en
end

local function GetHearthstoneBindPos()
    local bind = (GetBindLocation and GetBindLocation()) or (MykolaCharacterData and MykolaCharacterData.hearthstone)
    if type(bind) ~= "string" or bind == "" then return nil end

    local ready = true
    local getCD = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if getCD then
        local ok, startT, dur = pcall(getCD, HEARTH_ITEM_ID)
        if ok and not (ns.IsSecretValue and (ns.IsSecretValue(startT) or ns.IsSecretValue(dur)))
            and type(startT) == "number" and type(dur) == "number" and startT > 0 and dur > 1.5 then
            local nowGt = GetTime and GetTime() or 0
            if not (ns.IsSecretValue and ns.IsSecretValue(nowGt)) then
                local left = (startT + dur) - nowGt
                if left > 30 then
                    ready = false
                end
            end
        end
    end

    local bNorm = NormalizeName(bind)
    local facCode = GetPlayerFaction()
    local clsCode = GetPlayerClass()
    for nid, node in pairs(ns.ROUTE_FLIGHT_NODES or {}) do
        if IsNodeUsable(node, facCode, clsCode) then
            local sRu = NormalizeName(ShortNodeName(node.ru))
            local sEn = NormalizeName(ShortNodeName(node.en))
            if (sRu ~= "" and (bNorm:find(sRu, 1, true) or sRu:find(bNorm, 1, true)))
                or (sEn ~= "" and (bNorm:find(sEn, 1, true) or sEn:find(bNorm, 1, true))) then
                return { cont = node.cont, wx = node.wx, wy = node.wy, label = bind, ready = ready, fpID = nid }
            end
        end
    end
    for mid, z in pairs(ns.ROUTE_ZONES or {}) do
        local zRu = NormalizeName(z.ru or "")
        local zEn = NormalizeName(z.en or "")
        if (zRu ~= "" and (bNorm:find(zRu, 1, true) or zRu:find(bNorm, 1, true)))
            or (zEn ~= "" and (bNorm:find(zEn, 1, true) or zEn:find(bNorm, 1, true))) then
            local c, wx, wy = ns.ToWorldPos(mid, 50, 50)
            if c then
                return { cont = c, wx = wx, wy = wy, label = bind, ready = ready }
            end
        end
    end
    return nil
end

function ns.GetKnownFlightSummary()
    ns.ImportExternalKnownFlights()
    local _, idsTbl = EnsureKnownFlightStore()
    local facCode = GetPlayerFaction()
    local clsCode = GetPlayerClass()
    local known, total = 0, 0
    local missingList, knownList = {}, {}
    for nid, node in pairs(ns.ROUTE_FLIGHT_NODES or {}) do
        if IsNodeUsable(node, facCode, clsCode) then
            total = total + 1
            if idsTbl[nid] then
                known = known + 1
                table.insert(knownList, ns.GetFlightNodeDisplayName(node, false))
            else
                table.insert(missingList, ns.GetFlightNodeDisplayName(node, false))
            end
        end
    end
    table.sort(knownList)
    table.sort(missingList)
    return known, total, idsTbl, knownList, missingList
end

local function Dist2D(x1, y1, x2, y2)
    return math.sqrt((x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2))
end

-- Dijkstra travel estimator over KNOWN flight nodes + boats/trams/zeppelins + optional Hearthstone
local function ComputeTravel(fromCont, fromWX, fromWY, toCont, toWX, toWY, idsTbl, facCode, clsCode, hearthInfo)
    if not (fromCont and fromWX and fromWY and toCont and toWX and toWY) then
        return { secs = 999999, directYards = 0, usedFlight = false, usedTransport = false, viaText = "" }
    end

    local directYards = (fromCont == toCont) and Dist2D(fromWX, fromWY, toWX, toWY) or 999999
    if fromCont == toCont and directYards < 220 then
        return {
            secs          = math.floor(directYards / RIDE_YDS_PER_SEC + 0.5),
            directYards   = math.floor(directYards + 0.5),
            usedFlight    = false,
            usedTransport = false,
            viaText       = ns.L("ROUTE_VIA_HERE"),
        }
    end

    local vertices = {}
    local idxStart = 1
    vertices[idxStart] = { kind = "START", cont = fromCont, wx = fromWX, wy = fromWY }

    local idxGoal = 2
    vertices[idxGoal] = { kind = "GOAL", cont = toCont, wx = toWX, wy = toWY }

    local fpToVertex = {}
    for nid, node in pairs(ns.ROUTE_FLIGHT_NODES or {}) do
        if idsTbl[nid] and IsNodeUsable(node, facCode, clsCode) then
            local vi = #vertices + 1
            vertices[vi] = { kind = "FP", id = nid, cont = node.cont, wx = node.wx, wy = node.wy, name = ns.GetFlightNodeDisplayName(node, true) }
            fpToVertex[nid] = vi
        end
    end

    local dockPairs = {}
    local lang = ns.GetLang and ns.GetLang() or "en"
    for _, tr in ipairs(ns.ROUTE_TRANSPORTS or {}) do
        if tr.fac == "B" or tr.fac == facCode then
            local a = #vertices + 1
            local n1 = (lang == "en") and tr.en1 or (lang == "uk" and (tr.uk1 or tr.ru1 or tr.en1)) or (tr.ru1 or tr.en1)
            local n2 = (lang == "en") and tr.en2 or (lang == "uk" and (tr.uk2 or tr.ru2 or tr.en2)) or (tr.ru2 or tr.en2)
            vertices[a] = { kind = "DOCK", cont = tr.c1, wx = tr.wx1, wy = tr.wy1, name = n1 }
            local b = #vertices + 1
            vertices[b] = { kind = "DOCK", cont = tr.c2, wx = tr.wx2, wy = tr.wy2, name = n2 }
            table.insert(dockPairs, { a = a, b = b, secs = tr.secs or 240, label = n1 .. " -> " .. n2, cross = (tr.c1 ~= tr.c2) })
        end
    end

    local idxHearth = nil
    if hearthInfo and hearthInfo.ready then
        idxHearth = #vertices + 1
        vertices[idxHearth] = { kind = "HEARTH", cont = hearthInfo.cont, wx = hearthInfo.wx, wy = hearthInfo.wy, name = hearthInfo.label }
    end

    local nVerts = #vertices
    local adj = {}
    for i = 1, nVerts do adj[i] = {} end

    local function AddEdge(u, v, secs, tagKind, tagLabel)
        table.insert(adj[u], { to = v, w = secs, kind = tagKind, label = tagLabel })
    end

    -- Direct ride edges from START / HEARTH / DOCK / FP to nearby continent targets
    if fromCont == toCont then
        AddEdge(idxStart, idxGoal, directYards / RIDE_YDS_PER_SEC, "RIDE", nil)
    end
    for i = 3, nVerts do
        local vi = vertices[i]
        if i ~= idxHearth then
            if vi.cont == fromCont then
                local d = Dist2D(fromWX, fromWY, vi.wx, vi.wy)
                AddEdge(idxStart, i, d / RIDE_YDS_PER_SEC, "RIDE_TO", vi.name)
            end
            if vi.cont == toCont then
                local d = Dist2D(vi.wx, vi.wy, toWX, toWY)
                AddEdge(i, idxGoal, d / RIDE_YDS_PER_SEC, "RIDE_FROM", vi.name)
            end
            if idxHearth and vi.cont == vertices[idxHearth].cont then
                local d = Dist2D(vertices[idxHearth].wx, vertices[idxHearth].wy, vi.wx, vi.wy)
                AddEdge(idxHearth, i, d / RIDE_YDS_PER_SEC, "RIDE_TO", vi.name)
            end
        end
    end
    if idxHearth then
        AddEdge(idxStart, idxHearth, HEARTH_CAST_SECS, "HEARTH", hearthInfo.label)
        if vertices[idxHearth].cont == toCont then
            local d = Dist2D(vertices[idxHearth].wx, vertices[idxHearth].wy, toWX, toWY)
            AddEdge(idxHearth, idxGoal, d / RIDE_YDS_PER_SEC, "RIDE_FROM", hearthInfo.label)
        end
    end

    -- Known flight path edges
    for nid, vi in pairs(fpToVertex) do
        local eList = ns.ROUTE_FLIGHT_EDGES and ns.ROUTE_FLIGHT_EDGES[nid]
        if type(eList) == "table" then
            for k = 1, #eList, 2 do
                local toID, secs = eList[k], eList[k + 1]
                local vj = toID and fpToVertex[toID]
                if vj and secs then
                    AddEdge(vi, vj, secs, "FLY", vertices[vj].name)
                end
            end
        end
    end

    -- Boats / Trams / Zeppelins + short rides between docks & local flight masters
    for _, dp in ipairs(dockPairs) do
        AddEdge(dp.a, dp.b, dp.secs, "BOAT", dp.label)
        local va, vb = vertices[dp.a], vertices[dp.b]
        for nid, vf in pairs(fpToVertex) do
            local vfp = vertices[vf]
            if va.cont == vfp.cont then
                local d = Dist2D(va.wx, va.wy, vfp.wx, vfp.wy)
                if d <= 5000 then
                    AddEdge(vf, dp.a, d / RIDE_YDS_PER_SEC, "RIDE_TO", va.name)
                end
            end
            if vb.cont == vfp.cont then
                local d = Dist2D(vb.wx, vb.wy, vfp.wx, vfp.wy)
                if d <= 5000 then
                    AddEdge(dp.b, vf, d / RIDE_YDS_PER_SEC, "RIDE_TO", vfp.name)
                end
            end
        end
    end

    -- Standard O(V^2) Dijkstra (V ~ 65 -> ~4000 ops total, < 0.3ms in Lua!)
    local dist, prevV, prevE, done = {}, {}, {}, {}
    dist[idxStart] = 0
    while true do
        local best, bd = nil, nil
        for i = 1, nVerts do
            if not done[i] and dist[i] and (not bd or dist[i] < bd) then
                best, bd = i, dist[i]
            end
        end
        if not best or best == idxGoal then break end
        done[best] = true
        for _, edge in ipairs(adj[best]) do
            local nd = bd + edge.w
            if not dist[edge.to] or nd < dist[edge.to] then
                dist[edge.to] = nd
                prevV[edge.to] = best
                prevE[edge.to] = edge
            end
        end
    end

    if not dist[idxGoal] then
        return { secs = 999999, directYards = math.floor(directYards + 0.5), usedFlight = false, viaText = "" }
    end

    local usedFlight, usedHearth = false, false
    local lastFPName, boatLabel, lastRideYards = nil, nil, 0
    local cur = idxGoal
    while cur and cur ~= idxStart do
        local e = prevE[cur]
        local p = prevV[cur]
        if e and p then
            if e.kind == "FLY" then
                usedFlight = true
                if not lastFPName then
                    lastFPName = e.label
                end
            elseif e.kind == "BOAT" then
                if not boatLabel then
                    boatLabel = e.label
                end
            elseif e.kind == "HEARTH" then
                usedHearth = true
            elseif e.kind == "RIDE_FROM" then
                if lastRideYards == 0 then
                    lastRideYards = Dist2D(vertices[p].wx, vertices[p].wy, toWX, toWY)
                end
                if not lastFPName and vertices[p].kind == "FP" then
                    lastFPName = vertices[p].name
                end
            elseif e.kind == "RIDE" then
                if lastRideYards == 0 then
                    lastRideYards = directYards
                end
            end
        end
        cur = p
    end

    local viaParts = {}
    if usedHearth then
        table.insert(viaParts, ns.L("ROUTE_VIA_HEARTH", hearthInfo.label))
    elseif boatLabel then
        table.insert(viaParts, boatLabel)
    end
    if lastFPName then
        table.insert(viaParts, ns.L("ROUTE_VIA_FLY", lastFPName))
    end
    if #viaParts == 0 and fromCont == toCont then
        table.insert(viaParts, ns.L("ROUTE_VIA_RIDE", math.floor(directYards + 0.5)))
    elseif lastRideYards > 350 then
        table.insert(viaParts, string.format("+%d %s", math.floor(lastRideYards + 0.5), ns.L("ROUTE_UNIT_YDS")))
    end

    return {
        secs          = math.floor(dist[idxGoal] + 0.5),
        directYards   = math.floor(directYards + 0.5),
        usedFlight    = usedFlight,
        usedHearth    = usedHearth,
        boatLabel     = boatLabel,
        lastFPName    = lastFPName,
        viaText       = table.concat(viaParts, " -> "),
    }
end

local function GetZoneFlightStatus(zoneMapID, idsTbl, facCode, clsCode)
    local lookupMap = ZONE_HUB_MAP[zoneMapID] or zoneMapID
    local totalInZone, knownInZone, missingNames, knownNames = 0, 0, {}, {}
    for nid, node in pairs(ns.ROUTE_FLIGHT_NODES or {}) do
        if node.map == lookupMap and IsNodeUsable(node, facCode, clsCode) then
            totalInZone = totalInZone + 1
            local nm = ns.GetFlightNodeDisplayName(node, true)
            if idsTbl[nid] then
                knownInZone = knownInZone + 1
                table.insert(knownNames, nm)
            else
                table.insert(missingNames, nm)
            end
        end
    end
    if knownInZone > 0 then
        return "KNOWN", knownNames[1]
    elseif totalInZone > 0 then
        return "MISSING", missingNames[1]
    end
    return "NONE", nil
end

local function ReadLiveQuests()
    local list = {}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        local okN, numEntries = pcall(C_QuestLog.GetNumQuestLogEntries)
        if okN and type(numEntries) == "number" then
            for i = 1, numEntries do
                local okI, info = pcall(C_QuestLog.GetInfo, i)
                if okI and type(info) == "table" and not info.isHeader and info.questID and info.questID > 0 then
                    local okC, done = pcall(C_QuestLog.IsComplete, info.questID)
                    local tagID = nil
                    if C_QuestLog.GetQuestTagInfo then
                        local okT, tInfo = pcall(C_QuestLog.GetQuestTagInfo, info.questID)
                        if okT and type(tInfo) == "table" then
                            tagID = tInfo.tagID
                        end
                    end
                    list[#list + 1] = {
                        id         = info.questID,
                        title      = info.title or ("#" .. info.questID),
                        isComplete = (okC and done) and true or false,
                        level      = tonumber(info.level) or tonumber(info.difficultyLevel) or 0,
                        frequency  = tonumber(info.frequency) or 0,
                        tagID      = tagID,
                    }
                end
            end
            return list
        end
    end
    local saved = MykolaCharacterData and MykolaCharacterData.activeQuests
    if type(saved) == "table" then
        for _, q in ipairs(saved) do
            if type(q) == "table" and q.id then
                list[#list + 1] = {
                    id         = q.id,
                    title      = q.title or ("#" .. q.id),
                    isComplete = q.isComplete and true or false,
                    level      = tonumber(q.questLevel) or 0,
                }
            end
        end
    end
    return list
end

local function ResolveQuestTarget(q, showIncomplete)
    local qid = q.id
    local endRow = ns.ROUTE_ENDS and ns.ROUTE_ENDS[qid]
    local spotRow = ns.ROUTE_SPOTS and ns.ROUTE_SPOTS[qid]

    -- Live fallback to DonData if installed and missing from static DB
    if not endRow then
        local dd = rawget(_G, "DonData")
        local dqe = dd and dd.tables and dd.tables.QUEST_ENDS and dd.tables.QUEST_ENDS[qid]
        if type(dqe) == "table" and dqe[1] and dqe[2] and dqe[3] then
            endRow = { dqe[1], dqe[2], dqe[3], dqe[4] }
        end
    end

    if q.isComplete then
        if endRow then
            return {
                mapID = endRow[1],
                x     = endRow[2],
                y     = endRow[3],
                npcID = endRow[4],
                inst  = spotRow and spotRow[4] or nil,
                kind  = "READY",
            }
        end
        local inst = spotRow and spotRow[4]
        local dung = inst and ns.ROUTE_DUNGEONS and ns.ROUTE_DUNGEONS[inst]
        if dung and dung.map then
            return {
                mapID           = dung.map,
                x               = dung.x,
                y               = dung.y,
                inst            = inst,
                isDungeonTurnIn = true,
                kind            = "READY_DUNGEON",
            }
        end
        if spotRow then
            return {
                mapID = spotRow[1],
                x     = spotRow[2],
                y     = spotRow[3],
                inst  = inst,
                kind  = "READY",
            }
        end
        return nil
    end

    if not showIncomplete then
        return nil
    end

    if spotRow then
        local inst = spotRow[4]
        local dung = inst and ns.ROUTE_DUNGEONS and ns.ROUTE_DUNGEONS[inst]
        local res = {
            mapID    = spotRow[1],
            x        = spotRow[2],
            y        = spotRow[3],
            inst     = inst,
            kind     = inst and "ACTIVE_DUNGEON" or "ACTIVE",
            endMapID = endRow and endRow[1] or nil,
            endX     = endRow and endRow[2] or nil,
            endY     = endRow and endRow[3] or nil,
            endNpcID = endRow and endRow[4] or nil,
        }
        if dung and dung.map and (spotRow[1] == 0 or not spotRow[2]) then
            res.mapID = dung.map
            res.x     = dung.x
            res.y     = dung.y
            res.kind  = "ACTIVE_DUNGEON"
        end
        return res
    elseif endRow then
        return {
            mapID    = endRow[1],
            x        = endRow[2],
            y        = endRow[3],
            npcID    = endRow[4],
            kind     = "ACTIVE",
            endMapID = endRow[1],
            endX     = endRow[2],
            endY     = endRow[3],
            endNpcID = endRow[4],
        }
    end
    return nil
end

local function ClassifyRouteQuestCat(q, tgt)
    local low = ns.Utf8Lower and ns.Utf8Lower(q.title or "") or string.lower(q.title or "")
    if low:find("задание мастера", 1, true)
        or low:find("завдання майстра", 1, true)
        or low:find("craftsman's writ", 1, true)
        or low:find("особые заказы", 1, true)
        or low:find("special deliveries", 1, true) then
        return "WRIT"
    end
    if q.frequency == 2
        or low:find("высокий спрос", 1, true)
        or low:find("in demand", 1, true) then
        return "WEEKLY"
    end
    if q.frequency == 1 then
        return "DAILY"
    end
    if (tgt and (tgt.isDungeonTurnIn or tgt.inst)) or q.tagID == 81 or q.tagID == 62 then
        return "DUNGEON"
    end
    return nil
end

local function MatchesRouteCatFilter(cat, catFilter)
    if not catFilter or catFilter == "ALL" then return true end
    if catFilter == "SPECIAL" then
        return cat == "WRIT" or cat == "WEEKLY" or cat == "DAILY"
    elseif catFilter == "WRIT" then
        return cat == "WRIT"
    elseif catFilter == "WEEKLY" then
        return cat == "WEEKLY" or cat == "DAILY"
    end
    return true
end

function ns.BuildQuestRoutePlan(showIncomplete, chainMode, sameContOnly, catFilter)
    ns.ImportExternalKnownFlights()
    local _, idsTbl = EnsureKnownFlightStore()
    local facCode = GetPlayerFaction()
    local clsCode = GetPlayerClass()
    local pMap, pCont, pWX, pWY = ns.GetPlayerWorldPosition()
    local hearthInfo = GetHearthstoneBindPos()
    local liveQuests = ReadLiveQuests()

    local byZone = {}
    local readyTotal, shownCount, missingZoneFP = 0, 0, 0
    for _, q in ipairs(liveQuests) do
        if q.isComplete then
            readyTotal = readyTotal + 1
        end
    end
    local effectiveShowIncomplete = showIncomplete or (readyTotal == 0)

    for _, q in ipairs(liveQuests) do
        local tgt = ResolveQuestTarget(q, effectiveShowIncomplete)
        local routeCat = tgt and ClassifyRouteQuestCat(q, tgt) or nil
        if tgt and tgt.mapID and tgt.x and tgt.y and MatchesRouteCatFilter(routeCat, catFilter) then
            local tCont, tWX, tWY = ns.ToWorldPos(tgt.mapID, tgt.x, tgt.y)
            if not tCont then
                local zr = ns.ROUTE_ZONES and ns.ROUTE_ZONES[tgt.mapID]
                tCont = (zr and zr.c >= 0) and zr.c or pCont or 1
            end
            if not sameContOnly or not pCont or tCont == pCont then
                shownCount = shownCount + 1
                local grp = byZone[tgt.mapID]
                if not grp then
                    local fpStatus, fpName = GetZoneFlightStatus(tgt.mapID, idsTbl, facCode, clsCode)
                    if fpStatus == "MISSING" then
                        missingZoneFP = missingZoneFP + 1
                    end
                    grp = {
                        mapID    = tgt.mapID,
                        zoneName = ns.GetRouteZoneDisplayName(tgt.mapID),
                        cont     = tCont,
                        fpStatus = fpStatus,
                        fpName   = fpName,
                        hasReady = false,
                        quests   = {},
                        sumWX    = 0,
                        sumWY    = 0,
                        coordN   = 0,
                    }
                    byZone[tgt.mapID] = grp
                end
                if q.isComplete then
                    grp.hasReady = true
                end

                local npcName = GetNpcDisplayName(tgt.npcID)
                local endNpcName = GetNpcDisplayName(tgt.endNpcID)
                local endZoneName = (tgt.endMapID and tgt.endMapID > 0) and ns.GetRouteZoneDisplayName(tgt.endMapID) or nil
                local dungName = GetDungeonDisplayName(tgt.inst)
                local qDistYds = (tWX and pWX and pCont == tCont) and Dist2D(pWX, pWY, tWX, tWY) or 999999
                table.insert(grp.quests, {
                    id              = q.id,
                    title           = q.title,
                    isComplete      = q.isComplete,
                    isDungeonTurnIn = tgt.isDungeonTurnIn,
                    routeCat        = routeCat,
                    mapID           = tgt.mapID,
                    x               = tgt.x,
                    y               = tgt.y,
                    npcName         = npcName,
                    endNpcName      = endNpcName,
                    endZoneName     = endZoneName,
                    endX            = tgt.endX,
                    endY            = tgt.endY,
                    dungName        = dungName,
                    wx              = tWX,
                    wy              = tWY,
                    cont            = tCont,
                    directYards     = qDistYds,
                    kind            = tgt.kind,
                })
                if tWX and tWY then
                    grp.sumWX = grp.sumWX + tWX
                    grp.sumWY = grp.sumWY + tWY
                    grp.coordN = grp.coordN + 1
                end
            end
        end
    end

    local groups = {}
    for _, grp in pairs(byZone) do
        if grp.coordN > 0 then
            grp.centerWX = grp.sumWX / grp.coordN
            grp.centerWY = grp.sumWY / grp.coordN
        end
        grp.sameCont = (not pCont) or (grp.cont == pCont)
        grp.isHere = (pMap == grp.mapID) or (ZONE_HUB_MAP[pMap] == grp.mapID) or (ZONE_HUB_MAP[grp.mapID] == pMap)
        if grp.isHere and grp.cont == pCont and pWX and grp.centerWX and Dist2D(pWX, pWY, grp.centerWX, grp.centerWY) < 700 then
            grp.travel = { secs = math.floor(Dist2D(pWX, pWY, grp.centerWX, grp.centerWY) / RIDE_YDS_PER_SEC + 0.5), viaText = ns.L("ROUTE_VIA_HERE") }
        elseif pCont and pWX and grp.centerWX then
            grp.travel = ComputeTravel(pCont, pWX, pWY, grp.cont, grp.centerWX, grp.centerWY, idsTbl, facCode, clsCode, hearthInfo)
        else
            grp.travel = { secs = 999999, viaText = "" }
        end

        table.sort(grp.quests, function(a, b)
            if a.isComplete ~= b.isComplete then return a.isComplete end
            if math.abs((a.directYards or 0) - (b.directYards or 0)) > 1 then
                return (a.directYards or 0) < (b.directYards or 0)
            end
            return a.id < b.id
        end)
        table.insert(groups, grp)
    end

    local sortedGroups = {}
    if chainMode and pCont and pWX and pWY and #groups > 1 then
        local sameList, otherList = {}, {}
        for _, g in ipairs(groups) do
            if g.sameCont then table.insert(sameList, g) else table.insert(otherList, g) end
        end
        local function GreedySort(src, curC, curX, curY)
            local rem = {}
            for _, g in ipairs(src) do table.insert(rem, g) end
            while #rem > 0 do
                local bestIdx, bestCost, bestTravel = 1, 9999999, nil
                for idx, g in ipairs(rem) do
                    local tr = (curX and g.centerWX)
                        and ComputeTravel(curC, curX, curY, g.cont, g.centerWX, g.centerWY, idsTbl, facCode, clsCode, hearthInfo)
                        or g.travel
                    if tr.secs < bestCost then
                        bestCost = tr.secs
                        bestIdx = idx
                        bestTravel = tr
                    end
                end
                local pick = table.remove(rem, bestIdx)
                if #sortedGroups > 0 and bestTravel then
                    pick.chainFrom = sortedGroups[#sortedGroups].zoneName
                    pick.chainSecs = bestTravel.secs
                    pick.chainVia  = bestTravel.viaText
                end
                table.insert(sortedGroups, pick)
                curC, curX, curY = pick.cont, pick.centerWX or curX, pick.centerWY or curY
            end
            return curC, curX, curY
        end
        local c1, x1, y1 = GreedySort(sameList, pCont, pWX, pWY)
        GreedySort(otherList, c1, x1, y1)
    else
        table.sort(groups, function(a, b)
            if a.hasReady ~= b.hasReady then return a.hasReady end
            if a.sameCont ~= b.sameCont then return a.sameCont end
            local sa = a.travel and a.travel.secs or 999999
            local sb = b.travel and b.travel.secs or 999999
            if sa ~= sb then return sa < sb end
            return a.zoneName < b.zoneName
        end)
        sortedGroups = groups
    end

    -- Build flattened UI row list: continent separator -> Location header -> Quests
    local rows = {}
    local addedOtherBanner = false
    for idx, grp in ipairs(sortedGroups) do
        if not grp.sameCont and not addedOtherBanner and not sameContOnly then
            addedOtherBanner = true
            table.insert(rows, {
                rowType   = "ROUTE_SEP",
                rowKey    = "RSEP:" .. tostring(grp.cont),
                title     = ns.L("ROUTE_OTHER_CONT_HDR"),
                hearthStr = hearthInfo and (hearthInfo.label .. (hearthInfo.ready and "" or (" (" .. ns.L("ROUTE_HEARTH_CD") .. ")"))) or nil,
            })
        end
        local readyCnt = 0
        for _, q in ipairs(grp.quests) do
            if q.isComplete then readyCnt = readyCnt + 1 end
        end
        table.insert(rows, {
            rowType   = "ROUTE_LOC",
            rowKey    = "RLOC:" .. tostring(grp.mapID),
            mapID     = grp.mapID,
            zoneName  = grp.zoneName,
            sameCont  = grp.sameCont,
            isHere    = grp.isHere,
            fpStatus  = grp.fpStatus,
            fpName    = grp.fpName,
            travel    = grp.travel,
            chainFrom = grp.chainFrom,
            chainSecs = grp.chainSecs,
            chainVia  = grp.chainVia,
            questCnt  = #grp.quests,
            readyCnt  = readyCnt,
            firstQ    = grp.quests[1],
            orderIdx  = idx,
        })
        for _, q in ipairs(grp.quests) do
            table.insert(rows, {
                rowType         = "ROUTE_QUEST",
                rowKey          = "RQ:" .. tostring(q.id),
                id              = q.id,
                title           = q.title,
                isComplete      = q.isComplete,
                isDungeonTurnIn = q.isDungeonTurnIn,
                routeCat        = q.routeCat,
                mapID           = q.mapID,
                x               = q.x,
                y               = q.y,
                npcName         = q.npcName,
                endNpcName      = q.endNpcName,
                endZoneName     = q.endZoneName,
                endX            = q.endX,
                endY            = q.endY,
                dungName        = q.dungName,
                zoneName        = grp.zoneName,
                directYards     = q.directYards,
                sameCont        = grp.sameCont,
                kind            = q.kind,
            })
        end
    end

    return rows, {
        locCount      = #sortedGroups,
        shownQuests   = shownCount,
        readyTotal    = readyTotal,
        totalActive   = #liveQuests,
        missingZoneFP = missingZoneFP,
        playerMap     = pMap,
        playerZone    = ns.GetRouteZoneDisplayName(pMap),
    }
end

function ns.ClearRouteWaypoint()
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    local cleared = false
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, false)
        cleared = true
    end
    if C_Map and C_Map.ClearUserWaypoint then
        if (not C_Map.HasUserWaypoint) or C_Map.HasUserWaypoint() then
            pcall(C_Map.ClearUserWaypoint)
            cleared = true
        end
    end
    return cleared
end

function ns.SetRouteWaypoint(item, openWorldMap)
    if not item or not item.mapID or not item.x or not item.y then return end
    if InCombatLockdown and InCombatLockdown() then
        print(ns.L("PREFIX_WARN") .. ns.L("ERR_ROUTE_COMBAT"))
        return
    end

    local settings = ns.EnsureSettings and ns.EnsureSettings() or {}
    local usePin = (settings.routeSetWaypoint ~= false)
    local setOk = false
    if usePin and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local canSet = (not C_Map.CanSetUserWaypointOnMap) or C_Map.CanSetUserWaypointOnMap(item.mapID)
        if canSet then
            local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(item.mapID, item.x / 100.0, item.y / 100.0))
            if ok then
                setOk = true
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                    pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
                end
            end
        end
    end

    if openWorldMap then
        local wm = rawget(_G, "WorldMapFrame")
        if not (wm and wm.IsShown and wm:IsShown()) then
            if type(OpenWorldMap) == "function" then
                pcall(OpenWorldMap, item.mapID)
            elseif type(ToggleWorldMap) == "function" then
                pcall(ToggleWorldMap)
            end
        end
        wm = rawget(_G, "WorldMapFrame")
        if wm and wm.SetMapID then
            pcall(wm.SetMapID, wm, item.mapID)
        end
    end

    local label = item.title or item.zoneName or ("#" .. tostring(item.id or 0))
    local zone = item.zoneName or ns.GetRouteZoneDisplayName(item.mapID)
    if setOk then
        print(ns.L("PREFIX_OK") .. ns.L("MSG_ROUTE_PIN_SET", label, zone, item.x, item.y))
    else
        print(ns.L("PREFIX") .. ns.L("MSG_ROUTE_PIN_COORD", label, zone, item.x, item.y))
    end
end
