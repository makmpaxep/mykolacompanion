-- Core/CombatLogger.lua: Safe Auto Combat Logger for Warcraft Logs & Forever Logs (WoW Forever 16001)
local _, ns = ...

local autoStarted = false
local lastZoneKey = nil
local evalTimer = nil
local pendingAdvancedCvar = false

local FALLBACK_RAID_MAP_IDS = {
    [249]  = true, -- Onyxia's Lair
    [3052] = true, -- The Barrow Deeps
    [2981] = true, -- Hyjal Summit
    [409]  = true, -- Molten Core
    [469]  = true, -- Blackwing Lair
    [309]  = true, -- Zul'Gurub
    [509]  = true, -- Ruins of Ahn'Qiraj
    [531]  = true, -- Temple of Ahn'Qiraj
    [533]  = true, -- Naxxramas
}

local function BuildRaidMapIDSet()
    local set = {}
    for id, v in pairs(FALLBACK_RAID_MAP_IDS) do set[id] = v end
    for _, r in ipairs(ns.LOCKOUT_RAIDS or {}) do
        if r.mapID then set[r.mapID] = true end
    end
    return set
end

local function GetCVarSafe(name)
    if C_CVar and C_CVar.GetCVar then
        local ok, val = pcall(C_CVar.GetCVar, name)
        if ok then return val end
    end
    if type(GetCVar) == "function" then
        local ok, val = pcall(GetCVar, name)
        if ok then return val end
    end
    return nil
end

local function SetCVarSafe(name, val)
    if C_CVar and C_CVar.SetCVar then
        return pcall(C_CVar.SetCVar, name, val)
    end
    if type(SetCVar) == "function" then
        return pcall(SetCVar, name, val)
    end
    return false
end

function ns.IsCombatLoggingActive()
    if type(LoggingCombat) ~= "function" then return false end
    local ok, state = pcall(LoggingCombat)
    return ok and (state == true or state == 1)
end

function ns.IsAdvancedCombatLogEnabled()
    return tostring(GetCVarSafe("advancedCombatLogging") or "0") == "1"
end

function ns.EnsureAdvancedCombatLog(silent)
    if ns.IsAdvancedCombatLogEnabled() then
        pendingAdvancedCvar = false
        return true
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingAdvancedCvar = true
        return false
    end
    local ok = SetCVarSafe("advancedCombatLogging", "1")
    if ok then
        pendingAdvancedCvar = false
        if not silent then
            print(ns.L("PREFIX") .. ns.L("MSG_COMBATLOG_ADV_ON"))
        end
        return true
    end
    return false
end

function ns.FlushPendingCombatLogCvar()
    if pendingAdvancedCvar and not (InCombatLockdown and InCombatLockdown()) then
        ns.EnsureAdvancedCombatLog(false)
    end
end

function ns.GetCombatLogContext()
    local name, instanceType, _, _, _, _, _, mapID = "", "none", nil, nil, nil, nil, nil, 0
    if type(GetInstanceInfo) == "function" then
        local ok, n, it, _, _, _, _, _, mid = pcall(GetInstanceInfo)
        if ok then
            name = (ns.SafeString and ns.SafeString(n, "")) or (type(n) == "string" and n or "")
            instanceType = (ns.SafeString and ns.SafeString(it, "none")) or (type(it) == "string" and it or "none")
            mapID = (ns.SafeNumber and ns.SafeNumber(mid, 0)) or (tonumber(mid) or 0)
        end
    end
    local raidIDs = BuildRaidMapIDSet()
    local isRaid = (instanceType == "raid") or (mapID > 0 and raidIDs[mapID] == true)
    local isDungeon = (instanceType == "party") and (not isRaid)
    local s = ns.EnsureSettings()
    local shouldAutoLog = (isRaid and s.autoCombatLogRaid == true)
        or (isDungeon and s.autoCombatLogDungeons == true)
    return {
        name          = name,
        instanceType  = instanceType,
        mapID         = mapID,
        isRaid        = isRaid,
        isDungeon     = isDungeon,
        shouldAutoLog = shouldAutoLog,
        autoStarted   = autoStarted,
    }
end

function ns.EvaluateCombatLogging(reason)
    if type(LoggingCombat) ~= "function" then return end
    local s = ns.EnsureSettings()
    local ctx = ns.GetCombatLogContext()
    local zoneKey = tostring(ctx.instanceType) .. ":" .. tostring(ctx.mapID) .. ":" .. tostring(ctx.name)

    if ctx.shouldAutoLog then
        if s.autoAdvancedCombatLog ~= false then
            ns.EnsureAdvancedCombatLog(false)
        end
        if not ns.IsCombatLoggingActive() then
            pcall(LoggingCombat, true)
            autoStarted = true
            lastZoneKey = zoneKey
            print(ns.L("PREFIX") .. ns.L("MSG_COMBATLOG_AUTO_ON", ctx.name ~= "" and ctx.name or "?"))
        elseif lastZoneKey ~= zoneKey then
            autoStarted = true
            lastZoneKey = zoneKey
        end
        if ns.IsMainWindowShown and ns.IsMainWindowShown() then
            ns.RefreshUI()
        end
        return
    end

    if autoStarted and ns.IsCombatLoggingActive() then
        pcall(LoggingCombat, false)
        autoStarted = false
        lastZoneKey = nil
        print(ns.L("PREFIX") .. ns.L("MSG_COMBATLOG_AUTO_OFF"))
        if ns.IsMainWindowShown and ns.IsMainWindowShown() then
            ns.RefreshUI()
        end
    else
        lastZoneKey = nil
    end
end

function ns.ScheduleCombatLogCheck(delay, reason)
    if evalTimer and evalTimer.Cancel then
        evalTimer:Cancel()
        evalTimer = nil
    end
    local wait = delay or 1.5
    if C_Timer and C_Timer.NewTimer then
        evalTimer = C_Timer.NewTimer(wait, function()
            evalTimer = nil
            ns.EvaluateCombatLogging(reason or "TIMER")
        end)
    else
        ns.EvaluateCombatLogging(reason or "IMMEDIATE")
    end
end

function ns.ToggleCombatLoggingManual(forceState)
    if type(LoggingCombat) ~= "function" then return false end
    local target
    if forceState ~= nil then
        target = (forceState == true)
    else
        target = not ns.IsCombatLoggingActive()
    end
    local s = ns.EnsureSettings()
    if target then
        if s.autoAdvancedCombatLog ~= false then
            ns.EnsureAdvancedCombatLog(false)
        end
        pcall(LoggingCombat, true)
        autoStarted = false
        print(ns.L("PREFIX") .. ns.L("MSG_COMBATLOG_MANUAL_ON"))
    else
        pcall(LoggingCombat, false)
        autoStarted = false
        print(ns.L("PREFIX") .. ns.L("MSG_COMBATLOG_MANUAL_OFF"))
    end
    if ns.IsMainWindowShown and ns.IsMainWindowShown() then
        ns.RefreshUI()
    end
    return ns.IsCombatLoggingActive()
end
