-- Core/Snapshot.lua: Guarded SavedVariables logger & AI Prompt Generator
local _, ns = ...

-- Fast bag/bank-only update (zero quest/talent/reputation GC churn during looting or bank sorting!)
function ns.SaveInventoryOnly()
    ns.EnsureSettings()
    local bagsDetailed = ns.ScanBagsDetailed()
    if #bagsDetailed > 0 then
        MykolaCharacterData.bagItems = ns.ToCompactItems(bagsDetailed)
    end
    if ns.IsBankOpen and ns.IsBankOpen() then
        local bankDetailed = ns.ScanBankDetailed()
        MykolaCharacterData.bankItems    = ns.ToCompactItems(bankDetailed)
        MykolaCharacterData.bankLastScan = time and time() or 0
    end
    MykolaCharacterData.timestamp = time and time() or 0
end

function ns.SaveSnapshot(eventName)
    if eventName ~= "PLAYER_LOGOUT" and InCombatLockdown and InCombatLockdown() then
        return
    end
    local settings = ns.EnsureSettings()

    local name = UnitName and UnitName("player") or nil
    local class, race
    if UnitClass then
        local _, clsFile = UnitClass("player")
        class = clsFile
    end
    if UnitRace then
        local locRace, engRace = UnitRace("player")
        race = engRace or locRace
    end
    local level    = UnitLevel and UnitLevel("player") or 0
    local xp       = UnitXP and UnitXP("player") or 0
    local xpMax    = UnitXPMax and UnitXPMax("player") or 0
    local zone     = GetRealZoneText and GetRealZoneText() or ""
    local subZone  = GetSubZoneText and GetSubZoneText() or ""

    if name and name ~= "Unknown" then MykolaCharacterData.name = name end
    if class then MykolaCharacterData.class = class end
    if race then MykolaCharacterData.race = race end
    if level > 0 then MykolaCharacterData.level = level end
    if xpMax > 0 then
        MykolaCharacterData.xp    = xp
        MykolaCharacterData.xpMax = xpMax
    end
    if zone ~= "" then MykolaCharacterData.zone = zone end
    if subZone ~= "" then MykolaCharacterData.subZone = subZone end
    MykolaCharacterData.timestamp = time and time() or 0
    MykolaCharacterData.settings  = settings

    local extras = ns.GetCharacterExtras()
    if extras.faction ~= "" then MykolaCharacterData.faction = extras.faction end
    if extras.hearthstone ~= "" then MykolaCharacterData.hearthstone = extras.hearthstone end
    if extras.gold > 0 or (xpMax > 0 and eventName ~= "PLAYER_LOGOUT") then
        MykolaCharacterData.gold = extras.gold
    end

    -- Coordinates
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if mapID and C_Map.GetPlayerMapPosition then
        MykolaCharacterData.mapID = mapID
        local pos = C_Map.GetPlayerMapPosition(mapID, "player")
        if pos and pos.GetXY then
            local x, y = pos:GetXY()
            if x and y and (x > 0 or y > 0) then
                MykolaCharacterData.coordX = math.floor(x * 1000) / 10
                MykolaCharacterData.coordY = math.floor(y * 1000) / 10
            end
        end
    end

    -- Bags scan (never overwrite with empty table during logout)
    local bagsDetailed = ns.ScanBagsDetailed()
    if #bagsDetailed > 0 then
        MykolaCharacterData.bagItems = ns.ToCompactItems(bagsDetailed)
    end

    -- Bank scan if currently open (preserve cached bank on PLAYER_LOGOUT teardown)
    if ns.IsBankOpen and ns.IsBankOpen() then
        local bankDetailed = ns.ScanBankDetailed()
        if #bankDetailed > 0 or eventName ~= "PLAYER_LOGOUT" then
            MykolaCharacterData.bankItems    = ns.ToCompactItems(bankDetailed)
            MykolaCharacterData.bankLastScan = time and time() or 0
        end
    end
    MykolaCharacterData.bankItems = MykolaCharacterData.bankItems or {}

    -- Live Professions & Skills (only overwrite saved profByLine when live API returned real data!)
    local profByLine, skillsByName, isLiveProfs = ns.ReadProfessions()
    if isLiveProfs and next(profByLine) ~= nil then
        MykolaCharacterData.profByLine = profByLine
    end
    if isLiveProfs and next(skillsByName) ~= nil then
        MykolaCharacterData.skills = skillsByName
    end
    local cRank, cMax = 0, 0
    if profByLine[ns.SKILL.COOKING] then
        cRank = profByLine[ns.SKILL.COOKING].rank or 0
        cMax  = profByLine[ns.SKILL.COOKING].max or 0
    elseif MealbookChar and MealbookChar.skill then
        cRank = MealbookChar.skill.rank or 0
        cMax  = MealbookChar.skill.max or 0
    end
    if cRank > 0 then
        MykolaCharacterData.cookingRank = cRank
        MykolaCharacterData.cookingMax  = cMax
    end

    -- Equipped Gear, Talents, Reputations
    local gear = ns.ScanEquippedGear()
    if #gear > 0 then
        MykolaCharacterData.gear = gear
    end

    local talents = ns.ScanTalents()
    if talents.tabs and #talents.tabs > 0 then
        MykolaCharacterData.talents = talents
    end

    local reps = ns.ScanReputations()
    if #reps > 0 then
        MykolaCharacterData.reputations = reps
    end

    -- Active Quests (guard against PLAYER_LOGOUT client teardown dropping isComplete / level to 1)
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
        local prevByID = {}
        if type(MykolaCharacterData.activeQuests) == "table" then
            for _, pq in ipairs(MykolaCharacterData.activeQuests) do
                if type(pq) == "table" and pq.id then
                    prevByID[pq.id] = pq
                end
            end
        end
        local numEntries = C_QuestLog.GetNumQuestLogEntries()
        local quests = {}
        for i = 1, numEntries do
            local qInfo = C_QuestLog.GetInfo(i)
            if qInfo and not qInfo.isHeader then
                local isComplete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(qInfo.questID) or false
                local qLevel = 0
                if C_QuestLog.GetQuestDifficultyLevel then
                    local okDL, dl = pcall(C_QuestLog.GetQuestDifficultyLevel, qInfo.questID)
                    if okDL and type(dl) == "number" and dl > 0 then
                        qLevel = dl
                    end
                end
                if qLevel <= 1 and type(qInfo.difficultyLevel) == "number" and qInfo.difficultyLevel > qLevel then
                    qLevel = qInfo.difficultyLevel
                end
                if qLevel <= 1 and type(qInfo.level) == "number" and qInfo.level > qLevel then
                    qLevel = qInfo.level
                end
                local prevQ = prevByID[qInfo.questID]
                if eventName == "PLAYER_LOGOUT" and prevQ then
                    if not isComplete and prevQ.isComplete then
                        isComplete = true
                    end
                    if qLevel <= 1 and (tonumber(prevQ.questLevel) or 0) > 1 then
                        qLevel = prevQ.questLevel
                    end
                end
                table.insert(quests, {
                    id         = qInfo.questID,
                    title      = qInfo.title,
                    isComplete = isComplete,
                    questLevel = qLevel,
                })
            end
        end
        if #quests > 0 or (eventName ~= "PLAYER_LOGOUT" and IsLoggedIn and IsLoggedIn()) then
            MykolaCharacterData.activeQuests = quests
        end
    end

    -- Completed Quests
    if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
        local batch = C_QuestLog.GetAllCompletedQuestIDs()
        if type(batch) == "table" and #batch > 0 then
            MykolaCharacterData.completedQuests = batch
        end
    end

    -- Outdated Action Bar Spells (for AI Bridge & mykola_cli.py status)
    if ns.ScanActionBars and ns.BuildOutdatedBarsSnapshot then
        ns.ScanActionBars()
        if eventName ~= "PLAYER_LOGOUT" or (ns.HasSpellBookData and ns.HasSpellBookData()) then
            MykolaCharacterData.outdatedBarSpells = ns.BuildOutdatedBarsSnapshot()
        end
    end

    -- Pre-Raid / Phase 1 BiS progress summary (skip PLAYER_LOGOUT teardown so 0/16 never overwrites real counts)
    if eventName ~= "PLAYER_LOGOUT" and ns.BuildBisRows and ns.GetSavedBisClassAndSpec then
        local curPhase = ns.GetSavedBisPhase and ns.GetSavedBisPhase() or "P0"
        local _, bisStats = ns.BuildBisRows({ phase = curPhase, slotFilter = "ALL" })
        if bisStats then
            MykolaCharacterData.bisSummary = {
                classFile     = bisStats.classFile,
                specKey       = bisStats.specKey,
                phase         = curPhase,
                bisOwnedSlots = bisStats.bisOwnedSlots or 0,
                altOwnedSlots = bisStats.altOwnedSlots or 0,
                totalSlots    = bisStats.totalSlots or 16,
            }
        end
    end
