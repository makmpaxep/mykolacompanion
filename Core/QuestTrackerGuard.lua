-- Core/QuestTrackerGuard.lua: Combat-safe & taint-free Raid Quest Tracker auto-hide (WoW Forever 16001)
-- Uses ONLY C-methods SetAlpha(0) + SetScale(0.001) outside combat (never calls SetCollapsed / Hide on Blizzard tracker).
local _, ns = ...

local BLIZZ_TRACKERS  = { "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame" }
local CUSTOM_TRACKERS = { "!KalielsTrackerFrame", "Questie_BaseFrame", "MonkeyQuestFrame" }

local hiddenState        = {} -- [frame] = { alpha = num, scale = num }
local hookedFrames       = {} -- [frame] = true
local currentlyHidden    = false
local tempReveal         = false
local pendingAfterCombat = false
local isApplying         = false
local evalTimer          = nil
local reassertQueued     = false

local function IsInBattlegroundOrArena()
    if GetInstanceInfo then
        local ok, _, instType = pcall(GetInstanceInfo)
        if ok and not (ns.IsSecretValue and ns.IsSecretValue(instType)) then
            if instType == "pvp" or instType == "arena" then
                return true
            end
        end
    end
    local pvp = rawget(_G, "C_PvP")
    if type(pvp) == "table" and type(pvp.IsBattleground) == "function" then
        local ok, isBG = pcall(pvp.IsBattleground)
        if ok and not (ns.IsSecretValue and ns.IsSecretValue(isBG)) and isBG == true then
            return true
        end
    end
    return false
end

local function ShouldHideTracker()
    local s = ns.EnsureSettings and ns.EnsureSettings() or {}
    local mode = s.hideQuestTrackerInRaid or "OFF"
    if mode == "OFF" then
        return false
    end
    local inRaid = (IsInRaid and IsInRaid()) and true or false
    if not inRaid then
        return false
    end
    if mode == "RAID_BG" then
        return true
    end
    if mode == "RAID_ONLY" then
        return not IsInBattlegroundOrArena()
    end
    return false
end

local function CollectTrackerFrames()
    local frames = {}
    local seen = {}
    local function Push(f)
        if type(f) == "table" and not seen[f] and type(f.SetAlpha) == "function" and type(f.SetScale) == "function" then
            seen[f] = true
            table.insert(frames, f)
        end
    end

    for _, name in ipairs(BLIZZ_TRACKERS) do
        Push(rawget(_G, name))
    end
    for _, name in ipairs(CUSTOM_TRACKERS) do
        Push(rawget(_G, name))
    end
    local grip = rawget(_G, "QuestdonTrackerGrip")
    if type(grip) == "table" and type(grip.GetParent) == "function" then
        local ok, parent = pcall(grip.GetParent, grip)
        if ok and parent and parent ~= rawget(_G, "UIParent") then
            Push(parent)
        end
    end
    return frames
end

local function ReassertHidden()
    reassertQueued = false
    if not (currentlyHidden and ShouldHideTracker() and not tempReveal) then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingAfterCombat = true
        return
    end
    isApplying = true
    for frame in pairs(hiddenState) do
        pcall(frame.SetAlpha, frame, 0)
        pcall(frame.SetScale, frame, 0.001)
    end
    isApplying = false
end

local function QueueReassert()
    if isApplying or reassertQueued or not currentlyHidden or tempReveal then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingAfterCombat = true
        return
    end
    if C_Timer and C_Timer.After then
        reassertQueued = true
        C_Timer.After(0, ReassertHidden)
    end
end

local function EnsureFrameHooks(frame)
    if hookedFrames[frame] or not hooksecurefunc then
        return
    end
    hookedFrames[frame] = true
    local function OnChange()
        if currentlyHidden and hiddenState[frame] and not isApplying and not tempReveal then
            QueueReassert()
        end
    end
    pcall(hooksecurefunc, frame, "SetAlpha", OnChange)
    pcall(hooksecurefunc, frame, "SetScale", OnChange)
    pcall(hooksecurefunc, frame, "Show", OnChange)
end

