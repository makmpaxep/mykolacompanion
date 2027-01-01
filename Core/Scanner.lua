-- Core/Scanner.lua: Containers, Auctionator, Quests, Equipped Gear, Talents & Reputations
local _, ns = ...

local EQUIP_SLOTS = {
    { 1,  "Head" },
    { 2,  "Neck" },
    { 3,  "Shoulder" },
    { 15, "Back" },
    { 5,  "Chest" },
    { 9,  "Wrist" },
    { 10, "Hands" },
    { 6,  "Waist" },
    { 7,  "Legs" },
    { 8,  "Feet" },
    { 11, "Finger1" },
    { 12, "Finger2" },
    { 13, "Trinket1" },
    { 14, "Trinket2" },
    { 16, "MainHand" },
    { 17, "OffHand" },
    { 18, "Ranged" },
}

function ns.GetItemMeta(itemID, link)
    local name, itemLink, quality, itemLevel, sellPrice, icon, classID
    local query = link or itemID

    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if getInfo and query then
        local iName, iLink, iQuality, iLvl, _, _, _, _, _, iTex, iSell, iClass = getInfo(query)
        name      = iName
        itemLink  = iLink or link
        quality   = iQuality
        itemLevel = iLvl
        icon      = iTex
        sellPrice = iSell
        classID   = iClass
    end

    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if getInstant and (itemID or link) then
        local _, _, _, _, instantIcon, instantClass = getInstant(itemID or link)
        icon    = icon or instantIcon
        classID = classID or instantClass
    end

    if not icon and C_Item and C_Item.GetItemIconByID and itemID then
        icon = C_Item.GetItemIconByID(itemID)
    end

    return {
        name      = name,
        link      = itemLink,
        quality   = quality,
        itemLevel = itemLevel,
        sellPrice = sellPrice or 0,
        icon      = icon or ns.ICON_FALLBACK,
        classID   = classID,
    }
end

function ns.IsAuctionatorReady()
    return Auctionator and Auctionator.API and Auctionator.API.v1
        and type(Auctionator.API.v1.GetAuctionPriceByItemID) == "function"
end

function ns.GetLiveAHPrice(itemID, link)
    if not ns.IsAuctionatorReady() then
        return nil
    end
    if link and type(Auctionator.API.v1.GetAuctionPriceByItemLink) == "function" then
        local ok, price = pcall(Auctionator.API.v1.GetAuctionPriceByItemLink, "MykolaCompanion", link)
        if ok and type(price) == "number" and price > 0 then
            return price
        end
    end
    if itemID then
        local ok, price = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, "MykolaCompanion", itemID)
        if ok and type(price) == "number" and price > 0 then
            return price
        end
    end
    return nil
end

function ns.IsQuestDone(questID)
    if not questID then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, questID)
        if ok and done then return true end
    elseif IsQuestFlaggedCompleted then
        local ok, done = pcall(IsQuestFlaggedCompleted, questID)
        if ok and done then return true end
    end
    if MykolaCharacterData and type(MykolaCharacterData.completedQuests) == "table" then
        for _, id in ipairs(MykolaCharacterData.completedQuests) do
            if id == questID then return true end
        end
    end
    return false
end

