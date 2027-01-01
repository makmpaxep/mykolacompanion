-- Core\TalentAdvisor.lua: Talent preset selection, Forever v2 code import/export, and NEXT point solver
local _, ns = ...

ns.CLASS_ORDER = {
    "PRIEST", "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "SHAMAN", "MAGE", "WARLOCK", "DRUID",
}

ns.ROLE_COLORS = {
    LEVEL = { 0.35, 0.88, 0.45 },
    DPS   = { 1.00, 0.42, 0.35 },
    TANK  = { 0.38, 0.72, 1.00 },
    HEAL  = { 0.32, 0.92, 0.80 },
    PVP   = { 0.90, 0.50, 1.00 },
    CUSTOM= { 1.00, 0.82, 0.25 },
}

local SPEC_ICON_SPELL = {
    PRIEST_SHADOW_LVL   = 15473,   -- Shadowform
    PRIEST_SHADOW_RAID  = 15286,   -- Vampiric Embrace
    PRIEST_DISC_DUNGEON = 402174,  -- Penance
    PRIEST_DISC_RAID    = 10060,   -- Power Infusion
    PRIEST_HOLY_PENANCE = 402174,  -- Penance
    PRIEST_HOLY_RAID    = 401859,  -- Prayer of Mending
    WARRIOR_ARMS_LVL    = 12294,   -- Mortal Strike
    WARRIOR_FURY_RAID   = 23881,   -- Bloodthirst
    WARRIOR_PROT_TANK   = 23922,   -- Shield Slam
    PALADIN_RET_LVL     = 20375,   -- Seal of Command
    PALADIN_PROT_TANK   = 20925,   -- Holy Shield
    PALADIN_HOLY_RAID   = 1311606, -- Holy Shock
    HUNTER_BM_LVL       = 19574,   -- Bestial Wrath
    HUNTER_MM_RAID      = 1299346, -- Trueshot Aura
    HUNTER_SV_MELEE     = 19306,   -- Counterattack
    ROGUE_COMBAT_LVL    = 13877,   -- Blade Flurry
    ROGUE_ASSASSIN_PVE  = 399956,  -- Mutilate
    ROGUE_SUB_PVP       = 16511,   -- Hemorrhage
    SHAMAN_ENH_LVL      = 17364,   -- Stormstrike
    SHAMAN_TANK         = 16268,   -- Spirit Weapons
    SHAMAN_ELE_RAID     = 16166,   -- Lightning Mastery
    SHAMAN_RESTO_RAID   = 408521,  -- Riptide
    MAGE_FROST_LVL      = 11426,   -- Ice Barrier
    MAGE_ARCANE_RAID    = 12042,   -- Arcane Power
    MAGE_FIRE_RAID      = 11129,   -- Combustion
    WARLOCK_AFF_LVL     = 18265,   -- Siphon Life
    WARLOCK_DEMO_RAID   = 19028,   -- Soul Link
    WARLOCK_DESTRO_RAID = 412758,  -- Incinerate
    DRUID_FERAL_CAT     = 17007,   -- Leader of the Pack
    DRUID_FERAL_BEAR    = 407995,  -- Primal Bite
    DRUID_BAL_RAID      = 24858,   -- Moonkin Form
    DRUID_RESTO_RAID    = 408120,  -- Wild Growth
}

local lastEvalCache = nil