end

-- Strip WoW color/hyperlink/texture escape sequences for clean external AI prompts
local function StripWoWMarkup(text)
    if type(text) ~= "string" then return "" end
    local s = text
    s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
    s = s:gsub("|r", "")
    s = s:gsub("|H.-|h(.-)|h", "%1")
    s = s:gsub("|T.-|t", "")
    s = s:gsub("%%%%", "%%")
    s = s:gsub("%s+", " ")
    return s:match("^%s*(.-)%s*$") or ""
end

local function ShortText(s, maxLen)
    if type(s) ~= "string" or #s <= maxLen then return s or "" end
    local cut = s:sub(1, maxLen - 3)
    -- Avoid cutting mid UTF-8 multi-byte codepoint
    while #cut > 0 do
        local b = string.byte(cut, #cut)
        if b < 128 or b >= 192 then
            if b >= 192 then cut = cut:sub(1, #cut - 1) end
            break
        end
        cut = cut:sub(1, #cut - 1)
    end
    return cut .. "..."
end

local function AggregateBucketItems(list)
    local out = {}
    local byKey = {}
    for _, it in ipairs(list or {}) do
        local loc = it.loc or "BAG"
        local reason = StripWoWMarkup(it.reason or "")
        local k = loc .. ":" .. tostring(it.id or it.name or "?") .. ":" .. reason
        local rec = byKey[k]
        if rec then
            rec.count = rec.count + (tonumber(it.count) or 1)
        else
            rec = {
                id     = it.id,
                loc    = loc,
                name   = StripWoWMarkup(it.name or "?"),
                count  = tonumber(it.count) or 1,
                reason = reason,
                qTitle    = it.questTitle and StripWoWMarkup(it.questTitle) or nil,
                qID       = it.questID,
                questTier = it.questTier,
            }
            byKey[k] = rec
            table.insert(out, rec)
        end
    end
    return out
end

local function ResolveZoneAndNpcText(mapID, npcID)
    local zName = (ns.GetRouteZoneDisplayName and mapID) and ns.GetRouteZoneDisplayName(mapID) or ("Map#" .. tostring(mapID or 0))
    local npcName
    local row = (npcID and npcID > 0 and ns.ROUTE_NPCS) and ns.ROUTE_NPCS[npcID]
    if row then
        local lang = ns.GetLang and ns.GetLang() or "en"
        npcName = (lang == "en" and row.en) or row.ru or row.en
    end
    return StripWoWMarkup(zName), npcName and StripWoWMarkup(npcName) or nil
end

local function DescribeSpecialItem(itemID, itemName, playerFacShort)
    if type(itemID) ~= "number" or itemID <= 0 then return nil, 0 end

    local fi = ns.FOREVER_ITEMS and ns.FOREVER_ITEMS[itemID]
    if fi then
        local kind = fi.kind
        if kind == "SECRET" or kind == "CURRENCY" or kind == "KEY" then
            local desc = fi.key and ns.L and ns.L(fi.key) or kind
            return string.format("Forever %s: %s", kind, StripWoWMarkup(desc)), 95
        elseif kind == "CAMP" then
            local pName = ns.L and ns.L("PROF_NAME_" .. tostring(fi.prof or 0)) or ""
            local desc = fi.key and ns.L and ns.L(fi.key) or ""
            return string.format("Forever Camp (%s): %s", StripWoWMarkup(pName), StripWoWMarkup(desc)), 92
        elseif kind == "CAMP_BP" then
            local pName = ns.L and ns.L("PROF_NAME_" .. tostring(fi.prof or 0)) or ""
            return string.format("Forever Camp Blueprint (%s %d)", StripWoWMarkup(pName), fi.skill or 140), 90
        elseif kind == "FAVOR" then
            local pName = ns.L and ns.L("PROF_NAME_" .. tostring(fi.prof or 0)) or ""
            return string.format("Forever Favor Recipe (%s %d, %d Favor)", StripWoWMarkup(pName), fi.skill or 1, fi.favor or 30), 88
        elseif kind == "STARTER" and fi.q then
            local lang = ns.GetLang and ns.GetLang() or "en"
            local qTitle = (lang ~= "en" and fi.ru and fi.ru ~= "" and fi.ru) or fi.en or ("#" .. tostring(fi.q))
            local statusTag = (ns.IsQuestDone and ns.IsQuestDone(fi.q)) and "DONE" or "Starter"
            local facWarn = ""
            if (fi.fac == "A" or fi.fac == "H") and playerFacShort and fi.fac ~= playerFacShort then
                facWarn = "WRONG_FACTION(" .. fi.fac .. "_ONLY)! "
            elseif fi.fac == "A" or fi.fac == "H" then
                facWarn = fi.fac .. " "
            end
            local turnIn = ""
            if fi.map and fi.x and fi.y then
                local zName, npcName = ResolveZoneAndNpcText(fi.map, fi.npc)
                if npcName then
                    turnIn = string.format(" -> %s (%s [%.1f, %.1f])", npcName, zName, fi.x, fi.y)
                else
                    turnIn = string.format(" -> %s [%.1f, %.1f]", zName, fi.x, fi.y)
                end
            end
            return string.format("%sForever %s [%d] %s%s", facWarn, statusTag, fi.q, StripWoWMarkup(qTitle), turnIn), 96
        end
    end

    if ns.LIBRARY_BOOKS and ns.LIBRARY_BOOKS[itemID] then
        return "Stormwind Library Book (turn in inside Stormwind Library; keep)", 94
    end

    if ns.EvaluateRecipeForPlayer then
        local ok, rec = pcall(ns.EvaluateRecipeForPlayer, itemID)
        if ok and type(rec) == "table" and not rec.known and rec.tier and rec.tier > 0 then
            local tLbl = (rec.tier == 4 and "Main Spec")
                or (rec.tier == 3 and "Off-Spec")
                or (rec.tier == 2 and "Raid/Feast")
                or "Useful"
            local pLbl = rec.profName and StripWoWMarkup(rec.profName) or "Recipe"
            local sLbl = rec.matchedStat and (" -> " .. StripWoWMarkup(rec.matchedStat)) or ""
            return string.format("Recipe (%s%s, %s)", pLbl, sLbl, tLbl), 85
        end
    end

    if ns.GetItemBisMatches then
        local ok, matches = pcall(ns.GetItemBisMatches, itemID, nil, itemName)
        if ok and type(matches) == "table" and #matches > 0 then
            local m = matches[1]
            local spTitle = ns.GetBisSpecTitle and ns.GetBisSpecTitle(m.specKey) or m.specKey
            local rankStr = (m.rank == 1 or m.panel) and "#1 BiS" or ("Alt #" .. tostring(math.max(1, (m.rank or 2) - 1)))
            return string.format("Gear (%s %s)", StripWoWMarkup(spTitle), rankStr), 82
        end
    end

    local meta = ns.GetItemMeta and ns.GetItemMeta(itemID) or {}
    local classID = meta.classID
    local quality = meta.quality or 1
    local lowName = type(itemName) == "string" and (ns.Utf8Lower and ns.Utf8Lower(itemName) or string.lower(itemName)) or ""
    local paddedName = " " .. lowName .. " "
    if classID == 13 or (classID ~= 0 and classID ~= 7 and (paddedName:match("[%s%p]ключ[%s%p]") or lowName:find("ключ от ", 1, true) or lowName:find("ключ к ", 1, true) or lowName:find("ключ від ", 1, true) or lowName:find("ключ до ", 1, true) or paddedName:match("[^%a]keys?[^%a]"))) then
        return "Key (never vendor)", 89
    end
    if classID == 9 then
        return "Recipe/Pattern/Formula", 83
    end
    local qLinks = ns.QUEST_ITEM_LINKS and ns.QUEST_ITEM_LINKS[itemID]
    if qLinks then
        local activeSet = ns.GetActiveQuestSet and ns.GetActiveQuestSet() or {}
        local list = (type(qLinks) == "number") and { qLinks } or qLinks
        local bestQ, bestActive, bestOpen = nil, false, false
        local allDone = true
        for _, qid in ipairs(list) do
            local isDone = ns.IsQuestDone and ns.IsQuestDone(qid)
            if not isDone then allDone = false end
            if activeSet[qid] then
                bestQ = qid
                bestActive = true
                break
            elseif not isDone and not bestOpen then
                bestQ = qid
                bestOpen = true
            elseif not bestQ then
                bestQ = qid
            end
        end
        local qTitle = (bestQ and ns.GetQuestDisplayTitle) and StripWoWMarkup(ns.GetQuestDisplayTitle(bestQ)) or nil
        local label = bestQ and string.format("Quest [%d]%s", bestQ, qTitle and (" " .. qTitle) or "") or "Quest-linked item"
        if bestActive then
            return label .. " (active)", 58
        elseif allDone then
            return label .. " (DONE)", 76
        end
        return label .. " (open)", 80
    end
    if classID == 12 then
        return "Quest item", 79
    end

    -- Optional live WoW tooltip snippet for unknown Forever/custom items (Use/Equip/Quest starter text)
    local tipHint = nil
    local CTI = rawget(_G, "C_TooltipInfo")
    if CTI and type(CTI.GetItemByID) == "function" then
        local okT, data = pcall(CTI.GetItemByID, itemID)
        if okT and type(data) == "table" and type(data.lines) == "table" then
            for _, ln in ipairs(data.lines) do
                local txt = type(ln.leftText) == "string" and StripWoWMarkup(ln.leftText) or ""
                if txt ~= "" and (
                    txt:find("^Использование:") or txt:find("^Use:") or
                    txt:find("^Если на персонаже:") or txt:find("^Equip:") or
                    txt:find("Начинает задание") or txt:find("Begins a Quest")
                ) then
                    tipHint = ShortText(txt, 88)
                    break
                end
            end
        end
    end

    if classID == 2 or classID == 4 then
        local base = tipHint and ("Spare Gear | " .. tipHint) or "Spare Gear"
        return base, (quality >= 3) and 72 or 62
    end
    if classID == 7 or classID == 5 then
        return tipHint or "Trade Good / Reagent", 74
    end
    if tipHint then
        return tipHint, 71
    end
    if quality >= 2 and classID ~= 0 then
        return "Uncommon/Rare Item", 68
    end
    return nil, 40
end

local function CollectOtherInventory(d, buckets, playerFacShort)
    local seenBucket = {}
    for _, bName in ipairs({ "VENDOR", "AUCTION", "KEEP", "TAILS" }) do
        for _, it in ipairs(buckets[bName] or {}) do
            if it.id then
                seenBucket[(it.loc or "BAG") .. ":" .. tostring(it.id)] = true
            end
        end
    end

    local agg = {}
    local aggOrder = {}
    local function ScanList(list, locLabel)
        for _, it in ipairs(list or {}) do
            local iid = tonumber(it.id)
            if iid and iid > 0 then
                local bKey = locLabel .. ":" .. tostring(iid)
                if not seenBucket[bKey] then
                    if not agg[bKey] then
                        agg[bKey] = {
                            id    = iid,
                            loc   = locLabel,
                            name  = StripWoWMarkup(it.name or ("Item#" .. iid)),
                            count = tonumber(it.count) or 1,
                        }
                        table.insert(aggOrder, agg[bKey])
                    else
                        agg[bKey].count = agg[bKey].count + (tonumber(it.count) or 1)
                    end
                end
            end
        end
    end
    ScanList(d.bagItems, "BAG")
    ScanList(d.bankItems, "BANK")

    local annotated = {}
    for _, it in ipairs(aggOrder) do
        local hint, prio = DescribeSpecialItem(it.id, it.name, playerFacShort)
        -- Skip plain hearthstone (6948) and plain containers (classID 1) unless Forever DB knows them
        local skip = (it.id == 6948)
        if not skip then
            local meta = ns.GetItemMeta and ns.GetItemMeta(it.id) or {}
            if meta.classID == 1 and prio < 80 then
                skip = true
            elseif (meta.quality or 1) == 0 and prio < 70 then
                skip = true
            end
        end
        if not skip then
            it.hint = hint
            it.prio = prio
            table.insert(annotated, it)
        end
    end

    table.sort(annotated, function(a, b)
        if a.prio ~= b.prio then return a.prio > b.prio end
        if a.loc ~= b.loc then return a.loc < b.loc end
        return a.id < b.id
    end)
    return annotated
end

local function BuildQuestRouteLookup()
    local qMap = {}
    local topStops = {}
    local flightText = nil

    if ns.BuildQuestRoutePlan then
        local ok, rows = pcall(ns.BuildQuestRoutePlan, true, true, false, "ALL")
        if ok and type(rows) == "table" then
            for _, r in ipairs(rows) do
                if r.rowType == "ROUTE_LOC" then
                    if #topStops < 6 then
                        local tSecs = r.chainSecs or (r.travel and r.travel.secs)
                        local mins = tSecs and tSecs < 90000 and string.format("~%dm", math.max(1, math.floor((tSecs + 30) / 60))) or ""
                        local rawVia = r.chainVia or (r.travel and r.travel.viaText) or ""
                        local via = (rawVia ~= "") and (" " .. StripWoWMarkup(rawVia)) or ""
                        table.insert(topStops, string.format("%s (%d/%d ready%s%s)",
                            StripWoWMarkup(r.zoneName or "?"), r.readyCnt or 0, r.questCnt or 0,
                            mins ~= "" and (", " .. mins) or "", via))
                    end
                elseif r.rowType == "ROUTE_QUEST" and r.id then
                    qMap[r.id] = {
                        zoneName        = r.zoneName and StripWoWMarkup(r.zoneName) or nil,
                        npcName         = r.npcName and StripWoWMarkup(r.npcName) or nil,
                        x               = r.x,
                        y               = r.y,
                        isDungeonTurnIn = r.isDungeonTurnIn,
                        dungName        = r.dungName and StripWoWMarkup(r.dungName) or nil,
                        routeCat        = r.routeCat,
                        kind            = r.kind,
                    }
                end
            end
        end
    end

    if ns.GetKnownFlightSummary then
        local okF, known, total, _, knownList, missingList = pcall(ns.GetKnownFlightSummary)
        if okF and type(known) == "number" and type(total) == "number" and total > 0 then
            local shortK, shortM = {}, {}
            for _, fn in ipairs(knownList or {}) do
                local head = StripWoWMarkup(fn):match("^([^,]+)") or StripWoWMarkup(fn)
                table.insert(shortK, head)
            end
            for _, fn in ipairs(missingList or {}) do
                local head = StripWoWMarkup(fn):match("^([^,]+)") or StripWoWMarkup(fn)
                table.insert(shortM, head)
            end
            flightText = string.format("%d/%d known (%s)", known, total, table.concat(shortK, ", "))
            if #shortM > 0 and #shortM <= 16 then
                flightText = flightText .. " | Missing: " .. table.concat(shortM, ", ")
            end
        end
    end

    return qMap, topStops, flightText
end

-- Build compact or detailed AI-ready prompt directly from SavedVariables + local Forever DBs
function ns.BuildAIPromptText(detailedMode)
    if not (InCombatLockdown and InCombatLockdown()) then
        ns.SaveSnapshot("AI_EXPORT")
    end
    local d = MykolaCharacterData or {}
    local lines = {}
    local function Add(s) table.insert(lines, s) end

    -- Fallback identity fields if pre-fix SavedVariables lacked race/class
    local classVal = d.class
    if (not classVal or classVal == "") and UnitClass then
        local _, c = UnitClass("player")
        classVal = c
    end
    if (not classVal or classVal == "") and type(d.bisSummary) == "table" and d.bisSummary.specKey then
        classVal = tostring(d.bisSummary.specKey):match("^([A-Z]+)_")
    end
    local raceVal = d.race
    if (not raceVal or raceVal == "") and UnitRace then
        local lr, er = UnitRace("player")
        raceVal = er or lr
    end
    local facFull = d.faction or (UnitFactionGroup and UnitFactionGroup("player")) or "?"
    local facShort = (facFull == "Alliance" and "A") or (facFull == "Horde" and "H") or nil

    local xpPct = (d.xpMax and d.xpMax > 0) and math.floor(((d.xp or 0) / d.xpMax) * 100) or 0
    Add(string.format("### WoW Forever (16001) Character: %s (%s %s, %s) — Level %d (%d%% XP)",
        d.name or "?", raceVal or "?", classVal or "?", facFull, d.level or 1, xpPct))
    Add("- **Forever Server Rules & AI Instructions:** Reply in the user's language. Quest Log cap = **40** (NOT 20!). WoW Forever adds Camping (+XP/rested), Craftsman's Writs (`[WRIT]`, quests 94xxx), Reals (dungeon tokens), custom Boats (`Powderfuse Port/Riverglades <-> Steamwheedle Port/Tanaris`, `Stormwind <-> Auberdine`, `Menethil -> Southshore -> Auberdine`), Airships (`Alterac <-> Zephras Isle`, `Mulgore <-> Zephras Isle`), new zones/dungeons (`Hall of Thanes`, `Ruins of Lordaeron`, `Excavation Site: Wetlands`, `City of Dalaran`, `The Drowned City`, `Krol'dok Stronghold`, `Alcaz Prison`, `Blackmaw Hold`, `Shaper's Terrace`). Never advise vendoring Enchanting/Tailoring/Craft reagents, Library Books, Keys, or Quest Tails (`TAILS`).")
    Add(string.format("- **Location:** %s / %s [%.1f, %.1f] | **Hearthstone:** %s | **Gold:** %s",
        d.zone or "?", d.subZone or "?", d.coordX or 0, d.coordY or 0, d.hearthstone or "?",
        ns.FormatMoneyPlain(d.gold or 0)))
    Add("- **Professions:** " .. StripWoWMarkup(ns.GetPrimaryProfSummary(true)))
    if ns.GetLockoutPromptSummary then
        local lockSummary = ns.GetLockoutPromptSummary()
        if lockSummary and lockSummary ~= "" then
            Add("- **Lockouts & Cooldowns:** " .. lockSummary)
        end
    end

    -- Talents (grouped by tree in Detailed)
    if type(d.talents) == "table" and type(d.talents.tabs) == "table" and #d.talents.tabs > 0 then
        local tabParts = {}
        for _, t in ipairs(d.talents.tabs) do
            table.insert(tabParts, string.format("%s (%d)", t.name, t.points or 0))
        end
        local specTag = d.talents.specGroup and (" [Spec " .. tostring(d.talents.specGroup) .. "]") or ""
        local codeTag = d.talents.wowheadCode and (" | `" .. d.talents.wowheadCode .. "`") or ""
        Add("- **Talents" .. specTag .. ":** " .. table.concat(tabParts, " / ") .. codeTag)
        if detailedMode and type(d.talents.spent) == "table" and #d.talents.spent > 0 then
            local byTab, tabOrder = {}, {}
            for _, sp in ipairs(d.talents.spent) do
                local tName = sp.tab or "Talents"
                if not byTab[tName] then
                    byTab[tName] = {}
                    table.insert(tabOrder, tName)
                end
                table.insert(byTab[tName], string.format("%s %d/%d", sp.name, sp.rank, sp.max))
            end
            for _, tName in ipairs(tabOrder) do
                Add("  - " .. tName .. ": " .. table.concat(byTab[tName], ", "))
            end
        end
    end

    -- Action Bar Rank Guard (explicit even when 0 outdated so AI doesn't think check is missing)
    local outdatedBars = d.outdatedBarSpells
    if type(outdatedBars) == "table" then
        if #outdatedBars > 0 then
            local bParts = {}
            for i = 1, math.min(#outdatedBars, 12) do
                local ob = outdatedBars[i]
                table.insert(bParts, string.format("%s [%s #%d] (R%d->R%d%s)",
                    ob.name or "?", ob.bar or "?", ob.slotInBar or ob.slot or 0,
                    ob.currentRank or 0, ob.maxRank or 0, ob.isMacro and ", macro" or ""))
            end
            Add("- **Action Bars (Outdated Ranks: " .. #outdatedBars .. "):** " .. table.concat(bParts, "; "))
        else
            Add("- **Action Bars:** 0 outdated ranks (all scanned buttons/macros up-to-date)")
        end
    end

    -- Quests + Turn-In Coordinates + Route Logistics
    local qRouteMap, topStops, flightText = BuildQuestRouteLookup()
    local quests = d.activeQuests or {}
    local readyQ, activeQ = {}, {}
    local function FormatQuestTag(q, includeInProgressLoc)
        local rInfo = qRouteMap[q.id]
        local catTag = ""
        if rInfo and rInfo.routeCat and rInfo.routeCat ~= "NORMAL" then
            catTag = "[" .. rInfo.routeCat .. "] "
        end
        local locSuffix = ""
        if rInfo and rInfo.zoneName and rInfo.x and rInfo.y then
            if q.isComplete or includeInProgressLoc then
                local arrowLabel = q.isComplete and "-> " or "@ "
                if rInfo.isDungeonTurnIn and rInfo.dungName then
                    locSuffix = string.format(" (%s%s - %s, %s [%.1f, %.1f])",
                        arrowLabel, rInfo.dungName, rInfo.npcName or "?", rInfo.zoneName, rInfo.x, rInfo.y)
                elseif rInfo.npcName then
                    locSuffix = string.format(" (%s%s, %s [%.1f, %.1f])",
                        arrowLabel, rInfo.npcName, rInfo.zoneName, rInfo.x, rInfo.y)
                else
                    locSuffix = string.format(" (%s%s [%.1f, %.1f])", arrowLabel, rInfo.zoneName, rInfo.x, rInfo.y)
                end
            end
        elseif q.isComplete and ns.ROUTE_ENDS and ns.ROUTE_ENDS[q.id] then
            local qe = ns.ROUTE_ENDS[q.id]
            local zName, npcName = ResolveZoneAndNpcText(qe[1], qe[4])
            if qe[2] and qe[3] then
                locSuffix = string.format(" (-> %s%s [%.1f, %.1f])",
                    npcName and (npcName .. ", ") or "", zName, qe[2], qe[3])
            end
        end
        return string.format("%s[%d] %s%s", catTag, q.id or 0, q.title or "?", locSuffix)
    end

    for _, q in ipairs(quests) do
        if q.isComplete then
            table.insert(readyQ, FormatQuestTag(q, true))
        else
            table.insert(activeQ, FormatQuestTag(q, true))
        end
    end
    Add(string.format("- **Quests:** %d/40 active (%d free slots, %d ready to turn in)",
        #quests, math.max(0, 40 - #quests), #readyQ))
    if #readyQ > 0 then
        Add("  - Ready: " .. table.concat(readyQ, "; "))
    end
    if detailedMode and #activeQ > 0 then
        Add("  - In Progress: " .. table.concat(activeQ, "; "))
    end
    if #topStops > 0 then
        local stopLim = detailedMode and #topStops or math.min(3, #topStops)
        local sList = {}
        for i = 1, stopLim do table.insert(sList, topStops[i]) end
        Add("  - Route Stops: " .. table.concat(sList, " -> "))
    end
    if detailedMode and flightText then
        Add("  - Flight Paths: " .. flightText)
    end

    -- Equipped Gear
    local gear = d.gear or {}
    if #gear > 0 then
        if detailedMode then
            Add("- **Equipped Gear:**")
            for _, g in ipairs(gear) do
                local eStr = g.enchantID and (" (ench:" .. g.enchantID .. ")") or ""
                Add(string.format("  - %s: [%d] %s (iLvl %d)%s", g.slotName, g.id, g.name, g.iLvl or 0, eStr))
            end
        else
            local gSum = {}
            for _, g in ipairs(gear) do
                if g.slot == 16 or g.slot == 17 or g.slot == 18 or g.slot == 5 or g.slot == 1 then
                    table.insert(gSum, string.format("%s: %s (iLvl %d)", g.slotName, g.name, g.iLvl or 0))
                end
            end
            if #gSum > 0 then
                Add("- **Key Gear:** " .. table.concat(gSum, " | "))
            end
        end
    end

    -- Pre-Raid / Phase 1 BiS Progress + #1 Targets
    local bisPhase = ns.GetSavedBisPhase and ns.GetSavedBisPhase() or "P0"
    local bisLbl = (bisPhase == "P1") and "Phase 1 BiS" or "Pre-BiS"
    if ns.BuildBisRows then
        local okB, bRows, bStats = pcall(ns.BuildBisRows, { phase = bisPhase, slotFilter = "ALL" })
        if okB and type(bStats) == "table" and bStats.specKey then
            Add(string.format("- **%s (%s):** %d/%d #1 BiS owned (+%d alt slots)",
                bisLbl, bStats.specKey, bStats.bisOwnedSlots or 0,
                bStats.totalSlots or 16, bStats.altOwnedSlots or 0))
            local targets = {}
            local bySlot = {}
            for _, r in ipairs(bRows or {}) do
                if r.rowType == "BIS_SLOT" then
                    bySlot[r.slotKey] = { slot = StripWoWMarkup(r.slotLabel), topOwned = r.topOwnedState, anyOwned = r.anyOwnedState }
                elseif r.rowType == "BIS_ITEM" and r.isBis and bySlot[r.slotKey] and not bySlot[r.slotKey].bisItem then
                    bySlot[r.slotKey].bisItem = r
                end
            end
            for _, sk in ipairs(ns.PREBIS_SLOT_ORDER or {}) do
                local info = bySlot[sk]
                if info and info.bisItem and not info.topOwned then
                    local src = StripWoWMarkup(info.bisItem.src or "?")
                    local ownTag = info.anyOwned and " [have alt]" or ""
                    local bagTag = info.bisItem.owned and (" [" .. tostring(info.bisItem.owned) .. "]") or ""
                    if detailedMode then
                        Add(string.format("  - %s: [%d] %s -> %s%s%s",
                            info.slot, info.bisItem.id or 0, StripWoWMarkup(info.bisItem.name or "?"), src, bagTag, ownTag))
                    elseif #targets < 6 then
                        table.insert(targets, string.format("%s: %s (%s)",
                            info.slot, StripWoWMarkup(info.bisItem.name or "?"), ShortText(src, 42)))
                    end
                end
            end
            if not detailedMode and #targets > 0 then
                Add("  - Top Missing #1 BiS: " .. table.concat(targets, "; "))
            end
        end
    elseif type(d.bisSummary) == "table" and d.bisSummary.specKey then
        local sumLbl = (d.bisSummary.phase == "P1") and "Phase 1 BiS" or "Pre-BiS"
        Add(string.format("- **%s (%s):** %d/%d BiS owned (+%d alt slots)",
            sumLbl, d.bisSummary.specKey, d.bisSummary.bisOwnedSlots or 0,
            d.bisSummary.totalSlots or 16, d.bisSummary.altOwnedSlots or 0))
    end

    -- Crafting Profession Leveling Plans (< 300)
    if ns.EvaluateProfLevelingPlan and type(ns.PROF_CALC_LIST) == "table" then
        local profLines = {}
        for _, pMeta in ipairs(ns.PROF_CALC_LIST) do
            local rank = ns.GetProfRank and ns.GetProfRank(pMeta.line) or 0
            local isSecondary = (pMeta.line == 129 or pMeta.line == 185)
            if rank and rank > 0 and rank < 300 and (detailedMode or not isSecondary) then
                local okP, plan = pcall(ns.EvaluateProfLevelingPlan, { profKey = pMeta.key, fromZero = false, useBuffer = true, useOwned = true })
                if okP and type(plan) == "table" and #(plan.steps or {}) > 0 then
                    local stParts = {}
                    local maxSteps = detailedMode and 8 or 4
                    for i = 1, math.min(#plan.steps, maxSteps) do
                        local st = plan.steps[i]
                        table.insert(stParts, string.format("%d-%d: %s x%d", st.s, st.e, StripWoWMarkup(st.name), st.crafts))
                    end
                    local needParts = {}
                    local function AddNeeds(list, tag, lim)
                        for i = 1, math.min(#(list or {}), lim) do
                            local m = list[i]
                            if (m.buyQty or 0) > 0 then
                                table.insert(needParts, string.format("%s x%d (%s, have %d)",
                                    StripWoWMarkup(m.name), m.buyQty, tag, m.haveQty or 0))
                            end
                        end
                    end
                    AddNeeds(plan.ahList, "AH", detailedMode and 12 or 5)
                    AddNeeds(plan.vendorList, "Vendor", detailedMode and 6 or 2)
                    local buyStr = (#needParts > 0) and (" | Buy: " .. table.concat(needParts, ", ")) or " | All mats owned!"
                    table.insert(profLines, string.format("%s (%d->300): %s%s%s",
                        StripWoWMarkup(plan.title or pMeta.key), plan.fromSkill or rank,
                        table.concat(stParts, "; "),
                        (#plan.steps > maxSteps) and (", ... +" .. (#plan.steps - maxSteps) .. " steps") or "",
                        buyStr))
                end
            end
        end
        if #profLines > 0 then
            Add("- **Professions < 300 Leveling Plan (+20% buffer, minus Bags+Bank):**")
            for _, pl in ipairs(profLines) do
                Add("  - " .. pl)
            end
        end
    end

    -- Reagent Sorter + Quest Tails (Aggregated, markup-clean)
    local buckets, totals = ns.CollectCategorizedView()
    local aggVendor  = AggregateBucketItems(buckets.VENDOR)
    local aggAuction = AggregateBucketItems(buckets.AUCTION)
    local aggKeep    = AggregateBucketItems(buckets.KEEP)
    local aggTails   = AggregateBucketItems(buckets.TAILS or {})

    Add(string.format("- **Quest Tails (Bags+Bank):** %d detected", #aggTails))
    if #aggTails > 0 then
        local tParts = {}
        local tLim = detailedMode and 30 or 10
        for i = 1, math.min(#aggTails, tLim) do
            local it = aggTails[i]
            local tailTag = (it.questTier == (ns.QUEST_TAIL_TIER and ns.QUEST_TAIL_TIER.TAIL or 2)) and "DONE_TAIL" or "FORGOTTEN_OPEN"
            table.insert(tParts, string.format("[%s] [%d] %s x%d -> %s ([%s] %s)",
                it.loc, it.id or 0, it.name, it.count,
                tailTag,
                tostring(it.qID or "?"), it.qTitle or it.reason or "?"))
        end
        if #aggTails > tLim then
            table.insert(tParts, string.format("... +%d more", #aggTails - tLim))
        end
        Add("  - Tails: " .. table.concat(tParts, "; "))
    end

    Add(string.format("- **Reagent Sorter:** Vendor %d (%s) | Auction %d (%s) | Keep %d",
        #buckets.VENDOR, ns.FormatMoneyPlain(totals.VENDOR),
        #buckets.AUCTION, ns.FormatMoneyPlain(totals.AUCTION),
        #buckets.KEEP))

    local function FormatBucketList(title, list, maxItems)
        if #list == 0 then return end
        local itemsOut = {}
        for i = 1, math.min(#list, maxItems) do
            local it = list[i]
            table.insert(itemsOut, string.format("[%s] [%d] %s x%d (%s)",
                it.loc, it.id or 0, it.name, it.count, it.reason or ""))
        end
        if #list > maxItems then
            table.insert(itemsOut, string.format("... +%d more", #list - maxItems))
        end
        Add("  - " .. title .. ": " .. table.concat(itemsOut, "; "))
    end

    FormatBucketList("Auction", aggAuction, detailedMode and 40 or 12)
    FormatBucketList("Vendor", aggVendor, detailedMode and 30 or 8)
    FormatBucketList("Keep", aggKeep, detailedMode and 40 or 8)

    -- Other Non-Reagent Bag & Bank Items (Forever Secrets, Camp Utilities, Writs, Library Books, Keys, Recipes, Rep Items, Gear)
    local otherItems = CollectOtherInventory(d, buckets, facShort)
    if #otherItems > 0 then
        local oLim = detailedMode and 100 or 20
        local oParts = {}
        for i = 1, math.min(#otherItems, oLim) do
            local it = otherItems[i]
            local h = it.hint and (not detailedMode and ShortText(it.hint, 52) or it.hint) or nil
            if h and h ~= "" then
                table.insert(oParts, string.format("[%s] [%d] %s x%d (%s)",
                    it.loc, it.id, it.name, it.count, h))
            else
                table.insert(oParts, string.format("[%s] [%d] %s x%d",
                    it.loc, it.id, it.name, it.count))
            end
        end
        if #otherItems > oLim then
            table.insert(oParts, string.format("... +%d more", #otherItems - oLim))
        end
        Add(string.format("- **Bags & Bank Other Items (%d unique, non-reagent):** %s",
            #otherItems, table.concat(oParts, "; ")))
    end

    -- Reputations (detailed only, excluding pure Neutral 0/3000 untouched)
    if detailedMode and type(d.reputations) == "table" and #d.reputations > 0 then
        local repParts = {}
        for _, r in ipairs(d.reputations) do
            if r.reaction ~= 4 or (r.value or 0) ~= 0 then
                table.insert(repParts, string.format("%s: %s (%d/%d)", r.name, r.standing, r.value or 0, r.max or 0))
            end
        end
        if #repParts > 0 then
            Add("- **Notable Reputations:** " .. table.concat(repParts, "; "))
        end
    end

    return table.concat(lines, "\n")
end
