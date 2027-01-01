-- MykolaCompanion.lua: Lightweight Debounced & Combat-Safe Event Orchestrator (v5.2.3)
local ADDON_NAME, ns = ...

local refreshTimer
local overlayTimer
local barRefreshTimer
local talentRefreshTimer
local lockoutScanTimer
local flbRetryTimer
local pendingAfterCombat = false
local pendingCombatReason = nil
local lastNotifiedForgot = 0
local loginFinishedAt = 0

local HEAVY_EVENTS = {
    PLAYER_ENTERING_WORLD    = true,
    PLAYER_EQUIPMENT_CHANGED = true,
    SKILL_LINES_CHANGED      = true,
}

local function RunBarRefresh(reason, notifyIfNew)
    if not ns.ScanActionBars then return end
    if InCombatLockdown and InCombatLockdown() then
        pendingAfterCombat = true
        pendingCombatReason = reason or "BAR_REFRESH"
        return
    end
    ns.ScanActionBars()
    local forgot = ns.GetOutdatedBarCounts and ns.GetOutdatedBarCounts() or 0
    if ns.RefreshBarOverlays then
        ns.RefreshBarOverlays()
    end
    if ns.IsMainWindowShown and ns.IsMainWindowShown() then
        ns.RefreshUI()
    end

    if notifyIfNew then
        local settings = ns.EnsureSettings()
        local uptime = GetTime and GetTime() or 0
        if settings.notifyOnTrain ~= false and forgot > lastNotifiedForgot and (uptime - loginFinishedAt) > 5 then
            local list = ns.GetActionBarEntries and ns.GetActionBarEntries(false) or {}
            local names = {}
            for i = 1, math.min(#list, 3) do
                local it = list[i]
                table.insert(names, string.format("%s R%d->R%d", it.name or "?", it.currentRank or 0, it.maxRank or 0))
            end
            if #list > 3 then
                table.insert(names, "+" .. tostring(#list - 3))
            end
            print(ns.L("PREFIX_WARN") .. ns.L("MSG_BAR_NEW_RANK_WARN", forgot, table.concat(names, ", ")))
        end
    end
    lastNotifiedForgot = forgot
end

function ns.ScheduleBarRefresh(delay, reason, notifyIfNew)
    if barRefreshTimer and barRefreshTimer.Cancel then
        barRefreshTimer:Cancel()
        barRefreshTimer = nil
    end
    local wait = delay or 0.20
    if C_Timer and C_Timer.NewTimer then
        barRefreshTimer = C_Timer.NewTimer(wait, function()
            barRefreshTimer = nil
            RunBarRefresh(reason, notifyIfNew)
        end)
    else
        RunBarRefresh(reason, notifyIfNew)
    end
end

function ns.ScheduleLockoutScan(delay, reason)
    if lockoutScanTimer and lockoutScanTimer.Cancel then
        lockoutScanTimer:Cancel()
        lockoutScanTimer = nil
    end
    local wait = delay or 0.50
    if C_Timer and C_Timer.NewTimer then
        lockoutScanTimer = C_Timer.NewTimer(wait, function()
            lockoutScanTimer = nil
            if ns.ScanCharacterLockouts then
                ns.ScanCharacterLockouts(reason or "TIMER")
            end
            if ns.IsMainWindowShown and ns.IsMainWindowShown() then
                ns.RefreshUI()
            end
        end)
    elseif ns.ScanCharacterLockouts then
        ns.ScanCharacterLockouts(reason or "TIMER")
    end
end

local function RunRefresh(reason)
    -- Never run snapshot/UI rebuilds mid-combat: defer cleanly until combat ends!
    if InCombatLockdown and InCombatLockdown() then
        pendingAfterCombat  = true
        pendingCombatReason = reason or pendingCombatReason or "COMBAT_END"
        return
    end

    if HEAVY_EVENTS[reason] then
        ns.SaveSnapshot(reason)
    elseif ns.SaveInventoryOnly then
        ns.SaveInventoryOnly()
    end

    if ns.IsMainWindowShown() then
        ns.RefreshUI()
    end
    if ns.RefreshBagOverlays then
        ns.RefreshBagOverlays()
    end
    if ns.RefreshMerchantOverlays then
        ns.RefreshMerchantOverlays()
    end
    if ns.RefreshProfessionBadges then
        ns.RefreshProfessionBadges()
    end
end

-- Event-driven debounce (ZERO background polling! Collapses event bursts into one tiny pass)
function ns.ScheduleRefresh(delay, reason)
    if refreshTimer and refreshTimer.Cancel then
        refreshTimer:Cancel()
        refreshTimer = nil
    end
    local wait = delay or 0.40
    if C_Timer and C_Timer.NewTimer then
        refreshTimer = C_Timer.NewTimer(wait, function()
            refreshTimer = nil
            RunRefresh(reason)
        end)
    else
        RunRefresh(reason)
    end
end

function ns.ScheduleOverlayRefresh(delay)
    if overlayTimer and overlayTimer.Cancel then
        overlayTimer:Cancel()
        overlayTimer = nil
    end
    if C_Timer and C_Timer.NewTimer then
        overlayTimer = C_Timer.NewTimer(delay or 0.12, function()
            overlayTimer = nil
            if ns.RefreshBagOverlays then
                ns.RefreshBagOverlays()
            end
            if ns.RefreshMerchantOverlays then
                ns.RefreshMerchantOverlays()
            end
        end)
    else
        if ns.RefreshBagOverlays then
            ns.RefreshBagOverlays()
        end
        if ns.RefreshMerchantOverlays then
            ns.RefreshMerchantOverlays()
        end
    end
end

function ns.ScheduleTalentOverlayRefresh(delay)
    if talentRefreshTimer and talentRefreshTimer.Cancel then
        talentRefreshTimer:Cancel()
        talentRefreshTimer = nil
    end
    if C_Timer and C_Timer.NewTimer then
        talentRefreshTimer = C_Timer.NewTimer(delay or 0.08, function()
            talentRefreshTimer = nil
            if ns.InvalidateTalentCache then ns.InvalidateTalentCache() end
            if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
            if ns.IsMainWindowShown and ns.IsMainWindowShown() then ns.RefreshUI() end
        end)
    else
        if ns.InvalidateTalentCache then ns.InvalidateTalentCache() end
        if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
        if ns.IsMainWindowShown and ns.IsMainWindowShown() then ns.RefreshUI() end
    end
end

local eventFrame = CreateFrame("Frame")
local EVENTS = {
    "ADDON_LOADED",
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_LOGOUT",
    "PLAYER_REGEN_ENABLED",
    "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED",
    "PLAYERBANKSLOTS_CHANGED",
    "PLAYERBANKBAGSLOTS_CHANGED",
    "BANK_TABS_CHANGED",
    "MERCHANT_SHOW",
    "MERCHANT_UPDATE",
    "MERCHANT_FILTER_ITEM_UPDATE",
    "MERCHANT_CLOSED",
    "AUCTION_HOUSE_SHOW",
    "BAG_UPDATE_DELAYED",
    "SKILL_LINES_CHANGED",
    "TRADE_SKILL_SHOW",
    "TRADE_SKILL_LIST_UPDATE",
    "PLAYER_EQUIPMENT_CHANGED",
    "ACTIONBAR_SLOT_CHANGED",
    "ACTIONBAR_PAGE_CHANGED",
    "UPDATE_BONUS_ACTIONBAR",
    "LEARNED_SPELL_IN_SKILL_LINE",
    "SPELLS_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_TALENT_UPDATE",
    "TRAIT_CONFIG_UPDATED",
    "TRAIT_NODE_CHANGED",
    "CHARACTER_POINTS_CHANGED",
    "PLAYER_LEVEL_UP",
    "UPDATE_MACROS",
    "SPELL_DATA_LOAD_RESULT",
    "TRAINER_CLOSED",
    "QUEST_LOG_UPDATE",
    "QUEST_ACCEPTED",
    "QUEST_TURNED_IN",
    "GET_ITEM_INFO_RECEIVED",
    "TAXIMAP_OPENED",
    "FLIGHTPATH_DISCOVERED",
    "UPDATE_INSTANCE_INFO",
    "RAID_INSTANCE_WELCOME",
    "ZONE_CHANGED_NEW_AREA",
    "GROUP_ROSTER_UPDATE",
    "UNIT_SPELLCAST_SUCCEEDED",
    "CHAT_MSG_LOOT",
    "CHAT_MSG_CURRENCY",
}
for _, ev in ipairs(EVENTS) do
    pcall(eventFrame.RegisterEvent, eventFrame, ev)
end

eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            ns.EnsureSettings()
            if ns.InitFLBBridge then ns.InitFLBBridge() end
            ns.CreateMinimapButton()
            if ns.InitBagOverlays then ns.InitBagOverlays() end
            if ns.InitProfessionBadges then ns.InitProfessionBadges() end
            if ns.InitBarOverlays then ns.InitBarOverlays() end
            if ns.InitTalentOverlays then ns.InitTalentOverlays() end
        elseif arg1 == "Blizzard_Professions" or arg1 == "Blizzard_ProfessionsTemplates" then
            if ns.InitProfessionBadges then
                ns.InitProfessionBadges()
                ns.ScheduleProfessionBadgesRefresh(0.10)
            end
        elseif arg1 == "Blizzard_PlayerSpells" then
            if ns.InitTalentOverlays then
                ns.InitTalentOverlays()
                ns.ScheduleTalentOverlayRefresh(0.10)
            end
        end
        return
    end

    if event == "PLAYER_LOGIN" then
        loginFinishedAt = GetTime and GetTime() or 0
        ns.EnsureSettings()
        if ns.InitFLBBridge then ns.InitFLBBridge() end
        ns.CreateMinimapButton()
        if ns.UpdateMinimapButtonPosition then ns.UpdateMinimapButtonPosition() end
        if ns.InitBagOverlays then ns.InitBagOverlays() end
        if ns.InitProfessionBadges then ns.InitProfessionBadges() end
        if ns.InitBarOverlays then ns.InitBarOverlays() end
        if ns.InitTalentOverlays then ns.InitTalentOverlays() end
        if ns.ImportExternalKnownFlights then ns.ImportExternalKnownFlights() end
        if RequestRaidInfo then pcall(RequestRaidInfo) end
        if ns.ScanCharacterLockouts then ns.ScanCharacterLockouts(event) end
        ns.SaveSnapshot(event)
        lastNotifiedForgot = ns.GetOutdatedBarCounts and ns.GetOutdatedBarCounts() or 0
        ns.ScheduleOverlayRefresh(0.5)
        ns.ScheduleBarRefresh(0.60, event, false)
        ns.ScheduleTalentOverlayRefresh(0.65)
        if ns.ScheduleCombatLogCheck then ns.ScheduleCombatLogCheck(2.0, event) end
        if ns.ScheduleQuestTrackerEval then ns.ScheduleQuestTrackerEval(0.8, event) end
        return
    end

    if event == "PLAYER_LOGOUT" then
        if ns.ScanCharacterLockouts then ns.ScanCharacterLockouts(event) end
        ns.SaveSnapshot(event)
        return
    end

    if event == "PLAYER_REGEN_ENABLED" then
        if ns.FlushPendingCombatLogCvar then ns.FlushPendingCombatLogCvar() end
        if ns.FlushPendingQuestTrackerGuard then ns.FlushPendingQuestTrackerGuard() end
        if ns.FlushPendingFLBUpdates then ns.FlushPendingFLBUpdates() end
        if pendingAfterCombat then
            local r = pendingCombatReason
            pendingAfterCombat  = false
            pendingCombatReason = nil
            ns.ScheduleRefresh(0.35, r)
        end
        ns.ScheduleBarRefresh(0.20, event, false)
        return
    end

    if event == "LEARNED_SPELL_IN_SKILL_LINE" or event == "TRAINER_CLOSED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        ns.ScheduleBarRefresh(0.45, event, event ~= "ACTIVE_TALENT_GROUP_CHANGED")
        if event == "LEARNED_SPELL_IN_SKILL_LINE" then
            ns.ScheduleOverlayRefresh(0.15)
        elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
            if ns.InvalidateFLBCaches then ns.InvalidateFLBCaches(false) end
            if ns.InvalidateFoodProfileCache then ns.InvalidateFoodProfileCache() end
            if ns.InvalidateRecipeCache then ns.InvalidateRecipeCache() end
            if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache() end
            ns.ScheduleTalentOverlayRefresh(0.15)
            ns.ScheduleOverlayRefresh(0.18)
        end
        return
    end

    if event == "PLAYER_TALENT_UPDATE" or event == "TRAIT_CONFIG_UPDATED"
        or event == "TRAIT_NODE_CHANGED" or event == "CHARACTER_POINTS_CHANGED"
        or event == "PLAYER_LEVEL_UP" then
        if ns.InvalidateFLBCaches then ns.InvalidateFLBCaches(false) end
        if ns.InvalidateFoodProfileCache then ns.InvalidateFoodProfileCache() end
        if ns.InvalidateRecipeCache then ns.InvalidateRecipeCache() end
        if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache() end
        ns.ScheduleTalentOverlayRefresh(0.10)
        if event ~= "TRAIT_NODE_CHANGED" then
            ns.ScheduleOverlayRefresh(0.18)
            ns.ScheduleRefresh(0.45, event)
        end
        return
    end

    if event == "ACTIONBAR_SLOT_CHANGED" or event == "ACTIONBAR_PAGE_CHANGED"
        or event == "UPDATE_BONUS_ACTIONBAR" or event == "SPELLS_CHANGED"
        or event == "UPDATE_MACROS" or event == "SPELL_DATA_LOAD_RESULT" then
        ns.ScheduleBarRefresh(0.20, event, false)
        return
    end

    if event == "PLAYER_ENTERING_WORLD" then
        if ns.UpdateMinimapButtonPosition then ns.UpdateMinimapButtonPosition() end
        if RequestRaidInfo then pcall(RequestRaidInfo) end
        if ns.ScanCharacterLockouts then ns.ScanCharacterLockouts(event) end
        ns.ScheduleRefresh(0.60, event)
        ns.ScheduleBarRefresh(0.75, event, false)
        if ns.ScheduleCombatLogCheck then ns.ScheduleCombatLogCheck(1.5, event) end
        if ns.ScheduleQuestTrackerEval then ns.ScheduleQuestTrackerEval(0.8, event) end
        return
    end

    if event == "ZONE_CHANGED_NEW_AREA" then
        if ns.ScheduleCombatLogCheck then ns.ScheduleCombatLogCheck(1.5, event) end
        if ns.ScheduleQuestTrackerEval then ns.ScheduleQuestTrackerEval(0.5, event) end
        return
    end

    if event == "GROUP_ROSTER_UPDATE" then
        if ns.ScheduleQuestTrackerEval then ns.ScheduleQuestTrackerEval(0.25, event) end
        return
    end

    if event == "UPDATE_INSTANCE_INFO" or event == "RAID_INSTANCE_WELCOME" then
        if ns.ScanCharacterLockouts then ns.ScanCharacterLockouts(event) end
        if event == "RAID_INSTANCE_WELCOME" and ns.ScheduleCombatLogCheck then
            ns.ScheduleCombatLogCheck(1.5, event)
        end
        if ns.IsMainWindowShown and ns.IsMainWindowShown() then ns.RefreshUI() end
        return
    end

    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (ns.IsSecretValue and (ns.IsSecretValue(arg1) or ns.IsSecretValue(arg3))) then
            if arg1 == "player" and (not (InCombatLockdown and InCombatLockdown())) then
                if ns.IsTrackedCraftCdSpell and ns.IsTrackedCraftCdSpell(arg3) then
                    ns.ScheduleLockoutScan(0.60, "SPELLCAST")
                end
            end
        end
        return
    end

    if event == "CHAT_MSG_LOOT" or event == "CHAT_MSG_CURRENCY" then
        if not (ns.IsSecretValue and ns.IsSecretValue(arg1)) then
            if type(arg1) == "string" and (arg1:find("item:226404", 1, true) or arg1:find("currency:3469", 1, true)) then
                if ns.RecordUndermineReal then
                    ns.RecordUndermineReal(arg1)
                end
                if ns.IsMainWindowShown and ns.IsMainWindowShown() then
                    ns.RefreshUI()
                end
            end
        end
        return
    end

    if event == "BANKFRAME_OPENED" or event == "MERCHANT_SHOW" or event == "AUCTION_HOUSE_SHOW" then
        if event == "BANKFRAME_OPENED" then
            ns._bankInteractionOpen = true
            if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache() end
            if ns.EnsureBankOverlayHooks then ns.EnsureBankOverlayHooks() end
        elseif event == "MERCHANT_SHOW" and ns.EnsureMerchantOverlayHooks then
            ns.EnsureMerchantOverlayHooks()
        end
        ns.ScheduleOverlayRefresh(0.10)
        if event == "BANKFRAME_OPENED" and C_Timer and C_Timer.After then
            C_Timer.After(0.35, function()
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end)
        end
        ns.ScheduleRefresh(0.20, event)
        return
    end

    if event == "MERCHANT_UPDATE" or event == "MERCHANT_FILTER_ITEM_UPDATE" then
        ns.ScheduleOverlayRefresh(0.05)
        return
    end

    if event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYERBANKBAGSLOTS_CHANGED" or event == "BANK_TABS_CHANGED" then
        if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache() end
        ns.ScheduleOverlayRefresh(0.08)
        ns.ScheduleRefresh(0.30, event)
        return
    end

    if event == "BANKFRAME_CLOSED" or event == "MERCHANT_CLOSED" then
        if event == "BANKFRAME_CLOSED" then
            ns._bankInteractionOpen = false
            if ns.InvalidateGearEvalCache then
                ns.InvalidateGearEvalCache()
            end
        end
        ns.ScheduleRefresh(0.15, event)
        return
    end

    if event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN" then
        if ns.InvalidateQuestCache then
            ns.InvalidateQuestCache()
        end
        if ns.ScanCharacterLockouts then
            local qTurned = (event == "QUEST_TURNED_IN") and (ns.SafeNumber and ns.SafeNumber(arg1, 0) or tonumber(arg1) or 0) or 0
            ns.ScanCharacterLockouts(event, (qTurned > 0) and qTurned or nil)
        end
        ns.ScheduleOverlayRefresh(0.15)
        ns.ScheduleRefresh(0.30, event)
        return
    end

    if event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
        ns.ScheduleLockoutScan(0.25, event)
    end

    if event == "TAXIMAP_OPENED" then
        if ns.ScanOpenTaxiMap then ns.ScanOpenTaxiMap() end
        if ns.IsMainWindowShown and ns.IsMainWindowShown() then ns.RefreshUI() end
        return
    end

    if event == "FLIGHTPATH_DISCOVERED" then
        if ns.OnFlightPathDiscovered then ns.OnFlightPathDiscovered() end
        if ns.IsMainWindowShown and ns.IsMainWindowShown() then ns.RefreshUI() end
        return
    end

    if event == "GET_ITEM_INFO_RECEIVED" then
        if ns.HasPendingFLBLoading and ns.HasPendingFLBLoading() then
            if flbRetryTimer and flbRetryTimer.Cancel then
                flbRetryTimer:Cancel()
                flbRetryTimer = nil
            end
            if C_Timer and C_Timer.NewTimer then
                flbRetryTimer = C_Timer.NewTimer(0.30, function()
                    flbRetryTimer = nil
                    if InCombatLockdown and InCombatLockdown() then
                        pendingAfterCombat = true
                        pendingCombatReason = "FLB_LOAD"
                        return
                    end
                    if ns.InvalidateFLBCaches then ns.InvalidateFLBCaches(false) end
                    if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache() end
                    if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
                    if ns.IsMainWindowShown and ns.IsMainWindowShown() and ns.RefreshUI then
                        ns.RefreshUI()
                    end
                end)
            end
        end
        return
    end

    if event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" then
        if event == "PLAYER_EQUIPMENT_CHANGED" and ns.InvalidateFLBCaches then
            ns.InvalidateFLBCaches(false)
        end
        if ns.InvalidateGearEvalCache then
            ns.InvalidateGearEvalCache()
        end
        if event == "PLAYER_EQUIPMENT_CHANGED" then
            ns.ScheduleOverlayRefresh(0.05)
        end
    end

    -- Debounced lightweight refresh for bag/bank/skill changes
    ns.ScheduleRefresh(0.40, event)
end)

SLASH_MYKOLA1 = "/mykola"
SLASH_MYKOLA2 = "/микола"
SLASH_MYKOLA3 = "/коля"
SlashCmdList["MYKOLA"] = function(msg)
    local raw = (msg or ""):match("^%s*(.-)%s*$") or ""
    local cmd = ns.Utf8Lower and ns.Utf8Lower(raw) or string.lower(raw)
    if cmd == "builds" or cmd == "talents" or cmd == "білди" or cmd == "билды" then
        if ns.ShowMainFrameTab then
            ns.ShowMainFrameTab("BUILDS")
            return
        end
    elseif cmd == "bars" or cmd == "панели" or cmd == "панелі" then
        if ns.ShowMainFrameTab then
            ns.ShowMainFrameTab("BARS")
            return
        end
    elseif cmd == "route" or cmd == "маршрут" or cmd == "квести" or cmd == "квесты" then
        if ns.ShowMainFrameTab then
            ns.ShowMainFrameTab("ROUTE")
            return
        end
    elseif cmd == "cd" or cmd == "lockouts" or cmd == "кд" or cmd == "локи" then
        if ns.ShowMainFrameTab then
            ns.ShowMainFrameTab("LOCKOUTS")
            return
        end
    elseif cmd == "faq" or cmd == "help" or cmd == "?" or cmd == "довідка" or cmd == "справка" or cmd == "цвета" or cmd == "кольори" then
        if ns.ShowMainFrameTab then
            ns.ShowMainFrameTab("FAQ")
            return
        end
    elseif cmd == "bankdebug" then
        if ns.DebugBankHierarchy then
            ns.DebugBankHierarchy()
            return
        end
    elseif cmd == "geardebug" then
        if ns.DebugGearEval then
            ns.DebugGearEval()
            return
        end
    elseif cmd == "cursor" or cmd == "tooltip" or cmd == "курсор" or cmd:match("^cursor%s+") or cmd:match("^tooltip%s+") or cmd:match("^курсор%s+") then
        local arg = cmd:match("^%S+%s+(%S+)")
        local s = ns.EnsureSettings()
        if arg == "off" or arg == "default" or arg == "вимк" or arg == "выкл" then
            s.cursorTooltip = "OFF"
        elseif arg == "left" or arg == "ліво" or arg == "лево" then
            s.cursorTooltip = "LEFT"
        elseif arg == "right" or arg == "право" then
            s.cursorTooltip = "RIGHT"
        else
            local cur = s.cursorTooltip or "RIGHT"
            s.cursorTooltip = (cur == "RIGHT" and "LEFT") or (cur == "LEFT" and "OFF") or "RIGHT"
        end
        local key = (s.cursorTooltip == "RIGHT" and "MSG_CURSOR_RIGHT")
            or (s.cursorTooltip == "LEFT" and "MSG_CURSOR_LEFT")
            or "MSG_CURSOR_OFF"
        print(ns.L("PREFIX") .. ns.L(key))
        return
    elseif cmd == "tracker" or cmd == "трекер" or cmd == "questtracker" or cmd:match("^tracker%s+") or cmd:match("^трекер%s+") then
        local arg = cmd:match("^%S+%s+(%S+)")
        if ns.HandleQuestTrackerSlash then
            ns.HandleQuestTrackerSlash(arg)
        end
        return
    elseif cmd == "pin" or cmd == "marker" or cmd == "waypoint" or cmd == "мітка" or cmd == "метка" or cmd == "маркер" then
        local s = ns.EnsureSettings()
        local on = not (s.routeSetWaypoint ~= false)
        s.routeSetWaypoint = on
        if (not on) and ns.ClearRouteWaypoint then
            ns.ClearRouteWaypoint()
        end
        print(ns.L("PREFIX") .. ns.L(on and "MSG_ROUTE_PIN_ON" or "MSG_ROUTE_PIN_OFF"))
        ns.RefreshUI()
        return
    elseif cmd == "forever" or cmd == "форевер" or cmd == "секрети" or cmd == "секреты" then
        local s = ns.EnsureSettings()
        local on = not (s.showForeverTooltips ~= false)
        s.showForeverTooltips = on
        print(ns.L("PREFIX") .. ns.L(on and "MSG_FOREVER_ON" or "MSG_FOREVER_OFF"))
        return
    elseif cmd == "bis" or cmd == "бис" or cmd == "біс" or cmd == "пребис" then
        if ns.ShowMainFrameTab then
            ns.ShowMainFrameTab("BIS")
            return
        end
    elseif cmd == "profs" or cmd == "prof" or cmd == "профи" or cmd == "профы" or cmd == "прокачка" then
        if ns.ShowMainFrameTab then
            ns.ShowMainFrameTab("PROFS")
            return
        end
    elseif cmd == "crates" or cmd == "ящики" or cmd == "скрині" or cmd == "favor" then
        ns.EnsureSettings().profSubTab = "CRATES"
        if ns.ShowMainFrameTab then
            ns.ShowMainFrameTab("PROFS")
            return
        end
    elseif cmd == "log" or cmd == "лог" or cmd == "combatlog" or cmd:match("^log%s+") or cmd:match("^лог%s+") or cmd:match("^combatlog%s+") then
        local arg = cmd:match("^%S+%s+(%S+)")
        if arg == "on" or arg == "вкл" then
            if ns.ToggleCombatLoggingManual then ns.ToggleCombatLoggingManual(true) end
        elseif arg == "off" or arg == "выкл" or arg == "вимк" then
            if ns.ToggleCombatLoggingManual then ns.ToggleCombatLoggingManual(false) end
        elseif arg == "raid" or arg == "рейд" then
            local s = ns.EnsureSettings()
            s.autoCombatLogRaid = not (s.autoCombatLogRaid == true)
            print(ns.L("PREFIX") .. ns.L(s.autoCombatLogRaid and "MSG_COMBATLOG_RAID_ON" or "MSG_COMBATLOG_RAID_OFF"))
            if ns.EvaluateCombatLogging then ns.EvaluateCombatLogging("SLASH") end
            if ns.IsMainWindowShown and ns.IsMainWindowShown() then ns.RefreshUI() end
        elseif arg == "status" or arg == "статус" then
            local active = ns.IsCombatLoggingActive and ns.IsCombatLoggingActive()
            local adv = ns.IsAdvancedCombatLogEnabled and ns.IsAdvancedCombatLogEnabled()
            local s = ns.EnsureSettings()
            print(ns.L("PREFIX") .. ns.L("MSG_COMBATLOG_STATUS",
                ns.L(active and "LOCK_LOG_ON_SHORT" or "LOCK_LOG_OFF_SHORT"),
                adv and "ON" or "OFF",
                s.autoCombatLogRaid and "ON" or "OFF",
                s.autoCombatLogDungeons and "ON" or "OFF"))
        else
            if ns.ToggleCombatLoggingManual then ns.ToggleCombatLoggingManual() end
        end
        return
    elseif cmd == "settings" or cmd == "config" or cmd == "cfg" or cmd == "настройки" or cmd == "налаштування" then
        if ns.ShowMainFrameTab then
            ns.ShowMainFrameTab("SETTINGS")
            return
        end
    elseif cmd == "font" or cmd == "шрифт" or cmd:match("^font%s+") or cmd:match("^шрифт%s+") then
        local arg = cmd:match("^%S+%s+(%S+)")
        local s = ns.EnsureSettings()
        if arg == "noto" or arg == "arial" or arg == "wow" then
            s.uiFont = arg
        else
            local cur = s.uiFont or "noto"
            s.uiFont = (cur == "noto" and "arial") or (cur == "arial" and "wow") or "noto"
        end
        print(ns.L("PREFIX") .. ns.L("MSG_FONT_CHANGED", s.uiFont))
        if ns.RefreshUI then ns.RefreshUI() end
        if ns.RefreshExportModal then ns.RefreshExportModal() end
        if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
        return
    end
    ns.ToggleMainFrame()
end

SLASH_MYKOLAEXPORT1 = "/mykolaexport"
SLASH_MYKOLAEXPORT2 = "/коляекспорт"
SlashCmdList["MYKOLAEXPORT"] = function()
    ns.ShowExportModal()
end

SLASH_MYKOLASYNC1 = "/mykolasync"
SlashCmdList["MYKOLASYNC"] = function()
    ns.SaveSnapshot("SLASH_SYNC")
    print(ns.L("PREFIX") .. ns.L("MSG_SAVED_RELOAD"))
    ReloadUI()
end

SLASH_MYKOLAJUNK1 = "/mykolajunk"
SLASH_MYKOLAJUNK2 = "/мусор"
SLASH_MYKOLAJUNK3 = "/mykolapull"
SLASH_MYKOLAJUNK4 = "/банк"
SlashCmdList["MYKOLAJUNK"] = function()
    ns.PullCategoryFromBank("VENDOR", false)
end

SLASH_MYKOLASELL1 = "/mykolasell"
SLASH_MYKOLASELL2 = "/продать"
SLASH_MYKOLASELL3 = "/продати"
SlashCmdList["MYKOLASELL"] = function()
    ns.SellVendorJunk()
end

SLASH_MYKOLAAH1 = "/mykolaah"
SLASH_MYKOLAAH2 = "/аук"
SlashCmdList["MYKOLAAH"] = function()
    ns.PullCategoryFromBank("AUCTION", false)
end

SLASH_MYKOLABARS1 = "/mykolabars"
SLASH_MYKOLABARS2 = "/панели"
SLASH_MYKOLABARS3 = "/панелі"
SlashCmdList["MYKOLABARS"] = function()
    if ns.ShowMainFrameTab then
        ns.ShowMainFrameTab("BARS")
    else
        ns.ToggleMainFrame()
    end
end

SLASH_MYKOLABUILDS1 = "/mykolabuilds"
SLASH_MYKOLABUILDS2 = "/білди"
SLASH_MYKOLABUILDS3 = "/билды"
SLASH_MYKOLABUILDS4 = "/таланти"
SlashCmdList["MYKOLABUILDS"] = function()
    if ns.ShowMainFrameTab then
        ns.ShowMainFrameTab("BUILDS")
    else
        ns.ToggleMainFrame()
    end
end

SLASH_MYKOLAROUTE1 = "/mykolaroute"
SLASH_MYKOLAROUTE2 = "/маршрут"
SlashCmdList["MYKOLAROUTE"] = function()
    if ns.ShowMainFrameTab then
        ns.ShowMainFrameTab("ROUTE")
    else
        ns.ToggleMainFrame()
    end
end

SLASH_MYKOLABIS1 = "/mykolabis"
SLASH_MYKOLABIS2 = "/біс"
SLASH_MYKOLABIS3 = "/бис"
SLASH_MYKOLABIS4 = "/пребис"
SlashCmdList["MYKOLABIS"] = function()
    if ns.ShowMainFrameTab then
        ns.ShowMainFrameTab("BIS")
    else
        ns.ToggleMainFrame()
    end
end

SLASH_MYKOLAPROFS1 = "/mykolaprofs"
SLASH_MYKOLAPROFS2 = "/профи"
SLASH_MYKOLAPROFS3 = "/профы"
SLASH_MYKOLAPROFS4 = "/прокачка"
SlashCmdList["MYKOLAPROFS"] = function()
    if ns.ShowMainFrameTab then
        ns.ShowMainFrameTab("PROFS")
    else
        ns.ToggleMainFrame()
    end
end

SLASH_MYKOLACRATES1 = "/mykolacrates"
SLASH_MYKOLACRATES2 = "/ящики"
SLASH_MYKOLACRATES3 = "/скрині"
SlashCmdList["MYKOLACRATES"] = function()
    ns.EnsureSettings().profSubTab = "CRATES"
    if ns.ShowMainFrameTab then
        ns.ShowMainFrameTab("PROFS")
    else
        ns.ToggleMainFrame()
    end
end

SLASH_MYKOLASETTINGS1 = "/mykolasettings"
SLASH_MYKOLASETTINGS2 = "/mykolacfg"
SLASH_MYKOLASETTINGS3 = "/настройки"
SLASH_MYKOLASETTINGS4 = "/налаштування"
SlashCmdList["MYKOLASETTINGS"] = function()
    if ns.ShowMainFrameTab then
        ns.ShowMainFrameTab("SETTINGS")
    else
        ns.ToggleMainFrame()
    end
end

SLASH_MYKOLACD1 = "/mykolacd"
SLASH_MYKOLACD2 = "/кд"
SLASH_MYKOLACD3 = "/локи"
SlashCmdList["MYKOLACD"] = function()
    if ns.ShowMainFrameTab then
        ns.ShowMainFrameTab("LOCKOUTS")
    else
        ns.ToggleMainFrame()
    end
end

SLASH_MYKOLAFAQ1 = "/mykolafaq"
SLASH_MYKOLAFAQ2 = "/справка"
SLASH_MYKOLAFAQ3 = "/довідка"
SlashCmdList["MYKOLAFAQ"] = function()
    if ns.ShowMainFrameTab then
        ns.ShowMainFrameTab("FAQ")
    else
        ns.ToggleMainFrame()
    end
end