function ns.GetSpellIconTexture(spellID)
    if type(spellID) == "number" and spellID > 0 then
        local CS = rawget(_G, "C_Spell")
        if CS and type(CS.GetSpellTexture) == "function" then
            local ok, tex = pcall(CS.GetSpellTexture, spellID)
            if ok and tex then return tex end
        end
        local gsTex = rawget(_G, "GetSpellTexture")
        if type(gsTex) == "function" then
            local ok, tex = pcall(gsTex, spellID)
            if ok and tex then return tex end
        end
    end
    return ns.ICON_FALLBACK or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function ns.GetBuildIcon(build)
    if not build then
        return ns.ICON_FALLBACK or "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    local spID = SPEC_ICON_SPELL[build.id]
    if not spID and build.classFile and build.order and ns.FOREVER_CLASS_NODES then
        local clsData = ns.FOREVER_CLASS_NODES[build.classFile]
        local spMap = clsData and clsData.spellByNode
        if spMap then
            for i = #build.order, 1, -1 do
                local st = build.order[i]
                if st and st.node and spMap[st.node] then
                    spID = spMap[st.node]
                    break
                end
            end
        end
    end
    return ns.GetSpellIconTexture(spID)
end

local function GetCustomByClassStore()
    if type(MykolaAccountData) ~= "table" then
        MykolaAccountData = {}
    end
    if type(MykolaAccountData.customTalentBuilds) ~= "table" then
        MykolaAccountData.customTalentBuilds = {}
    end
    return MykolaAccountData.customTalentBuilds
end

local function EnsureTalentStore()
    if type(MykolaCharacterData) ~= "table" then
        MykolaCharacterData = {}
    end
    if type(MykolaCharacterData.talentBuilds) ~= "table" then
        MykolaCharacterData.talentBuilds = {}
    end
    local tb = MykolaCharacterData.talentBuilds
    if type(tb.selectedBySpec) ~= "table" then tb.selectedBySpec = {} end
    if type(tb.previewByClass) ~= "table" then tb.previewByClass = {} end
    local acctCustom = GetCustomByClassStore()
    if type(tb.customByClass) == "table" and next(tb.customByClass) ~= nil then
        for cls, list in pairs(tb.customByClass) do
            if type(list) == "table" then
                acctCustom[cls] = acctCustom[cls] or {}
                local seen = {}
                for _, ex in ipairs(acctCustom[cls]) do
                    if ex and ex.id then seen[ex.id] = true end
                end
                for _, oldB in ipairs(list) do
                    if oldB and oldB.id and not seen[oldB.id] then
                        table.insert(acctCustom[cls], oldB)
                        seen[oldB.id] = true
                    end
                end
            end
        end
        tb.customByClass = {}
    end
    return tb, acctCustom
end

function ns.GetPlayerClassFile()
    local _, cls = UnitClass("player")
    return cls or "PRIEST"
end

function ns.GetClassDisplayName(classFile)
    local tbl = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
    if type(tbl) == "table" and type(tbl[classFile]) == "string" and tbl[classFile] ~= "" then
        return tbl[classFile]
    end
    return ns.L("CLASS_" .. tostring(classFile))
end

function ns.GetTalentDisplayInfo(classFile, nodeID, liveInfo)
    local CS = rawget(_G, "C_Spell")
    local name, spellID
    if liveInfo then
        local CT = rawget(_G, "C_Traits")
        local CCT = rawget(_G, "C_ClassTalents")
        local configID = ns.GetActiveConfigIDForSpec and ns.GetActiveConfigIDForSpec()
            or (CCT and CCT.GetActiveConfigID and CCT.GetActiveConfigID())
        local entryID = (type(liveInfo.activeEntry) == "table" and liveInfo.activeEntry.entryID)
            or (type(liveInfo.entryIDs) == "table" and liveInfo.entryIDs[1])
        if CT and configID and entryID and CT.GetEntryInfo and CT.GetDefinitionInfo then
            local okE, entry = pcall(CT.GetEntryInfo, configID, entryID)
            if okE and type(entry) == "table" and entry.definitionID then
                local okD, def = pcall(CT.GetDefinitionInfo, entry.definitionID)
                if okD and type(def) == "table" then
                    spellID = def.overriddenSpellID or def.spellID
                    name = def.overrideName
                end
            end
        end
    end
    local clsData = ns.FOREVER_CLASS_NODES and ns.FOREVER_CLASS_NODES[classFile]
    if not spellID and clsData and clsData.spellByNode then
        spellID = clsData.spellByNode[nodeID]
    end
    if (not name or name == "") and spellID and CS and type(CS.GetSpellName) == "function" then
        local okN, sn = pcall(CS.GetSpellName, spellID)
        if okN and type(sn) == "string" and sn ~= "" then
            name = sn
        end
    end
    if (not name or name == "") and type(GetSpellInfo) == "function" and spellID then
        local okN, sn = pcall(GetSpellInfo, spellID)
        if okN and type(sn) == "string" and sn ~= "" then
            name = sn
        end
    end
    return name, spellID
