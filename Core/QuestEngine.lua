-- Core/QuestEngine.lua: Safe Detection of Completed Quest Leftovers (TAIL) & Forgotten Quest Items (FORGOTTEN)
local _, ns = ...

local Q_TIER = ns.QUEST_TAIL_TIER

-- Reusable dungeon boss-summon, portal, douse & T0.5 chain-visibility tools: never flag as disposable TAILS
local REUSABLE_QUEST_TOOLS = {
    [22115] = true, -- Extra-Dimensional Ghost Revealer (Anthion Harmon & Bodley visibility incl. 8995/8996)
    [21986] = true, -- Banner of Provocation (BRD Ring of Law: summons Theldren)
    [22056] = true, -- Brazier of Beckoning (UBRS: summons Lord Valthalak)
    [22049] = true, -- Brazier of Beckoning (Stratholme: Jarien & Sothos)
    [22050] = true, -- Brazier of Beckoning (LBRS: Mor Grayhoof)
    [22051] = true, -- Brazier of Beckoning (DM:E: Isalien)
    [22052] = true, -- Brazier of Beckoning (Scholomance: Kormok)
    [22057] = true, -- Brazier of Invocation (permanent T0.5 summon tool)
    [22014] = true, -- Hallowed Brazier (T0.5 quest tool)
    [21984] = true, -- Left Piece of Lord Valthalak's Amulet
    [22046] = true, -- Right Piece of Lord Valthalak's Amulet
    [22047] = true, -- Top Piece of Lord Valthalak's Amulet
    [22048] = true, -- Lord Valthalak's Amulet
    [17333] = true, -- Aqual Quintessence (Molten Core douse)
    [22754] = true, -- Eternal Quintessence (Molten Core reusable douse)
    [17191] = true, -- Scepter of Celebras (Maraudon portal)
    [19931] = true, -- Gurubashi Mojo Madness (ZG Edge of Madness)
    [10589] = true, -- Oathstone of Ysera's Dragonflight
}

local cachedActiveSet = nil
local evalCache = {}

function ns.InvalidateQuestCache()
    cachedActiveSet = nil
    for k in pairs(evalCache) do
        evalCache[k] = nil
    end
end

function ns.GetActiveQuestSet()
    if cachedActiveSet then
        return cachedActiveSet
    end
    local set = {}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        local okN, numEntries = pcall(C_QuestLog.GetNumQuestLogEntries)
        if okN and type(numEntries) == "number" then
            for i = 1, numEntries do
                local okI, info = pcall(C_QuestLog.GetInfo, i)
                if okI and type(info) == "table" and not info.isHeader and info.questID and info.questID > 0 then
                    set[info.questID] = true
                end
            end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        local okN, numEntries = pcall(GetNumQuestLogEntries)
        if okN and type(numEntries) == "number" then
            for i = 1, numEntries do
                local okQ, _, _, _, isHeader, _, _, _, questID = pcall(GetQuestLogTitle, i)
                if okQ and not isHeader and type(questID) == "number" and questID > 0 then
                    set[questID] = true
                end
            end
        end
    elseif MykolaCharacterData and type(MykolaCharacterData.activeQuests) == "table" then
        for _, q in ipairs(MykolaCharacterData.activeQuests) do
            if q and q.id then
                set[q.id] = true
            end
        end
    end
    cachedActiveSet = set
    return set
end

local function GetPlayerFactionCode()
    if UnitFactionGroup then
        local ok, fac = pcall(UnitFactionGroup, "player")
        if ok and fac == "Horde" then
            return "H"
        elseif ok and fac == "Alliance" then
            return "A"
        end
    end
    return nil
end

local function IsKeyItem(itemID, classID, name)
    if classID == 13 or (Enum and Enum.ItemClass and classID == Enum.ItemClass.Key) then
        return true
    end
    -- Avoid false positives on Consumables (classID 0, e.g. "ключевая вода", "зелье Зимних Ключей") or Trade Goods (7)
    if classID == 0 or classID == 7 then
        return false
    end
    if type(name) == "string" and name ~= "" then
        local low = ns.Utf8Lower and ns.Utf8Lower(name) or string.lower(name)
        local padded = " " .. low .. " "
        if padded:match("[%s%p]ключ[%s%p]") or low:find("ключ от ", 1, true) or low:find("ключ к ", 1, true) or low:find("ключ від ", 1, true) or low:find("ключ до ", 1, true) then
            return true
        end
        if padded:match("[^%a]keys?[^%a]") then
            return true
        end
    end
    return false
end

local function CollectQuestIDs(itemID)
    local out = {}
    local seen = {}
    local function Add(q)
        if type(q) == "number" and q > 0 and not seen[q] then
            seen[q] = true
            table.insert(out, q)
        end
    end

    local raw = ns.QUEST_ITEM_LINKS and ns.QUEST_ITEM_LINKS[itemID]
    if type(raw) == "number" then
        Add(raw)
    elseif type(raw) == "table" then
        for _, q in ipairs(raw) do Add(q) end
    end

    local dd = rawget(_G, "DonData")
    local ddLinks = dd and dd.tables and dd.tables.ATT_QUESTITEMS and dd.tables.ATT_QUESTITEMS[itemID]
    if type(ddLinks) == "table" then
        for _, q in ipairs(ddLinks) do Add(q) end
    end

    return out
end

