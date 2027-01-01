-- Core/SpellRanks.lua: Spellbook Rank Index, Action Bar + Macro Scanner & Safe Upgrader
local _, ns = ...

local MAX_ACTION_SLOTS = 180
local ROMAN_DIGITS = { I = 1, V = 5, X = 10 }

local spellBookIndex   = {} -- [normSpellKey] = { name, maxRank, maxSpellID, maxSubtext, icon }
local spellBookByID    = {} -- [spellID] = normSpellKey
local lastScanEntries  = {} -- ordered list of outdated / downrank / macro entries
local issueBySlot      = {} -- [actionSlot] = entry
local forgottenCount   = 0
local totalEntryCount  = 0
local uncachedAsked    = {}

local function Trim(s)
    return (s and s:match("^%s*(.-)%s*$")) or ""
end

local function RomanToNumber(numeral)
    if not numeral or numeral == "" then return nil end
    local total, prev = 0, 0
    for i = #numeral, 1, -1 do
        local v = ROMAN_DIGITS[numeral:sub(i, i)]
        if not v then return nil end
        total = (v < prev) and (total - v) or (total + v)
        prev = v
    end
    return total
end

local function ParseRankNumber(subText)
    if type(subText) ~= "string" or subText == "" then
        return nil
    end
    local n = subText:match("(%d+)")
    return n and tonumber(n) or nil
end

local function StripRankNumeral(name, subText)
    if type(name) ~= "string" then return "" end
    local base, numeral = name:match("^(.-)%s+([IVX]+)$")
    local rankNum = ParseRankNumber(subText)
    if base and rankNum and RomanToNumber(numeral) == rankNum then
        return base
    end
    return name
end

local function NormalizeSpellKey(name, subText)
    local stripped = Trim(StripRankNumeral(name or "", subText))
    return ns.Utf8Lower and ns.Utf8Lower(stripped) or string.lower(stripped)
end