function ns.ScanContainerDetailed(bagID)
    local items = {}
    local numSlots = 0
    if C_Container and C_Container.GetContainerNumSlots then
        numSlots = C_Container.GetContainerNumSlots(bagID) or 0
    elseif GetContainerNumSlots then
        numSlots = GetContainerNumSlots(bagID) or 0
    end

    for slotID = 1, numSlots do
        local itemID, count, itemName, link, quality, icon, isLocked, hasNoValue
        if C_Container and C_Container.GetContainerItemInfo then
            local info = C_Container.GetContainerItemInfo(bagID, slotID)
            if info then
                itemID     = info.itemID
                count      = info.stackCount
                link       = info.hyperlink
                itemName   = info.itemName
                quality    = info.quality
                icon       = info.iconFileID
                isLocked   = info.isLocked
                hasNoValue = info.hasNoValue and true or false
            end
        else
            if GetContainerItemID then
                itemID = GetContainerItemID(bagID, slotID)
            end
            if GetContainerItemInfo then
                local tex, itemCount, locked, iQuality, _, _, itemLink, _, noValue = GetContainerItemInfo(bagID, slotID)
                icon       = tex
                count      = itemCount
                isLocked   = locked
                quality    = iQuality
                link       = itemLink
                hasNoValue = noValue and true or false
            end
        end

        if itemID then
            local meta = ns.GetItemMeta(itemID, link)
            if not itemName and link then
                itemName = link:match("%[(.-)%]")
            end
            table.insert(items, {
                bag       = bagID,
                slot      = slotID,
                id        = itemID,
                name      = itemName or meta.name or ("Item#" .. itemID),
                count     = count or 1,
                quality   = quality or meta.quality or 1,
                link      = link or meta.link,
                icon      = icon or meta.icon or ns.ICON_FALLBACK,
                sellPrice  = hasNoValue and 0 or (meta.sellPrice or 0),
                hasNoValue = hasNoValue,
                classID    = meta.classID,
                isLocked   = isLocked and true or false,
            })
        end
    end
    return items
end

function ns.ScanBagsDetailed()
    local allItems = {}
    local bags = ns.GetBagIDs and ns.GetBagIDs() or { 0, 1, 2, 3, 4, 5 }
    for _, b in ipairs(bags) do
        for _, it in ipairs(ns.ScanContainerDetailed(b)) do
            table.insert(allItems, it)
        end
    end
    return allItems
end

function ns.ScanBankDetailed()
    local allBankItems = {}
    local bankBags = ns.GetBankBagIDs and ns.GetBankBagIDs() or { -1 }
    for _, b in ipairs(bankBags) do
        for _, it in ipairs(ns.ScanContainerDetailed(b)) do
            table.insert(allBankItems, it)
        end
    end
    return allBankItems
end

function ns.ToCompactItems(detailedList)
    local compact = {}
    for _, it in ipairs(detailedList) do
        table.insert(compact, {
            id    = it.id,
            name  = it.name,
            count = it.count,
        })
    end
    return compact
end

function ns.ScanEquippedGear()
    local gear = {}
    if not (GetInventoryItemLink or GetInventoryItemID) then
        return gear
    end
    local getDetLvl = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    for _, sInfo in ipairs(EQUIP_SLOTS) do
        local slot, slotName = sInfo[1], sInfo[2]
        local okL, link   = pcall(GetInventoryItemLink or function() return nil end, "player", slot)
        local okI, itemID = pcall(GetInventoryItemID or function() return nil end, "player", slot)
        link   = okL and link or nil
        itemID = okI and itemID or nil
        if link and not itemID then
            itemID = tonumber(link:match("item:(%d+)"))
        end
        if itemID then
            local meta = ns.GetItemMeta(itemID, link)
            local iLvl = meta.itemLevel or 0
            if link and getDetLvl then
                local okD, dLvl = pcall(getDetLvl, link)
                if okD and type(dLvl) == "number" and dLvl > 0 then
                    iLvl = dLvl
                end
            end
            local enchID = link and tonumber(link:match("item:%d+:(%d+)")) or 0
            table.insert(gear, {
                slot      = slot,
                slotName  = slotName,
                id        = itemID,
                name      = (link and link:match("%[(.-)%]")) or meta.name or ("Item#" .. itemID),
                quality   = meta.quality or 1,
                iLvl      = iLvl,
                enchantID = (enchID and enchID > 0) and enchID or nil,
            })
        end
    end
    return gear
end

