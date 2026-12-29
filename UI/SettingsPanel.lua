-- UI/SettingsPanel.lua: Settings, Language & Font Switcher, Auctionator Thresholds & Quick Controls Cheatsheet
local _, ns = ...

local LANG_OPTIONS = {
    { code = "uk", label = "Українська" },
    { code = "ru", label = "Русский" },
    { code = "en", label = "English" },
}

local FONT_OPTIONS = {
    { code = "noto",  key = "SET_FONT_NOTO" },
    { code = "arial", key = "SET_FONT_ARIAL" },
    { code = "wow",   key = "SET_FONT_WOW" },
}

local CURSOR_ORDER = { "RIGHT", "LEFT", "OFF" }
local CORNER_ORDER = { "TOPRIGHT", "TOPLEFT" }
local RAID_TRACKER_ORDER = { "OFF", "RAID_BG", "RAID_ONLY" }
local AH_MIN_STEPS = { 500, 1000, 2500, 5000 }
local AH_RATIO_STEPS = { 1.25, 1.50, 2.00 }
local GITHUB_URL = "https://github.com/makmpaxep/mykolacompanion"

local function FitCheckHitRect(cb)
    if not (cb and cb.text and cb.text.GetStringWidth) then return end
    local w = math.ceil(cb.text:GetStringWidth() or 0)
    if w > 0 then
        cb:SetHitRectInsets(0, -(math.min(w + 4, 268)), 0, 0)
    end
end