local function ApplyTrackerState(wantHide)
    if InCombatLockdown and InCombatLockdown() then
        pendingAfterCombat = true
        return false, true
    end

    isApplying = true
    if wantHide then
        for _, frame in ipairs(CollectTrackerFrames()) do
            EnsureFrameHooks(frame)
            local okA, rawA = pcall(frame.GetAlpha, frame)
            local okS, rawS = pcall(frame.GetScale, frame)
            local okSh, shown = true, true
            if type(frame.IsShown) == "function" then
                okSh, shown = pcall(frame.IsShown, frame)
            end
            local a = okA and (ns.SafeNumber and ns.SafeNumber(rawA, 1) or tonumber(rawA) or 1) or 1
            local sc = okS and (ns.SafeNumber and ns.SafeNumber(rawS, 1) or tonumber(rawS) or 1) or 1

            -- Only capture frames that are genuinely visible so we never fight addons like Questdon
            if not hiddenState[frame] and okSh and shown and a > 0.05 and sc > 0.05 then
                hiddenState[frame] = { alpha = a, scale = sc }
            end
            if hiddenState[frame] then
                pcall(frame.SetAlpha, frame, 0)
                pcall(frame.SetScale, frame, 0.001)
            end
        end
        currentlyHidden = true
    else
        for frame, saved in pairs(hiddenState) do
            pcall(frame.SetScale, frame, saved.scale or 1)
            pcall(frame.SetAlpha, frame, saved.alpha or 1)
            hiddenState[frame] = nil
        end
        currentlyHidden = false
    end
    isApplying = false
    return true, false
end

function ns.EvaluateQuestTrackerGuard(reason)
    if not ShouldHideTracker() then
        tempReveal = false
    end
    local wantHide = ShouldHideTracker() and (not tempReveal)
    if not wantHide and not currentlyHidden and next(hiddenState) == nil then
        return true, false
    end
    return ApplyTrackerState(wantHide)
end

function ns.ScheduleQuestTrackerEval(delay, reason)
    if evalTimer and evalTimer.Cancel then
        evalTimer:Cancel()
        evalTimer = nil
    end
    if C_Timer and C_Timer.NewTimer then
        evalTimer = C_Timer.NewTimer(delay or 0.25, function()
            evalTimer = nil
            ns.EvaluateQuestTrackerGuard(reason or "TIMER")
        end)
    else
        ns.EvaluateQuestTrackerGuard(reason or "DIRECT")
    end
end

function ns.FlushPendingQuestTrackerGuard()
    if pendingAfterCombat then
        pendingAfterCombat = false
        ns.EvaluateQuestTrackerGuard("COMBAT_END")
    end
end

function ns.HandleQuestTrackerSlash(arg)
    local s = ns.EnsureSettings and ns.EnsureSettings()
    if not s then return end
    local a = arg and (ns.Utf8Lower and ns.Utf8Lower(arg) or string.lower(arg)) or ""

    if a == "off" or a == "вимк" or a == "выкл" then
        s.hideQuestTrackerInRaid = "OFF"
        tempReveal = false
        ns.EvaluateQuestTrackerGuard("SLASH")
        print(ns.L("PREFIX") .. ns.L("MSG_TRACKER_MODE_OFF"))
    elseif a == "bg" or a == "all" or a == "все" or a == "всі" or a == "raid_bg" then
        s.hideQuestTrackerInRaid = "RAID_BG"
        tempReveal = false
        ns.EvaluateQuestTrackerGuard("SLASH")
        print(ns.L("PREFIX") .. ns.L("MSG_TRACKER_MODE_RAID_BG"))
    elseif a == "raid" or a == "pve" or a == "raid_only" then
        s.hideQuestTrackerInRaid = "RAID_ONLY"
        tempReveal = false
        ns.EvaluateQuestTrackerGuard("SLASH")
        print(ns.L("PREFIX") .. ns.L("MSG_TRACKER_MODE_RAID_ONLY"))
    elseif ShouldHideTracker() then
        tempReveal = not tempReveal
        local _, deferred = ApplyTrackerState(not tempReveal)
        if deferred then
            print(ns.L("PREFIX") .. ns.L("MSG_TRACKER_DEFERRED"))
        elseif tempReveal then
            print(ns.L("PREFIX") .. ns.L("MSG_TRACKER_PEEK_ON"))
        else
            print(ns.L("PREFIX") .. ns.L("MSG_TRACKER_PEEK_OFF"))
        end
    else
        local cur = s.hideQuestTrackerInRaid or "OFF"
        local nxt = (cur == "OFF" and "RAID_BG") or (cur == "RAID_BG" and "RAID_ONLY") or "OFF"
        s.hideQuestTrackerInRaid = nxt
        tempReveal = false
        ns.EvaluateQuestTrackerGuard("SLASH")
        local msgKey = (nxt == "RAID_BG" and "MSG_TRACKER_MODE_RAID_BG")
            or (nxt == "RAID_ONLY" and "MSG_TRACKER_MODE_RAID_ONLY")
            or "MSG_TRACKER_MODE_OFF"
        print(ns.L("PREFIX") .. ns.L(msgKey))
    end

    if ns.IsMainWindowShown and ns.IsMainWindowShown() and ns.RefreshUI then
        ns.RefreshUI()
    end
end