local function GetTraitNodeDisplayName(configID, info)
    local CT = rawget(_G, "C_Traits")
    local CS = rawget(_G, "C_Spell")
    if not (CT and info) then return nil, nil end
    local entryID = (type(info.activeEntry) == "table" and info.activeEntry.entryID)
        or (type(info.entryIDs) == "table" and info.entryIDs[1])
    if not entryID or type(CT.GetEntryInfo) ~= "function" then return nil, nil end
    local okE, entry = pcall(CT.GetEntryInfo, configID, entryID)
    if not (okE and type(entry) == "table" and entry.definitionID and type(CT.GetDefinitionInfo) == "function") then
        return nil, nil
    end
    local okD, def = pcall(CT.GetDefinitionInfo, entry.definitionID)
    if not (okD and type(def) == "table") then return nil, nil end
    local spID = def.overriddenSpellID or def.spellID
    local name = def.overrideName
    if (not name or name == "") and spID and CS and type(CS.GetSpellName) == "function" then
        local okN, sn = pcall(CS.GetSpellName, spID)
        if okN and type(sn) == "string" and sn ~= "" then
            name = sn
        end
    end
    return name, spID
end

local function BuildWowheadForeverCode(byNodeID)
    if type(byNodeID) ~= "table" or type(ns.FOREVER_CLASS_NODES) ~= "table" then return nil end
    local _, clsFile = UnitClass("player")
    local clsData = clsFile and ns.FOREVER_CLASS_NODES[clsFile]
    if not (clsData and clsData.trees) then return nil end
    local sub = { "", "", "" }
    for t = 1, 3 do
        local list = clsData.trees[t] or {}
        local s = {}
        for _, nid in ipairs(list) do
            table.insert(s, tostring(byNodeID[nid] or 0))
        end
        local str = table.concat(s)
        str = str:gsub("0+$", "")
        sub[t] = str
    end
    local code
    if sub[2] == "" and sub[3] == "" then
        code = sub[1]
    elseif sub[2] == "" then
        code = sub[1] .. "--" .. sub[3]
    elseif sub[3] == "" then
        code = sub[1] .. "-" .. sub[2]
    else
        code = sub[1] .. "-" .. sub[2] .. "-" .. sub[3]
    end
    if code == "" then return nil end
    return "v2" .. code .. "_t0"
end

function ns.GetActiveSpecIndex()
    if type(GetActiveTalentGroup) == "function" then
        local ok, g = pcall(GetActiveTalentGroup)
        if ok and type(g) == "number" and g >= 1 then return g end
    end
    local CS = rawget(_G, "C_SpecializationInfo")
    if type(CS) == "table" and type(CS.GetActiveSpecGroup) == "function" then
        local ok, g = pcall(CS.GetActiveSpecGroup)
        if ok and type(g) == "number" and g >= 1 then return g end
    end
    return 1
end

function ns.GetActiveConfigIDForSpec()
    local CCT = rawget(_G, "C_ClassTalents")
    local CS  = rawget(_G, "C_SpecializationInfo")
    local CT  = rawget(_G, "C_Traits")
    local activeCfg = CCT and CCT.GetActiveConfigID and select(2, pcall(CCT.GetActiveConfigID))
    if type(activeCfg) == "number" and activeCfg > 0 and CT and type(CT.ConfigHasStagedChanges) == "function" then
        local okS, staged = pcall(CT.ConfigHasStagedChanges, activeCfg)
        if okS and staged then
            return activeCfg
        end
    end
    if type(CS) == "table" and type(CS.GetActiveSpecGroup) == "function" and type(CS.GetCombatConfigIDForSpecGroup) == "function" then
        local okG, grp = pcall(CS.GetActiveSpecGroup)
        if okG and type(grp) == "number" and grp > 0 then
            local okCfg, cfgID = pcall(CS.GetCombatConfigIDForSpecGroup, grp)
            if okCfg and type(cfgID) == "number" and cfgID > 0 then
                return cfgID
            end
        end
    end
    if type(activeCfg) == "number" and activeCfg > 0 then
        return activeCfg
    end
    return nil