local function NextStep(list, curVal, eps)
    local idx = 1
    for i, v in ipairs(list) do
        if eps and math.abs((tonumber(curVal) or 0) - v) < eps then
            idx = i
            break
        elseif (not eps) and v == curVal then
            idx = i
            break
        end
    end
    return list[(idx % #list) + 1]
end

local function MakeToggle(pane, x, y, lKey, getter, setter, SetBtnTooltip, tipKey)
    local cb = CreateFrame("CheckButton", nil, pane, "UICheckButtonTemplate")
    cb:SetSize(20, 20)
    cb:SetPoint("TOPLEFT", pane, "TOPLEFT", x, y)
    cb.text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cb.text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.text:SetJustifyH("LEFT")
    cb.text:SetWordWrap(false)
    cb.lKey = lKey
    cb.getter = getter
    cb:SetScript("OnClick", function(self)
        setter(self:GetChecked() and true or false)
        ns.RefreshUI()
    end)
    if SetBtnTooltip and tipKey then
        SetBtnTooltip(cb, nil, tipKey)
    end
    return cb
end

function ns.CreateSettingsPane(f, inset, SetBtnTooltip)
    local pane = CreateFrame("Frame", nil, inset, "BackdropTemplate")
    pane:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -140)
    pane:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 42)
    pane:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true,
        tileSize = 8,
        edgeSize = 10,
        insets   = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    pane:SetBackdropColor(0.06, 0.05, 0.04, 0.88)
    pane:SetBackdropBorderColor(0.45, 0.34, 0.18, 0.70)
    pane:Hide()
    f.settingsPane = pane

    local lblLang = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblLang:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -12)
    lblLang:SetWidth(106)
    lblLang:SetJustifyH("LEFT")
    lblLang:SetTextColor(0.94, 0.78, 0.36)
    pane.lblLang = lblLang

    pane.langChoiceBtns = {}
    for idx, opt in ipairs(LANG_OPTIONS) do
        local b = ns.CreateFlatButton(pane, 156, 22, "DEFAULT")
        b:SetPoint("TOPLEFT", pane, "TOPLEFT", 124 + (idx - 1) * 162, -8)
        b:SetScript("OnClick", function()
            ns.SetLang(opt.code)
            if ns.InvalidateQuestCache then ns.InvalidateQuestCache() end
            if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache(true) end
            if ns.ScanActionBars then ns.ScanActionBars() end
            if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
            ns.RefreshUI()
            if ns.RefreshExportModal then ns.RefreshExportModal() end
        end)
        pane.langChoiceBtns[opt.code] = b
    end

    local lblFont = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblFont:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -38)
    lblFont:SetWidth(106)
    lblFont:SetJustifyH("LEFT")
    lblFont:SetTextColor(0.94, 0.78, 0.36)
    pane.lblFont = lblFont

    pane.fontChoiceBtns = {}
    for idx, opt in ipairs(FONT_OPTIONS) do
        local b = ns.CreateFlatButton(pane, 156, 22, "DEFAULT")
        b:SetPoint("TOPLEFT", pane, "TOPLEFT", 124 + (idx - 1) * 162, -34)
        b.key = opt.key
        b:SetScript("OnClick", function()
            ns.EnsureSettings().uiFont = opt.code
            print(ns.L("PREFIX") .. ns.L("MSG_FONT_CHANGED", opt.code))
            ns.RefreshUI()
            if ns.RefreshExportModal then ns.RefreshExportModal() end
            if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
        end)
        pane.fontChoiceBtns[opt.code] = b
    end

    local secUI = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    secUI:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -62)
    secUI:SetTextColor(0.94, 0.78, 0.36)
    pane.secUI = secUI

    pane.toggles = {
        MakeToggle(pane, 14, -78, "SET_CB_MINIMAP",
            function() return not (ns.EnsureSettings().minimapHidden == true) end,
            function(on) if ns.SetMinimapButtonShown then ns.SetMinimapButtonShown(on) end end),
        MakeToggle(pane, 322, -78, "SET_CB_FOREVER_TIPS",
            function() return ns.EnsureSettings().showForeverTooltips ~= false end,
            function(on) ns.EnsureSettings().showForeverTooltips = on end),
        MakeToggle(pane, 14, -97, "SET_CB_GEAR_TIPS",
            function() return ns.EnsureSettings().showGearTooltips ~= false end,
            function(on) ns.EnsureSettings().showGearTooltips = on end),
        MakeToggle(pane, 322, -97, "SET_CB_BAG_OV",
            function() return ns.EnsureSettings().showBagOverlays ~= false end,
            function(on)
                ns.EnsureSettings().showBagOverlays = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end),
        MakeToggle(pane, 14, -116, "SET_CB_FOOD_CORNERS",
            function() return ns.EnsureSettings().showFoodMarkers ~= false end,
            function(on)
                ns.EnsureSettings().showFoodMarkers = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end),
        MakeToggle(pane, 322, -116, "SET_CB_QUEST_CORNERS",
            function() return ns.EnsureSettings().showQuestMarkers ~= false end,
            function(on)
                ns.EnsureSettings().showQuestMarkers = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end),
        MakeToggle(pane, 14, -135, "SET_CB_BAR_OV",
            function() return ns.EnsureSettings().showBarOverlays ~= false end,
            function(on)
                ns.EnsureSettings().showBarOverlays = on
                if ns.RefreshBarOverlays then ns.RefreshBarOverlays() end
            end),
        MakeToggle(pane, 322, -135, "SET_CB_TRAIN_ALERT",
            function() return ns.EnsureSettings().notifyOnTrain ~= false end,
            function(on) ns.EnsureSettings().notifyOnTrain = on end),
        MakeToggle(pane, 14, -154, "SET_CB_RECIPE_MARKERS",
            function() return ns.EnsureSettings().showRecipeMarkers ~= false end,
            function(on)
                ns.EnsureSettings().showRecipeMarkers = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
                if ns.RefreshMerchantOverlays then ns.RefreshMerchantOverlays() end
            end, SetBtnTooltip, "SET_TIP_RECIPE_MARKERS"),
        MakeToggle(pane, 322, -154, "SET_CB_RECIPE_OWN_ONLY",
            function() return ns.EnsureSettings().recipeOnlyOwnProfs ~= false end,
            function(on)
                ns.EnsureSettings().recipeOnlyOwnProfs = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
                if ns.RefreshMerchantOverlays then ns.RefreshMerchantOverlays() end
            end, SetBtnTooltip, "SET_TIP_RECIPE_OWN_ONLY"),
        MakeToggle(pane, 14, -173, "SET_CB_SPEC_BAG_TINT",
            function() return ns.EnsureSettings().showSpecBagTint ~= false end,
            function(on)
                ns.EnsureSettings().showSpecBagTint = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end, SetBtnTooltip, "SET_TIP_SPEC_BAG_TINT"),
        MakeToggle(pane, 322, -173, "SET_CB_ROUTE_PIN",
            function() return ns.EnsureSettings().routeSetWaypoint ~= false end,
            function(on)
                ns.EnsureSettings().routeSetWaypoint = on
                if (not on) and ns.ClearRouteWaypoint then ns.ClearRouteWaypoint() end
            end, SetBtnTooltip, "TIP_ROUTE_PIN"),
        MakeToggle(pane, 14, -192, "SET_CB_GEAR_SPEC_MARKS",
            function() return ns.EnsureSettings().showGearSpecMarkers ~= false end,
            function(on)
                ns.EnsureSettings().showGearSpecMarkers = on
                if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache() end
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end, SetBtnTooltip, "SET_TIP_GEAR_SPEC_MARKS"),
        MakeToggle(pane, 322, -192, "SET_CB_PROF_SPEC_MARKS",
            function() return ns.EnsureSettings().showProfListSpecMarks ~= false end,
            function(on)
                ns.EnsureSettings().showProfListSpecMarks = on
                if ns.RefreshProfessionBadges then ns.RefreshProfessionBadges() end
            end, SetBtnTooltip, "SET_TIP_PROF_SPEC_MARKS"),
        MakeToggle(pane, 14, -212, "SET_CB_REMEMBER_TAB",
            function() return ns.EnsureSettings().rememberLastTab ~= false end,
            function(on) ns.EnsureSettings().rememberLastTab = on end,
            SetBtnTooltip, "SET_TIP_REMEMBER_TAB"),
        MakeToggle(pane, 14, -317, "SET_CB_AUTOLOG_RAID",
            function() return ns.EnsureSettings().autoCombatLogRaid == true end,
            function(on)
                ns.EnsureSettings().autoCombatLogRaid = on
                if ns.EvaluateCombatLogging then ns.EvaluateCombatLogging("SETTING") end
            end, SetBtnTooltip, "SET_TIP_AUTOLOG_RAID"),
        MakeToggle(pane, 322, -317, "SET_CB_AUTOLOG_DUNG",
            function() return ns.EnsureSettings().autoCombatLogDungeons == true end,
            function(on)
                ns.EnsureSettings().autoCombatLogDungeons = on
                if ns.EvaluateCombatLogging then ns.EvaluateCombatLogging("SETTING") end
            end, SetBtnTooltip, "SET_TIP_AUTOLOG_DUNG"),
        MakeToggle(pane, 14, -337, "SET_CB_HIDE_BAGNON_ARROWS",
            function() return ns.EnsureSettings().hideBagnonUpgradeArrows == true end,
            function(on)
                ns.EnsureSettings().hideBagnonUpgradeArrows = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end, SetBtnTooltip, "SET_TIP_HIDE_BAGNON_ARROWS"),
        MakeToggle(pane, 322, -337, "SET_CB_FLB_SCORING",
            function() return ns.EnsureSettings().useFLBScoring ~= false end,
            function(on)
                ns.EnsureSettings().useFLBScoring = on
                if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache() end
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end, SetBtnTooltip, "SET_TIP_FLB_SCORING"),
    }
    pane.cbFLBScoring = pane.toggles[#pane.toggles]

    local lblCorner = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblCorner:SetPoint("TOPLEFT", pane, "TOPLEFT", 322, -215)
    lblCorner:SetWidth(134)
    lblCorner:SetJustifyH("LEFT")
    lblCorner:SetTextColor(0.86, 0.80, 0.68)
    pane.lblCorner = lblCorner

    local bCorner = ns.CreateFlatButton(pane, 148, 22, "DEFAULT")
    bCorner:SetPoint("TOPLEFT", pane, "TOPLEFT", 458, -211)
    bCorner:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.markerCorner = NextStep(CORNER_ORDER, s.markerCorner or "TOPRIGHT")
        if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
        if ns.RefreshMerchantOverlays then ns.RefreshMerchantOverlays() end
        ns.RefreshUI()
    end)
    SetBtnTooltip(bCorner, nil, "SET_TIP_CORNER")
    pane.btnCorner = bCorner

    local lblCursor = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblCursor:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -241)
    lblCursor:SetWidth(138)
    lblCursor:SetJustifyH("LEFT")
    lblCursor:SetTextColor(0.86, 0.80, 0.68)
    pane.lblCursor = lblCursor

    local bCursor = ns.CreateFlatButton(pane, 148, 22, "DEFAULT")
    bCursor:SetPoint("TOPLEFT", pane, "TOPLEFT", 154, -237)
    bCursor:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.cursorTooltip = NextStep(CURSOR_ORDER, s.cursorTooltip or "RIGHT")
        ns.RefreshUI()
    end)
    SetBtnTooltip(bCursor, nil, "SET_TIP_CURSOR")
    pane.btnCursor = bCursor

    local lblGearOffspec = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblGearOffspec:SetPoint("TOPLEFT", pane, "TOPLEFT", 322, -241)
    lblGearOffspec:SetWidth(134)
    lblGearOffspec:SetJustifyH("LEFT")
    lblGearOffspec:SetTextColor(0.86, 0.80, 0.68)
    pane.lblGearOffspec = lblGearOffspec

    local bGearOffspec = ns.CreateFlatButton(pane, 148, 22, "DEFAULT")
    bGearOffspec:SetPoint("TOPLEFT", pane, "TOPLEFT", 458, -237)
    bGearOffspec:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        local opts = ns.GetGearSpecOptionsForPlayer and ns.GetGearSpecOptionsForPlayer() or { "AUTO", "OFF" }
        s.gearOffSpec = NextStep(opts, s.gearOffSpec or "AUTO")
        if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache() end
        if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
        ns.RefreshUI()
    end)
    SetBtnTooltip(bGearOffspec, nil, "SET_TIP_GEAR_OFFSPEC")
    pane.btnGearOffspec = bGearOffspec

    local lblAhMin = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblAhMin:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -267)
    lblAhMin:SetWidth(138)
    lblAhMin:SetJustifyH("LEFT")
    lblAhMin:SetTextColor(0.86, 0.80, 0.68)
    pane.lblAhMin = lblAhMin

    local bAhMin = ns.CreateFlatButton(pane, 148, 22, "DEFAULT")
    bAhMin:SetPoint("TOPLEFT", pane, "TOPLEFT", 154, -263)
    bAhMin:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.ahMinProfitCopper = NextStep(AH_MIN_STEPS, s.ahMinProfitCopper or 500)
        ns.RefreshUI()
    end)
    SetBtnTooltip(bAhMin, nil, "SET_TIP_AH_MIN")
    pane.btnAhMin = bAhMin

    local lblAhRatio = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblAhRatio:SetPoint("TOPLEFT", pane, "TOPLEFT", 322, -267)
    lblAhRatio:SetWidth(134)
    lblAhRatio:SetJustifyH("LEFT")
    lblAhRatio:SetTextColor(0.86, 0.80, 0.68)
    pane.lblAhRatio = lblAhRatio

    local bAhRatio = ns.CreateFlatButton(pane, 148, 22, "DEFAULT")
    bAhRatio:SetPoint("TOPLEFT", pane, "TOPLEFT", 458, -263)
    bAhRatio:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.ahMinVendorRatio = NextStep(AH_RATIO_STEPS, s.ahMinVendorRatio or 1.25, 0.05)
        ns.RefreshUI()
    end)
    SetBtnTooltip(bAhRatio, nil, "SET_TIP_AH_RATIO")
    pane.btnAhRatio = bAhRatio

    local lblRaidTracker = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblRaidTracker:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -293)
    lblRaidTracker:SetWidth(138)
    lblRaidTracker:SetJustifyH("LEFT")
    lblRaidTracker:SetTextColor(0.86, 0.80, 0.68)
    pane.lblRaidTracker = lblRaidTracker

    local bRaidTracker = ns.CreateFlatButton(pane, 148, 22, "DEFAULT")
    bRaidTracker:SetPoint("TOPLEFT", pane, "TOPLEFT", 154, -289)
    bRaidTracker:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.hideQuestTrackerInRaid = NextStep(RAID_TRACKER_ORDER, s.hideQuestTrackerInRaid or "OFF")
        if ns.EvaluateQuestTrackerGuard then ns.EvaluateQuestTrackerGuard("SETTING") end
        ns.RefreshUI()
    end)
    SetBtnTooltip(bRaidTracker, nil, "SET_TIP_RAID_TRACKER")
    pane.btnRaidTracker = bRaidTracker

    -- Selectable GitHub Project Link (full CLI version, bug tracker, updates & support)
    local lblGithub = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblGithub:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 12, 10)
    lblGithub:SetWidth(246)
    lblGithub:SetJustifyH("LEFT")
    lblGithub:SetTextColor(0.94, 0.78, 0.36)
    pane.lblGithub = lblGithub

    local ebGithub = CreateFrame("EditBox", nil, pane, "BackdropTemplate")
    ebGithub:SetPoint("LEFT", lblGithub, "RIGHT", 6, 0)
    ebGithub:SetPoint("RIGHT", pane, "RIGHT", -12, 0)
    ebGithub:SetHeight(20)
    ebGithub:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    ebGithub:SetBackdropColor(0.03, 0.03, 0.02, 0.92)
    ebGithub:SetBackdropBorderColor(0.45, 0.35, 0.22, 0.90)
    ebGithub:SetFontObject("GameFontHighlightSmall")
    ebGithub:SetTextColor(0.45, 0.85, 1.00)
    ebGithub:SetTextInsets(6, 6, 0, 0)
    ebGithub:SetAutoFocus(false)
    ebGithub:SetText(GITHUB_URL)
    ebGithub:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    ebGithub:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    ebGithub:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    ebGithub:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(GITHUB_URL)
            self:HighlightText()
        end
    end)
    SetBtnTooltip(ebGithub, "GitHub", "SET_TIP_GITHUB")
    pane.ebGithub = ebGithub

    -- Bottom Action Buttons for SETTINGS tab
    local bReset = ns.CreateFlatButton(inset, 312, 26, "RED")
    bReset:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bReset:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        local keepLang = s.lang
        for k, v in pairs(ns.DEFAULT_SETTINGS or {}) do
            s[k] = v
        end
        s.lang = keepLang
        if ns.SetMinimapButtonShown then ns.SetMinimapButtonShown(true) end
        if ns.UpdateMinimapButtonPosition then ns.UpdateMinimapButtonPosition() end
        if ns.ClearRouteWaypoint then ns.ClearRouteWaypoint() end
        if ns.InvalidateGearEvalCache then ns.InvalidateGearEvalCache() end
        if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
        if ns.RefreshMerchantOverlays then ns.RefreshMerchantOverlays() end
        if ns.RefreshProfessionBadges then ns.RefreshProfessionBadges() end
        if ns.RefreshBarOverlays then ns.RefreshBarOverlays() end
        if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
        if ns.EvaluateCombatLogging then ns.EvaluateCombatLogging("RESET") end
        if ns.EvaluateQuestTrackerGuard then ns.EvaluateQuestTrackerGuard("RESET") end
        print(ns.L("PREFIX") .. ns.L("MSG_SETTINGS_RESET"))
        ns.RefreshUI()
        if ns.RefreshExportModal then ns.RefreshExportModal() end
    end)
    SetBtnTooltip(bReset, nil, "SET_TIP_RESET")
    bReset:Hide()
    f.btnSetReset = bReset

    local bClrOvr = ns.CreateFlatButton(inset, 312, 26, "RED")
    bClrOvr:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bClrOvr:SetScript("OnClick", function()
        if ns.ClearAllOverrides then ns.ClearAllOverrides() end
    end)
    SetBtnTooltip(bClrOvr, nil, "SET_TIP_CLR_OVR")
    bClrOvr:Hide()
    f.btnSetClearOvr = bClrOvr