local function GetSpellNameSafe(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local n = C_Spell.GetSpellName(spellID)
        if n and n ~= "" then return n end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if info and info.name then return info.name end
    end
    if GetSpellInfo then
        return (GetSpellInfo(spellID))
    end
    return nil
end

local function GetSpellSubtextSafe(spellID, hintSubName)
    if type(hintSubName) == "string" and hintSubName ~= "" then
        return hintSubName
    end
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellSubtext then
        local st = C_Spell.GetSpellSubtext(spellID)
        if st and st ~= "" then return st end
    end
    if GetSpellSubtext then
        local st = GetSpellSubtext(spellID)
        if st and st ~= "" then return st end
    end
    if C_Spell and C_Spell.IsSpellDataCached and C_Spell.RequestLoadSpellData then
        if not C_Spell.IsSpellDataCached(spellID) and not uncachedAsked[spellID] then
            uncachedAsked[spellID] = true
            pcall(C_Spell.RequestLoadSpellData, spellID)
        end
    end
    return nil
end

local function GetSpellTextureSafe(spellID)
    if not spellID then return ns.ICON_FALLBACK end
    if C_Spell and C_Spell.GetSpellTexture then
        local tex = C_Spell.GetSpellTexture(spellID)
        if tex then return tex end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if info and info.iconID then return info.iconID end
    end
    if GetSpellTexture then
        return GetSpellTexture(spellID) or ns.ICON_FALLBACK
    end
    return ns.ICON_FALLBACK
end

local function IsSpellPassiveSafe(spellID, hintPassive)
    if hintPassive then return true end
    if C_Spell and C_Spell.IsSpellPassive then
        local ok, p = pcall(C_Spell.IsSpellPassive, spellID)
        if ok and p then return true end
    elseif IsPassiveSpell then
        local ok, p = pcall(IsPassiveSpell, spellID)
        if ok and p then return true end
    end
    return false
end

local function RecordSpellBookEntry(spellID, rawName, rawSub, isPassive)
    if not spellID or spellID <= 0 or IsSpellPassiveSafe(spellID, isPassive) then
        return
    end
    local name = rawName or GetSpellNameSafe(spellID)
    if not name or name == "" then return end
    local sub = GetSpellSubtextSafe(spellID, rawSub)
    local rankNum = ParseRankNumber(sub)
    if not rankNum or rankNum <= 0 then
        return
    end
    local key = NormalizeSpellKey(name, sub)
    if key == "" then return end

    spellBookByID[spellID] = key
    local existing = spellBookIndex[key]
    if not existing or rankNum > existing.maxRank or (rankNum == existing.maxRank and spellID > existing.maxSpellID) then
        spellBookIndex[key] = {
            key        = key,
            name       = StripRankNumeral(name, sub),
            maxRank    = rankNum,
            maxSpellID = spellID,
            maxSubtext = sub,
            icon       = GetSpellTextureSafe(spellID),
        }
    end
end

function ns.RebuildSpellBookRankIndex()
    spellBookIndex = {}
    spellBookByID  = {}

    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookItemInfo then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or "spell"
        local spellEnum = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
        local numLines = C_SpellBook.GetNumSpellBookSkillLines() or 0
        for lineIdx = 1, numLines do
            local lineInfo = C_SpellBook.GetSpellBookSkillLineInfo(lineIdx)
            if lineInfo and not lineInfo.offSpecID then
                local offset = lineInfo.itemIndexOffset or 0
                local count  = lineInfo.numSpellBookItems or 0
                for slot = offset + 1, offset + count do
                    local info = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                    if info and (not spellEnum or info.itemType == spellEnum or info.itemType == "SPELL") then
                        local sid = info.spellID or info.actionID
                        RecordSpellBookEntry(sid, info.name, info.subName, info.isPassive)
                    end
                end
            end
        end
        return spellBookIndex
    end

    if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
        local bookType = rawget(_G, "BOOKTYPE_SPELL") or "spell"
        local numTabs = GetNumSpellTabs() or 0
        for tab = 1, numTabs do
            local _, _, offset, numSlots = GetSpellTabInfo(tab)
            if offset and numSlots then
                for slot = offset + 1, offset + numSlots do
                    local itemType, sid = GetSpellBookItemInfo(slot, bookType)
                    if itemType == "SPELL" and sid then
                        local nm, sub
                        if GetSpellBookItemName then
                            nm, sub = GetSpellBookItemName(slot, bookType)
                        end
                        RecordSpellBookEntry(sid, nm, sub, false)
                    end
                end
            end
        end
    end
    return spellBookIndex
end

-- Map visible button frames back to human bar names so Edit Mode & custom bars display cleanly
local function BuildSlotBarNameMap()
    local map = {}
    local function AssignRange(startSlot, label)
        for s = startSlot, startSlot + 11 do
            if not map[s] then map[s] = label end
        end
    end

    local prefixes = {
        { "ActionButton",                ns.L("BAR_NAME_MAIN") },
        { "MultiBarBottomLeftButton",    ns.L("BAR_NAME_BOTLEFT") },
        { "MultiBarBottomRightButton",   ns.L("BAR_NAME_BOTRIGHT") },
        { "MultiBarRightButton",         ns.L("BAR_NAME_RIGHT") },
        { "MultiBarLeftButton",          ns.L("BAR_NAME_RIGHT2") },
        { "MultiBar5Button",             ns.L("BAR_NAME_EXTRA", 6) },
        { "MultiBar6Button",             ns.L("BAR_NAME_EXTRA", 7) },
        { "MultiBar7Button",             ns.L("BAR_NAME_EXTRA", 8) },
    }
    for _, def in ipairs(prefixes) do
        for j = 1, 12 do
            local btn = rawget(_G, def[1] .. j)
            local act = btn and (btn.action or (btn.GetAttribute and btn:GetAttribute("action")))
            if type(act) == "number" and act > 0 and act <= MAX_ACTION_SLOTS then
                map[act] = def[2]
            end
        end
    end

    AssignRange(1,  ns.L("BAR_NAME_MAIN"))
    AssignRange(13, ns.L("BAR_NAME_PAGE", 2))
    AssignRange(25, ns.L("BAR_NAME_RIGHT"))
    AssignRange(37, ns.L("BAR_NAME_RIGHT2"))
    AssignRange(49, ns.L("BAR_NAME_BOTRIGHT"))
    AssignRange(61, ns.L("BAR_NAME_BOTLEFT"))
    for st = 1, 4 do
        AssignRange(73 + (st - 1) * 12, ns.L("BAR_NAME_STANCE", st))
    end
    for ex = 5, 10 do
        AssignRange(121 + (ex - 5) * 12, ns.L("BAR_NAME_EXTRA", ex))
    end
    return map
end

local function InspectMacroExplicitRank(macroBody)
    if type(macroBody) ~= "string" or macroBody == "" then
        return nil
    end
    local worstMatch
    for line in macroBody:gmatch("[^\r\n]+") do
        local clean = Trim(line)
        local isCast = clean:match("^/[cC][aA][sS][tT]")
            or clean:match("^/[uU][sS][eE]")
            or clean:match("^#[sS][hH][oO][wW]")
        if isCast then
            -- Drop all [...] macro conditionals BEFORE splitting conditional/sequence segments on ; or ,
            local noCmd = clean:gsub("^#[^%s]+%s*", ""):gsub("^/[%a]+%s*", "")
            local noCond = noCmd:gsub("%b[]", "")
            for seg in noCond:gmatch("[^;,]+") do
                local expr = Trim(seg):gsub("^!", ""):gsub("^[rR][eE][sS][eE][tT]=[^%s]+%s*", "")
                local spName, rankParen = expr:match("^(.-)%s*%(([^)]*%d+[^)]*)%)%s*$")
                if spName and rankParen then
                    local rankNum = ParseRankNumber(rankParen)
                    local key = NormalizeSpellKey(spName, nil)
                    local known = key ~= "" and spellBookIndex[key]
                    if known and rankNum and rankNum > 0 and rankNum < known.maxRank then
                        if not worstMatch or (known.maxRank - rankNum) > (worstMatch.known.maxRank - worstMatch.slotRank) then
                            worstMatch = {
                                known    = known,
                                slotRank = rankNum,
                                slotID   = 0,
                            }
                        end
                    end
                end
            end
        end
    end
    return worstMatch
end

local function InspectActionSlot(slot, ignoredMap)
    local fnGetAction = (C_ActionBar and C_ActionBar.GetActionInfo) or GetActionInfo
    if not fnGetAction then return nil end

    local actionType, id, subType = fnGetAction(slot)
    if not actionType or not id or id == 0 then
        return nil
    end

    if actionType == "spell" then
        local name = GetSpellNameSafe(id)
        local sub  = GetSpellSubtextSafe(id, nil)
        local slotRank = ParseRankNumber(sub)
        local key = name and NormalizeSpellKey(name, sub)
        local known = key and spellBookIndex[key]
        if known and slotRank and slotRank > 0 then
            if id == known.maxSpellID or slotRank >= known.maxRank then
                return nil, key -- confirms max rank exists on bars
            end
            return {
                slot         = slot,
                spellID      = id,
                spellKey     = key,
                name         = StripRankNumeral(name, sub),
                icon         = known.icon or GetSpellTextureSafe(id),
                currentRank  = slotRank,
                maxRank      = known.maxRank,
                maxSpellID   = known.maxSpellID,
                isMacro      = false,
                isIgnored    = (ignoredMap[slot] == id),
            }, nil
        end
        return nil, nil
    end

    if actionType == "macro" then
        local macroName, macroIcon, macroBody
        if GetMacroInfo then
            macroName, macroIcon, macroBody = GetMacroInfo(id)
        end
        local explicit = InspectMacroExplicitRank(macroBody)
        local resolvedID = (subType == "spell" and id) or (GetMacroSpell and GetMacroSpell(id))
        local resolvedOutdated
        local resolvedIsMaxKey

        if resolvedID and resolvedID > 0 then
            local rName = GetSpellNameSafe(resolvedID)
            local rSub  = GetSpellSubtextSafe(resolvedID, nil)
            local rRank = ParseRankNumber(rSub)
            local rKey  = rName and NormalizeSpellKey(rName, rSub)
            local rKnown = rKey and spellBookIndex[rKey]
            if rKnown and rRank and rRank > 0 then
                if resolvedID == rKnown.maxSpellID or rRank >= rKnown.maxRank then
                    resolvedIsMaxKey = rKey
                else
                    resolvedOutdated = { known = rKnown, slotRank = rRank, slotID = resolvedID }
                end
            end
        end

        local match = resolvedOutdated or explicit
        if match then
            local sid = (match.slotID and match.slotID > 0) and match.slotID or (id * 100000 + match.slotRank)
            return {
                slot         = slot,
                spellID      = sid,
                spellKey     = match.known.key,
                name         = match.known.name,
                icon         = macroIcon or match.known.icon or ns.ICON_FALLBACK,
                currentRank  = match.slotRank,
                maxRank      = match.known.maxRank,
                maxSpellID   = match.known.maxSpellID,
                isMacro      = true,
                macroIndex   = id,
                macroName    = macroName or ("#" .. tostring(id)),
                isIgnored    = (ignoredMap[slot] == sid),
            }, resolvedIsMaxKey
        end
        return nil, resolvedIsMaxKey
    end

    return nil, nil
end

function ns.ScanActionBars()
    local settings   = ns.EnsureSettings()
    local ignoredMap = (MykolaCharacterData and MykolaCharacterData.ignoredBarRanks) or {}
    ns.RebuildSpellBookRankIndex()

    local barNames     = BuildSlotBarNameMap()
    local rawIssues    = {}
    local hasMaxOnBars = {}

    for slot = 1, MAX_ACTION_SLOTS do
        local issue, maxKey = InspectActionSlot(slot, ignoredMap)
        if maxKey then
            hasMaxOnBars[maxKey] = true
        end
        if issue then
            local slotInBar = ((slot - 1) % 12) + 1
            issue.barName   = barNames[slot] or ns.L("BAR_NAME_EXTRA", math.ceil(slot / 12))
            issue.slotInBar = slotInBar
            issue.rowKey    = "BAR:" .. tostring(slot) .. ":" .. tostring(issue.spellID)
            table.insert(rawIssues, issue)
        end
    end

    local nextIssuesBySlot = {}
    local ordered = {}
    local forgot = 0

    for _, it in ipairs(rawIssues) do
        local hasMax = hasMaxOnBars[it.spellKey] == true
        it.hasMaxOnBars = hasMax
        if it.isIgnored then
            it.status = "IGNORED"
            it.reason = ns.L("BAR_REASON_IGNORED", it.barName, it.slotInBar, it.currentRank, it.maxRank)
        elseif it.isMacro then
            -- Macro with explicit rank is highlighted unless max rank is already elsewhere or ignored
            it.status = hasMax and "DOWNRANK" or "MACRO"
            it.reason = ns.L("BAR_REASON_MACRO", it.barName, it.slotInBar, it.macroName or "?", it.currentRank, it.maxRank)
        elseif hasMax then
            it.status = "DOWNRANK"
            it.reason = ns.L("BAR_REASON_DOWNRANK", it.barName, it.slotInBar, it.currentRank, it.maxRank)
        else
            it.status = "FORGOT"
            it.reason = ns.L("BAR_REASON_FORGOT", it.barName, it.slotInBar, it.currentRank, it.maxRank)
            forgot = forgot + 1
        end
        if it.status == "MACRO" then
            forgot = forgot + 1
        end
        nextIssuesBySlot[it.slot] = it
        table.insert(ordered, it)
    end

    local prio = { FORGOT = 1, MACRO = 2, DOWNRANK = 3, IGNORED = 4 }
    table.sort(ordered, function(a, b)
        local pa, pb = prio[a.status] or 9, prio[b.status] or 9
        if pa ~= pb then return pa < pb end
        return a.slot < b.slot
    end)

    lastScanEntries = ordered
    issueBySlot     = nextIssuesBySlot
    forgottenCount  = forgot
    totalEntryCount = #ordered
    return ordered, forgot
end

function ns.GetActionBarEntries(includeDownranks)
    local res = {}
    for _, it in ipairs(lastScanEntries) do
        if it.status == "FORGOT" or it.status == "MACRO" or includeDownranks then
            table.insert(res, it)
        end
    end
    return res
end

function ns.GetActionSlotRankIssue(slot)
    if type(slot) ~= "number" then return nil end
    return issueBySlot[slot]
end

function ns.GetOutdatedBarCounts()
    local forgotten, upgradeable = 0, 0
    for _, it in ipairs(lastScanEntries) do
        if it.status == "FORGOT" or it.status == "MACRO" then
            forgotten = forgotten + 1
        end
        if it.status == "FORGOT" and not it.isMacro and not it.isIgnored then
            upgradeable = upgradeable + 1
        end
    end
    return forgotten, upgradeable, totalEntryCount
end

function ns.GetIgnoredBarCount()
    local ignoredMap = MykolaCharacterData and MykolaCharacterData.ignoredBarRanks
    if type(ignoredMap) ~= "table" then return 0 end
    local n = 0
    for _ in pairs(ignoredMap) do n = n + 1 end
    return n
end

function ns.ToggleIgnoreBarSlot(entry)
    if not entry or not entry.slot then return end
    ns.EnsureSettings()
    if type(MykolaCharacterData.ignoredBarRanks) ~= "table" then
        MykolaCharacterData.ignoredBarRanks = {}
    end
    local map = MykolaCharacterData.ignoredBarRanks
    if map[entry.slot] == entry.spellID then
        map[entry.slot] = nil
        print(ns.L("PREFIX") .. ns.L("MSG_BAR_IGNORED_CLR", entry.name or "?", entry.slot))
    else
        map[entry.slot] = entry.spellID
        print(ns.L("PREFIX") .. ns.L("MSG_BAR_IGNORED_SET", entry.name or "?", entry.slot))
    end
    ns.ScanActionBars()
    if MykolaCharacterData and ns.BuildOutdatedBarsSnapshot then
        MykolaCharacterData.outdatedBarSpells = ns.BuildOutdatedBarsSnapshot()
        MykolaCharacterData.outdatedBars = nil
    end
    if ns.RefreshBarOverlays then ns.RefreshBarOverlays() end
    if ns.IsMainWindowShown and ns.IsMainWindowShown() then ns.RefreshUI() end
end

function ns.ResetIgnoredBarSlots()
    ns.EnsureSettings()
    local count = ns.GetIgnoredBarCount()
    MykolaCharacterData.ignoredBarRanks = {}
    print(ns.L("PREFIX") .. ns.L("MSG_BAR_IGNORED_RESET", count))
    ns.ScanActionBars()
    if MykolaCharacterData and ns.BuildOutdatedBarsSnapshot then
        MykolaCharacterData.outdatedBarSpells = ns.BuildOutdatedBarsSnapshot()
        MykolaCharacterData.outdatedBars = nil
    end
    if ns.RefreshBarOverlays then ns.RefreshBarOverlays() end
    if ns.IsMainWindowShown and ns.IsMainWindowShown() then ns.RefreshUI() end
end

-- Compact array for SavedVariables / AI Bridge / mykola_cli.py
function ns.BuildOutdatedBarsSnapshot()
    local out = {}
    for _, it in ipairs(lastScanEntries) do
        if it.status == "FORGOT" or it.status == "MACRO" then
            table.insert(out, {
                slot        = it.slot,
                bar         = it.barName,
                slotInBar   = it.slotInBar,
                name        = it.name,
                currentRank = it.currentRank,
                maxRank     = it.maxRank,
                spellID     = it.spellID,
                maxSpellID  = it.maxSpellID,
                status      = it.status,
                isMacro     = it.isMacro or false,
                macroName   = it.macroName,
            })
        end
    end
    return out
end

function ns.HasSpellBookData()
    return next(spellBookIndex) ~= nil
end

-- Out-of-combat safe 1-click slot replacement
function ns.UpgradeSelectedBarSlots(selectedSlotsSet)
    if InCombatLockdown and InCombatLockdown() then
        print(ns.L("PREFIX_ERR") .. ns.L("ERR_COMBAT_LOCKED"))
        return 0
    end
    local pickupFn = (C_Spell and C_Spell.PickupSpell) or PickupSpell
    local placeFn  = (C_ActionBar and C_ActionBar.PlaceAction) or PlaceAction
    if not (pickupFn and placeFn and ClearCursor and GetCursorInfo) then
        return 0
    end

    ns.ScanActionBars()
    local upgradedLines = {}
    local upgradedCount = 0

    for _, it in ipairs(lastScanEntries) do
        if not it.isMacro and it.status == "FORGOT" and it.maxSpellID and (not selectedSlotsSet or selectedSlotsSet[it.slot]) then
            ClearCursor()
            local okPick = pcall(pickupFn, it.maxSpellID)
            local cursorType = okPick and GetCursorInfo()
            if cursorType == "spell" then
                local okPlace = pcall(placeFn, it.slot)
                ClearCursor()
                if okPlace then
                    upgradedCount = upgradedCount + 1
                    table.insert(upgradedLines, string.format("%s (%s #%d: R%d -> R%d)", it.name, it.barName, it.slotInBar, it.currentRank, it.maxRank))
                end
            else
                ClearCursor()
            end
        end
    end

    if upgradedCount == 0 then
        print(ns.L("PREFIX") .. ns.L("MSG_BAR_NONE_UPGRADED"))
        return 0
    end

    print(ns.L("PREFIX_OK") .. ns.L("MSG_BAR_UPGRADED", upgradedCount))
    for i = 1, math.min(#upgradedLines, 8) do
        print("  • " .. upgradedLines[i])
    end

    ns.ScanActionBars()
    if ns.RefreshBarOverlays then ns.RefreshBarOverlays() end
    if ns.SaveSnapshot then ns.SaveSnapshot("BAR_UPGRADE") end
    if ns.IsMainWindowShown and ns.IsMainWindowShown() then ns.RefreshUI() end
    return upgradedCount
end