end

function ns.ScanTalents()
    local res = { tabs = {}, spent = {}, byNodeID = {}, specGroup = ns.GetActiveSpecIndex() }

    -- WoW Forever 16001 modern C_Traits path (prefers active spec config, respects staged clicks)
    local CT = rawget(_G, "C_Traits")
    local configID = ns.GetActiveConfigIDForSpec()
    if type(CT) == "table" and type(configID) == "number" and configID > 0 and type(CT.GetConfigInfo) == "function" then
            local okCfg, cfg = pcall(CT.GetConfigInfo, configID)
            local treeID = okCfg and type(cfg) == "table" and type(cfg.treeIDs) == "table" and cfg.treeIDs[1]
            if type(treeID) == "number" and type(CT.GetTreeNodes) == "function" then
                res.treeID = treeID
                res.configID = configID

                local groupToIdx = {}
                if type(CT.GetGroupDisplayInfoByTreeID) == "function" then
                    local okG, displays = pcall(CT.GetGroupDisplayInfoByTreeID, treeID)
                    if okG and type(displays) == "table" and #displays > 0 then
                        local sorted = {}
                        for _, g in ipairs(displays) do table.insert(sorted, g) end
                        table.sort(sorted, function(a, b)
                            return (a.orderIndex or 0) < (b.orderIndex or 0)
                        end)
                        for idx, g in ipairs(sorted) do
                            if g.groupID then
                                groupToIdx[g.groupID] = idx
                            end
                            table.insert(res.tabs, {
                                name    = g.displayName or ("Tab " .. idx),
                                points  = 0,
                                groupID = g.groupID,
                            })
                        end
                    end
                end

                local okNodes, nodeIDs = pcall(CT.GetTreeNodes, treeID)
                if okNodes and type(nodeIDs) == "table" then
                    for _, nodeID in ipairs(nodeIDs) do
                        local okN, info = pcall(CT.GetNodeInfo, configID, nodeID)
                        if okN and type(info) == "table" and info.isVisible ~= false then
                            local rk = tonumber(info.currentRank)
                                or tonumber(info.activeRank)
                                or tonumber(info.ranksPurchased)
                                or 0
                            res.byNodeID[nodeID] = rk

                            local tabIdx
                            if type(info.groupIDs) == "table" then
                                for _, gid in ipairs(info.groupIDs) do
                                    if groupToIdx[gid] then
                                        tabIdx = groupToIdx[gid]
                                        break
                                    end
                                end
                            end
                            local tabObj = tabIdx and res.tabs[tabIdx]
                            if tabObj then
                                tabObj.points = (tabObj.points or 0) + rk
                            end

                            if rk > 0 then
                                local tName, spID = GetTraitNodeDisplayName(configID, info)
                                table.insert(res.spent, {
                                    tab     = (tabObj and tabObj.name) or "Talents",
                                    name    = tName or ("Node#" .. tostring(nodeID)),
                                    rank    = rk,
                                    max     = tonumber(info.maxRanks) or rk,
                                    nodeID  = nodeID,
                                    spellID = spID,
                                })
                            end
                        end
                    end
                end

                res.wowheadCode = BuildWowheadForeverCode(res.byNodeID)
                if #res.tabs > 0 or next(res.byNodeID) ~= nil then
                    return res
                end
            end
        end

    -- Legacy Classic GetNumTalentTabs fallback
    if not (GetNumTalentTabs and GetTalentTabInfo) then
        return res
    end
    local okN, numTabs = pcall(GetNumTalentTabs)
    if not okN or type(numTabs) ~= "number" or numTabs <= 0 then
        return res
    end

    for t = 1, numTabs do
        local okT, r1, r2, r3, _, r5 = pcall(GetTalentTabInfo, t)
        if okT then
            local tabName = (type(r1) == "string" and r1) or r2 or ("Tab " .. t)
            local pts     = (type(r1) == "string" and r3) or r5
            if type(pts) ~= "number" and GetNumTalents and GetTalentInfo then
                pts = 0
                local okNT, numTal = pcall(GetNumTalents, t)
                if okNT and type(numTal) == "number" then
                    for i = 1, numTal do
                        local okTi, _, _, _, _, rk = pcall(GetTalentInfo, t, i)
                        if okTi then pts = pts + (tonumber(rk) or 0) end
                    end
                end
            end
            table.insert(res.tabs, { name = tabName, points = tonumber(pts) or 0 })

            if GetNumTalents and GetTalentInfo then
                local okNT, numTal = pcall(GetNumTalents, t)
                if okNT and type(numTal) == "number" then
                    for i = 1, numTal do
                        local okTi, tName, _, _, _, rank, maxRank = pcall(GetTalentInfo, t, i)
                        local rk = okTi and (tonumber(rank) or 0) or 0
                        if rk > 0 then
                            table.insert(res.spent, {
                                tab  = tabName,
                                name = tName or ("Talent#" .. i),
                                rank = rk,
                                max  = tonumber(maxRank) or rk,
                            })
                        end
                    end
                end
            end
        end
    end
    return res