end

function ns.GetBuildsForClass(classFile)
    local _, acctCustom = EnsureTalentStore()
    local list = {}
    local presets = (ns.TALENT_BUILDS and ns.TALENT_BUILDS[classFile]) or {}
    for _, b in ipairs(presets) do
        table.insert(list, b)
    end
    local custom = acctCustom[classFile]
    if type(custom) == "table" then
        for _, c in ipairs(custom) do
            table.insert(list, c)
        end
    end
    return list
end

function ns.GetBuildByID(classFile, buildID)
    if not buildID then return nil end
    for _, b in ipairs(ns.GetBuildsForClass(classFile)) do
        if b.id == buildID then return b end
    end
    return nil
end

function ns.GetPreviewClass()
    local tb = EnsureTalentStore()
    return tb.selectedPreviewClass or ns.GetPlayerClassFile()
end

function ns.SetPreviewClass(classFile)
    if not (ns.FOREVER_CLASS_NODES and ns.FOREVER_CLASS_NODES[classFile]) then return end
    local tb = EnsureTalentStore()
    tb.selectedPreviewClass = classFile
end

function ns.GetSelectedBuildID(classFile, specGroup)
    local tb = EnsureTalentStore()
    local playerCls = ns.GetPlayerClassFile()
    classFile = classFile or playerCls
    local id
    if classFile == playerCls then
        local spec = specGroup or (ns.GetActiveSpecIndex and ns.GetActiveSpecIndex()) or 1
        id = tb.selectedBySpec[spec]
    else
        id = tb.previewByClass[classFile]
    end
    if id and ns.GetBuildByID(classFile, id) then
        return id
    end
    local list = ns.GetBuildsForClass(classFile)
    return list[1] and list[1].id or nil
end

function ns.SelectTalentBuild(buildID, classFile)
    local tb = EnsureTalentStore()
    local playerCls = ns.GetPlayerClassFile()
    classFile = classFile or playerCls
    if not ns.GetBuildByID(classFile, buildID) then return false end
    if classFile == playerCls then
        local spec = (ns.GetActiveSpecIndex and ns.GetActiveSpecIndex()) or 1
        tb.selectedBySpec[spec] = buildID
    else
        tb.previewByClass[classFile] = buildID
    end
    lastEvalCache = nil
    if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
    return true
end

function ns.GetBuildTitle(build)
    if not build then return "?" end
    if build.customTitle then return build.customTitle end
    if build.titleKey then return ns.L(build.titleKey) end
    return build.id or "?"
end

function ns.GetBuildSummary(build)
    if not build then return "" end
    if build.customSummary then return build.customSummary end
    if build.summaryKey then return ns.L(build.summaryKey) end
    return ""
end

local function DetectClassFromUrl(urlStr)
    if type(urlStr) ~= "string" then return nil end
    local lower = urlStr:lower()
    local clsMatch = lower:match("talent%-calc/([a-z]+)/")
    if clsMatch then
        local upper = clsMatch:upper()
        if ns.FOREVER_CLASS_NODES and ns.FOREVER_CLASS_NODES[upper] then
            return upper
        end
    end
    return nil
end

