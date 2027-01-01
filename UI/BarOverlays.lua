-- UI/BarOverlays.lua: Action Button Border + Corner Upgrade Arrow + Spell Rank Tooltip
local _, ns = ...

local EDGE = 2
local MAX_EXT_BUTTONS = 180

local hooksInstalled = false
local tipHooked      = false
local activeOverlays = {}
local barOverlays    = setmetatable({}, { __mode = "k" })
local barTipAdded    = setmetatable({}, { __mode = "k" })

local BLIZZARD_BAR_PREFIXES = {
    "ActionButton",
    "BonusActionButton",
    "MultiBarBottomLeftButton",
    "MultiBarBottomRightButton",
    "MultiBarRightButton",
    "MultiBarLeftButton",
    "MultiBar5Button",
    "MultiBar6Button",
    "MultiBar7Button",
}

local function MakeEdge(frame, p1, p2, w, h)
    local t = frame:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(1, 0.28, 0.10, 0.96)
    t:SetPoint(p1, frame, p1, 0, 0)
    t:SetPoint(p2, frame, p2, 0, 0)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    return t
end

local function GetOrCreateBarOverlay(btn)
    local o = barOverlays[btn]
    if o then return o end
    if InCombatLockdown and InCombatLockdown() then return nil end

    local anchor = btn.icon or btn
    o = CreateFrame("Frame", nil, btn)
    o:SetAllPoints(anchor)
    if o.SetFrameLevel and btn.GetFrameLevel then
        o:SetFrameLevel((tonumber(btn:GetFrameLevel()) or 1) + 6)
    end
    if o.EnableMouse then
        o:EnableMouse(false)
    end

    o.edges = {
        MakeEdge(o, "TOPLEFT",    "TOPRIGHT",    nil,  EDGE),
        MakeEdge(o, "BOTTOMLEFT", "BOTTOMRIGHT", nil,  EDGE),
        MakeEdge(o, "TOPLEFT",    "BOTTOMLEFT",  EDGE, nil),
        MakeEdge(o, "TOPRIGHT",   "BOTTOMRIGHT", EDGE, nil),
    }

    -- Crisp corner upgrade chevron (TOPLEFT stays clear of Keybind, Count, Macro Name & SpellCoda numbers)
    local arrowBg = o:CreateTexture(nil, "OVERLAY", nil, 6)
    arrowBg:SetSize(13, 13)
    arrowBg:SetPoint("TOPLEFT", o, "TOPLEFT", 1, -1)
    arrowBg:SetColorTexture(0.06, 0.04, 0.04, 0.84)
    o.arrowBg = arrowBg

    local arrowTex = o:CreateTexture(nil, "OVERLAY", nil, 7)
    arrowTex:SetSize(10, 10)
    arrowTex:SetPoint("RIGHT", arrowBg, "RIGHT", -1, 0)
    arrowTex:SetTexture("Interface\\Buttons\\UI-SortArrow")
    arrowTex:SetTexCoord(0, 1, 1, 0) -- flips downward sort arrow into crisp UP arrow
    o.arrowTex = arrowTex

    local macroTag = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    macroTag:SetDrawLayer("OVERLAY", 7)
    macroTag:SetPoint("LEFT", arrowBg, "LEFT", 2, 0)
    if macroTag.SetFont and STANDARD_TEXT_FONT then
        pcall(macroTag.SetFont, macroTag, STANDARD_TEXT_FONT, 9, "OUTLINE")
    end
    macroTag:SetText("M")
    macroTag:Hide()
    o.macroTag = macroTag

    o:Hide()
    barOverlays[btn] = o
    return o
end

local function StyleBarOverlay(o, issue)
    local isMacro = (issue.status == "MACRO")
    local r, g, b, a = 1.00, 0.28, 0.10, 0.96
    if isMacro then
        r, g, b, a = 0.78, 0.45, 1.00, 0.95
    end
    for _, edge in ipairs(o.edges) do
        edge:SetColorTexture(r, g, b, a)
    end
    if o.arrowTex and o.arrowTex.SetVertexColor then
        o.arrowTex:SetVertexColor(isMacro and 0.90 or 1.00, isMacro and 0.72 or 0.85, isMacro and 1.00 or 0.20, 1.0)
    end
    if o.macroTag then
        o.macroTag:SetShown(isMacro)
        o.macroTag:SetTextColor(0.92, 0.76, 1.00, 1.0)
    end
    if o.arrowBg then
        o.arrowBg:SetWidth(isMacro and 21 or 13)
    end
end

local function GetButtonActionSlot(btn)
    if not btn then return nil end
    local act = btn.action
    if type(act) ~= "number" and btn.GetAttribute then
        act = btn:GetAttribute("action")
    end
    return (type(act) == "number" and act > 0) and act or nil
end