end

function ns.ApplySettingsFonts(f)
    local p = f and f.settingsPane
    if not (p and ns.ApplyFont) then return end
    for _, fs in ipairs({ p.lblLang, p.lblFont, p.secUI, p.lblCorner, p.lblCursor, p.lblGearOffspec, p.lblAhMin, p.lblAhRatio, p.lblRaidTracker, p.lblGithub, p.ebGithub }) do
        if fs then ns.ApplyFont(fs, "SMALL") end
    end
    for _, b in pairs(p.langChoiceBtns or {}) do ns.ApplyFont(b, "TAB") end
    for _, b in pairs(p.fontChoiceBtns or {}) do ns.ApplyFont(b, "TAB") end
    for _, b in ipairs({ p.btnCorner, p.btnCursor, p.btnGearOffspec, p.btnAhMin, p.btnAhRatio, p.btnRaidTracker, f.btnSetReset, f.btnSetClearOvr }) do
        if b then ns.ApplyFont(b, "TAB") end
    end
    for _, cb in ipairs(p.toggles or {}) do
        if cb and cb.text then ns.ApplyFont(cb.text, "SMALL") end
    end
end

function ns.RefreshSettingsPane(f, ovrCount)
    local p = f and f.settingsPane
    if not p then return end

    local s = ns.EnsureSettings()
    local curLang = ns.GetLang and ns.GetLang() or "uk"
    local curFont = s.uiFont or "noto"

    p.lblLang:SetText(ns.L("SET_LANG_LBL"))
    for _, opt in ipairs(LANG_OPTIONS) do
        local b = p.langChoiceBtns[opt.code]
        if b then
            local act = (opt.code == curLang)
            if ns.SetButtonVariant then ns.SetButtonVariant(b, act and "ACTIVE" or "DEFAULT") end
            b:SetText((act and "[v] " or "") .. opt.label)
        end
    end

    p.lblFont:SetText(ns.L("SET_FONT_LBL"))
    for _, opt in ipairs(FONT_OPTIONS) do
        local b = p.fontChoiceBtns[opt.code]
        if b then
            local act = (opt.code == curFont)
            if ns.SetButtonVariant then ns.SetButtonVariant(b, act and "ACTIVE" or "DEFAULT") end
            b:SetText((act and "[v] " or "") .. ns.L(opt.key))
        end
    end

    p.secUI:SetText(ns.L("SET_SEC_UI"))
    local flbReady = ns.IsFLBAvailable and ns.IsFLBAvailable(2)
    for _, cb in ipairs(p.toggles or {}) do
        if cb == p.cbFLBScoring then
            cb.text:SetText(ns.L(flbReady and "SET_CB_FLB_SCORING" or "SET_CB_FLB_SCORING_MISSING"))
            if flbReady then
                cb.text:SetTextColor(1.0, 1.0, 1.0)
            else
                cb.text:SetTextColor(0.58, 0.58, 0.58)
            end
        else
            cb.text:SetText(ns.L(cb.lKey))
        end
        cb:SetChecked(cb.getter() and true or false)
        FitCheckHitRect(cb)
    end

    p.lblCorner:SetText(ns.L("SET_CORNER_LBL"))
    p.btnCorner:SetText(ns.L((s.markerCorner == "TOPLEFT") and "SET_CORNER_TL" or "SET_CORNER_TR"))

    p.lblCursor:SetText(ns.L("SET_CURSOR_LBL"))
    local cMode = s.cursorTooltip or "RIGHT"
    local cKey = (cMode == "LEFT" and "SET_CURSOR_LEFT") or (cMode == "OFF" and "SET_CURSOR_OFF") or "SET_CURSOR_RIGHT"
    p.btnCursor:SetText(ns.L(cKey))

    p.lblGearOffspec:SetText(ns.L("SET_GEAR_OFFSPEC_LBL"))
    local gMode = s.gearOffSpec or "AUTO"
    local gText
    if gMode == "AUTO" then
        gText = ns.L("SET_GEAR_OFFSPEC_AUTO")
    elseif gMode == "OFF" then
        gText = ns.L("SET_GEAR_OFFSPEC_OFF")
    else
        gText = ns.GetBisSpecTitle and ns.GetBisSpecTitle(gMode) or gMode
    end
    p.btnGearOffspec:SetText(gText)

    p.lblAhMin:SetText(ns.L("SET_AH_MIN_LBL"))
    p.btnAhMin:SetText(ns.FormatMoneyPlain(s.ahMinProfitCopper or 500))

    p.lblAhRatio:SetText(ns.L("SET_AH_RATIO_LBL"))
    p.btnAhRatio:SetText(string.format("%.2fx", tonumber(s.ahMinVendorRatio) or 1.25))

    if p.lblRaidTracker and p.btnRaidTracker then
        p.lblRaidTracker:SetText(ns.L("SET_RAID_TRACKER_LBL"))
        local rtMode = s.hideQuestTrackerInRaid or "OFF"
        local rtKey = (rtMode == "RAID_BG" and "SET_RAID_TRACKER_RAID_BG")
            or (rtMode == "RAID_ONLY" and "SET_RAID_TRACKER_RAID_ONLY")
            or "SET_RAID_TRACKER_OFF"
        p.btnRaidTracker:SetText(ns.L(rtKey))
    end

    p.lblGithub:SetText(ns.L("SET_GITHUB_LBL"))
    if p.ebGithub and p.ebGithub:GetText() ~= GITHUB_URL then
        p.ebGithub:SetText(GITHUB_URL)
    end

    if f.btnSetReset then f.btnSetReset:SetText(ns.L("SET_BTN_RESET")) end
    if f.btnSetClearOvr then
        f.btnSetClearOvr:SetText(ns.L("SET_BTN_CLR_OVR", ovrCount or 0))
        if f.btnSetClearOvr.SetEnabled then
            f.btnSetClearOvr:SetEnabled((ovrCount or 0) > 0)
        end
    end
end