local function ResolveQuestMeta(qID)
    local m = ns.QUEST_META and ns.QUEST_META[qID]
    if m then
        return m
    end
    local dd = rawget(_G, "DonData")
    local qRow = dd and dd.tables and dd.tables.ATT_QUESTS and dd.tables.ATT_QUESTS[qID]
    if type(qRow) == "table" then
        local flags = type(qRow[8]) == "string" and qRow[8] or ""
        return {
            fac = (qRow[4] == "A" or qRow[4] == "H") and qRow[4] or nil,
            lvl = tonumber(qRow[5]) or 0,
            rep = flags:find("r", 1, true) and true or false,
            en  = type(qRow[13]) == "string" and qRow[13] or "",
        }
    end
    return {}
end

function ns.GetQuestDisplayTitle(qID, meta)
    local m = meta or ResolveQuestMeta(qID)
    local lang = ns.GetLang and ns.GetLang() or "en"
    if lang == "ru" or lang == "uk" then
        if type(m.ru) == "string" and m.ru ~= "" then return m.ru end
        if type(m.en) == "string" and m.en ~= "" then return m.en end
    else
        if type(m.en) == "string" and m.en ~= "" then return m.en end
        if type(m.ru) == "string" and m.ru ~= "" then return m.ru end
    end
    return "#" .. tostring(qID)
end

-- Returns { tier = TAIL|FORGOTTEN, questID, questTitle, questLevel } or nil
function ns.EvaluateQuestItem(itemID, entry)
    if not itemID then return nil end

    -- Fast cache hit only when no entry overrides metadata
    if not entry and evalCache[itemID] ~= nil then
        return evalCache[itemID] ~= false and evalCache[itemID] or nil
    end

    local function ReturnCached(val)
        if not entry then
            evalCache[itemID] = val or false
        end
        return val
    end

    -- 1. Hard safety exclusions: Library books, reusable quest tools, protected quests, professions, food, trade goods
    if ns.LIBRARY_BOOKS and ns.LIBRARY_BOOKS[itemID] then
        return ReturnCached(nil)
    end
    if REUSABLE_QUEST_TOOLS[itemID] then
        return ReturnCached(nil)
    end
    local qProt = ns.QUEST_PROTECTED and ns.QUEST_PROTECTED[itemID]
    if qProt and not ns.IsQuestDone(qProt.q) then
        return ReturnCached(nil)
    end
    local fi = ns.FOREVER_ITEMS and ns.FOREVER_ITEMS[itemID]
    if fi and fi.protect and fi.kind ~= "STARTER" then
        return ReturnCached(nil)
    end
    if ns.EvaluateFoodForPlayer and ns.EvaluateFoodForPlayer(itemID) then
        return ReturnCached(nil)
    end

    local meta = (ns.GetItemMeta and ns.GetItemMeta(itemID, entry and entry.link)) or {}
    local classID   = (entry and entry.classID) or meta.classID
    local name      = (entry and entry.name) or meta.name
    local sellPrice = (entry and entry.sellPrice) or meta.sellPrice or 0

    if not classID then
        local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if getInstant then
            local _, _, _, _, _, cID = getInstant(itemID)
            classID = cID
        end
    end

    if ns.IsCraftReagentItem and ns.IsCraftReagentItem(itemID, classID) then
        return ReturnCached(nil)
    end

    -- 2. Never classify Keys or Gear/Containers/Recipes/TradeGoods/Consumables (unless unsellable quest starter)
    if IsKeyItem(itemID, classID, name) then
        return ReturnCached(nil)
    end

    local qIDs = CollectQuestIDs(itemID)
    if #qIDs == 0 then
        return ReturnCached(nil)
    end

    local myFac = GetPlayerFactionCode()
    local activeSet = ns.GetActiveQuestSet()
    local anyStarter = false
    local doneQuests = {}
    local openQuests = {}

    for _, qID in ipairs(qIDs) do
        local qm = ResolveQuestMeta(qID)
        if qm.st then anyStarter = true end
        local facOk = (not myFac) or (not qm.fac) or (qm.fac == myFac)
        if facOk then
            if qm.rep then
                -- Repeatable quest item (Faire / Un'Goro / Rep): never mark as leftover!
                return ReturnCached(nil)
            end
            if activeSet[qID] then
                -- Currently active in quest log: keep untouched!
                return ReturnCached(nil)
            end
            if ns.IsQuestDone(qID) then
                table.insert(doneQuests, { id = qID, meta = qm })
            else
                table.insert(openQuests, { id = qID, meta = qm })
            end
        end
    end

    -- 3. Strict item-class guard so normal gear / potions / consumables are never misflagged
    local isQuestClass = (classID == 12) or (Enum and Enum.ItemClass and classID == Enum.ItemClass.Questitem)
    if not isQuestClass then
        -- Allow non-Quest class ONLY for unsellable quest starters (e.g. classID 0/15 with sellPrice == 0)
        if not (anyStarter and sellPrice == 0 and classID ~= 2 and classID ~= 4 and classID ~= 1 and classID ~= 7 and classID ~= 9) then
            return ReturnCached(nil)
        end
    end

    -- 4. Verdict: TAIL (all faction quests completed) vs FORGOTTEN (uncompleted, none in log)
    if #doneQuests > 0 and #openQuests == 0 then
        local first = doneQuests[1]
        return ReturnCached({
            tier       = Q_TIER.TAIL,
            questID    = first.id,
            questTitle = ns.GetQuestDisplayTitle(first.id, first.meta),
            questLevel = first.meta.lvl or 0,
        })
    end

    if #openQuests > 0 then
        local first = openQuests[1]
        return ReturnCached({
            tier       = Q_TIER.FORGOTTEN,
            questID    = first.id,
            questTitle = ns.GetQuestDisplayTitle(first.id, first.meta),
            questLevel = first.meta.lvl or 0,
            isStarter  = anyStarter,
        })
    end

    return ReturnCached(nil)
end