local function SplitDashThree(code)
    local parts = {}
    local cur = {}
    for i = 1, #code do
        local ch = code:sub(i, i)
        if ch == "-" then
            table.insert(parts, table.concat(cur))
            cur = {}
            if #parts == 2 then
                table.insert(parts, code:sub(i + 1))
                return parts[1] or "", parts[2] or "", parts[3] or ""
            end
        else
            table.insert(cur, ch)
        end
    end
    table.insert(parts, table.concat(cur))
    return parts[1] or "", parts[2] or "", parts[3] or ""
end

function ns.ParseForeverTalentCode(rawInput, fallbackClass)
    if type(rawInput) ~= "string" then return nil, "TALENT_IMPORT_EMPTY" end
    local text = rawInput:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil, "TALENT_IMPORT_EMPTY" end

    local detectedCls = DetectClassFromUrl(text)
    local classFile = detectedCls or fallbackClass or ns.GetPlayerClassFile()
    local clsData = ns.FOREVER_CLASS_NODES and ns.FOREVER_CLASS_NODES[classFile]
    if not (clsData and clsData.trees) then return nil, "TALENT_IMPORT_BAD" end

    -- Extract talent code portion after talent-calc/<class>/ or directly
    local code = text:match("talent%-calc/[^/]+/([^/%s?#]+)") or text:match("([vV]?%d*%-*%d*%-*%d+[_t0-9]*)") or text
    -- Strip ONLY the single version digit (e.g. "v2"), NEVER greedy digits into Tree 1!
    code = code:gsub("^[vV]%d", "")
    code = code:gsub("_.*$", "")
    if code == "" or not code:match("^[0-9%-]+$") then
        return nil, "TALENT_IMPORT_BAD"
    end

    local s1, s2, s3 = SplitDashThree(code)
    local segs = { s1, s2, s3 }
    local nodes = {}
    local counts = { 0, 0, 0 }
    local order = {}
    local perTreeSteps = { {}, {}, {} }

    for t = 1, 3 do
        local treeNodes = clsData.trees[t] or {}
        local seg = segs[t] or ""
        for slot = 1, math.min(#seg, #treeNodes) do
            local d = tonumber(seg:sub(slot, slot)) or 0
            if d > 0 then
                local nid = treeNodes[slot]
                local maxR = (clsData.maxByNode and clsData.maxByNode[nid]) or d
                if d > maxR then d = maxR end
                nodes[nid] = d
                counts[t] = counts[t] + d
                table.insert(perTreeSteps[t], { node = nid, target = d, tree = t })
            end
        end
    end

    local total = counts[1] + counts[2] + counts[3]
    if total <= 0 then
        return nil, "TALENT_IMPORT_BAD"
    end

    -- Order primary tree first, then secondary trees, preserving tree slot sequence
    local treeRank = { 1, 2, 3 }
    table.sort(treeRank, function(a, b)
        if counts[a] == counts[b] then return a < b end
        return counts[a] > counts[b]
    end)
    local curLvl = 10
    for _, t in ipairs(treeRank) do
        for _, st in ipairs(perTreeSteps[t]) do
            local eLvl = curLvl + st.target - 1
            st.lvl = (curLvl == eLvl) and tostring(curLvl) or (curLvl .. "-" .. eLvl)
            curLvl = eLvl + 1
            table.insert(order, st)
        end
    end

    local splitStr = string.format("%d/%d/%d", counts[1], counts[2], counts[3])
    -- Simple deterministic hash so distinct custom builds with the same split never collide
    local h = 5381
    for i = 1, #code do
        h = (h * 33 + string.byte(code, i)) % 65536
    end
    return {
        id            = string.format("CUSTOM_%s_%d_%d_%d_%04X", classFile, counts[1], counts[2], counts[3], h),
        classFile     = classFile,
        role          = "CUSTOM",
        split         = splitStr,
        customTitle   = ns.L("TALENT_CUSTOM_NAME", splitStr),
        customSummary = ns.L("TALENT_CUSTOM_DESC", total),
        nodes         = nodes,
        order         = order,
        isCustom      = true,
    }, nil
end

function ns.ImportCustomBuild(rawInput, targetClass, customName)
    local parsed, errKey = ns.ParseForeverTalentCode(rawInput, targetClass)
    if not parsed then
        return nil, errKey
    end
    if type(customName) == "string" then
        local trimmed = customName:gsub("^%s+", ""):gsub("%s+$", "")
        if trimmed ~= "" then
            parsed.customTitle = trimmed .. " (" .. parsed.split .. ")"
        end
    end
    local _, acctCustom = EnsureTalentStore()
    local arr = acctCustom[parsed.classFile]
    if type(arr) ~= "table" then
        arr = {}
        acctCustom[parsed.classFile] = arr
    end
    local replaced = false
    for idx, existing in ipairs(arr) do
        if existing.id == parsed.id then
            arr[idx] = parsed
            replaced = true
            break
        end
    end
    if not replaced then
        table.insert(arr, parsed)
    end
    ns.SelectTalentBuild(parsed.id, parsed.classFile)
    return parsed, nil
end

function ns.DeleteCustomBuild(classFile, buildID)
    local _, acctCustom = EnsureTalentStore()
    local arr = acctCustom[classFile]
    if type(arr) ~= "table" then return end
    for i = #arr, 1, -1 do
        if arr[i].id == buildID then
            table.remove(arr, i)
        end
    end
    local sel = ns.GetSelectedBuildID(classFile)
    if sel == buildID then
        local list = ns.GetBuildsForClass(classFile)
        if list[1] then
            ns.SelectTalentBuild(list[1].id, classFile)
        end
    end
    lastEvalCache = nil
    if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
end

function ns.ExportBuildToCode(build)
    if not (build and build.nodes and ns.FOREVER_CLASS_NODES) then return "" end
    local clsData = ns.FOREVER_CLASS_NODES[build.classFile]
    if not (clsData and clsData.trees) then return "" end
    local sub = { "", "", "" }
    for t = 1, 3 do
        local s = {}
        for _, nid in ipairs(clsData.trees[t] or {}) do
            table.insert(s, tostring(build.nodes[nid] or 0))
        end
        sub[t] = table.concat(s):gsub("0+$", "")
    end
    local body
    if sub[2] == "" and sub[3] == "" then
        body = sub[1]
    elseif sub[2] == "" then
        body = sub[1] .. "--" .. sub[3]
    elseif sub[3] == "" then
        body = sub[1] .. "-" .. sub[2]
    else
        body = sub[1] .. "-" .. sub[2] .. "-" .. sub[3]
    end
    return "v2" .. body .. "_t0"
end

function ns.ExportBuildToUrl(build)
    return ns.ExportBuildToCode(build)
end

local function ReadLiveTreeState(classFile)
    local liveByNode = {}
    local spentTotal = 0
    local unspentPts = 0
    local isPlayer = (classFile == ns.GetPlayerClassFile())
    if not isPlayer then
        return liveByNode, 0, 0, false
    end

    local CT  = rawget(_G, "C_Traits")
    local configID = ns.GetActiveConfigIDForSpec and ns.GetActiveConfigIDForSpec()
    if type(CT) == "table" and type(configID) == "number" and configID > 0 and type(CT.GetConfigInfo) == "function" then
            local okCfg, cfg = pcall(CT.GetConfigInfo, configID)
            local treeID = okCfg and type(cfg) == "table" and type(cfg.treeIDs) == "table" and cfg.treeIDs[1]
            if type(treeID) == "number" and type(CT.GetTreeNodes) == "function" then
                if type(CT.GetTreeCurrencyInfo) == "function" then
                    local okCur, curList = pcall(CT.GetTreeCurrencyInfo, configID, treeID, true)
                    if okCur and type(curList) == "table" and curList[1] then
                        unspentPts = tonumber(curList[1].quantity) or 0
                    end
                end
                local okNodes, nodeIDs = pcall(CT.GetTreeNodes, treeID)
                if okNodes and type(nodeIDs) == "table" then
                    for _, nid in ipairs(nodeIDs) do
                        local okN, info = pcall(CT.GetNodeInfo, configID, nid)
                        if okN and type(info) == "table" and info.isVisible ~= false then
                            local cur = tonumber(info.currentRank) or 0
                            if cur <= 0 then cur = tonumber(info.ranksPurchased) or 0 end
                            liveByNode[nid] = {
                                cur          = cur,
                                max          = tonumber(info.maxRanks) or 1,
                                canBuy       = info.canPurchaseRank and true or false,
                                posY         = tonumber(info.posY) or 0,
                                info         = info,
                            }
                            spentTotal = spentTotal + cur
                        end
                    end
                end
                return liveByNode, spentTotal, unspentPts, true
            end
    end

    if unspentPts == 0 and type(UnitCharacterPoints) == "function" then
        local okU, p = pcall(UnitCharacterPoints, "player")
        if okU and type(p) == "number" then unspentPts = p end
    end
    return liveByNode, spentTotal, unspentPts, true
end

function ns.ExportCurrentTalentsToCode(classFile)
    local cls = classFile or ns.GetPlayerClassFile()
    if cls ~= ns.GetPlayerClassFile() then return "" end
    local liveByNode, spentTotal = ReadLiveTreeState(cls)
    if not spentTotal or spentTotal <= 0 then return "" end
    local nodes = {}
    for nid, info in pairs(liveByNode) do
        if info and (info.cur or 0) > 0 then
            nodes[nid] = info.cur
        end
    end
    if not next(nodes) then return "" end
    return ns.ExportBuildToCode({ classFile = cls, nodes = nodes })
end

function ns.SaveCurrentTalentsAsBuild(customName)
    local cls = ns.GetPlayerClassFile()
    local code = ns.ExportCurrentTalentsToCode(cls)
    if not code or code == "" then
        return nil, "TALENT_SAVE_EMPTY"
    end
    return ns.ImportCustomBuild(code, cls, customName)
end

function ns.EvaluateTalentPlan(classFileOverride, buildIDOverride)
    local playerCls = ns.GetPlayerClassFile()
    local classFile = classFileOverride or playerCls
    local buildID   = buildIDOverride or ns.GetSelectedBuildID(classFile)
    local build     = ns.GetBuildByID(classFile, buildID)
    if not build then return nil end

    local liveByNode, spentTotal, unspentPts, isPlayerLive = ReadLiveTreeState(classFile)
    local targetNodes = build.nodes or {}
    local clsData     = ns.FOREVER_CLASS_NODES and ns.FOREVER_CLASS_NODES[classFile] or {}
    local maxByNode   = clsData.maxByNode or {}

    local matchedPts = 0
    local totalTarget = 0
    local offPlanPts = 0
    local byNode = {}

    for nid, tgt in pairs(targetNodes) do
        totalTarget = totalTarget + tgt
        local live = liveByNode[nid]
        local cur = live and live.cur or 0
        matchedPts = matchedPts + math.min(cur, tgt)
        if cur > tgt then
            offPlanPts = offPlanPts + (cur - tgt)
        end
        local name, spellID = ns.GetTalentDisplayInfo(classFile, nid, live and live.info)
        byNode[nid] = {
            nodeID  = nid,
            cur     = cur,
            target  = tgt,
            max     = (live and live.max) or maxByNode[nid] or tgt,
            canBuy  = live and live.canBuy or false,
            state   = (isPlayerLive and cur >= tgt) and "DONE" or "PLANNED",
            name    = name or ("#" .. tostring(nid)),
            spellID = spellID,
        }
    end

    for nid, live in pairs(liveByNode) do
        if live.cur > 0 and not targetNodes[nid] then
            offPlanPts = offPlanPts + live.cur
            local name, spellID = ns.GetTalentDisplayInfo(classFile, nid, live.info)
            byNode[nid] = {
                nodeID  = nid,
                cur     = live.cur,
                target  = 0,
                max     = live.max or 1,
                canBuy  = live.canBuy,
                state   = "EXTRA",
                name    = name or ("#" .. tostring(nid)),
                spellID = spellID,
            }
        elseif live.cur > (targetNodes[nid] or 0) and byNode[nid] then
            byNode[nid].state = "EXTRA"
        end
    end

    -- Determine NEXT recommended step & build roadmap step rows
    local nextStepIdx = nil
    local nextNodeID  = nil
    if isPlayerLive then
        -- Priority 1: first uncompleted step in build.order that Blizzard currently allows buying!
        for idx, st in ipairs(build.order or {}) do
            local rec = byNode[st.node]
            if rec and rec.cur < st.target and rec.canBuy then
                nextStepIdx = idx
                nextNodeID  = st.node
                break
            end
        end
        -- Priority 2: any uncompleted target node Blizzard currently allows buying (if player changed order)
        if not nextNodeID then
            for _, rec in pairs(byNode) do
                if rec and rec.target and rec.cur < rec.target and rec.canBuy then
                    nextNodeID = rec.nodeID
                    for idx, st in ipairs(build.order or {}) do
                        if st.node == nextNodeID and rec.cur < st.target then
                            nextStepIdx = idx
                            break
                        end
                    end
                    break
                end
            end
        end
        -- Priority 3 (e.g. 0 unspent points right now): point to first upcoming uncompleted step
        if not nextNodeID then
            for idx, st in ipairs(build.order or {}) do
                local rec = byNode[st.node]
                if rec and rec.cur < st.target then
                    nextStepIdx = idx
                    nextNodeID  = st.node
                    break
                end
            end
        end
    end

    if nextNodeID and byNode[nextNodeID] then
        byNode[nextNodeID].state = "NEXT"
        local nextStep = build.order[nextStepIdx]
        byNode[nextNodeID].nextTarget  = (nextStep and nextStep.target) or byNode[nextNodeID].target
        byNode[nextNodeID].nextStepIdx = nextStepIdx
        if nextStep and nextStep.lvl then
            byNode[nextNodeID].lvl = nextStep.lvl
        end
    end

    local stepsOut = {}
    for idx, st in ipairs(build.order or {}) do
        local rec = byNode[st.node] or {}
        local stepDone = isPlayerLive and ((rec.cur or 0) >= (st.target or 1))
        if not rec.stepIdx or (not stepDone and (rec.cur or 0) < (st.target or 1) and not rec.activeStepSet) then
            rec.stepIdx = idx
            rec.lvl = st.lvl
            if not stepDone then rec.activeStepSet = true end
        end
        table.insert(stepsOut, {
            idx     = idx,
            nodeID  = st.node,
            tree    = st.tree,
            lvl     = st.lvl,
            target  = st.target,
            cur     = rec.cur or 0,
            max     = rec.max or st.target,
            name    = rec.name or st.key or ("#" .. tostring(st.node)),
            spellID = rec.spellID,
            done    = stepDone,
            isNext  = (idx == nextStepIdx),
        })
    end

    local res = {
        build       = build,
        classFile   = classFile,
        isPlayer    = isPlayerLive,
        matchedPts  = matchedPts,
        totalTarget = totalTarget,
        spentTotal  = spentTotal,
        unspentPts  = unspentPts,
        offPlanPts  = offPlanPts,
        byNode      = byNode,
        nextNodeID  = nextNodeID,
        nextStepIdx = nextStepIdx,
        steps       = stepsOut,
    }
    if classFile == playerCls then
        lastEvalCache = res
    end
    return res
end

function ns.InvalidateTalentCache()
    lastEvalCache = nil
end

function ns.GetTalentNodeAdvice(nodeID)
    if not nodeID then return nil end
    local eval = lastEvalCache or ns.EvaluateTalentPlan(ns.GetPlayerClassFile())
    if not (eval and eval.byNode) then return nil end
    return eval.byNode[nodeID], eval
end
