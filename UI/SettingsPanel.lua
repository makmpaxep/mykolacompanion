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
local AH_MIN_STEPS = { 500, 1000, 2500, 5000 }
local AH_RATIO_STEPS = { 1.25, 1.50, 2.00 }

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
    pane:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -66)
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
    lblLang:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -15)
    lblLang:SetWidth(106)
    lblLang:SetJustifyH("LEFT")
    lblLang:SetTextColor(0.94, 0.78, 0.36)
    pane.lblLang = lblLang

    pane.langChoiceBtns = {}
    for idx, opt in ipairs(LANG_OPTIONS) do
        local b = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
        b:SetSize(156, 22)
        b:SetPoint("TOPLEFT", pane, "TOPLEFT", 124 + (idx - 1) * 162, -11)
        b:SetScript("OnClick", function()
            ns.SetLang(opt.code)
            ns.RefreshUI()
            if ns.RefreshExportModal then ns.RefreshExportModal() end
        end)
        pane.langChoiceBtns[opt.code] = b
    end

    local lblFont = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblFont:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -42)
    lblFont:SetWidth(106)
    lblFont:SetJustifyH("LEFT")
    lblFont:SetTextColor(0.94, 0.78, 0.36)
    pane.lblFont = lblFont

    pane.fontChoiceBtns = {}
    for idx, opt in ipairs(FONT_OPTIONS) do
        local b = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
        b:SetSize(156, 22)
        b:SetPoint("TOPLEFT", pane, "TOPLEFT", 124 + (idx - 1) * 162, -38)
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
    secUI:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -68)
    secUI:SetTextColor(0.94, 0.78, 0.36)
    pane.secUI = secUI

    pane.toggles = {
        MakeToggle(pane, 14, -88, "SET_CB_MINIMAP",
            function() return not (ns.EnsureSettings().minimapHidden == true) end,
            function(on) if ns.SetMinimapButtonShown then ns.SetMinimapButtonShown(on) end end),
        MakeToggle(pane, 322, -88, "SET_CB_FOREVER_TIPS",
            function() return ns.EnsureSettings().showForeverTooltips ~= false end,
            function(on) ns.EnsureSettings().showForeverTooltips = on end),
        MakeToggle(pane, 14, -111, "SET_CB_GEAR_TIPS",
            function() return ns.EnsureSettings().showGearTooltips ~= false end,
            function(on) ns.EnsureSettings().showGearTooltips = on end),
        MakeToggle(pane, 322, -111, "SET_CB_BAG_OV",
            function() return ns.EnsureSettings().showBagOverlays ~= false end,
            function(on)
                ns.EnsureSettings().showBagOverlays = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end),
        MakeToggle(pane, 14, -134, "SET_CB_FOOD_CORNERS",
            function() return ns.EnsureSettings().showFoodMarkers ~= false end,
            function(on)
                ns.EnsureSettings().showFoodMarkers = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end),
        MakeToggle(pane, 322, -134, "SET_CB_QUEST_CORNERS",
            function() return ns.EnsureSettings().showQuestMarkers ~= false end,
            function(on)
                ns.EnsureSettings().showQuestMarkers = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end),
        MakeToggle(pane, 14, -157, "SET_CB_BAR_OV",
            function() return ns.EnsureSettings().showBarOverlays ~= false end,
            function(on)
                ns.EnsureSettings().showBarOverlays = on
                if ns.RefreshBarOverlays then ns.RefreshBarOverlays() end
            end),
        MakeToggle(pane, 322, -157, "SET_CB_TRAIN_ALERT",
            function() return ns.EnsureSettings().notifyOnTrain ~= false end,
            function(on) ns.EnsureSettings().notifyOnTrain = on end),
        MakeToggle(pane, 14, -180, "SET_CB_RECIPE_MARKERS",
            function() return ns.EnsureSettings().showRecipeMarkers ~= false end,
            function(on)
                ns.EnsureSettings().showRecipeMarkers = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
                if ns.RefreshMerchantOverlays then ns.RefreshMerchantOverlays() end
            end, SetBtnTooltip, "SET_TIP_RECIPE_MARKERS"),
        MakeToggle(pane, 322, -180, "SET_CB_RECIPE_OWN_ONLY",
            function() return ns.EnsureSettings().recipeOnlyOwnProfs ~= false end,
            function(on)
                ns.EnsureSettings().recipeOnlyOwnProfs = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
                if ns.RefreshMerchantOverlays then ns.RefreshMerchantOverlays() end
            end, SetBtnTooltip, "SET_TIP_RECIPE_OWN_ONLY"),
        MakeToggle(pane, 14, -203, "SET_CB_SPEC_BAG_TINT",
            function() return ns.EnsureSettings().showSpecBagTint ~= false end,
            function(on)
                ns.EnsureSettings().showSpecBagTint = on
                if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
            end, SetBtnTooltip, "SET_TIP_SPEC_BAG_TINT"),
        MakeToggle(pane, 322, -203, "SET_CB_ROUTE_PIN",
            function() return ns.EnsureSettings().routeSetWaypoint ~= false end,
            function(on)
                ns.EnsureSettings().routeSetWaypoint = on
                if (not on) and ns.ClearRouteWaypoint then ns.ClearRouteWaypoint() end
            end, SetBtnTooltip, "TIP_ROUTE_PIN"),
        MakeToggle(pane, 322, -233, "SET_CB_PROF_SPEC_MARKS",
            function() return ns.EnsureSettings().showProfListSpecMarks ~= false end,
            function(on)
                ns.EnsureSettings().showProfListSpecMarks = on
                if ns.RefreshProfessionBadges then ns.RefreshProfessionBadges() end
            end, SetBtnTooltip, "SET_TIP_PROF_SPEC_MARKS"),
    }

    local lblCursor = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblCursor:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -236)
    lblCursor:SetWidth(138)
    lblCursor:SetJustifyH("LEFT")
    lblCursor:SetTextColor(0.86, 0.80, 0.68)
    pane.lblCursor = lblCursor

    local bCursor = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
    bCursor:SetSize(148, 22)
    bCursor:SetPoint("TOPLEFT", pane, "TOPLEFT", 154, -232)
    bCursor:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.cursorTooltip = NextStep(CURSOR_ORDER, s.cursorTooltip or "RIGHT")
        ns.RefreshUI()
    end)
    SetBtnTooltip(bCursor, nil, "SET_TIP_CURSOR")
    pane.btnCursor = bCursor

    local lblAhMin = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblAhMin:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -265)
    lblAhMin:SetWidth(138)
    lblAhMin:SetJustifyH("LEFT")
    lblAhMin:SetTextColor(0.86, 0.80, 0.68)
    pane.lblAhMin = lblAhMin

    local bAhMin = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
    bAhMin:SetSize(148, 22)
    bAhMin:SetPoint("TOPLEFT", pane, "TOPLEFT", 154, -261)
    bAhMin:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.ahMinProfitCopper = NextStep(AH_MIN_STEPS, s.ahMinProfitCopper or 500)
        ns.RefreshUI()
    end)
    SetBtnTooltip(bAhMin, nil, "SET_TIP_AH_MIN")
    pane.btnAhMin = bAhMin

    local lblAhRatio = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lblAhRatio:SetPoint("TOPLEFT", pane, "TOPLEFT", 322, -265)
    lblAhRatio:SetWidth(134)
    lblAhRatio:SetJustifyH("LEFT")
    lblAhRatio:SetTextColor(0.86, 0.80, 0.68)
    pane.lblAhRatio = lblAhRatio

    local bAhRatio = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
    bAhRatio:SetSize(148, 22)
    bAhRatio:SetPoint("TOPLEFT", pane, "TOPLEFT", 458, -261)
    bAhRatio:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.ahMinVendorRatio = NextStep(AH_RATIO_STEPS, s.ahMinVendorRatio or 1.25, 0.05)
        ns.RefreshUI()
    end)
    SetBtnTooltip(bAhRatio, nil, "SET_TIP_AH_RATIO")
    pane.btnAhRatio = bAhRatio

    -- Cheatsheet Card (Controls + Slash Commands)
    local cheatBox = CreateFrame("Frame", nil, pane, "BackdropTemplate")
    cheatBox:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -293)
    cheatBox:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -12, 10)
    cheatBox:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true,
        tileSize = 8,
        edgeSize = 10,
        insets   = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    cheatBox:SetBackdropColor(0.03, 0.03, 0.02, 0.72)
    cheatBox:SetBackdropBorderColor(0.38, 0.30, 0.16, 0.60)
    pane.cheatBox = cheatBox

    local cheatHdr = cheatBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cheatHdr:SetPoint("TOPLEFT", cheatBox, "TOPLEFT", 10, -8)
    cheatHdr:SetTextColor(1.0, 0.84, 0.36)
    pane.cheatHdr = cheatHdr

    local cheatLeft = cheatBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cheatLeft:SetPoint("TOPLEFT", cheatBox, "TOPLEFT", 10, -28)
    cheatLeft:SetWidth(290)
    cheatLeft:SetJustifyH("LEFT")
    cheatLeft:SetJustifyV("TOP")
    cheatLeft:SetTextColor(0.84, 0.88, 0.94)
    pane.cheatLeft = cheatLeft

    local cheatRight = cheatBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cheatRight:SetPoint("TOPLEFT", cheatBox, "TOPLEFT", 312, -28)
    cheatRight:SetWidth(286)
    cheatRight:SetJustifyH("LEFT")
    cheatRight:SetJustifyV("TOP")
    cheatRight:SetTextColor(0.88, 0.84, 0.72)
    pane.cheatRight = cheatRight

    -- Bottom Action Buttons for SETTINGS tab
    local bReset = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
    bReset:SetSize(310, 26)
    bReset:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bReset:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        local keepLang = s.lang
        for k, v in pairs(ns.DEFAULT_SETTINGS or {}) do
            s[k] = v
        end
        s.lang = keepLang
        if ns.SetMinimapButtonShown then ns.SetMinimapButtonShown(true) end
        if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
        if ns.RefreshMerchantOverlays then ns.RefreshMerchantOverlays() end
        if ns.RefreshProfessionBadges then ns.RefreshProfessionBadges() end
        if ns.RefreshBarOverlays then ns.RefreshBarOverlays() end
        if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
        print(ns.L("PREFIX") .. ns.L("MSG_SETTINGS_RESET"))
        ns.RefreshUI()
    end)
    SetBtnTooltip(bReset, nil, "SET_TIP_RESET")
    bReset:Hide()
    f.btnSetReset = bReset

    local bClrOvr = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
    bClrOvr:SetSize(310, 26)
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
    for _, fs in ipairs({ p.lblLang, p.lblFont, p.secUI, p.lblCursor, p.lblAhMin, p.lblAhRatio, p.cheatHdr }) do
        ns.ApplyFont(fs, "SMALL")
    end
    for _, fs in ipairs({ p.cheatLeft, p.cheatRight }) do
        ns.ApplyFont(fs, "SMALL")
    end
    for _, b in pairs(p.langChoiceBtns or {}) do ns.ApplyFont(b, "TAB") end
    for _, b in pairs(p.fontChoiceBtns or {}) do ns.ApplyFont(b, "TAB") end
    for _, b in ipairs({ p.btnCursor, p.btnAhMin, p.btnAhRatio, f.btnSetReset, f.btnSetClearOvr }) do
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
            b:SetText((act and "|cffffd700[v] " or "|cffb8a990") .. opt.label .. "|r")
        end
    end

    p.lblFont:SetText(ns.L("SET_FONT_LBL"))
    for _, opt in ipairs(FONT_OPTIONS) do
        local b = p.fontChoiceBtns[opt.code]
        if b then
            local act = (opt.code == curFont)
            b:SetText((act and "|cffffd700[v] " or "|cffb8a990") .. ns.L(opt.key) .. "|r")
        end
    end

    p.secUI:SetText(ns.L("SET_SEC_UI"))
    for _, cb in ipairs(p.toggles or {}) do
        cb.text:SetText(ns.L(cb.lKey))
        cb:SetChecked(cb.getter() and true or false)
        FitCheckHitRect(cb)
    end

    p.lblCursor:SetText(ns.L("SET_CURSOR_LBL"))
    local cMode = s.cursorTooltip or "RIGHT"
    local cKey = (cMode == "LEFT" and "SET_CURSOR_LEFT") or (cMode == "OFF" and "SET_CURSOR_OFF") or "SET_CURSOR_RIGHT"
    p.btnCursor:SetText(ns.L(cKey))

    p.lblAhMin:SetText(ns.L("SET_AH_MIN_LBL"))
    p.btnAhMin:SetText(ns.FormatMoneyPlain(s.ahMinProfitCopper or 500))

    p.lblAhRatio:SetText(ns.L("SET_AH_RATIO_LBL"))
    p.btnAhRatio:SetText(string.format("%.2fx", tonumber(s.ahMinVendorRatio) or 1.25))

    p.cheatHdr:SetText(ns.L("SET_CHEATSHEET_HDR"))
    p.cheatLeft:SetText(ns.L("SET_CHEATSHEET_LEFT"))
    p.cheatRight:SetText(ns.L("SET_CHEATSHEET_RIGHT"))

    if f.btnSetReset then f.btnSetReset:SetText(ns.L("SET_BTN_RESET")) end
    if f.btnSetClearOvr then
        f.btnSetClearOvr:SetText(ns.L("SET_BTN_CLR_OVR", ovrCount or 0))
        if f.btnSetClearOvr.SetEnabled then
            f.btnSetClearOvr:SetEnabled((ovrCount or 0) > 0)
        end
    end
end