local function UpdateActionButtonOverlay(btn, enabled)
    if not btn then return end
    local existing = barOverlays[btn]
    if not enabled or (btn.IsShown and not btn:IsShown()) then
        if existing then existing:Hide() end
        return
    end

    local slot = GetButtonActionSlot(btn)
    local issue = slot and ns.GetActionSlotRankIssue and ns.GetActionSlotRankIssue(slot)
    if not issue or (issue.status ~= "FORGOT" and issue.status ~= "MACRO") then
        if existing then existing:Hide() end
        return
    end

    local o = GetOrCreateBarOverlay(btn)
    if not o then return end
    StyleBarOverlay(o, issue)
    o:Show()
    activeOverlays[o] = true
end

local function CollectActionButtonFrames()
    local list = {}
    local seen = {}
    local function AddBtn(name)
        local btn = rawget(_G, name)
        if btn and not seen[btn] then
            seen[btn] = true
            table.insert(list, btn)
        end
    end

    for _, prefix in ipairs(BLIZZARD_BAR_PREFIXES) do
        for j = 1, 12 do
            AddBtn(prefix .. j)
        end
    end

    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if isLoaded then
        if isLoaded("Bartender4") then
            for i = 1, MAX_EXT_BUTTONS do AddBtn("BT4Button" .. i) end
        elseif isLoaded("ElvUI") then
            for b = 1, 15 do
                for j = 1, 12 do AddBtn("ElvUI_Bar" .. b .. "Button" .. j) end
            end
        elseif isLoaded("Dominos") then
            for i = 1, MAX_EXT_BUTTONS do AddBtn("DominosActionButton" .. i) end
        end
    end
    return list
end

function ns.RefreshBarOverlays()
    local settings = ns.EnsureSettings()
    local enabled = settings.showBarOverlays ~= false

    for o in pairs(activeOverlays) do
        o:Hide()
        activeOverlays[o] = nil
    end

    if not enabled then
        return
    end

    local buttons = CollectActionButtonFrames()
    for _, btn in ipairs(buttons) do
        UpdateActionButtonOverlay(btn, enabled)
    end
end

local function AppendActionSlotTooltip(tooltip, forcedSlot)
    if not tooltip or barTipAdded[tooltip] then return end
    local slot = forcedSlot
    if not slot and tooltip.GetOwner then
        local owner = tooltip:GetOwner()
        slot = GetButtonActionSlot(owner)
    end
    if not slot or not ns.GetActionSlotRankIssue then return end

    local issue = ns.GetActionSlotRankIssue(slot)
    if not issue then return end

    barTipAdded[tooltip] = true
    if issue.status == "FORGOT" then
        tooltip:AddLine(ns.L("PREFIX") .. "|cffff6633" .. ns.L("TIP_BAR_FORGOT", issue.currentRank, issue.maxRank) .. "|r", 1, 0.55, 0.35, true)
    elseif issue.status == "MACRO" then
        tooltip:AddLine(ns.L("PREFIX") .. "|cffcc88ff" .. ns.L("TIP_BAR_MACRO", issue.macroName or "?", issue.currentRank, issue.maxRank) .. "|r", 0.85, 0.72, 1, true)
    elseif issue.status == "IGNORED" then
        tooltip:AddLine(ns.L("PREFIX") .. "|cff999999" .. ns.L("TIP_BAR_IGNORED", issue.currentRank, issue.maxRank) .. "|r", 0.72, 0.72, 0.72, true)
    elseif issue.status == "DOWNRANK" then
        tooltip:AddLine(ns.L("PREFIX") .. "|cff66bbff" .. ns.L("TIP_BAR_DOWNRANK", issue.currentRank, issue.maxRank) .. "|r", 0.55, 0.85, 1, true)
    end
end

local function InitBarTooltipHook()
    if tipHooked then return end
    tipHooked = true

    if GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipCleared", function(self)
            barTipAdded[self] = nil
        end)
    end

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        local function OnPostTip(tooltip)
            if tooltip == GameTooltip then
                AppendActionSlotTooltip(tooltip, nil)
            end
        end
        if Enum.TooltipDataType.Spell then
            pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Spell, OnPostTip)
        end
        if Enum.TooltipDataType.Macro then
            pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Macro, OnPostTip)
        end
    end

    if GameTooltip and type(GameTooltip.SetAction) == "function" then
        hooksecurefunc(GameTooltip, "SetAction", function(self, actionSlot)
            AppendActionSlotTooltip(self, actionSlot)
        end)
    end
end

function ns.InitBarOverlays()
    InitBarTooltipHook()
    if hooksInstalled then return end
    hooksInstalled = true

    local function TriggerButtonSoon()
        if ns.ScheduleBarRefresh then
            ns.ScheduleBarRefresh(0.15, "ACTION_UPDATE", false)
        end
    end

    if type(rawget(_G, "ActionButton_Update")) == "function" then
        hooksecurefunc("ActionButton_Update", function(btn)
            if InCombatLockdown and InCombatLockdown() then return end
            local settings = ns.EnsureSettings()
            UpdateActionButtonOverlay(btn, settings.showBarOverlays ~= false)
        end)
    end

    local btnMixin = rawget(_G, "ActionBarActionButtonMixin")
    if type(btnMixin) == "table" and type(btnMixin.UpdateAction) == "function" then
        hooksecurefunc(btnMixin, "UpdateAction", TriggerButtonSoon)
    end
end