end

function ns.ScanReputations()
    local reps = {}
    local C = rawget(_G, "C_Reputation")
    if type(C) == "table" and type(C.GetNumFactions) == "function" and type(C.GetFactionDataByIndex) == "function" then
        local okN, count = pcall(C.GetNumFactions)
        if okN and type(count) == "number" and count > 0 then
            for i = 1, count do
                local okF, d = pcall(C.GetFactionDataByIndex, i)
                if okF and type(d) == "table" and type(d.name) == "string" and d.name ~= "" then
                    local isPureHeader = d.isHeader and not d.isHeaderWithRep
                    if not isPureHeader then
                        local reaction = d.reaction or 4
                        local low  = d.currentReactionThreshold or 0
                        local high = d.nextReactionThreshold or 1
                        local cur  = d.currentStanding or 0
                        table.insert(reps, {
                            id       = d.factionID or 0,
                            name     = d.name,
                            reaction = reaction,
                            standing = rawget(_G, "FACTION_STANDING_LABEL" .. tostring(reaction)) or tostring(reaction),
                            value    = cur - low,
                            max      = high - low,
                        })
                    end
                end
            end
        end
        return reps
    end

    local getN = rawget(_G, "GetNumFactions")
    local getF = rawget(_G, "GetFactionInfo")
    if type(getN) == "function" and type(getF) == "function" then
        local okN, count = pcall(getN)
        if okN and type(count) == "number" and count > 0 then
            for i = 1, count do
                local okF, name, _, standing, low, high, val, _, _, isHeader, _, hasRep, _, _, fID = pcall(getF, i)
                if okF and type(name) == "string" and name ~= "" and not (isHeader and not hasRep) then
                    local r = standing or 4
                    table.insert(reps, {
                        id       = fID or 0,
                        name     = name,
                        reaction = r,
                        standing = rawget(_G, "FACTION_STANDING_LABEL" .. tostring(r)) or tostring(r),
                        value    = (val or 0) - (low or 0),
                        max      = (high or 1) - (low or 0),
                    })
                end
            end
        end
    end
    return reps
end

function ns.GetCharacterExtras()
    local gold = 0
    if GetMoney then
        local okM, m = pcall(GetMoney)
        if okM and type(m) == "number" then gold = m end
    end
    local hs = ""
    if GetBindLocation then
        local okH, loc = pcall(GetBindLocation)
        if okH and type(loc) == "string" then hs = loc end
    end
    local faction = ""
    if UnitFactionGroup then
        local okF, f = pcall(UnitFactionGroup, "player")
        if okF and type(f) == "string" then faction = f end
    end
    return { gold = gold, hearthstone = hs, faction = faction }
end
