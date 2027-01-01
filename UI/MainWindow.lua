-- UI/MainWindow.lua: WoW Forever Native Reagent Sorter, Per-Row Checkboxes & One-Way Bank Actions
local _, ns = ...

local mainFrame
local overrideMenu
local buildsMenu
local activeTab          = "VENDOR"
local prevNonSettingsTab = "VENDOR"
local RESTORABLE_TABS = {
    VENDOR = true, AUCTION = true, KEEP = true, TAILS = true, PROFS = true,
    LOCKOUTS = true, ROUTE = true, BARS = true, BUILDS = true, BIS = true,
}
local searchQuery        = ""
local rowPool            = {}
local excludedRows       = {} -- Session per-row unchecked map: [rowKey] = true
local includedBarRows    = {} -- Session opt-in map for intentional downranks / ignored bar slots
local currentBuckets     = { VENDOR = {}, AUCTION = {}, KEEP = {} }
local currentTotals      = { VENDOR = 0, AUCTION = 0, KEEP = 0 }
local routeStats         = {}
local lockoutsStats      = {}
local bisSlotFilter   = "ALL"
local bisCollapsed    = {}
local bisStats        = {}
local profPlan        = nil
local cratesReport    = nil
local ROW_H           = 42

local function FitCheckboxHitRect(cb, maxW)
    if not (cb and cb.text and cb.text.GetStringWidth) then return end
    local w = math.ceil(cb.text:GetStringWidth() or 0)
    if maxW and maxW > 0 then
        w = math.min(w, maxW)
    end
    if w > 0 then
        cb:SetHitRectInsets(0, -(w + 4), 0, 0)
    end
end

local function FormatRouteTime(secs)
    if not secs or secs >= 999999 then return "?" end
    if secs < 10 then return ns.L("ROUTE_TIME_LESS1") end
    if secs < 60 then return ns.L("ROUTE_TIME_SEC", math.floor(secs + 0.5)) end
    return ns.L("ROUTE_TIME_MIN", math.max(1, math.floor(secs / 60 + 0.5)))
end

local function FpEntryLabel(entry)
    if type(entry) == "table" then
        if entry.zoneName and entry.name and entry.zoneName ~= entry.name then
            return string.format("%s (%s)", entry.name, entry.zoneName)
        end
        return entry.name or entry.zoneName or tostring(entry.id or "?")
    end
    return tostring(entry or "?")
end

function ns.ApplyForeverWash(frame)
    if not frame or not frame.CreateTexture then return end
    if frame.Bg then
        local w = frame:CreateTexture(nil, "BACKGROUND", nil, 7)
        w:SetAllPoints(frame.Bg)
        w:SetColorTexture(0.14, 0.11, 0.09, 0.92)
        frame.foreverWash = w
    end
    if frame.Inset and frame.Inset.Bg then
        local iw = frame.Inset:CreateTexture(nil, "BACKGROUND", nil, 7)
        iw:SetAllPoints(frame.Inset.Bg)
        iw:SetColorTexture(0.10, 0.08, 0.07, 0.92)
        frame.Inset.foreverWash = iw
    end
end

local TAB_BANNERS = {
    ITEMS    = "Interface\\AddOns\\MykolaCompanion\\Media\\Textures\\Tabs\\TabItems",
    TAILS    = "Interface\\AddOns\\MykolaCompanion\\Media\\Textures\\Tabs\\TabTails",
    PROFS    = "Interface\\AddOns\\MykolaCompanion\\Media\\Textures\\Tabs\\TabProfs",
    LOCKOUTS = "Interface\\AddOns\\MykolaCompanion\\Media\\Textures\\Tabs\\TabLockouts",
    ROUTE    = "Interface\\AddOns\\MykolaCompanion\\Media\\Textures\\Tabs\\TabRoute",
    BARS     = "Interface\\AddOns\\MykolaCompanion\\Media\\Textures\\Tabs\\TabBars",
    BUILDS   = "Interface\\AddOns\\MykolaCompanion\\Media\\Textures\\Tabs\\TabBuilds",
    BIS      = "Interface\\AddOns\\MykolaCompanion\\Media\\Textures\\Tabs\\TabBis",
}

local function ApplyTabCardVisual(btn, isActive)
    if not (btn and btn.SetBackdropColor) then return end
    if isActive then
        btn:SetBackdropColor(0.18, 0.13, 0.06, 1.00)
        btn:SetBackdropBorderColor(0.96, 0.76, 0.28, 1.00)
        if btn.art then btn.art:SetVertexColor(1.00, 1.00, 1.00, 1.00) end
        if btn.plaque then btn.plaque:SetColorTexture(0.18, 0.13, 0.05, 0.84) end
        if btn.plaqueTop then btn.plaqueTop:SetColorTexture(0.94, 0.74, 0.28, 0.95) end
    else
        btn:SetBackdropColor(0.08, 0.06, 0.05, 1.00)
        btn:SetBackdropBorderColor(0.42, 0.33, 0.20, 0.92)
        if btn.art then btn.art:SetVertexColor(0.76, 0.74, 0.72, 1.00) end
        if btn.plaque then btn.plaque:SetColorTexture(0.05, 0.04, 0.03, 0.78) end
        if btn.plaqueTop then btn.plaqueTop:SetColorTexture(0.42, 0.33, 0.20, 0.75) end
    end
end

function ns.AttachForeverScrollBar(parent, scrollFrame, scrollChild, stepPx)
    local step = stepPx or 38
    scrollFrame:EnableMouseWheel(true)

    local rail = CreateFrame("Button", nil, parent, "BackdropTemplate")
    rail:SetWidth(10)
    rail:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -6, -6)
    rail:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -6, 6)
    rail:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    rail:SetBackdropColor(0.04, 0.03, 0.02, 0.92)
    rail:SetBackdropBorderColor(0.36, 0.28, 0.17, 0.80)

    local thumb = CreateFrame("Button", nil, rail)
    thumb:SetWidth(8)
    thumb:SetPoint("TOP", rail, "TOP", 0, -2)

    local thumbTex = thumb:CreateTexture(nil, "ARTWORK")
    thumbTex:SetAllPoints()
    thumbTex:SetColorTexture(0.74, 0.54, 0.20, 0.95)

    local thumbHL = thumb:CreateTexture(nil, "HIGHLIGHT")
    thumbHL:SetAllPoints()
    thumbHL:SetColorTexture(0.94, 0.74, 0.30, 1.00)
    thumbHL:SetBlendMode("ADD")

    local function GetScrollMetrics()
        local viewH  = scrollFrame:GetHeight() or 0
        local childH = (scrollChild and scrollChild.GetHeight and scrollChild:GetHeight()) or 0
        local range  = math.max(0, (scrollFrame.GetVerticalScrollRange and scrollFrame:GetVerticalScrollRange()) or (childH - viewH) or 0)
        return viewH, childH, range
    end

    local function UpdateThumb()
        local trackH = math.max(16, (rail:GetHeight() or 16) - 4)
        local viewH, childH, range = GetScrollMetrics()
        local fits = (range <= 0.5) and (viewH <= 0 or childH <= viewH + 0.5)
        if fits then
            if (scrollFrame:GetVerticalScroll() or 0) > 0 then
                scrollFrame:SetVerticalScroll(0)
            end
            thumb:SetHeight(trackH)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOP", rail, "TOP", 0, -2)
            thumbTex:SetColorTexture(0.22, 0.18, 0.13, 0.55)
            thumbHL:SetAlpha(0.20)
        else
            local ratio = (childH > 0 and viewH > 0) and (viewH / childH) or 0.5
            local tH = math.max(26, math.min(trackH - 4, math.floor(trackH * ratio + 0.5)))
            local travel = math.max(1, trackH - tH)
            local curOff = math.max(0, math.min(range, scrollFrame:GetVerticalScroll() or 0))
            local yTop = math.floor((curOff / range) * travel + 0.5)
            thumb:SetHeight(tH)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOP", rail, "TOP", 0, -(2 + yTop))
            thumbTex:SetColorTexture(0.74, 0.54, 0.20, 0.95)
            thumbHL:SetAlpha(1.00)
        end
        rail:Show()
    end

    local dragStartY, dragStartScroll = nil, 0
    thumb:SetScript("OnMouseDown", function(_, btn)
        if btn ~= "LeftButton" then return end
        local _, _, range = GetScrollMetrics()
        if range <= 0.5 then return end
        local _, cy = GetCursorPosition()
        local scale = rail:GetEffectiveScale() or 1
        dragStartY = cy / scale
        dragStartScroll = scrollFrame:GetVerticalScroll() or 0
        rail:SetScript("OnUpdate", function()
            if not dragStartY then return end
            local _, _, curRange = GetScrollMetrics()
            if curRange <= 0.5 then return end
            local _, ncy = GetCursorPosition()
            local curY = ncy / (rail:GetEffectiveScale() or 1)
            local trackH = math.max(16, (rail:GetHeight() or 16) - 4)
            local travel = math.max(1, trackH - (thumb:GetHeight() or 26))
            local nxt = dragStartScroll + ((dragStartY - curY) / travel) * curRange
            scrollFrame:SetVerticalScroll(math.max(0, math.min(curRange, nxt)))
        end)
    end)
    thumb:SetScript("OnMouseUp", function()
        dragStartY = nil
        rail:SetScript("OnUpdate", nil)
    end)

    rail:SetScript("OnMouseDown", function(_, btn)
        if btn ~= "LeftButton" then return end
        local _, _, range = GetScrollMetrics()
        if range <= 0.5 then return end
        local _, cy = GetCursorPosition()
        local curY = cy / (rail:GetEffectiveScale() or 1)
        local top = (rail:GetTop() or 0) - 2
        local trackH = math.max(16, (rail:GetHeight() or 16) - 4)
        local frac = math.max(0, math.min(1, (top - curY) / trackH))
        scrollFrame:SetVerticalScroll(frac * range)
    end)

    scrollFrame:SetScript("OnMouseWheel", function(_, delta)
        local _, _, range = GetScrollMetrics()
        if range <= 0.5 then return end
        local cur = scrollFrame:GetVerticalScroll() or 0
        scrollFrame:SetVerticalScroll(math.max(0, math.min(range, cur - delta * step)))
    end)

    local function RefreshScroll()
        if scrollFrame.UpdateScrollChildRect then
            scrollFrame:UpdateScrollChildRect()
        end
        UpdateThumb()
    end

    scrollFrame:HookScript("OnScrollRangeChanged", RefreshScroll)
    scrollFrame:HookScript("OnVerticalScroll", UpdateThumb)
    scrollFrame:HookScript("OnSizeChanged", function(_, w)
        if w and w > 0 and scrollChild and scrollChild.SetWidth then
            scrollChild:SetWidth(w)
        end
        RefreshScroll()
    end)
    if parent and parent.HookScript then
        parent:HookScript("OnShow", RefreshScroll)
    end
    UpdateThumb()
    return rail, RefreshScroll
end

local function HideOverrideMenu()
    if overrideMenu then
        overrideMenu:Hide()
    end
    if buildsMenu then
        buildsMenu:Hide()
    end
end

local function ShowOverrideMenu(anchorBtn, itemData)
    if not overrideMenu then
        local m = CreateFrame("Frame", "MykolaOverrideMenu", UIParent, "BackdropTemplate")
        m:SetSize(208, 126)
        m:SetFrameStrata("FULLSCREEN_DIALOG")
        m:SetClampedToScreen(true)
        m:EnableMouse(true)
        m:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile     = true,
            tileSize = 16,
            edgeSize = 12,
            insets   = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        m:SetBackdropColor(0.10, 0.08, 0.06, 0.98)
        m:SetBackdropBorderColor(0.68, 0.52, 0.26, 0.95)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "MykolaOverrideMenu")
        end

        local hdr = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hdr:SetPoint("TOPLEFT", 10, -8)
        hdr:SetPoint("TOPRIGHT", -10, -8)
        hdr:SetJustifyH("LEFT")
        hdr:SetWordWrap(false)
        m.header = hdr

        m.opts = {}
        local defs = {
            { mode = nil,       key = "OVR_AUTO" },
            { mode = "KEEP",    key = "OVR_KEEP" },
            { mode = "AUCTION", key = "OVR_AUCTION" },
            { mode = "VENDOR",  key = "OVR_VENDOR" },
        }
        for i, d in ipairs(defs) do
            local b = CreateFrame("Button", nil, m)
            b:SetSize(192, 22)
            b:SetPoint("TOPLEFT", 8, -26 - (i - 1) * 23)
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(0.85, 0.68, 0.28, 0.22)
            local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetPoint("LEFT", 4, 0)
            b.label = fs
            b.mode  = d.mode
            b.lKey  = d.key
            b:SetScript("OnClick", function()
                ns.SetItemOverride(m.itemData, b.mode)
                m:Hide()
            end)
            m.opts[i] = b
        end
        overrideMenu = m
    end

    if ns.ApplyFont then
        ns.ApplyFont(overrideMenu.header, "SMALL")
        for _, b in ipairs(overrideMenu.opts) do
            ns.ApplyFont(b.label, "BODY")
        end
    end
    overrideMenu.itemData = itemData
    overrideMenu.header:SetText("|cffffd700" .. (itemData.name or ns.L("OVR_TITLE")) .. "|r")
    local currentOvr = MykolaCharacterData and MykolaCharacterData.overrides and MykolaCharacterData.overrides[itemData.id]
    for _, b in ipairs(overrideMenu.opts) do
        local isActive = (b.mode == currentOvr)
        local mark = isActive and "|cff55ee66• |r" or "  "
        b.label:SetText(mark .. ns.L(b.lKey))
    end

    overrideMenu:ClearAllPoints()
    overrideMenu:SetPoint("TOPLEFT", anchorBtn, "BOTTOMRIGHT", -170, 4)
    overrideMenu:Show()
end

local function IsRowChecked(item)
    if not item then return false end
    if item.rowType == "BAR" then
        if item.isMacro then
            return false
        end
        if item.status == "FORGOT" then
            return not excludedRows[item.rowKey]
        end
        return includedBarRows[item.rowKey] == true
    end
    return not excludedRows[item.rowKey]
end

local function SetRowChecked(item, checked)
    if not item or (item.rowType == "BAR" and item.isMacro) then return end
    if item.rowType == "BAR" and item.status ~= "FORGOT" then
        includedBarRows[item.rowKey] = checked and true or nil
    elseif checked then
        excludedRows[item.rowKey] = nil
    else
        excludedRows[item.rowKey] = true
    end
end

local function GetSelectedIDsFor(bucketName, locFilter, excludeBooks)
    local ids = {}
    local count = 0
    for _, it in ipairs(currentBuckets[bucketName] or {}) do
        if it.loc == locFilter and IsRowChecked(it) and (not excludeBooks or not it.isBook) then
            if not ids[it.id] then
                ids[it.id] = true
                count = count + 1
            end
        end
    end
    return ids, count
end

local function GetSelectedBarSlots()
    local slots = {}
    local count = 0
    local settings = ns.EnsureSettings()
    local entries = ns.GetActionBarEntries and ns.GetActionBarEntries(settings.showDownranksInList) or {}
    for _, it in ipairs(entries) do
        if not it.isMacro and IsRowChecked(it) then
            if not slots[it.slot] then
                slots[it.slot] = true
                count = count + 1
            end
        end
    end
    return slots, count
end

local function UpdateTabVisuals()
    if not mainFrame then return end
    local titles = {
        VENDOR  = ns.L("TAB_VENDOR"),
        AUCTION = ns.L("TAB_AUCTION"),
        KEEP    = ns.L("TAB_KEEP"),
        TAILS   = ns.L("TAB_TAILS"),
        ROUTE   = ns.L("TAB_ROUTE"),
        BARS    = ns.L("TAB_BARS"),
        BUILDS   = ns.L("TAB_BUILDS"),
        BIS      = ns.L("TAB_BIS"),
        PROFS    = ns.L("TAB_PROFS"),
        LOCKOUTS = ns.L("TAB_LOCKOUTS"),
        SETTINGS = ns.L("TAB_SETTINGS"),
    }
    local barForgot = ns.GetOutdatedBarCounts and ns.GetOutdatedBarCounts() or 0
    local talentEval = ns.EvaluateTalentPlan and ns.GetPlayerClassFile and ns.EvaluateTalentPlan(ns.GetPlayerClassFile())
    local isItemsActive = (activeTab == "VENDOR" or activeTab == "AUCTION" or activeTab == "KEEP")
    for key, btn in pairs(mainFrame.tabs) do
        if key == "ITEMS" then
            if isItemsActive then
                local n = #(currentBuckets[activeTab] or {})
                btn:SetText(string.format("|cffffd700%s (%d) v|r", titles[activeTab] or "?", n))
                ApplyTabCardVisual(btn, true)
            else
                local vN = #(currentBuckets.VENDOR or {})
                local aN = #(currentBuckets.AUCTION or {})
                local kN = #(currentBuckets.KEEP or {})
                local tot = vN + aN + kN
                local prefix = (vN > 0 and "|cffffaa55") or (aN > 0 and "|cff66ccff") or "|cffcfc3ad"
                btn:SetText(string.format("%s%s (%d) v|r", prefix, ns.L("TAB_ITEMS_MENU"), tot))
                ApplyTabCardVisual(btn, false)
            end
        elseif key == "PROFS" then
            local prefix = (key == activeTab) and "|cffffd700" or "|cffcfc3ad"
            local costTag = ""
            if profPlan and profPlan.totalAhCopper and profPlan.totalAhCopper > 0 then
                costTag = " (" .. ns.FormatMoneyPlain(profPlan.totalAhCopper) .. ")"
            elseif profPlan and profPlan.playerRank and profPlan.playerRank > 0 then
                costTag = string.format(" (%d)", profPlan.playerRank)
            end
            btn:SetText(string.format("%s%s%s|r", prefix, titles[key], costTag))
            ApplyTabCardVisual(btn, key == activeTab)
        elseif key == "LOCKOUTS" then
            local st = lockoutsStats or {}
            local tot = (st.curActiveRaids or 0) + (st.curReadyProfs or 0)
            local prefix = (key == activeTab) and "|cffffd700"
                or ((st.curReadyProfs or 0) > 0 and "|cff44ee66")
                or ((st.curActiveRaids or 0) > 0 and "|cffffaa55")
                or "|cffcfc3ad"
            btn:SetText(string.format("%s%s (%d)|r", prefix, titles[key], tot))
            ApplyTabCardVisual(btn, key == activeTab)
        elseif key == "SETTINGS" then
            local prefix = (key == activeTab) and "|cffffd700" or "|cffcfc3ad"
            btn:SetText(string.format("%s%s|r", prefix, titles[key]))
            ApplyTabCardVisual(btn, key == activeTab)
        elseif key == "BIS" then
            local ownedN = (bisStats and bisStats.bisOwnedSlots) or 0
            local totalN = (bisStats and bisStats.totalSlots) or 16
            local prefix = (key == activeTab) and "|cffffd700"
                or (ownedN >= totalN and "|cff44ee66" or "|cffcfc3ad")
            btn:SetText(string.format("%s%s (%d/%d)|r", prefix, titles[key], ownedN, totalN))
            ApplyTabCardVisual(btn, key == activeTab)
        elseif key == "BUILDS" then
            local matched = talentEval and talentEval.matchedPts or 0
            local totalT  = talentEval and talentEval.totalTarget or 51
            local prefix  = (key == activeTab) and "|cffffd700" or "|cff88ddff"
            btn:SetText(string.format("%s%s (%d/%d)|r", prefix, titles[key], matched, totalT))
            ApplyTabCardVisual(btn, key == activeTab)
        elseif key == "ROUTE" then
            local readyN = (routeStats and routeStats.readyTotal) or 0
            local prefix = (key == activeTab) and "|cffffd700"
                or (readyN > 0 and "|cff66ee88" or "|cffcfc3ad")
            btn:SetText(string.format("%s%s (%d)|r", prefix, titles[key], readyN))
            ApplyTabCardVisual(btn, key == activeTab)
        else
            local n = (key == "BARS") and barForgot or #(currentBuckets[key] or {})
            local prefix = (key == activeTab) and "|cffffd700"
                or ((key == "BARS" and n > 0) and "|cffff8855")
                or ((key == "TAILS" and n > 0) and "|cffff6655")
                or "|cffcfc3ad"
            btn:SetText(string.format("%s%s (%d)|r", prefix, titles[key], n))
            ApplyTabCardVisual(btn, key == activeTab)
        end
        local tfs = btn.GetFontString and btn:GetFontString()
        if tfs then
            tfs:SetWordWrap(false)
            tfs:Show()
        end
    end
    if mainFrame.btnSettings then
        local isSet = (activeTab == "SETTINGS")
        if ns.SetButtonVariant then
            ns.SetButtonVariant(mainFrame.btnSettings, isSet and "ACTIVE" or "DEFAULT")
        end
        mainFrame.btnSettings:SetText(titles.SETTINGS or "Settings")
    end
    if mainFrame.btnFaq then
        local isFaq = (activeTab == "FAQ")
        if ns.SetButtonVariant then
            ns.SetButtonVariant(mainFrame.btnFaq, isFaq and "ACTIVE" or "DEFAULT")
        end
        mainFrame.btnFaq:SetText("?")
    end
end

local function SetBtnTooltip(btn, labelText, tipKey)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(labelText or (self.GetText and self:GetText()) or (self.text and self.text:GetText()), 1, 0.82, 0)
        if tipKey then
            GameTooltip:AddLine(ns.L(tipKey), 1, 1, 1, true)
        end
        if self == mainFrame.btnBarUpgrade and InCombatLockdown and InCombatLockdown() then
            GameTooltip:AddLine(ns.L("TIP_BAR_COMBAT"), 1, 0.35, 0.35, true)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

local function UpdateActionButtons()
    if not mainFrame then return end
    local f = mainFrame
    local isBars     = (activeTab == "BARS")
    local isBuilds   = (activeTab == "BUILDS")
    local isTails    = (activeTab == "TAILS")
    local isRoute    = (activeTab == "ROUTE")
    local isBis      = (activeTab == "BIS")
    local isProfs    = (activeTab == "PROFS")
    local isLockouts = (activeTab == "LOCKOUTS")
    local isSettings = (activeTab == "SETTINGS")
    local isFaq      = (activeTab == "FAQ")
    local isStdItems = (activeTab == "VENDOR" or activeTab == "AUCTION" or activeTab == "KEEP")
    local isItems    = (not isBars) and (not isBuilds) and (not isRoute) and (not isBis) and (not isProfs) and (not isLockouts) and (not isSettings) and (not isFaq)
    local bankOpen = (ns.IsBankOpen and ns.IsBankOpen()) and true or false
    local vendOpen = (MerchantFrame and MerchantFrame:IsShown()) and not bankOpen
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false

    local _, bankVendorN = GetSelectedIDsFor("VENDOR",  "BANK", false)
    local _, bagVendorN  = GetSelectedIDsFor("VENDOR",  "BAG",  false)
    local _, bankAHN     = GetSelectedIDsFor("AUCTION", "BANK", false)
    local _, bagAHN      = GetSelectedIDsFor("AUCTION", "BAG",  false)
    local _, bagKeepN    = GetSelectedIDsFor("KEEP",    "BAG",  true)
    local _, bankKeepN   = GetSelectedIDsFor("KEEP",    "BANK", false)
    local _, bankTailsN  = GetSelectedIDsFor("TAILS",   "BANK", false)
    local _, bagTailsN   = GetSelectedIDsFor("TAILS",   "BAG",  false)
    local _, barUpgradeN = GetSelectedBarSlots()

    -- Left & Right contextual buttons (strictly ONE-WAY actions!)
    f.btnPullVendor:SetText(ns.L("BTN_PULL_VENDOR_N", bankVendorN))
    f.btnSellVendor:SetText(ns.L("BTN_SELL_VENDOR_N", bagVendorN))
    f.btnPullAH:SetText(ns.L("BTN_PULL_AH_N", bankAHN))
    f.btnDepositAH:SetText(ns.L("BTN_DEPOSIT_BANK_N", bagAHN))
    f.btnDepositKeep:SetText(ns.L("BTN_DEPOSIT_BANK_N", bagKeepN))
    f.btnPullKeep:SetText(ns.L("BTN_PULL_KEEP_N", bankKeepN))
    if f.btnPullTails then f.btnPullTails:SetText(ns.L("BTN_PULL_TAILS_N", bankTailsN)) end
    if f.btnDepositTails then f.btnDepositTails:SetText(ns.L("BTN_DEPOSIT_TAILS_N", bagTailsN)) end
    f.btnBarUpgrade:SetText(ns.L("BTN_BAR_UPGRADE_N", barUpgradeN))
    f.btnBarRescan:SetText(ns.L("BTN_BAR_RESCAN"))
    if f.btnOpenTalents then f.btnOpenTalents:SetText(ns.L("BTN_OPEN_TALENTS")) end
    if f.btnSaveMyBuild then f.btnSaveMyBuild:SetText(ns.L("BTN_SAVE_MY_BUILD")) end
    if f.btnExportBuild then f.btnExportBuild:SetText(ns.L("BTN_EXPORT_BUILD")) end
    if f.btnRoutePinNearest then
        local pinOn = (ns.EnsureSettings().routeSetWaypoint ~= false)
        f.btnRoutePinNearest:SetText(ns.L(pinOn and "BTN_ROUTE_PIN_NEAREST" or "BTN_ROUTE_SHOW_NEAREST"))
    end
    if f.btnRouteRefresh then f.btnRouteRefresh:SetText(ns.L("BTN_ROUTE_REFRESH")) end
    if f.btnBisMine then f.btnBisMine:SetText(ns.L("BTN_BIS_MINE")) end
    if f.btnBisAlts then
        f.btnBisAlts:SetText(ns.L((ns.EnsureSettings().bisShowAllAlts == true) and "BTN_BIS_TOP2" or "BTN_BIS_ALL_ALTS"))
    end
    if f.btnProfsCopy then f.btnProfsCopy:SetText(ns.L((ns.EnsureSettings().profSubTab == "CRATES") and "BTN_CRATES_COPY" or "BTN_PROFS_COPY")) end
    if f.btnProfsAuc then f.btnProfsAuc:SetText(ns.L((ns.EnsureSettings().profSubTab == "CRATES") and "BTN_CRATES_AUC" or "BTN_PROFS_AUC")) end

    if f.cbSelectAll then f.cbSelectAll:SetShown((not isBuilds) and (not isRoute) and (not isBis) and (not isProfs) and (not isLockouts) and (not isSettings) and (not isFaq)) end
    if f.searchBox then f.searchBox:SetShown((not isBuilds) and (not isRoute) and (not isBis) and (not isProfs) and (not isLockouts) and (not isSettings) and (not isFaq)) end
    f.cbPoor:SetShown(isStdItems)
    f.cbSpices:SetShown(isStdItems)
    f.cbOverlays:SetShown(isStdItems)
    if f.cbQuestMarkers then f.cbQuestMarkers:SetShown(isTails) end
    f.cbBarOverlays:SetShown(isBars)
    f.cbBarDownranks:SetShown(isBars)
    if f.buildsBar then f.buildsBar:SetShown(isBuilds) end
    if f.routeBar then f.routeBar:SetShown(isRoute) end
    if f.bisBar then f.bisBar:SetShown(isBis) end
    local isCratesSub = isProfs and (ns.EnsureSettings().profSubTab == "CRATES")
    if f.profsSubBar then f.profsSubBar:SetShown(isProfs) end
    if f.profsBar then f.profsBar:SetShown(isProfs and (not isCratesSub)) end
    if f.cratesBar then f.cratesBar:SetShown(isCratesSub) end
    if f.lockoutsBar then f.lockoutsBar:SetShown(isLockouts) end
    if f.listBox then
        f.listBox:ClearAllPoints()
        f.listBox:SetPoint("TOPLEFT", f.inset or f, "TOPLEFT", 8, isProfs and -190 or -172)
        f.listBox:SetPoint("BOTTOMRIGHT", f.inset or f, "BOTTOMRIGHT", -8, 42)
        f.listBox:SetShown((not isSettings) and (not isLockouts) and (not (isFaq and f.faqPane)))
    end
    if f.lockoutsPane then f.lockoutsPane:SetShown(isLockouts) end
    if f.settingsPane then f.settingsPane:SetShown(isSettings) end
    if f.faqPane then f.faqPane:SetShown(isFaq) end

    f.btnPullVendor:SetShown(activeTab == "VENDOR")
    f.btnSellVendor:SetShown(activeTab == "VENDOR")
    f.btnPullAH:SetShown(activeTab == "AUCTION")
    f.btnDepositAH:SetShown(activeTab == "AUCTION")
    f.btnDepositKeep:SetShown(activeTab == "KEEP")
    f.btnPullKeep:SetShown(activeTab == "KEEP")
    if f.btnPullTails then f.btnPullTails:SetShown(isTails) end
    if f.btnDepositTails then f.btnDepositTails:SetShown(isTails) end
    f.btnBarUpgrade:SetShown(isBars)
    f.btnBarRescan:SetShown(isBars)
    if f.btnOpenTalents then f.btnOpenTalents:SetShown(isBuilds) end
    if f.btnSaveMyBuild then f.btnSaveMyBuild:SetShown(isBuilds) end
    if f.btnExportBuild then f.btnExportBuild:SetShown(isBuilds) end
    if f.btnRoutePinNearest then f.btnRoutePinNearest:SetShown(isRoute) end
    if f.btnRouteRefresh then f.btnRouteRefresh:SetShown(isRoute) end
    if f.btnBisMine then f.btnBisMine:SetShown(isBis) end
    if f.btnBisAlts then f.btnBisAlts:SetShown(isBis) end
    if f.btnProfsCopy then f.btnProfsCopy:SetShown(isProfs) end
    if f.btnProfsAuc then f.btnProfsAuc:SetShown(isProfs) end
    if f.btnLockRefresh then f.btnLockRefresh:SetShown(isLockouts) end
    if f.btnLockCombatLog then f.btnLockCombatLog:SetShown(isLockouts) end
    if f.btnLockRemoveAlt then f.btnLockRemoveAlt:SetShown(isLockouts) end
    if f.btnSetReset then f.btnSetReset:SetShown(isSettings) end
    if f.btnSetClearOvr then f.btnSetClearOvr:SetShown(isSettings) end

    if f.btnPullVendor.SetEnabled then
        f.btnPullVendor:SetEnabled(bankOpen and bankVendorN > 0)
        f.btnSellVendor:SetEnabled(vendOpen and bagVendorN > 0)
        f.btnPullAH:SetEnabled(bankOpen and bankAHN > 0)
        f.btnDepositAH:SetEnabled(bankOpen and bagAHN > 0)
        f.btnDepositKeep:SetEnabled(bankOpen and bagKeepN > 0)
        f.btnPullKeep:SetEnabled(bankOpen and bankKeepN > 0)
        if f.btnPullTails then f.btnPullTails:SetEnabled(bankOpen and bankTailsN > 0) end
        if f.btnDepositTails then f.btnDepositTails:SetEnabled(bankOpen and bagTailsN > 0) end
        f.btnBarUpgrade:SetEnabled((not inCombat) and barUpgradeN > 0)
        if f.btnBisMine then
            f.btnBisMine:SetEnabled((ns.IsBisCustomSelection and ns.IsBisCustomSelection()) or (bisSlotFilter ~= "ALL"))
        end
        if f.btnRoutePinNearest then
            local hasPin = false
            for _, it in ipairs(f.visibleList or {}) do
                if it.rowType == "ROUTE_QUEST" or (it.rowType == "ROUTE_LOC" and it.firstQ) then
                    hasPin = true
                    break
                end
            end
            f.btnRoutePinNearest:SetEnabled((not inCombat) and hasPin)
        end
        if f.btnProfsAuc then
            local hasBuy = false
            if ns.EnsureSettings().profSubTab == "CRATES" then
                local sel = cratesReport and cratesReport.selected
                if sel and (((sel.buyCrates or 0) > 0) or ((sel.buyMats or 0) > 0)) then
                    hasBuy = true
                end
            else
                for _, m in ipairs((profPlan and profPlan.ahList) or {}) do
                    if (m.buyQty or 0) > 0 then hasBuy = true; break end
                end
            end
            local hasApi = (Auctionator and Auctionator.API and Auctionator.API.v1 and Auctionator.API.v1.CreateShoppingList) and true or false
            f.btnProfsAuc:SetEnabled(hasApi and hasBuy)
        end
    end
end

local function UpdateSelectAllState(visibleList)
    if not (mainFrame and mainFrame.cbSelectAll) then return end
    if #visibleList == 0 then
        mainFrame.cbSelectAll:SetChecked(false)
        return
    end
    local anyCheckable = false
    local allChecked = true
    for _, it in ipairs(visibleList) do
        if not (it.rowType == "BAR" and it.isMacro) then
            anyCheckable = true
            if not IsRowChecked(it) then
                allChecked = false
                break
            end
        end
    end
    mainFrame.cbSelectAll:SetChecked(anyCheckable and allChecked)
end

local function GetOrCreateRow(parent, idx)
    if rowPool[idx] then
        return rowPool[idx]
    end

    local row = CreateFrame("Button", nil, parent)
    row:SetSize(605, ROW_H)
    row:EnableMouse(true)
    row:RegisterForClicks("RightButtonUp", "LeftButtonUp")

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    local defBg = (idx % 2 == 0) and { 0.16, 0.12, 0.09, 0.35 } or { 0.10, 0.08, 0.06, 0.20 }
    bg:SetColorTexture(defBg[1], defBg[2], defBg[3], defBg[4])
    row.bg = bg
    row.defaultBg = defBg

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.90, 0.72, 0.28, 0.14)

    local div = row:CreateTexture(nil, "BORDER")
    div:SetHeight(1)
    div:SetPoint("BOTTOMLEFT", 4, 0)
    div:SetPoint("BOTTOMRIGHT", -4, 0)
    div:SetColorTexture(0.42, 0.32, 0.18, 0.25)

    -- Per-row include/skip checkbox
    local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    cb:SetSize(20, 20)
    cb:SetPoint("LEFT", row, "LEFT", 3, 0)
    cb:SetScript("OnClick", function(self)
        local d = row.itemData
        if not d then return end
        SetRowChecked(d, self:GetChecked() and true or false)
        ns.RefreshUI()
    end)
    cb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.L("TIP_ROW_CHECK"), 1, 0.88, 0.45, true)
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.cb = cb

    local badge = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badge:SetPoint("TOPLEFT", 24, -5)
    badge:SetWidth(56)
    badge:SetJustifyH("LEFT")
    badge:SetWordWrap(false)
    if ns.ApplyFont then ns.ApplyFont(badge, "TINY") end
    row.badge = badge

    local iconBorder = row:CreateTexture(nil, "BORDER")
    iconBorder:SetSize(26, 26)
    iconBorder:SetPoint("LEFT", 82, 0)
    iconBorder:SetColorTexture(0.45, 0.36, 0.22, 0.9)
    row.iconBorder = iconBorder

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER", iconBorder, "CENTER", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local foodCornerBg = row:CreateTexture(nil, "OVERLAY")
    foodCornerBg:SetSize(8, 8)
    foodCornerBg:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    foodCornerBg:SetColorTexture(0, 0, 0, 0.92)
    foodCornerBg:Hide()
    row.foodCornerBg = foodCornerBg

    local foodCorner = row:CreateTexture(nil, "OVERLAY", nil, 1)
    foodCorner:SetSize(6, 6)
    foodCorner:SetPoint("CENTER", foodCornerBg, "CENTER", 0, 0)
    foodCorner:SetColorTexture(0.12, 0.90, 1.00, 1.00)
    foodCorner:Hide()
    row.foodCorner = foodCorner

    local questCornerBg = row:CreateTexture(nil, "OVERLAY")
    questCornerBg:SetSize(8, 8)
    questCornerBg:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 0, 0)
    questCornerBg:SetColorTexture(0, 0, 0, 0.92)
    questCornerBg:Hide()
    row.questCornerBg = questCornerBg

    local questCorner = row:CreateTexture(nil, "OVERLAY", nil, 1)
    questCorner:SetSize(6, 6)
    questCorner:SetPoint("CENTER", questCornerBg, "CENTER", 0, 0)
    questCorner:SetColorTexture(1.00, 0.22, 0.18, 1.00)
    questCorner:Hide()
    row.questCorner = questCorner

    local title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOPLEFT", iconBorder, "TOPRIGHT", 8, 0)
    title:SetPoint("RIGHT", row, "RIGHT", -88, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    if ns.ApplyFont then ns.ApplyFont(title, "BODY") end
    row.title = title

    local price = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    price:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -5)
    price:SetWidth(80)
    price:SetJustifyH("RIGHT")
    price:SetWordWrap(false)
    if ns.ApplyFont then ns.ApplyFont(price, "SMALL") end
    row.price = price

    local reason = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    reason:SetPoint("BOTTOMLEFT", iconBorder, "BOTTOMRIGHT", 8, 0)
    reason:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    reason:SetJustifyH("LEFT")
    reason:SetWordWrap(false)
    if ns.ApplyFont then ns.ApplyFont(reason, "SMALL") end
    row.reason = reason

    local barIgnBtn = ns.CreateFlatButton(row, 68, 18, "DEFAULT")
    barIgnBtn:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -6, 3)
    local barIgnFs = barIgnBtn.GetFontString and barIgnBtn:GetFontString()
    if ns.ApplyFont and barIgnFs then ns.ApplyFont(barIgnFs, "TINY") end
    barIgnBtn:SetScript("OnClick", function()
        HideOverrideMenu()
        if row.itemData and ns.ToggleIgnoreBarSlot then
            ns.ToggleIgnoreBarSlot(row.itemData)
        end
    end)
    barIgnBtn:SetScript("OnEnter", function(self)
        local d = row.itemData
        if not d then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local key = (d.status == "IGNORED") and "TIP_BAR_BTN_RESTORE" or "TIP_BAR_BTN_DOWNRANK"
        GameTooltip:AddLine(ns.L(key), 1, 0.88, 0.45, true)
        GameTooltip:Show()
    end)
    barIgnBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    barIgnBtn:Hide()
    row.barIgnBtn = barIgnBtn

    row:SetScript("OnClick", function(self, btn)
        if not self.itemData then return end
        local d = self.itemData
        if d.rowType == "BIS_SLOT" then
            HideOverrideMenu()
            bisCollapsed[d.slotKey] = not bisCollapsed[d.slotKey]
            ns.RefreshUI()
            return
        end
        if d.rowType == "PROFS_SUM" or d.rowType == "PROFS_STEP" or d.rowType == "CRATE_SUM" then
            HideOverrideMenu()
            return
        end
        if d.rowType == "CRATE_ITEM" then
            HideOverrideMenu()
            if btn == "LeftButton" and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
                local itemLink = d.link or (ns.GetItemMeta and ns.GetItemMeta(d.id).link)
                    or string.format("|cff%s|Hitem:%d::::::::60:::::|h[%s]|h|r", d.hex or "ffffff", d.id, d.name or "?")
                ChatEdit_InsertLink(itemLink)
                return
            end
            ns.EnsureSettings().cratesSelectedId = d.id
            ns.RefreshUI()
            return
        end
        if d.rowType == "BUILD_SUMMARY" or d.rowType == "BUILD_STEP" or d.rowType == "ROUTE_SEP" then
            HideOverrideMenu()
            return
        end
        if d.rowType == "ROUTE_LOC" then
            HideOverrideMenu()
            if d.firstQ and ns.SetRouteWaypoint then
                ns.SetRouteWaypoint(d.firstQ, btn == "LeftButton")
            end
            return
        end
        if d.rowType == "ROUTE_QUEST" then
            HideOverrideMenu()
            if ns.SetRouteWaypoint then
                ns.SetRouteWaypoint(d, btn == "LeftButton")
            end
            return
        end
        if d.rowType == "BAR" then
            HideOverrideMenu()
            if btn == "RightButton" and ns.ToggleIgnoreBarSlot then
                ns.ToggleIgnoreBarSlot(d)
            end
            return
        end
        if d.id and btn == "LeftButton" and IsModifiedClick then
            local itemLink = d.link or (ns.GetItemMeta and ns.GetItemMeta(d.id).link)
                or string.format("|cff%s|Hitem:%d::::::::60:::::|h[%s]|h|r", d.hex or "ffffff", d.id, d.name or "?")
            if IsModifiedClick("DRESSUP") and DressUpItemLink then
                HideOverrideMenu()
                pcall(DressUpItemLink, itemLink)
                return
            end
            if IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
                HideOverrideMenu()
                ChatEdit_InsertLink(itemLink)
                return
            end
        end
        if d.rowType == "PROFS_MAT" or d.rowType == "BIS_ITEM" then
            HideOverrideMenu()
            return
        end
        if btn == "RightButton" then
            ShowOverrideMenu(self, d)
        else
            HideOverrideMenu()
        end
    end)

    row:SetScript("OnEnter", function(self)
        if not self.itemData then return end
        local d = self.itemData
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if d.rowType == "CRATE_SUM" then
            local r = d.report or {}
            local target = r.selected or r.bestEntry
            GameTooltip:SetText(ns.L("CRATES_TIP_SUM_TITLE"), 1, 0.85, 0.25)
            if target and target.hasFullPrice then
                GameTooltip:AddDoubleLine(ns.L("CRATES_TIP_BEST_LABEL"), (target.shortName or target.name or "?") .. " (" .. ns.FormatMoneyPlain(target.perFavor) .. "/" .. ns.L("CRATES_FAVOR_SHORT") .. ")", 0.7, 0.92, 0.7, 0.4, 1, 0.55)
                GameTooltip:AddLine(ns.L("CRATES_TIP_PLAN_FMT", target.cratesNeeded or 1, target.planFavor or target.favor or 0, ns.FormatMoneyPlain(target.planCopper or 0)), 0.85, 0.92, 1.0, true)
            end
            if r.turnIn then
                local ti = r.turnIn
                GameTooltip:AddLine(ns.L("CRATE_TIP_TURNIN", ti.npc, ti.zone, ti.x, ti.y), 0.75, 0.85, 1.0, true)
            end
            if not r.aucReady then
                GameTooltip:AddLine(ns.L("CRATES_NO_AUC_SCAN"), 1, 0.55, 0.30, true)
            end
            GameTooltip:Show()
            return
        end
        if d.rowType == "CRATE_ITEM" then
            local e = d.entry or {}
            GameTooltip:SetText(string.format("%s  (+%d %s)", e.name or "?", e.favor or 0, ns.L("CRATES_FAVOR_SHORT")), 1, 0.85, 0.25)
            GameTooltip:AddDoubleLine(ns.L("CRATES_TIP_CRATE_PRICE"), e.hasCratePrice and ns.FormatMoney(e.cratePrice) or ns.L("PROFS_NO_AH_SHORT"), 0.8, 0.85, 0.95, 1, 1, 1)
            if (e.crateOwned or 0) > 0 then
                GameTooltip:AddDoubleLine(ns.L("CRATES_TIP_CRATE_OWNED"), tostring(e.crateOwned), 0.45, 0.95, 0.55, 0.45, 0.95, 0.55)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(ns.L("CRATES_TIP_ALL_OPTS"), 1, 0.82, 0.35)
            for idx, opt in ipairs(e.options or {}) do
                local prefix = (idx == 1 and opt.hasPrice) and "|cff44ee66* |r" or "  "
                local left = string.format("%s%dx %s", prefix, opt.qty or 1, opt.name or "?")
                local right
                if opt.hasPrice then
                    local pf = e.hasCratePrice and ns.FormatMoneyPlain(opt.perFavor) or ns.FormatMoneyPlain(opt.fillPerFavor)
                    right = string.format("%s (%s/F)", ns.FormatMoneyPlain(opt.matCopper), pf)
                else
                    right = ns.L("PROFS_NO_AH_SHORT")
                end
                if (opt.haveQty or 0) > 0 then
                    right = right .. string.format(" [+%d]", opt.haveQty)
                end
                GameTooltip:AddDoubleLine(left, right, 0.9, 0.92, 0.96, (idx == 1 and opt.hasPrice) and 0.4 or 0.85, (idx == 1 and opt.hasPrice) and 0.95 or 0.85, (idx == 1 and opt.hasPrice) and 0.55 or 0.78)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(ns.L("CRATES_TIP_PLAN_FMT", e.cratesNeeded or 1, e.planFavor or e.favor or 0, ns.FormatMoneyPlain(e.planCopper or 0)), 0.80, 0.92, 1.0, true)
            GameTooltip:AddLine(ns.L("CRATES_TIP_CLICK_SELECT"), 0.70, 0.70, 0.70, true)
            GameTooltip:Show()
            return
        end
        if d.rowType == "PROFS_SUM" then
            local p = d.plan or {}
            GameTooltip:SetText(string.format("%s (%d -> %d)", p.title or "?", p.fromSkill or 1, p.toSkill or 300), 1, 0.85, 0.25)
            GameTooltip:AddDoubleLine(ns.L("PROFS_TIP_AH"), ns.FormatMoney(p.totalAhCopper or 0), 0.7, 0.85, 1, 1, 1, 1)
            GameTooltip:AddDoubleLine(ns.L("PROFS_TIP_VENDOR"), ns.FormatMoney(p.totalVendorCopper or 0), 0.7, 0.9, 0.7, 1, 1, 1)
            GameTooltip:AddDoubleLine(ns.L("PROFS_TIP_TOTAL"), ns.FormatMoney(p.totalCopper or 0), 1, 0.85, 0.35, 1, 0.9, 0.3)
            if (p.missingPriceCount or 0) > 0 then
                GameTooltip:AddLine(ns.L("PROFS_MISSING_AH_WARN", p.missingPriceCount), 1, 0.55, 0.30, true)
            end
            GameTooltip:Show()
            return
        end
        if d.rowType == "PROFS_MAT" then
            local m = d.mat or {}
            if d.link then
                GameTooltip:SetHyperlink(d.link)
            elseif d.id and GameTooltip.SetItemByID then
                pcall(GameTooltip.SetItemByID, GameTooltip, d.id)
            end
            if GameTooltip:NumLines() == 0 then
                GameTooltip:SetText(d.name or "?", 1, 0.85, 0.25)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(ns.L("PREFIX") .. ns.L("PROFS_MAT_DETAIL_FMT", m.needQty or 0, m.haveQty or 0, m.buyQty or 0), 1, 0.90, 0.45, true)
            if m.hasPrice then
                local srcKey = m.isVendor and "PROFS_SRC_VENDOR_PRICE" or "PROFS_SRC_AH_PRICE"
                GameTooltip:AddDoubleLine(ns.L(srcKey), ns.FormatMoney(m.unitCopper or 0), 0.7, 0.85, 1, 1, 1, 1)
                if (m.buyQty or 0) > 0 then
                    GameTooltip:AddDoubleLine(ns.L("PROFS_LINE_TOTAL"), ns.FormatMoney(m.lineCopper or 0), 0.8, 0.8, 0.8, 0.4, 0.95, 0.5)
                end
            else
                GameTooltip:AddLine(ns.L("PROFS_NO_AH_DATA"), 1, 0.55, 0.30, true)
            end
            GameTooltip:AddLine(ns.L("BIS_SHIFT_LINK_TIP"), 0.70, 0.70, 0.70, true)
            GameTooltip:Show()
            return
        end
        if d.rowType == "PROFS_STEP" then
            local st = d.step or {}
            local rng = st.isRod and string.format("[%d]", st.s or 1) or string.format("[%d-%d]", st.s or 1, st.e or 300)
            GameTooltip:SetText(string.format("%s %s (~%dx)", rng, st.name or "?", st.crafts or 1), 1, 0.85, 0.25)
            if st.src and st.src ~= "" then
                GameTooltip:AddLine(st.src, 0.65, 0.92, 0.72, true)
            end
            GameTooltip:AddLine(" ")
            for _, sm in ipairs(st.mats or {}) do
                GameTooltip:AddLine(string.format("  • %s x%d (%s: %d)", sm.name or "?", sm.q or 1, ns.L("PROFS_TOT_WORD"), sm.tot or 0), 0.86, 0.92, 1.0, true)
            end
            GameTooltip:Show()
            return
        end
        if d.rowType == "BIS_SLOT" then
            local bisPhase = (ns.GetSavedBisPhase and ns.GetSavedBisPhase()) or "P0"
            GameTooltip:SetText(d.slotLabel or "?", 1, 0.85, 0.25)
            if d.topName then
                local topKey = (bisPhase == "P1") and "BIS_TOP_LABEL_P1" or "BIS_TOP_LABEL"
                GameTooltip:AddLine(string.format("%s: |cff%s%s|r", ns.L(topKey), d.topHex or "ffffff", d.topName), 1, 1, 1, true)
            end
            GameTooltip:AddLine(ns.L("BIS_SLOT_TOGGLE_TIP", d.totalAlts or 0), 0.72, 0.88, 1.0, true)
            GameTooltip:Show()
            return
        end
        if d.rowType == "BIS_ITEM" then
            if d.link then
                GameTooltip:SetHyperlink(d.link)
            elseif d.id and GameTooltip.SetItemByID then
                pcall(GameTooltip.SetItemByID, GameTooltip, d.id)
            end
            if GameTooltip:NumLines() == 0 then
                GameTooltip:SetText(d.name or "?", 1, 0.85, 0.25)
            end
            GameTooltip:AddLine(" ")
            local bisPhase = d.phase or (ns.GetSavedBisPhase and ns.GetSavedBisPhase()) or "P0"
            local topRankKey = (bisPhase == "P1") and "BIS_RANK_TOP_P1" or "BIS_RANK_TOP"
            local rankLbl = d.isBis and ns.L(topRankKey) or ns.L("BIS_RANK_ALT", math.max(1, (d.rank or 2) - 1))
            GameTooltip:AddLine(ns.L("PREFIX") .. string.format("%s (%s)", rankLbl, d.slotLabel or "?"), 1, 0.88, 0.35, true)
            if d.src and d.src ~= "" then
                GameTooltip:AddLine(ns.L("BIS_SOURCE_FMT", d.src), 0.76, 0.90, 1.0, true)
            end
            if d.owned then
                local oKey = (d.owned == "EQUIPPED" and "BIS_OWN_EQUIPPED") or (d.owned == "BAG" and "BIS_OWN_BAG") or "BIS_OWN_BANK"
                GameTooltip:AddLine(ns.L("BIS_STATUS_FMT", ns.L(oKey)), 0.35, 0.95, 0.55, true)
            end
            if type(d.flbGain) == "number" then
                local gKey = d.flbGainLater and "BIS_FLB_GAIN_LATER_TIP" or "BIS_FLB_GAIN_TIP"
                GameTooltip:AddLine(ns.L(gKey, string.format("%.1f", d.flbGain)), 0.27, 0.93, 0.40, true)
            end
            GameTooltip:AddLine(ns.L("BIS_SHIFT_LINK_TIP"), 0.70, 0.70, 0.70, true)
            GameTooltip:Show()
            return
        end
        if d.rowType == "ROUTE_SEP" then
            GameTooltip:SetText(d.title or ns.L("ROUTE_OTHER_CONT_HDR"), 0.86, 0.72, 1.0)
            if d.hearthStr and d.hearthStr ~= "" then
                GameTooltip:AddLine(d.hearthStr, 0.90, 0.86, 0.72, true)
            end
            GameTooltip:Show()
            return
        end
        if d.rowType == "ROUTE_LOC" then
            GameTooltip:SetText(ns.L("ROUTE_LOC_TITLE_FMT", d.zoneName or "?", d.questCnt or 0), 1, 0.85, 0.25)
            local tr = d.travel or {}
            local via = tr.viaText or ""
            local tStr = FormatRouteTime(tr.secs)
            if via ~= "" then
                GameTooltip:AddLine(string.format("%s (%s)", via, tStr), 0.76, 0.88, 0.98, true)
            end
            if d.chainFrom and d.chainVia and d.chainSecs then
                GameTooltip:AddLine(ns.L("ROUTE_CHAIN_FROM", d.chainFrom) .. d.chainVia .. " (" .. FormatRouteTime(d.chainSecs) .. ")", 0.72, 0.92, 0.80, true)
            end
            if d.fpStatus == "KNOWN" and d.fpName then
                GameTooltip:AddLine(ns.L("ROUTE_FP_KNOWN_INFO", d.fpName), 0.35, 0.92, 0.50, true)
            elseif d.fpStatus == "MISSING" and d.fpName then
                GameTooltip:AddLine(ns.L("ROUTE_FP_MISS_INFO", d.fpName), 1.0, 0.65, 0.20, true)
            else
                GameTooltip:AddLine(ns.L("ROUTE_FP_NONE_INFO"), 0.78, 0.75, 0.68, true)
            end
            if d.firstQ then
                local pinOn = (ns.EnsureSettings().routeSetWaypoint ~= false)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(ns.L(pinOn and "ROUTE_HINT_CLICK" or "ROUTE_HINT_CLICK_NOPIN"), 0.55, 0.82, 1.0, true)
            end
            GameTooltip:Show()
            return
        end
        if d.rowType == "ROUTE_QUEST" then
            if d.isComplete then
                GameTooltip:SetText(d.title or "?", 0.50, 0.95, 0.55)
            else
                GameTooltip:SetText(d.title or "?", 0.60, 0.84, 1.0)
            end
            if d.routeCat == "WRIT" then
                GameTooltip:AddLine(ns.L("ROUTE_TIP_CAT_WRIT"), 1.0, 0.84, 0.25, true)
            elseif d.routeCat == "WEEKLY" then
                GameTooltip:AddLine(ns.L("ROUTE_TIP_CAT_WEEKLY"), 0.86, 0.52, 1.0, true)
            elseif d.routeCat == "DAILY" then
                GameTooltip:AddLine(ns.L("ROUTE_TIP_CAT_DAILY"), 0.30, 0.85, 1.0, true)
            end
            local px, py = d.x or 0, d.y or 0
            local destLabel = d.dungName or d.npcName or d.zoneName or ("#" .. tostring(d.id or 0))
            if d.isDungeonTurnIn then
                GameTooltip:AddLine(ns.L("ROUTE_DUNGEON_TURNIN", destLabel, px, py), 1.0, 0.62, 0.25, true)
            elseif d.isComplete then
                GameTooltip:AddLine(ns.L("ROUTE_NPC_TURNIN", destLabel, px, py), 0.65, 0.92, 0.72, true)
            else
                GameTooltip:AddLine(ns.L("ROUTE_OBJECTIVE_SPOT", destLabel, px, py), 0.68, 0.84, 0.98, true)
                if d.endNpcName or d.endZoneName then
                    local turnLabel = d.endNpcName and d.endZoneName and (d.endNpcName .. " (" .. d.endZoneName .. ")")
                        or (d.endNpcName or d.endZoneName)
                    local ex, ey = d.endX or px, d.endY or py
                    GameTooltip:AddLine(ns.L("ROUTE_NPC_TURNIN", turnLabel, ex, ey), 0.65, 0.92, 0.72, true)
                end
            end
            if d.zoneName then
                local distTxt = (d.directYards and d.directYards > 0 and d.directYards < 900000) and string.format(" (~%d %s)", math.floor(d.directYards), ns.L("ROUTE_UNIT_YDS")) or ""
                GameTooltip:AddLine(d.zoneName .. distTxt, 0.86, 0.80, 0.66, true)
            end
            local pinOn = (ns.EnsureSettings().routeSetWaypoint ~= false)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(ns.L(pinOn and "ROUTE_HINT_CLICK" or "ROUTE_HINT_CLICK_NOPIN"), 0.55, 0.82, 1.0, true)
            GameTooltip:Show()
            return
        end
        if d.rowType == "BUILD_SUMMARY" then
            GameTooltip:SetText(d.titleText or "?", 1, 0.85, 0.25)
            GameTooltip:AddLine(d.reason or "", 0.92, 0.90, 0.82, true)
            if d.exportUrl and d.exportUrl ~= "" then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(d.exportUrl, 0.55, 0.82, 1.0, true)
            end
            GameTooltip:Show()
            return
        end
        if d.rowType == "BUILD_STEP" then
            if d.spellID and GameTooltip.SetSpellByID then
                pcall(GameTooltip.SetSpellByID, GameTooltip, d.spellID)
            end
            if GameTooltip:NumLines() == 0 then
                GameTooltip:SetText(d.name or "?", 1, 0.85, 0.25)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format("%s#%d • %s %s (%d/%d)", ns.L("PREFIX"), d.idx or 0, ns.L("TALENT_LVL_TAG"), d.lvl or "?", d.cur or 0, d.target or 1), 1, 0.88, 0.45, true)
            GameTooltip:Show()
            return
        end
        if d.rowType == "BAR" then
            local tipID = d.maxSpellID or (d.spellID and d.spellID < 10000000 and d.spellID)
            if tipID and GameTooltip.SetSpellByID then
                pcall(GameTooltip.SetSpellByID, GameTooltip, tipID)
            end
            if GameTooltip:NumLines() == 0 then
                GameTooltip:SetText(d.name or "?", 1, 0.85, 0.25)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(ns.L("PREFIX") .. (d.reason or ""), 1, 1, 1, true)
            GameTooltip:AddLine(ns.L("TIP_BAR_ROW_ACTIONS"))
            GameTooltip:Show()
            return
        end
        if d.link then
            GameTooltip:SetHyperlink(d.link)
        elseif d.id then
            GameTooltip:SetItemByID(d.id)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L("PREFIX") .. (d.reason or ""), 1, 1, 1, true)
        if d.sellPrice and d.sellPrice > 0 then
            GameTooltip:AddDoubleLine(ns.L("TIP_ROW_VENDOR", d.count), ns.FormatMoney(d.sellPrice * d.count), 0.7, 0.7, 0.7, 1, 1, 1)
        end
        if d.ahPrice and d.ahPrice > 0 then
            GameTooltip:AddDoubleLine(ns.L("TIP_ROW_AUCTION", d.count), ns.FormatMoney(d.ahPrice * d.count), 0.7, 0.85, 1, 1, 1, 1)
            if d.ahEval and d.ahEval.hasPrice then
                local gainColR, gainColG, gainColB = 0.40, 0.95, 0.45
                if (d.ahEval.netGain or 0) <= 0 then
                    gainColR, gainColG, gainColB = 0.95, 0.45, 0.40
                end
                local sign = (d.ahEval.netGain or 0) >= 0 and "+" or "-"
                GameTooltip:AddDoubleLine(
                    ns.L("TIP_ROW_AH_NET"),
                    sign .. ns.FormatMoney(math.abs(d.ahEval.netGain or 0)) .. "  (" .. ns.L("TIP_ROW_DEPOSIT", ns.FormatMoneyPlain(d.ahEval.deposit or 0)) .. ")",
                    0.70, 0.85, 1.0,
                    gainColR, gainColG, gainColB
                )
            end
        end
        GameTooltip:AddLine(ns.L("TIP_ROW_OVERRIDE"))
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    rowPool[idx] = row
    return row
end

local function ApplyWindowFonts(f)
    if not (f and ns.ApplyFont) then return end
    ns.ApplyFont(f.TitleText or f.title, "HEADER")
    ns.ApplyFont(f.profText, "BODY")
    ns.ApplyFont(f.stateText, "SMALL")
    ns.ApplyFont(f.goldText, "SMALL")
    ns.ApplyFont(f.summaryText, "SMALL")
    ns.ApplyFont(f.emptyText, "BODY")
    for _, tb in pairs(f.tabs or {}) do ns.ApplyFont(tb, "SMALL") end
    if f.searchBox then
        ns.ApplyFont(f.searchBox, "SMALL")
        ns.ApplyFont(f.searchBox.Instructions or f.searchBox.placeholder, "SMALL")
    end
    for _, cb in ipairs({
        f.cbPoor, f.cbSpices, f.cbOverlays, f.cbQuestMarkers,
        f.cbBarOverlays, f.cbBarDownranks, f.cbTalentOverlays,
        f.cbBisVerified, f.cbBisTips, f.cbRouteAll, f.cbRouteCont, f.cbRoutePin,
        f.cbProfBuf, f.cbProfOwned, f.cbCrateOwned,
    }) do
        if cb and cb.text then ns.ApplyFont(cb.text, "SMALL") end
    end
    if f.profsSubHint then ns.ApplyFont(f.profsSubHint, "SMALL") end
    for _, btn in ipairs({
        f.btnClearOvr, f.btnClearBarIgn, f.btnBuildClass, f.btnBuildPreset,
        f.btnBuildImport, f.btnBuildDelete, f.btnBisPhase, f.btnBisClass, f.btnBisSpec, f.btnBisSlot,
        f.btnProfSubLevel, f.btnProfSubCrates,
        f.btnProfPick, f.btnProfRange, f.btnProfView, f.btnProfsCopy, f.btnProfsAuc,
        f.btnCrateAll, f.btnCrateBig, f.btnCrateOwned, f.btnCrateTarget,
        f.btnRouteFlights, f.btnRouteSortMode, f.btnRouteCat, f.btnPullVendor, f.btnSellVendor,
        f.btnPullAH, f.btnDepositAH, f.btnDepositKeep, f.btnPullKeep, f.btnPullTails,
        f.btnDepositTails, f.btnBarUpgrade, f.btnBarRescan, f.btnOpenTalents,
        f.btnSaveMyBuild, f.btnExportBuild, f.btnRoutePinNearest, f.btnRouteRefresh, f.btnBisMine,
        f.btnBisAlts, f.btnSettings, f.btnFaq, f.btnAI, f.btnReload,
    }) do
        if btn then ns.ApplyFont(btn, "TAB") end
    end
    for _, r in ipairs(rowPool) do
        ns.ApplyFont(r.badge, "TINY")
        ns.ApplyFont(r.title, "BODY")
        ns.ApplyFont(r.price, "SMALL")
        ns.ApplyFont(r.reason, "SMALL")
    end
    if ns.ApplySettingsFonts then ns.ApplySettingsFonts(f) end
    if ns.ApplyFaqFonts then ns.ApplyFaqFonts(f) end
    if ns.ApplyLockoutsFonts then ns.ApplyLockoutsFonts(f) end
end

local function ApplyLocaleAndHeader()
    if not mainFrame then return end
    local f = mainFrame
    ApplyWindowFonts(f)
    local titleStr = ns.L("ADDON_TITLE") .. "  |cff9b8d74v" .. (ns.VERSION or "5.2.3") .. "|r"
    if f.SetTitle then
        f:SetTitle(titleStr)
    elseif f.title then
        f.title:SetText(titleStr)
    end

    f.cbPoor.text:SetText(ns.L("CB_POOR_SHORT"))
    f.cbSpices.text:SetText(ns.L("CB_SPICES_SHORT"))
    f.cbOverlays.text:SetText(ns.L("CB_OVERLAYS_SHORT"))
    FitCheckboxHitRect(f.cbPoor)
    FitCheckboxHitRect(f.cbSpices)
    FitCheckboxHitRect(f.cbOverlays)
    if f.cbQuestMarkers then
        f.cbQuestMarkers.text:SetText(ns.L("CB_QUEST_MARKERS"))
        FitCheckboxHitRect(f.cbQuestMarkers)
    end
    f.cbBarOverlays.text:SetText(ns.L("CB_BAR_OVERLAYS"))
    f.cbBarDownranks.text:SetText(ns.L("CB_BAR_DOWNRANKS"))
    FitCheckboxHitRect(f.cbBarOverlays)
    FitCheckboxHitRect(f.cbBarDownranks)

    if f.searchBox then
        if f.searchBox.Instructions then
            f.searchBox.Instructions:SetText(ns.L("SEARCH_PLACEHOLDER"))
        elseif f.searchBox.placeholder then
            f.searchBox.placeholder:SetText(ns.L("SEARCH_PLACEHOLDER"))
        end
    end

    local isBars     = (activeTab == "BARS")
    local isBuilds   = (activeTab == "BUILDS")
    local isRoute    = (activeTab == "ROUTE")
    local isBis      = (activeTab == "BIS")
    local isProfs    = (activeTab == "PROFS")
    local isLockouts = (activeTab == "LOCKOUTS")
    local isSettings = (activeTab == "SETTINGS")
    local isFaq      = (activeTab == "FAQ")
    local ovrCount = 0
    if MykolaCharacterData and type(MykolaCharacterData.overrides) == "table" then
        for _ in pairs(MykolaCharacterData.overrides) do ovrCount = ovrCount + 1 end
    end
    if f.btnClearOvr then
        if (not isBars) and (not isBuilds) and (not isRoute) and (not isBis) and (not isProfs) and (not isLockouts) and (not isSettings) and (not isFaq) and ovrCount > 0 then
            f.btnClearOvr:SetText(ns.L("BTN_OVR_PILL", ovrCount))
            f.btnClearOvr:Show()
        else
            f.btnClearOvr:Hide()
        end
    end
    if ns.RefreshSettingsPane then ns.RefreshSettingsPane(f, ovrCount) end

    local barIgnCount = ns.GetIgnoredBarCount and ns.GetIgnoredBarCount() or 0
    if f.btnClearBarIgn then
        if isBars and barIgnCount > 0 then
            f.btnClearBarIgn:SetText(ns.L("BTN_BAR_IGN_PILL", barIgnCount))
            f.btnClearBarIgn:Show()
        else
            f.btnClearBarIgn:Hide()
        end
    end

    if f.routeBar then
        local settings = ns.EnsureSettings()
        local pinOn = (settings.routeSetWaypoint ~= false)
        f.cbRouteAll.text:SetText(ns.L("CB_ROUTE_ALL"))
        f.cbRouteCont.text:SetText(ns.L("CB_ROUTE_CONT"))
        FitCheckboxHitRect(f.cbRouteAll)
        FitCheckboxHitRect(f.cbRouteCont)
        if f.cbRoutePin then
            f.cbRoutePin.text:SetText(ns.L("CB_ROUTE_PIN"))
            f.cbRoutePin:SetChecked(pinOn)
            FitCheckboxHitRect(f.cbRoutePin)
        end
        f.cbRouteAll:SetChecked(settings.routeShowIncomplete == true)
        f.cbRouteCont:SetChecked(settings.routeSameContinent == true)
        f.btnRouteSortMode:SetText(ns.L((settings.routeChainMode == true) and "BTN_ROUTE_MODE_CHAIN" or "BTN_ROUTE_MODE_FROMME"))
        if f.btnRouteCat then
            local cf = settings.routeCatFilter or "ALL"
            local cKey = (cf == "SPECIAL" and "BTN_ROUTE_CAT_SPECIAL")
                or (cf == "WRIT" and "BTN_ROUTE_CAT_WRIT")
                or (cf == "WEEKLY" and "BTN_ROUTE_CAT_WEEKLY")
                or "BTN_ROUTE_CAT_ALL"
            f.btnRouteCat:SetText(ns.L(cKey))
        end
        local kc, tc = 0, 0
        if ns.GetKnownFlightSummary then
            kc, tc = ns.GetKnownFlightSummary()
        end
        f.btnRouteFlights:SetText(ns.L("BTN_ROUTE_FLIGHTS_N", kc or 0, tc or 0))
    end

    if f.bisBar then
        local settings = ns.EnsureSettings()
        local bPhase = (ns.GetSavedBisPhase and ns.GetSavedBisPhase()) or "P0"
        if f.btnBisPhase then
            local phLbl = (bPhase == "P1") and ("|cffc586ff" .. ns.L("BIS_PHASE_P1_SHORT") .. "|r") or ns.L("BIS_PHASE_P0_SHORT")
            f.btnBisPhase:SetText(phLbl .. " v")
            if ns.SetButtonVariant then ns.SetButtonVariant(f.btnBisPhase, (bPhase == "P1") and "ACTIVE" or "DEFAULT") end
        end
        if ns.GetSavedBisClassAndSpec and ns.GetBisSpecTitle then
            local bCls, bSpecKey = ns.GetSavedBisClassAndSpec()
            f.btnBisClass:SetText((ns.GetClassDisplayName and ns.GetClassDisplayName(bCls or "PRIEST") or "PRIEST") .. " v")
            f.btnBisSpec:SetText(ns.GetBisSpecTitle(bSpecKey) .. " v")
        else
            f.btnBisClass:SetText((ns.GetClassDisplayName and ns.GetClassDisplayName(ns.GetPlayerClassFile and ns.GetPlayerClassFile() or "PRIEST") or "PRIEST") .. " v")
            f.btnBisSpec:SetText(ns.L("BIS_RELAUNCH_BTN"))
        end
        local slotText = (bisSlotFilter == "ALL") and ns.L("BIS_SLOT_ALL") or (ns.GetBisSlotLabel and ns.GetBisSlotLabel(bisSlotFilter) or bisSlotFilter)
        f.btnBisSlot:SetText(slotText .. " v")
        f.cbBisVerified.text:SetText(ns.L("CB_BIS_VERIFIED"))
        f.cbBisVerified:SetChecked(settings.bisHideUnconfirmed ~= false)
        FitCheckboxHitRect(f.cbBisVerified, 72)
        f.cbBisTips.text:SetText(ns.L("CB_BIS_TIPS"))
        f.cbBisTips:SetChecked(settings.showBisTooltips ~= false)
        FitCheckboxHitRect(f.cbBisTips, 80)
    end

    if f.profsSubBar then
        local settings = ns.EnsureSettings()
        local isCrates = (settings.profSubTab == "CRATES")
        f.btnProfSubLevel:SetText(ns.L("PROFS_SUB_LEVEL"))
        f.btnProfSubCrates:SetText(ns.L("PROFS_SUB_CRATES"))
        if ns.SetButtonVariant then
            ns.SetButtonVariant(f.btnProfSubLevel, isCrates and "DEFAULT" or "ACTIVE")
            ns.SetButtonVariant(f.btnProfSubCrates, isCrates and "ACTIVE" or "DEFAULT")
        end
        if f.profsSubHint then
            if isCrates then
                local ti = (ns.GetWaylaidTurnInInfo and ns.GetWaylaidTurnInInfo()) or (cratesReport and cratesReport.turnIn)
                if ti then
                    f.profsSubHint:SetText("|cff9ec4de" .. ns.L("CRATES_SUB_HINT", ti.npc, ti.zone, ti.x, ti.y) .. "|r")
                end
            else
                local aucOk = ns.IsAuctionatorReady and ns.IsAuctionatorReady()
                f.profsSubHint:SetText(aucOk and ("|cff44ee66" .. ns.L("PROFS_AUC_OK_SHORT") .. "|r") or ("|cffffaa33" .. ns.L("PROFS_AUC_OFF_SHORT") .. "|r"))
            end
        end
    end

    if f.cratesBar then
        local settings = ns.EnsureSettings()
        local cf = settings.cratesFilter or "ALL"
        f.btnCrateAll:SetText(ns.L("CRATES_FLT_ALL"))
        f.btnCrateBig:SetText(ns.L("CRATES_FLT_BIG"))
        f.btnCrateOwned:SetText(ns.L("CRATES_FLT_OWNED"))
        if ns.SetButtonVariant then
            ns.SetButtonVariant(f.btnCrateAll, (cf == "ALL") and "ACTIVE" or "DEFAULT")
            ns.SetButtonVariant(f.btnCrateBig, (cf == "BIG") and "ACTIVE" or "DEFAULT")
            ns.SetButtonVariant(f.btnCrateOwned, (cf == "OWNED") and "ACTIVE" or "DEFAULT")
        end
        local tf = tonumber(settings.cratesTargetFavor)
        if tf == nil then tf = 240 end
        f.btnCrateTarget:SetText((tf <= 0) and ns.L("CRATES_TGT_ONE") or ns.L("CRATES_TGT_FMT", tf))
        f.cbCrateOwned.text:SetText(ns.L("CB_PROFS_OWNED"))
        f.cbCrateOwned:SetChecked(settings.cratesUseOwned ~= false)
        FitCheckboxHitRect(f.cbCrateOwned)
    end

    if f.profsBar then
        local settings = ns.EnsureSettings()
        if profPlan and f.btnProfPick then
            local rkTag = (profPlan.playerRank and profPlan.playerRank > 0) and string.format(" (%d)", profPlan.playerRank) or ""
            f.btnProfPick:SetText((profPlan.title or "?") .. rkTag .. " v")
            f.btnProfRange:SetText(ns.L("PROFS_RANGE_FMT", profPlan.fromSkill or 1, profPlan.toSkill or 300))
            if f.btnProfRange.SetEnabled then
                f.btnProfRange:SetEnabled((profPlan.playerRank or 0) > 0 and (profPlan.playerRank or 0) < 300)
            end
        elseif f.btnProfPick then
            f.btnProfPick:SetText(ns.L("BIS_RELAUNCH_BTN"))
            f.btnProfRange:SetText("1 -> 300")
        end
        local viewMode = settings.profCalcView or "SHOP"
        f.btnProfView:SetText(ns.L((viewMode == "STEPS") and "PROFS_VIEW_STEPS" or "PROFS_VIEW_SHOP"))
        f.cbProfBuf.text:SetText(ns.L("CB_PROFS_BUF"))
        f.cbProfBuf:SetChecked(settings.profCalcBuffer ~= false)
        FitCheckboxHitRect(f.cbProfBuf)
        f.cbProfOwned.text:SetText(ns.L("CB_PROFS_OWNED"))
        f.cbProfOwned:SetChecked(settings.profCalcUseOwned ~= false)
        FitCheckboxHitRect(f.cbProfOwned)
    end

    f.btnAI:SetText(ns.L("BTN_AI_SHORT"))
    f.btnReload:SetText(ns.L("BTN_RELOAD_SHORT"))
    UpdateActionButtons()
end

function ns.RefreshUI()
    if not mainFrame or not mainFrame:IsShown() then
        return
    end

    local settings = ns.EnsureSettings()
    if RESTORABLE_TABS[activeTab] then
        settings.lastTab = activeTab
    end
    currentBuckets, currentTotals = ns.CollectCategorizedView()
    if ns.ScanActionBars then
        ns.ScanActionBars()
    end
    ApplyLocaleAndHeader()

    mainFrame.profText:SetText("|cfff0c05a" .. ns.L("PROFS_LABEL") .. "|r" .. ns.GetPrimaryProfSummary(false, true))

    local bankStr = (ns.IsBankOpen and ns.IsBankOpen()) and ns.L("BANK_OPEN") or ns.L("BANK_CLOSED")
    local vendStr = (MerchantFrame and MerchantFrame:IsShown()) and ns.L("VENDOR_OPEN") or ns.L("VENDOR_CLOSED")
    local aucStr  = ns.IsAuctionatorReady() and ns.L("AUC_OK") or ns.L("AUC_NONE")
    local extras  = ns.GetCharacterExtras()
    local stateStr = ns.L("STATE_LINE", bankStr, vendStr, aucStr)
    if ns.IsFLBAvailable and ns.IsFLBAvailable(2) and ns.GetFLBVersion then
        stateStr = stateStr .. "  •  FLB: |cff44ee66v" .. tostring(ns.GetFLBVersion()) .. "|r"
    end
    mainFrame.stateText:SetText("|cffcfc3ad" .. stateStr .. "|r")
    if mainFrame.goldText then
        mainFrame.goldText:SetText(ns.FormatMoney(extras.gold or 0))
    end

    mainFrame.cbPoor:SetChecked(settings.includePoorGrey)
    mainFrame.cbSpices:SetChecked(settings.includeVendorSpices)
    mainFrame.cbOverlays:SetChecked(settings.showBagOverlays ~= false)
    if mainFrame.cbQuestMarkers then mainFrame.cbQuestMarkers:SetChecked(settings.showQuestMarkers ~= false) end
    mainFrame.cbBarOverlays:SetChecked(settings.showBarOverlays ~= false)
    mainFrame.cbBarDownranks:SetChecked(settings.showDownranksInList == true)

    local isBars     = (activeTab == "BARS")
    local isBuilds   = (activeTab == "BUILDS")
    local isRoute    = (activeTab == "ROUTE")
    local isBis      = (activeTab == "BIS")
    local isProfs    = (activeTab == "PROFS")
    local isLockouts = (activeTab == "LOCKOUTS")
    local isSettings = (activeTab == "SETTINGS")
    local isFaq      = (activeTab == "FAQ")
    local routeRows
    if ns.BuildQuestRoutePlan then
        if isRoute then
            routeRows, routeStats = ns.BuildQuestRoutePlan(
                settings.routeShowIncomplete == true,
                settings.routeChainMode == true,
                settings.routeSameContinent == true,
                settings.routeCatFilter or "ALL"
            )
        else
            local _, st = ns.BuildQuestRoutePlan(false, false, false)
            routeStats = st or {}
        end
    else
        routeStats = {}
    end

    local bisRows
    local curBisPhase = (ns.GetSavedBisPhase and ns.GetSavedBisPhase()) or "P0"
    if ns.BuildBisRows then
        if isBis then
            bisRows, bisStats = ns.BuildBisRows({
                phase          = curBisPhase,
                slotFilter     = bisSlotFilter,
                collapsedSlots = bisCollapsed,
            })
        else
            local _, st = ns.BuildBisRows({ phase = curBisPhase, slotFilter = "ALL" })
            bisStats = st or {}
        end
    else
        bisStats = {}
    end

    local profRows
    local isCratesSub = isProfs and (settings.profSubTab == "CRATES")
    if isCratesSub and ns.BuildWaylaidCratesRows then
        profRows, cratesReport = ns.BuildWaylaidCratesRows()
    elseif ns.BuildProfCalcRows then
        if isProfs then
            profRows, profPlan = ns.BuildProfCalcRows()
        elseif ns.EvaluateProfLevelingPlan then
            profPlan = ns.EvaluateProfLevelingPlan()
        end
    else
        profPlan = nil
    end

    if ns.GetLockoutBadgeStats then
        if isLockouts and ns.ScanCharacterLockouts then
            ns.ScanCharacterLockouts("TAB_REFRESH")
        end
        lockoutsStats = ns.GetLockoutBadgeStats() or {}
    else
        lockoutsStats = {}
    end

    UpdateTabVisuals()
    ApplyWindowFonts(mainFrame)

    local rawList
    local buildEval
    if isSettings or isLockouts or isFaq then
        rawList = {}
    elseif isProfs then
        rawList = profRows or {}
    elseif isBis then
        rawList = bisRows or {}
    elseif isRoute then
        rawList = routeRows or {}
    elseif isBuilds and ns.EvaluateTalentPlan then
        local previewCls = ns.GetPreviewClass and ns.GetPreviewClass() or (ns.GetPlayerClassFile and ns.GetPlayerClassFile()) or "PRIEST"
        buildEval = ns.EvaluateTalentPlan(previewCls)
        if mainFrame.buildsBar then
            mainFrame.btnBuildClass:SetText(ns.GetClassDisplayName(previewCls) .. " v")
            if buildEval and buildEval.build then
                mainFrame.btnBuildPreset:SetText(ns.GetBuildTitle(buildEval.build) .. " v")
                mainFrame.btnBuildDelete:SetShown(buildEval.build.isCustom == true)
            else
                mainFrame.btnBuildPreset:SetText("- v")
                mainFrame.btnBuildDelete:Hide()
            end
            mainFrame.btnBuildImport:SetText(ns.L("TALENT_BTN_IMPORT"))
            mainFrame.cbTalentOverlays.text:SetText(ns.L("CB_TALENT_OVERLAYS"))
            mainFrame.cbTalentOverlays:SetChecked(settings.showTalentOverlays ~= false)
            FitCheckboxHitRect(mainFrame.cbTalentOverlays, 96)
        end
        rawList = {}
        if buildEval and buildEval.build then
            local b = buildEval.build
            local roleColor = (ns.ROLE_COLORS and ns.ROLE_COLORS[b.role]) or { 1, 0.85, 0.35 }
            table.insert(rawList, {
                rowType   = "BUILD_SUMMARY",
                buildObj  = b,
                role      = b.role or "DPS",
                roleColor = roleColor,
                split     = b.split or "?",
                titleText = ns.GetBuildTitle(b),
                matched   = buildEval.matchedPts or 0,
                total     = buildEval.totalTarget or 51,
                isPlayer  = buildEval.isPlayer,
                reason    = ns.GetBuildSummary(b),
                exportUrl = ns.ExportBuildToUrl and ns.ExportBuildToUrl(b) or "",
            })
            for _, st in ipairs(buildEval.steps or {}) do
                table.insert(rawList, {
                    rowType  = "BUILD_STEP",
                    idx      = st.idx,
                    lvl      = st.lvl,
                    tree     = st.tree,
                    target   = st.target,
                    cur      = st.cur,
                    max      = st.max,
                    name     = st.name,
                    spellID  = st.spellID,
                    done     = st.done,
                    isNext   = st.isNext,
                    isPlayer = buildEval.isPlayer,
                })
            end
        end
    elseif isBars then
        rawList = {}
        local entries = ns.GetActionBarEntries and ns.GetActionBarEntries(settings.showDownranksInList == true) or {}
        for _, it in ipairs(entries) do
            it.rowType = "BAR"
            table.insert(rawList, it)
        end
    else
        rawList = currentBuckets[activeTab] or {}
    end

    local list = rawList
    local q = ((not isBuilds) and (not isRoute) and (not isBis) and (not isProfs) and (not isLockouts) and (not isSettings) and (not isFaq)) and (ns.Utf8Lower and ns.Utf8Lower((searchQuery or ""):match("^%s*(.-)%s*$") or "") or string.lower((searchQuery or ""):match("^%s*(.-)%s*$") or "")) or ""
    if q ~= "" then
        list = {}
        for _, item in ipairs(rawList) do
            local rawHay = (item.name or "") .. " " .. (item.reason or "") .. " " .. (item.barName or "")
            local hay = ns.Utf8Lower and ns.Utf8Lower(rawHay) or string.lower(rawHay)
            if string.find(hay, q, 1, true) then
                table.insert(list, item)
            end
        end
    end

    mainFrame.visibleList = list
    UpdateSelectAllState(list)
    UpdateActionButtons()

    for _, row in ipairs(rowPool) do
        row:Hide()
    end

    if isSettings then
        mainFrame.emptyText:Hide()
    elseif isFaq then
        if mainFrame.faqPane then
            mainFrame.emptyText:Hide()
            if ns.RefreshFaqPane then
                ns.RefreshFaqPane(mainFrame)
            end
        else
            mainFrame.emptyText:SetText(ns.L("EMPTY_BIS_RELAUNCH"))
            mainFrame.emptyText:Show()
            mainFrame.scrollChild:SetHeight(40)
        end
    elseif isLockouts then
        mainFrame.emptyText:Hide()
        if ns.RefreshLockoutsPane then
            ns.RefreshLockoutsPane(mainFrame)
        end
    elseif #list == 0 then
        local emptyKey = isBars and "EMPTY_BARS_OK"
            or (isProfs and ((not ns.BuildProfCalcRows) and "EMPTY_BIS_RELAUNCH" or "EMPTY_PROFS_DONE"))
            or (isBis and ((not ns.BuildBisRows) and "EMPTY_BIS_RELAUNCH" or "EMPTY_BIS"))
            or (isRoute and (((settings.routeCatFilter or "ALL") ~= "ALL") and "EMPTY_ROUTE_FILTER" or "EMPTY_ROUTE_NONE"))
            or ((activeTab == "TAILS") and "EMPTY_TAILS_OK" or "EMPTY_TAB")
        mainFrame.emptyText:SetText((q ~= "" and #rawList > 0) and ns.L("EMPTY_SEARCH") or ns.L(emptyKey))
        mainFrame.emptyText:Show()
        mainFrame.scrollChild:SetHeight(40)
    else
        mainFrame.emptyText:Hide()
        for i, item in ipairs(list) do
            local row = GetOrCreateRow(mainFrame.scrollChild, i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            row.itemData = item
            if row.bg and row.defaultBg then
                row.bg:SetColorTexture(row.defaultBg[1], row.defaultBg[2], row.defaultBg[3], row.defaultBg[4])
            end
            if row.barIgnBtn then row.barIgnBtn:Hide() end
            row.reason:SetPoint("RIGHT", row, "RIGHT", -6, 0)

            if item.rowType == "CRATE_SUM" then
                local r = item.report or {}
                local sel = r.selected or r.bestEntry
                if row.bg then row.bg:SetColorTexture(0.16, 0.22, 0.14, 0.82) end
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(1.0)
                row.badge:SetText("|cff44ee66" .. ns.L("CRATES_BADGE_PLAN") .. "|r")
                row.icon:SetTexture((sel and sel.icon) or "Interface\\Icons\\INV_Box_01")
                row.iconBorder:SetColorTexture(0.35, 0.90, 0.45, 0.95)
                if sel and sel.hasFullPrice then
                    local rkNum = sel.viewRank or sel.rank or 1
                    row.title:SetText(string.format("|cffffd700%s #%d: %s (+%d)|r",
                        ns.L("CRATES_SEL_WORD"), rkNum, sel.shortName or sel.name or "?", sel.favor or 0))
                    local pfCol = (sel.perFavor <= 550 and "44ee66") or (sel.perFavor <= 900 and "ffd700") or "ff8844"
                    row.price:SetText(string.format("|cff%s%s/%s|r", pfCol, ns.FormatMoneyPlain(sel.perFavor), ns.L("CRATES_FAVOR_SHORT")))
                    row.reason:SetTextColor(0.80, 0.94, 0.86)
                    if (sel.buyCrates or 0) == 0 and (sel.buyMats or 0) == 0 then
                        row.reason:SetText(ns.L("CRATES_SUM_ALL_OWNED", sel.planFavor or 0, sel.cratesNeeded or 1))
                    else
                        local bName = (sel.bestOpt and sel.bestOpt.name) or "?"
                        row.reason:SetText(ns.L("CRATES_SUM_BUY_LINE",
                            sel.planFavor or 0, sel.cratesNeeded or 1,
                            sel.buyCrates or 0, sel.buyMats or 0, bName,
                            ns.FormatMoneyPlain(sel.planCopper or 0)))
                    end
                else
                    row.title:SetText("|cffffcc55" .. ns.L("PROFS_SUB_CRATES") .. "|r")
                    row.price:SetText("")
                    row.reason:SetTextColor(1.0, 0.65, 0.35)
                    row.reason:SetText(ns.L("CRATES_NO_AUC_SCAN"))
                end
                row:Show()
            elseif item.rowType == "CRATE_ITEM" then
                local e = item.entry or {}
                local sel = item.report and item.report.selected
                local isSel = (sel and sel.id == e.id)
                if row.bg then
                    if isSel then
                        row.bg:SetColorTexture(0.24, 0.28, 0.16, 0.90)
                    elseif (e.viewRank or e.rank or 99) <= 3 then
                        row.bg:SetColorTexture(0.11, 0.20, 0.14, 0.72)
                    end
                end
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(e.hasFullPrice and 1.0 or 0.78)
                local dispRk = e.viewRank or e.rank
                local rankStr = dispRk and ("#" .. tostring(dispRk) .. " ") or ""
                row.badge:SetText(string.format("|cff%s%s+%d|r", (e.favor or 0) >= 30 and "44ee66" or "ffd700", rankStr, e.favor or 0))
                row.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Box_01")
                if isSel then
                    row.iconBorder:SetColorTexture(1.0, 0.85, 0.25, 1.0)
                elseif e.q == 2 then
                    row.iconBorder:SetColorTexture(0.20, 0.90, 0.30, 0.92)
                else
                    row.iconBorder:SetColorTexture(0.75, 0.75, 0.75, 0.80)
                end
                local ownedTag = ((e.crateOwned or 0) > 0) and string.format("  |cff55ccff[%s: %d]|r", ns.L("CRATES_IN_BAG_SHORT"), e.crateOwned) or ""
                local matOkTag = e.bestOwnedOpt and ("  |cff44ee66[" .. ns.L("CRATES_MATS_READY") .. "]|r") or ""
                row.title:SetText(string.format("|cff%s%s|r%s%s", e.hex or "ffffff", e.shortName or e.name or "?", ownedTag, matOkTag))
                if e.hasFullPrice then
                    local pfCol = (e.perFavor <= 550 and "44ee66") or (e.perFavor <= 900 and "ffd700") or "ff8844"
                    row.price:SetText(string.format("|cff%s%s/%s|r", pfCol, ns.FormatMoneyPlain(e.perFavor), ns.L("CRATES_FAVOR_SHORT")))
                else
                    row.price:SetText("|cffff8844" .. ns.L("PROFS_NO_AH_SHORT") .. "|r")
                end
                local best = e.bestOpt
                if best then
                    local cTxt = e.hasCratePrice and ns.FormatMoneyPlain(e.cratePrice) or "?"
                    local mTxt = best.hasPrice and ns.FormatMoneyPlain(best.matCopper) or "?"
                    local tTxt = e.hasFullPrice and ns.L("CRATES_PER_CRATE_FMT", ns.FormatMoneyPlain(e.totalCopper)) or ""
                    row.reason:SetTextColor(0.82, 0.86, 0.92)
                    row.reason:SetText(ns.L("CRATES_ROW_FMT", best.qty, best.name, mTxt, cTxt) .. tTxt)
                else
                    row.reason:SetText("")
                end
                row:Show()
            elseif item.rowType == "PROFS_SUM" then
                local p = item.plan or {}
                if row.bg then row.bg:SetColorTexture(0.16, 0.22, 0.14, 0.80) end
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(1.0)
                row.badge:SetText("|cff44ee66" .. ns.L("PROFS_BADGE_SUM") .. "|r")
                row.icon:SetTexture((p.meta and p.meta.icon) or ns.ICON_FALLBACK)
                row.iconBorder:SetColorTexture(0.35, 0.90, 0.45, 0.95)
                local bufTag = p.useBuffer and " (+20%)" or ""
                row.title:SetText(string.format("|cffffd700%s (%d -> %d)|r |cffcfc3ad~%d %s%s|r",
                    p.title or "?", p.fromSkill or 1, p.toSkill or 300, p.totalCrafts or 0, ns.L("PROFS_CRAFTS_WORD"), bufTag))
                row.price:SetText(ns.FormatMoney(p.totalCopper or 0))
                local missTxt = (p.missingPriceCount and p.missingPriceCount > 0) and ("  |cffff8844" .. ns.L("PROFS_MISS_SHORT", p.missingPriceCount) .. "|r") or ""
                row.reason:SetTextColor(0.75, 0.92, 1.0)
                row.reason:SetText(ns.L("PROFS_SUM_LINE", ns.FormatMoneyPlain(p.totalAhCopper or 0), ns.FormatMoneyPlain(p.totalVendorCopper or 0)) .. missTxt)
                row:Show()
            elseif item.rowType == "PROFS_MAT" then
                local m = item.mat or {}
                if row.bg and (m.buyQty or 0) == 0 then
                    row.bg:SetColorTexture(0.10, 0.22, 0.14, 0.58)
                end
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha((m.buyQty or 0) > 0 and 1.0 or 0.72)
                if (m.buyQty or 0) == 0 then
                    row.badge:SetText("|cff44ee66" .. ns.L("PROFS_BADGE_HAVE") .. "|r")
                    row.iconBorder:SetColorTexture(0.25, 0.90, 0.42, 0.95)
                elseif m.isVendor then
                    row.badge:SetText("|cff88ee88" .. ns.L("PROFS_BADGE_NPC") .. "|r")
                    row.iconBorder:SetColorTexture(0.35, 0.85, 0.48, 0.85)
                else
                    row.badge:SetText("|cff55ccff" .. ns.L("PROFS_BADGE_AH") .. "|r")
                    row.iconBorder:SetColorTexture(0.30, 0.78, 1.00, 0.90)
                end
                row.icon:SetTexture(item.icon or ns.ICON_FALLBACK)
                local buyStr = ((m.buyQty or 0) > 0)
                    and string.format("|cffffd700x%d|r", m.buyQty)
                    or ("|cff44ee66" .. ns.L("PROFS_READY_OK") .. "|r")
                row.title:SetText(string.format("|cff%s%s|r  %s", item.hex or "ffffff", item.name or "?", buyStr))
                if (m.buyQty or 0) == 0 then
                    row.price:SetText("|cff44ee660|r")
                elseif m.hasPrice then
                    row.price:SetText(ns.FormatMoney(m.lineCopper or 0))
                else
                    row.price:SetText("|cffff8844" .. ns.L("PROFS_NO_AH_SHORT") .. "|r")
                end
                local unitTxt = m.hasPrice and ns.FormatMoneyPlain(m.unitCopper or 0) or ns.L("PROFS_NO_AH_SHORT")
                row.reason:SetTextColor(0.80, 0.84, 0.90)
                row.reason:SetText(ns.L("PROFS_MAT_ROW_FMT", m.needQty or 0, m.haveQty or 0, m.buyQty or 0, unitTxt))
                row:Show()
            elseif item.rowType == "PROFS_STEP" then
                local st = item.step or {}
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(1.0)
                local rng = st.isRod and string.format("%d", st.s or 1) or string.format("%d-%d", st.s or 1, st.e or 300)
                row.badge:SetText("|cffffd700" .. rng .. "|r")
                row.icon:SetTexture((item.plan and item.plan.meta and item.plan.meta.icon) or ns.ICON_FALLBACK)
                row.iconBorder:SetColorTexture(st.isRod and 0.95 or 0.35, st.isRod and 0.72 or 0.78, st.isRod and 0.25 or 1.0, 0.95)
                row.title:SetText(string.format("|cffffe288%s|r  |cff88ee88(~%dx)|r", st.name or "?", st.crafts or 1))
                local srcFull = st.src or ""
                local srcTag = srcFull
                if st.isRod or srcFull == "Нужен в сумках" or srcFull == "Потрібен у сумках" or srcFull == "Keep in bags" then
                    srcTag = "|cffffcc44" .. ns.L("PROFS_SRC_IN_BAGS") .. "|r"
                elseif srcFull == "Тренер" or srcFull == "Trainer" then
                    srcTag = "|cff9e9588" .. srcFull .. "|r"
                else
                    local head = srcFull:match("^([^,:]+)") or srcFull
                    if head:find("^Manual") then head = "Manual" end
                    if #head > 14 then head = srcFull:match("^(%S+)") or head end
                    srcTag = "|cffffb347" .. head .. "|r"
                end
                row.price:SetText(srcTag)
                local parts = {}
                for _, sm in ipairs(st.mats or {}) do
                    table.insert(parts, string.format("%s x%d", sm.name or "?", sm.tot or 0))
                end
                local matLine = table.concat(parts, "  •  ")
                row.reason:SetTextColor(0.75, 0.88, 0.98)
                row.reason:SetText(matLine)
                row:Show()
            elseif item.rowType == "BIS_SLOT" then
                local bisPhase = (ns.GetSavedBisPhase and ns.GetSavedBisPhase()) or "P0"
                if row.bg then
                    if item.topOwnedState then
                        row.bg:SetColorTexture(0.11, 0.23, 0.14, 0.78)
                    elseif bisPhase == "P1" then
                        row.bg:SetColorTexture(0.18, 0.11, 0.25, 0.80)
                    else
                        row.bg:SetColorTexture(0.22, 0.18, 0.11, 0.78)
                    end
                end
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(1.0)
                local hdrCol = (bisPhase == "P1") and "|cffd6a6ff" or "|cffffd700"
                row.badge:SetText((item.isCollapsed and "|cff88ccff[+]|r " or (hdrCol .. "[-]|r ")) .. string.format("|cffb8a990(%d)|r", item.totalAlts or 0))
                row.icon:SetTexture(item.topIcon or ns.ICON_FALLBACK)
                if item.topOwnedState then
                    row.iconBorder:SetColorTexture(0.25, 0.90, 0.42, 0.95)
                elseif bisPhase == "P1" then
                    row.iconBorder:SetColorTexture(0.68, 0.42, 0.96, 0.92)
                else
                    row.iconBorder:SetColorTexture(0.72, 0.56, 0.24, 0.90)
                end
                row.title:SetText(string.format("%s%s|r  |cffcfc3ad-|r |cff%s%s|r", hdrCol, item.slotLabel or "?", item.topHex or "ffffff", item.topName or "?"))
                if item.topOwnedState then
                    local okKey = (item.topOwnedState == "EQUIPPED" and "BIS_OWN_EQUIPPED") or (item.topOwnedState == "BAG" and "BIS_OWN_BAG") or "BIS_OWN_BANK"
                    row.price:SetText("|cff44ee66" .. ns.L(okKey) .. "|r")
                elseif item.anyOwnedState then
                    row.price:SetText("|cff88ccff" .. ns.L("BIS_OWN_ALT") .. "|r")
                else
                    row.price:SetText("")
                end
                row.reason:SetTextColor(0.80, 0.76, 0.66)
                row.reason:SetText(ns.L("BIS_SLOT_HDR_HINT", item.shownAlts or 0, item.totalAlts or 0))
                row:Show()
            elseif item.rowType == "BIS_ITEM" then
                if row.bg then
                    if item.owned == "EQUIPPED" then
                        row.bg:SetColorTexture(0.10, 0.23, 0.14, 0.62)
                    elseif item.owned == "BAG" or item.owned == "BANK" then
                        row.bg:SetColorTexture(0.10, 0.19, 0.25, 0.62)
                    end
                end
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(item.isBis and 1.0 or 0.90)
                if item.isBis then
                    row.badge:SetText("|cff44ee66" .. ns.L("BIS_BADGE_BIS") .. "|r")
                else
                    row.badge:SetText("|cff88bbdd" .. ns.L("BIS_BADGE_ALT", math.max(1, (item.rank or 2) - 1)) .. "|r")
                end
                row.icon:SetTexture(item.icon or ns.ICON_FALLBACK)
                if item.owned == "EQUIPPED" then
                    row.iconBorder:SetColorTexture(0.25, 0.92, 0.42, 1.0)
                elseif item.owned == "BAG" then
                    row.iconBorder:SetColorTexture(0.30, 0.80, 1.00, 0.95)
                elseif item.owned == "BANK" then
                    row.iconBorder:SetColorTexture(1.00, 0.78, 0.24, 0.95)
                else
                    row.iconBorder:SetColorTexture(0.45, 0.36, 0.22, 0.85)
                end
                item.flbGain = nil
                item.flbGainLater = nil
                local flbBadge = nil
                if item.isPlayerClass and item.owned ~= "EQUIPPED" and item.owned ~= "BAG"
                    and ns.IsFLBAvailable and ns.IsFLBAvailable(4) and ns.GetFLBGain and ns.FindFLBLineForSpec then
                    local flbLine = ns.FindFLBLineForSpec(item.specKey, item.classFile, true)
                    if flbLine then
                        local gain, _, isLater = ns.GetFLBGain(item.link or item.id, flbLine, true)
                        local minGain = (ns.GetFLBUpgradeThreshold and ns.GetFLBUpgradeThreshold()) or 0.05
                        if type(gain) == "number" and gain >= minGain then
                            item.flbGain = gain
                            item.flbGainLater = isLater and true or false
                            flbBadge = string.format("+%.1f FLB", gain)
                        end
                    end
                end
                local indent = item.isBis and "" or "  "
                local tags = ""
                if item.easy then tags = tags .. " |cff44ee66" .. ns.L("BIS_TAG_EASY") .. "|r" end
                if item.rare then tags = tags .. " |cffff8844" .. ns.L("BIS_TAG_RARE") .. "|r" end
                if item.unconf then tags = tags .. " |cff999999" .. ns.L("BIS_TAG_UNCONF") .. "|r" end
                if item.owned == "BANK" and flbBadge then
                    tags = tags .. " |cff44ee66(" .. flbBadge .. ")|r"
                end
                row.title:SetText(string.format("%s|cff%s%s|r%s", indent, item.hex or "ffffff", item.name or "?", tags))
                if item.owned == "EQUIPPED" then
                    row.price:SetText("|cff44ee66" .. ns.L("BIS_OWN_EQUIPPED") .. "|r")
                elseif item.owned == "BAG" then
                    row.price:SetText("|cff55ccff" .. ns.L("BIS_OWN_BAG") .. "|r")
                elseif item.owned == "BANK" then
                    row.price:SetText("|cffffcc44" .. ns.L("BIS_OWN_BANK") .. "|r")
                elseif flbBadge then
                    row.price:SetText("|cff44ee66" .. flbBadge .. "|r")
                else
                    row.price:SetText("")
                end
                local sc = item.srcCol or { 0.76, 0.88, 0.98 }
                row.reason:SetTextColor(sc[1], sc[2], sc[3])
                row.reason:SetText(indent .. (item.src or ""))
                row:Show()
            elseif item.rowType == "ROUTE_SEP" then
                if row.bg then row.bg:SetColorTexture(0.18, 0.14, 0.26, 0.78) end
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(1.0)
                row.badge:SetText(ns.L("ROUTE_BADGE_OTHER"))
                row.iconBorder:SetColorTexture(0.55, 0.38, 0.85, 0.90)
                row.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
                row.title:SetText("|cffdcb8ff" .. (item.title or ns.L("ROUTE_OTHER_CONT_HDR")) .. "|r")
                row.price:SetText("")
                row.reason:SetTextColor(0.80, 0.75, 0.94)
                row.reason:SetText(item.hearthStr or "")
                row:Show()
            elseif item.rowType == "ROUTE_LOC" then
                if row.bg then
                    if item.isHere then
                        row.bg:SetColorTexture(0.12, 0.24, 0.16, 0.72)
                    else
                        row.bg:SetColorTexture(0.24, 0.19, 0.10, 0.72)
                    end
                end
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(1.0)
                if item.isHere then
                    row.badge:SetText(ns.L("ROUTE_BADGE_HERE"))
                    row.iconBorder:SetColorTexture(0.25, 0.90, 0.42, 1.0)
                    row.icon:SetTexture("Interface\\Icons\\INV_Misc_Compass_01")
                elseif item.fpStatus == "MISSING" then
                    row.badge:SetText(ns.L("ROUTE_BADGE_FP_MISS"))
                    row.iconBorder:SetColorTexture(1.00, 0.65, 0.18, 1.0)
                    row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                elseif item.fpStatus == "KNOWN" then
                    row.badge:SetText(ns.L("ROUTE_BADGE_FP_OK"))
                    row.iconBorder:SetColorTexture(0.30, 0.78, 1.00, 1.0)
                    row.icon:SetTexture("Interface\\Icons\\Ability_Mount_Gryphon_01")
                elseif not item.sameCont then
                    row.badge:SetText(ns.L("ROUTE_BADGE_OTHER"))
                    row.iconBorder:SetColorTexture(0.72, 0.48, 0.98, 0.95)
                    row.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
                else
                    row.badge:SetText(ns.L("ROUTE_BADGE_HERE"))
                    row.iconBorder:SetColorTexture(0.55, 0.78, 0.95, 0.90)
                    row.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
                end
                local locTitle = ns.L("ROUTE_LOC_TITLE_FMT", item.zoneName or "?", item.questCnt or 0)
                row.title:SetText(string.format("|cffffd700%d. %s|r", item.orderIdx or 1, locTitle))

                local tr = item.travel or {}
                local chainOn = (settings.routeChainMode == true)
                local secs = (chainOn and item.chainSecs) or tr.secs
                local timeStr = item.isHere and ns.L("ROUTE_TIME_LESS1") or FormatRouteTime(secs)
                local timeCol = item.isHere and "44ee66" or ((item.fpStatus == "MISSING") and "ffaa33" or "88ddff")
                row.price:SetText(string.format("|cff%s%s|r", timeCol, timeStr))

                local via = (chainOn and item.chainFrom and item.chainVia)
                    and (ns.L("ROUTE_CHAIN_FROM", item.chainFrom) .. item.chainVia)
                    or (tr.viaText or "")
                local fpPart
                if item.fpStatus == "KNOWN" and item.fpName then
                    fpPart = ns.L("ROUTE_FP_KNOWN_INFO", item.fpName)
                elseif item.fpStatus == "MISSING" and item.fpName then
                    fpPart = ns.L("ROUTE_FP_MISS_INFO", item.fpName)
                else
                    fpPart = ns.L("ROUTE_FP_NONE_INFO")
                end
                if item.fpStatus == "MISSING" then
                    row.reason:SetTextColor(1.0, 0.72, 0.28)
                    row.reason:SetText((via ~= "") and (fpPart .. "  |  " .. via) or fpPart)
                elseif item.isHere then
                    row.reason:SetTextColor(0.55, 0.92, 0.62)
                    row.reason:SetText((via ~= "") and via or fpPart)
                else
                    row.reason:SetTextColor(0.76, 0.88, 0.98)
                    row.reason:SetText((via ~= "" and fpPart ~= "") and (via .. "  |  " .. fpPart) or (via ~= "" and via or fpPart))
                end
                row:Show()
            elseif item.rowType == "ROUTE_QUEST" then
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(item.isComplete and 1.0 or 0.86)
                local cat = item.routeCat
                local catTag = ""
                if cat == "WRIT" then
                    catTag = ns.L("ROUTE_TAG_WRIT") .. " "
                elseif cat == "WEEKLY" then
                    catTag = ns.L("ROUTE_TAG_WEEKLY") .. " "
                elseif cat == "DAILY" then
                    catTag = ns.L("ROUTE_TAG_DAILY") .. " "
                elseif cat == "DUNGEON" and (not item.isDungeonTurnIn) then
                    catTag = ns.L("ROUTE_TAG_DUNGEON") .. " "
                end

                if item.isDungeonTurnIn then
                    row.badge:SetText(ns.L("ROUTE_BADGE_DUNGEON"))
                elseif item.isComplete then
                    row.badge:SetText(ns.L("ROUTE_BADGE_READY"))
                else
                    row.badge:SetText(ns.L("ROUTE_BADGE_ACTIVE"))
                end

                if cat == "WRIT" then
                    row.iconBorder:SetColorTexture(1.0, 0.82, 0.16, 0.98)
                    row.icon:SetTexture("Interface\\Icons\\INV_Scroll_03")
                elseif cat == "WEEKLY" then
                    row.iconBorder:SetColorTexture(0.84, 0.44, 1.0, 0.98)
                    row.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_02")
                elseif cat == "DAILY" then
                    row.iconBorder:SetColorTexture(0.22, 0.82, 1.0, 0.95)
                    row.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
                elseif item.isDungeonTurnIn or cat == "DUNGEON" then
                    row.iconBorder:SetColorTexture(1.0, 0.55, 0.22, 0.95)
                    row.icon:SetTexture("Interface\\Icons\\INV_Misc_Key_03")
                elseif item.isComplete then
                    row.iconBorder:SetColorTexture(0.28, 0.90, 0.42, 0.95)
                    row.icon:SetTexture("Interface\\Icons\\INV_Letter_15")
                else
                    row.iconBorder:SetColorTexture(0.35, 0.76, 1.0, 0.90)
                    row.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
                end

                local tHex = item.isDungeonTurnIn and "ffb066"
                    or (item.isComplete and "88ee88" or (cat == "WRIT" and "ffe484" or (cat == "WEEKLY" and "e4b8ff" or "9ad4ff")))
                row.title:SetText(string.format("  %s|cff%s%s|r", catTag, tHex, item.title or "?"))

                if item.directYards and item.directYards > 0 and item.directYards < 900000 then
                    row.price:SetText(string.format("|cffcfc3ad~%d %s|r", math.floor(item.directYards + 0.5), ns.L("ROUTE_UNIT_YDS")))
                elseif item.x and item.y and (item.x > 0 or item.y > 0) then
                    row.price:SetText(string.format("|cffe0d4bc[%.1f, %.1f]|r", item.x, item.y))
                else
                    row.price:SetText("")
                end

                local px, py = item.x or 0, item.y or 0
                local destLabel = item.dungName or item.npcName or item.zoneName or ("#" .. tostring(item.id or 0))
                if item.isDungeonTurnIn then
                    row.reason:SetTextColor(1.0, 0.68, 0.35)
                    row.reason:SetText("  " .. ns.L("ROUTE_DUNGEON_TURNIN", destLabel, px, py))
                elseif item.isComplete then
                    row.reason:SetTextColor(0.68, 0.92, 0.72)
                    row.reason:SetText("  " .. ns.L("ROUTE_NPC_TURNIN", destLabel, px, py))
                else
                    row.reason:SetTextColor(0.68, 0.84, 0.98)
                    local line = ns.L("ROUTE_OBJECTIVE_SPOT", destLabel, px, py)
                    if item.endNpcName then
                        local ez = (item.endZoneName and item.endZoneName ~= item.zoneName) and (" (" .. item.endZoneName .. ")") or ""
                        line = line .. " -> " .. item.endNpcName .. ez
                    end
                    row.reason:SetText("  " .. line)
                end
                row:Show()
            elseif item.rowType == "BUILD_SUMMARY" then
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(1.0)
                local rc = item.roleColor or { 1, 0.85, 0.35 }
                row.badge:SetText(string.format("|cff%02x%02x%02x[%s]|r", math.floor(rc[1]*255), math.floor(rc[2]*255), math.floor(rc[3]*255), item.role or "?"))
                row.icon:SetTexture((item.buildObj and ns.GetBuildIcon and ns.GetBuildIcon(item.buildObj)) or "Interface\\Icons\\INV_Misc_Book_11")
                row.iconBorder:SetColorTexture(rc[1], rc[2], rc[3], 0.95)
                row.title:SetText(string.format("|cffffd700%s|r", item.titleText or "?"))
                if item.isPlayer then
                    row.price:SetText(string.format("|cff88ee88%d/%d|r", item.matched or 0, item.total or 51))
                else
                    row.price:SetText("|cff88ccff" .. ns.L("TALENT_PTS_SHORT", item.total or 51) .. "|r")
                end
                row.reason:SetTextColor(0.92, 0.88, 0.76)
                row.reason:SetText(item.reason or "")
                row:Show()
            elseif item.rowType == "BUILD_STEP" then
                row.cb:SetShown(false)
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row:SetAlpha(item.done and 0.65 or 1.0)
                local spTex = (ns.GetSpellIconTexture and ns.GetSpellIconTexture(item.spellID)) or ns.ICON_FALLBACK
                row.icon:SetTexture(spTex)
                row.badge:SetText("|cffb8a990" .. ns.L("TALENT_LVL_SHORT", item.lvl or "?") .. "|r")
                if item.isNext then
                    row.iconBorder:SetColorTexture(1.00, 0.82, 0.12, 1.0)
                    row.title:SetText(string.format("|cffffd700#%d  %s|r", item.idx or 0, item.name or "?"))
                    row.price:SetText(string.format("|cffffd700%d/%d >>|r", item.cur or 0, item.target or 1))
                    row.reason:SetTextColor(1.0, 0.88, 0.45)
                    row.reason:SetText(ns.L("TALENT_STEP_NEXT_TIP"))
                elseif item.done then
                    row.iconBorder:SetColorTexture(0.22, 0.88, 0.34, 0.90)
                    row.title:SetText(string.format("|cff88ee88#%d  %s|r", item.idx or 0, item.name or "?"))
                    row.price:SetText(string.format("|cff44ee66%d/%d|r |TInterface\\RaidFrame\\ReadyCheck-Ready:11:11|t", item.cur or 0, item.target or 1))
                    row.reason:SetTextColor(0.55, 0.85, 0.60)
                    row.reason:SetText(ns.L("TALENT_STEP_DONE_TIP"))
                else
                    row.iconBorder:SetColorTexture(0.28, 0.78, 1.00, 0.85)
                    row.title:SetText(string.format("|cffd8ecff#%d  %s|r", item.idx or 0, item.name or "?"))
                    if item.isPlayer then
                        row.price:SetText(string.format("|cff9ad4ff%d/%d|r", item.cur or 0, item.target or 1))
                    else
                        row.price:SetText(string.format("|cff9ad4ff0/%d|r", item.target or 1))
                    end
                    row.reason:SetTextColor(0.68, 0.82, 0.92)
                    row.reason:SetText(ns.L("TALENT_STEP_TREE_FMT", item.tree or 1, item.target or 1))
                end
                row:Show()
            elseif item.rowType == "BAR" then
                local checked = IsRowChecked(item)
                row.cb:SetShown(item.status == "FORGOT")
                if row.foodCornerBg then row.foodCornerBg:Hide() end
                if row.foodCorner then row.foodCorner:Hide() end
                if row.questCornerBg then row.questCornerBg:Hide() end
                if row.questCorner then row.questCorner:Hide() end
                row.cb:SetChecked(checked)
                row:SetAlpha((item.status == "FORGOT" and checked) and 1.0 or (item.isMacro and 0.92 or (checked and 1.0 or 0.55)))
                if row.barIgnBtn then
                    if item.status == "FORGOT" or item.status == "MACRO" then
                        row.barIgnBtn:SetText(ns.L("BTN_BAR_MARK_DOWNRANK"))
                        row.barIgnBtn:Show()
                        row.reason:SetPoint("RIGHT", row, "RIGHT", -78, 0)
                    elseif item.status == "IGNORED" then
                        row.barIgnBtn:SetText(ns.L("BTN_BAR_UNIGNORE"))
                        row.barIgnBtn:Show()
                        row.reason:SetPoint("RIGHT", row, "RIGHT", -78, 0)
                    end
                end

                row.badge:SetText(item.isMacro and ns.L("BAR_BADGE_MACRO") or ("|cff00ccff[" .. (item.barName or "?") .. "]|r"))
                row.icon:SetTexture(item.icon or ns.ICON_FALLBACK)
                if item.status == "FORGOT" then
                    row.iconBorder:SetColorTexture(1.0, 0.28, 0.10, 1.0)
                    row.title:SetText(string.format("|cffffd700%s|r  |cff999999#%d|r", item.name or "?", item.slotInBar or 0))
                    row.reason:SetTextColor(1.0, 0.62, 0.42)
                elseif item.status == "MACRO" then
                    row.iconBorder:SetColorTexture(0.78, 0.45, 1.0, 1.0)
                    row.title:SetText(string.format("|cffdcb8ff%s|r  |cff999999#%d|r", item.name or "?", item.slotInBar or 0))
                    row.reason:SetTextColor(0.84, 0.68, 1.0)
                elseif item.status == "IGNORED" then
                    row.iconBorder:SetColorTexture(0.45, 0.45, 0.45, 0.85)
                    row.title:SetText(string.format("|cffaaaaaa%s|r  |cff888888#%d|r", item.name or "?", item.slotInBar or 0))
                    row.reason:SetTextColor(0.65, 0.65, 0.65)
                else
                    row.iconBorder:SetColorTexture(0.35, 0.72, 1.0, 0.90)
                    row.title:SetText(string.format("|cff9ad4ff%s|r  |cff888888#%d|r", item.name or "?", item.slotInBar or 0))
                    row.reason:SetTextColor(0.65, 0.85, 1.0)
                end
                row.price:SetText("|cff88ee88" .. ns.L("BAR_RANK_ARROW", item.currentRank or 0, item.maxRank or 0) .. "|r")
                row.reason:SetText(item.reason or "")
                row:Show()
            else
                local checked = IsRowChecked(item)
                row.cb:SetShown(true)
                row.cb:SetChecked(checked)
                row:SetAlpha(checked and 1.0 or 0.45)

                if item.loc == "BAG" then
                    row.badge:SetText(ns.L("BADGE_BAG"))
                elseif item.isCached then
                    row.badge:SetText(ns.L("BADGE_BANK_CACHE"))
                else
                    row.badge:SetText(ns.L("BADGE_BANK"))
                end
                row.icon:SetTexture(item.icon or ns.ICON_FALLBACK)

                -- Color icon border by skill-up probability if active leveling mat, else item quality
                local diffCol = (item.skillDiff and item.skillDiff > 0) and ns.DIFF_COLORS and ns.DIFF_COLORS[item.skillDiff]
                local hex = "ffffff"
                local qCol = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.quality]
                if qCol then
                    hex = qCol.hex:gsub("^|cff", "")
                end
                local qTailCol = (item.questTier and item.questTier > 0) and ns.QUEST_TAIL_COLORS and ns.QUEST_TAIL_COLORS[item.questTier]
                if diffCol then
                    row.iconBorder:SetColorTexture(diffCol[1], diffCol[2], diffCol[3], 1.0)
                elseif qTailCol then
                    row.iconBorder:SetColorTexture(qTailCol[1], qTailCol[2], qTailCol[3], 0.95)
                elseif qCol then
                    row.iconBorder:SetColorTexture(qCol.r or 0.6, qCol.g or 0.6, qCol.b or 0.6, 0.9)
                else
                    row.iconBorder:SetColorTexture(0.45, 0.36, 0.22, 0.9)
                end

                local showFood = (settings.showBagOverlays ~= false) and (settings.showFoodMarkers ~= false)
                local foodEval = showFood and item.id and ns.EvaluateFoodForPlayer and ns.EvaluateFoodForPlayer(item.id)
                local fCol = foodEval and foodEval.tier and foodEval.tier > (ns.FOOD_TIER and ns.FOOD_TIER.NONE or 0)
                    and ns.FOOD_TIER_COLORS and ns.FOOD_TIER_COLORS[foodEval.tier]
                if fCol and row.foodCornerBg and row.foodCorner then
                    local mPt = (settings.markerCorner == "TOPLEFT") and "TOPLEFT" or "TOPRIGHT"
                    if row.foodCornerBg._pt ~= mPt then
                        row.foodCornerBg:ClearAllPoints()
                        row.foodCornerBg:SetPoint(mPt, row.icon, mPt, 0, 0)
                        row.foodCornerBg._pt = mPt
                    end
                    row.foodCorner:SetColorTexture(fCol[1], fCol[2], fCol[3], fCol[4] or 1.0)
                    row.foodCornerBg:Show()
                    row.foodCorner:Show()
                else
                    if row.foodCornerBg then row.foodCornerBg:Hide() end
                    if row.foodCorner then row.foodCorner:Hide() end
                end

                if qTailCol and row.questCornerBg and row.questCorner then
                    row.questCorner:SetColorTexture(qTailCol[1], qTailCol[2], qTailCol[3], qTailCol[4] or 1.0)
                    row.questCornerBg:Show()
                    row.questCorner:Show()
                else
                    if row.questCornerBg then row.questCornerBg:Hide() end
                    if row.questCorner then row.questCorner:Hide() end
                end

                local ovrTag = item.isOverride and " |cffffd700[*]|r" or ""
                row.title:SetText(string.format("|cff%s%s|r |cfff0e0c0x%d|r%s", hex, item.name or "?", item.count or 1, ovrTag))
                row.price:SetText(ns.FormatMoney(item.displayCopper or 0))

                if item.isOverride then
                    row.reason:SetTextColor(1.0, 0.85, 0.28)
                elseif item.isBook then
                    row.reason:SetTextColor(1.0, 0.80, 0.32)
                elseif item.bucket == "TAILS" then
                    if item.questTier == (ns.QUEST_TAIL_TIER and ns.QUEST_TAIL_TIER.TAIL or 2) then
                        row.reason:SetTextColor(1.0, 0.45, 0.38)
                    else
                        row.reason:SetTextColor(1.0, 0.84, 0.34)
                    end
                elseif item.bucket == "AUCTION" then
                    row.reason:SetTextColor(0.55, 0.85, 1.0)
                elseif item.bucket == "VENDOR" then
                    row.reason:SetTextColor(0.95, 0.58, 0.45)
                else
                    row.reason:SetTextColor(0.75, 0.88, 0.72)
                end
                row.reason:SetText(item.reason or "")
                row:Show()
            end
        end
        mainFrame.scrollChild:SetHeight(math.max(ROW_H, #list * ROW_H))
    end

    if mainFrame.refreshScroll then
        mainFrame.refreshScroll()
    end

    if isSettings then
        local curLang = string.upper(ns.GetLang and ns.GetLang() or "uk")
        local curFont = settings.uiFont or "noto"
        local curCursor = settings.cursorTooltip or "RIGHT"
        mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("FOOTER_SETTINGS",
            curLang, curFont, curCursor,
            ns.FormatMoneyPlain(settings.ahMinProfitCopper or 500)) .. "|r")
    elseif isFaq then
        if not mainFrame.faqPane then
            mainFrame.summaryText:SetText("|cffffaa33" .. ns.L("EMPTY_BIS_RELAUNCH") .. "|r")
        else
            mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("FOOTER_FAQ", ns.VERSION or "5.2.3") .. "|r")
        end
    elseif isLockouts then
        local st = lockoutsStats or {}
        if (settings.lockoutsView == "DUNGEONS") then
            mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("FOOTER_LOCKOUTS_REALS",
                st.charCount or 0, st.realsToday or 0, st.curRealsOwned or 0) .. "|r")
        else
            mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("FOOTER_LOCKOUTS",
                st.charCount or 0, st.activeRaids or 0, st.readyProfs or 0, st.weeklyDone or 0) .. "|r")
        end
    elseif isProfs then
        if settings.profSubTab == "CRATES" then
            local sel = cratesReport and cratesReport.selected
            if sel and sel.hasFullPrice then
                mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("FOOTER_CRATES",
                    sel.name or "?", sel.cratesNeeded or 1, sel.planFavor or 0, ns.FormatMoneyPlain(sel.planCopper or 0)) .. "|r")
            elseif sel then
                mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("CRATES_NO_AUC_SCAN") .. "|r")
            else
                mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("EMPTY_CRATES_OWNED") .. "|r")
            end
        elseif not (profPlan and ns.EvaluateProfLevelingPlan) then
            mainFrame.summaryText:SetText("|cffffaa33" .. ns.L("EMPTY_BIS_RELAUNCH") .. "|r")
        else
            local missTag = (profPlan.missingPriceCount and profPlan.missingPriceCount > 0)
                and (" |cffff8844" .. ns.L("PROFS_MISS_SHORT", profPlan.missingPriceCount) .. "|r") or ""
            mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("FOOTER_PROFS", profPlan.title or "?", profPlan.fromSkill or 1, profPlan.toSkill or 300, ns.FormatMoneyPlain(profPlan.totalAhCopper or 0), ns.FormatMoneyPlain(profPlan.totalVendorCopper or 0)) .. "|r" .. missTag)
        end
    elseif isBis then
        if not (bisStats and bisStats.specKey and ns.GetBisSpecTitle) then
            mainFrame.summaryText:SetText("|cffffaa33" .. ns.L("EMPTY_BIS_RELAUNCH") .. "|r")
        else
            local spTitle = ns.GetBisSpecTitle(bisStats.specKey)
            local clsTitle = (bisStats.classFile and ns.GetClassDisplayName and ns.GetClassDisplayName(bisStats.classFile)) or bisStats.classFile or ""
            mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("FOOTER_BIS", clsTitle, spTitle, bisStats.bisOwnedSlots or 0, bisStats.totalSlots or 16, bisStats.altOwnedSlots or 0) .. "|r")
        end
    elseif isRoute then
        local lc = (routeStats and routeStats.locCount) or 0
        local sq = (routeStats and routeStats.shownQuests) or 0
        local rt = (routeStats and routeStats.readyTotal) or 0
        local mfp = (routeStats and routeStats.missingZoneFP) or 0
        local txt = "|cffe0d4bc" .. ns.L("FOOTER_ROUTE", lc, sq, rt) .. "|r"
        if mfp > 0 then
            txt = txt .. "|cffffaa33" .. ns.L("FOOTER_ROUTE_MISS_FP", mfp) .. "|r"
        end
        mainFrame.summaryText:SetText(txt)
    elseif isBuilds then
        if buildEval and buildEval.isPlayer then
            mainFrame.summaryText:SetText(string.format("|cffe0d4bc%s|r|cff88ee88%d/%d|r  |cffb8a990(%s %d)|r",
                ns.L("FOOTER_BUILDS"), buildEval.matchedPts or 0, buildEval.totalTarget or 51,
                ns.L("FOOTER_BUILDS_FREE"), buildEval.unspentPts or 0))
        else
            mainFrame.summaryText:SetText("|cff88ccff" .. ns.L("FOOTER_BUILDS_PREVIEW", ns.GetClassDisplayName(buildEval and buildEval.classFile or "PRIEST")) .. "|r")
        end
    elseif isBars then
        local barForgot = ns.GetOutdatedBarCounts and ns.GetOutdatedBarCounts() or 0
        if barForgot > 0 then
            mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("FOOTER_BARS") .. "|r|cffff6633" .. tostring(barForgot) .. "|r")
        else
            mainFrame.summaryText:SetText("|cff66dd88" .. ns.L("FOOTER_BARS_NONE") .. "|r")
        end
    elseif activeTab == "TAILS" then
        local doneN, forgN = 0, 0
        local tailTier = ns.QUEST_TAIL_TIER and ns.QUEST_TAIL_TIER.TAIL or 2
        for _, it in ipairs(rawList) do
            if it.questTier == tailTier then
                doneN = doneN + 1
            else
                forgN = forgN + 1
            end
        end
        mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L("FOOTER_TAILS", #rawList, doneN, forgN) .. "|r")
    else
        -- Calculate selected total money for footer
        local selectedCopper = 0
        for _, it in ipairs(rawList) do
            if IsRowChecked(it) then
                selectedCopper = selectedCopper + (it.displayCopper or 0)
            end
        end
        local fKey = (activeTab == "VENDOR" and "FOOTER_VENDOR")
            or (activeTab == "AUCTION" and "FOOTER_AUCTION")
            or "FOOTER_KEEP"
        mainFrame.summaryText:SetText("|cffe0d4bc" .. ns.L(fKey) .. "|r" .. ns.FormatMoney(selectedCopper))
    end
end

local function CreateShellFrame()
    local okT, f = pcall(CreateFrame, "Frame", "MykolaMainFrame", UIParent, "ButtonFrameTemplate")
    if okT and f then
        f:SetSize(674, 712)
        f:SetPoint("CENTER", 0, 20)
        if f.SetTitle then f:SetTitle("Mykola Companion") end
        if f.SetPortraitToAsset then f:SetPortraitToAsset(ns.MINIMAP_ICON) end
        local port = (f.GetPortrait and f:GetPortrait()) or (f.PortraitContainer and f.PortraitContainer.portrait) or f.portrait
        if port then
            if port.SetTexture then port:SetTexture(ns.MINIMAP_ICON) end
            if port.SetTexCoord then port:SetTexCoord(0.05, 0.95, 0.05, 0.95) end
        end

        local inset = f.Inset
        if not inset then
            inset = CreateFrame("Frame", nil, f, "BackdropTemplate")
            f.Inset = inset
        end
        inset:ClearAllPoints()
        inset:SetPoint("TOPLEFT", f, "TOPLEFT", 13, -76)
        inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -13, 45)
        ns.ApplyForeverWash(f)

        local close = f.CloseButton or f.closeButton or (f.TitleContainer and f.TitleContainer.CloseButton)
        if not close then
            close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
            close:SetPoint("TOPRIGHT", -3, -3)
        end
        local topLvl = math.max(
            (f:GetFrameLevel() or 1),
            (f.NineSlice and f.NineSlice.GetFrameLevel and f.NineSlice:GetFrameLevel()) or 0,
            (f.TitleContainer and f.TitleContainer.GetFrameLevel and f.TitleContainer:GetFrameLevel()) or 0,
            (close.GetFrameLevel and close:GetFrameLevel()) or 0
        )
        close:SetFrameLevel(topLvl + 10)
        close:Show()
        close:SetScript("OnClick", function()
            HideOverrideMenu()
            f:Hide()
        end)

        if f.TitleContainer then
            f.TitleContainer:EnableMouse(true)
            f.TitleContainer:SetHitRectInsets(0, 28, 0, 0)
            f.TitleContainer:RegisterForDrag("LeftButton")
            f.TitleContainer:SetScript("OnDragStart", function() HideOverrideMenu() f:StartMoving() end)
            f.TitleContainer:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
        end
        return f, inset
    end

    f = CreateFrame("Frame", "MykolaMainFrame", UIParent, "BackdropTemplate")
    f:SetSize(674, 712)
    f:SetPoint("CENTER", 0, 20)
    f:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true,
        tileSize = 16,
        edgeSize = 14,
        insets   = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.11, 0.08, 0.06, 0.97)
    f:SetBackdropBorderColor(0.58, 0.44, 0.22, 0.95)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -8)
    title:SetTextColor(1, 0.84, 0.35)
    f.title = title

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
    close:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
    close:SetScript("OnClick", function() HideOverrideMenu() f:Hide() end)

    local inset = CreateFrame("Frame", nil, f, "BackdropTemplate")
    inset:SetPoint("TOPLEFT", f, "TOPLEFT", 13, -76)
    inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -13, 45)
    inset:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true,
        tileSize = 8,
        edgeSize = 10,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    inset:SetBackdropColor(0.08, 0.06, 0.05, 0.92)
    inset:SetBackdropBorderColor(0.45, 0.34, 0.18, 0.75)
    f.Inset = inset
    return f, inset
end

local function ShowDropdownItems(anchorBtn, items)
    if not buildsMenu then
        buildsMenu = CreateFrame("Frame", "MykolaBuildsTabMenu", UIParent, "BackdropTemplate")
        buildsMenu:SetFrameStrata("FULLSCREEN_DIALOG")
        buildsMenu:SetClampedToScreen(true)
        buildsMenu:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile     = true,
            tileSize = 8,
            edgeSize = 10,
            insets   = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        buildsMenu:SetBackdropColor(0.10, 0.08, 0.06, 0.97)
        buildsMenu:SetBackdropBorderColor(0.62, 0.48, 0.22, 0.95)
        buildsMenu.btns = {}
        if type(UISpecialFrames) == "table" then
            table.insert(UISpecialFrames, "MykolaBuildsTabMenu")
        end
    end
    if buildsMenu:IsShown() and buildsMenu._owner == anchorBtn then
        buildsMenu:Hide()
        return
    end
    buildsMenu._owner = anchorBtn
    for _, b in ipairs(buildsMenu.btns) do b:Hide() end
    local w = 296
    for idx, it in ipairs(items) do
        local btn = buildsMenu.btns[idx]
        if not btn then
            btn = CreateFrame("Button", nil, buildsMenu)
            btn:SetHeight(23)
            local hl = btn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(0.90, 0.72, 0.28, 0.20)
            local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            txt:SetPoint("LEFT", 6, 0)
            txt:SetPoint("RIGHT", -6, 0)
            txt:SetJustifyH("LEFT")
            txt:SetWordWrap(false)
            btn.txt = txt
            buildsMenu.btns[idx] = btn
        end
        if ns.ApplyFont then ns.ApplyFont(btn.txt, "BODY") end
        btn:SetWidth(w - 10)
        btn:SetPoint("TOPLEFT", buildsMenu, "TOPLEFT", 5, -5 - (idx - 1) * 24)
        btn.txt:SetText(it.label)
        btn:SetScript("OnClick", function()
            buildsMenu:Hide()
            if it.onSelect then it.onSelect() end
        end)
        btn:Show()
    end
    buildsMenu:SetSize(w, math.max(28, #items * 24 + 10))
    buildsMenu:ClearAllPoints()
    buildsMenu:SetPoint("TOPLEFT", anchorBtn, "BOTTOMLEFT", 0, -2)
    buildsMenu:Show()
end

function ns.ShowDropdownMenu(anchorBtn, items)
    ShowDropdownItems(anchorBtn, items)
end

local function CreateProfsControls(f, inset, SetBtnTooltip)
    f.inset = inset
    local subBar = CreateFrame("Frame", nil, inset)
    subBar:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -138)
    subBar:SetSize(632, 22)
    subBar:Hide()
    f.profsSubBar = subBar

    local bSubLvl = ns.CreateFlatButton(subBar, 148, 22, "DEFAULT")
    bSubLvl:SetPoint("LEFT", 0, 0)
    bSubLvl:SetScript("OnClick", function()
        ns.EnsureSettings().profSubTab = "LEVELING"
        ns.RefreshUI()
    end)
    f.btnProfSubLevel = bSubLvl

    local bSubCrates = ns.CreateFlatButton(subBar, 178, 22, "DEFAULT")
    bSubCrates:SetPoint("LEFT", bSubLvl, "RIGHT", 4, 0)
    bSubCrates:SetScript("OnClick", function()
        ns.EnsureSettings().profSubTab = "CRATES"
        ns.RefreshUI()
    end)
    f.btnProfSubCrates = bSubCrates

    local subHint = subBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subHint:SetPoint("LEFT", bSubCrates, "RIGHT", 8, 0)
    subHint:SetPoint("RIGHT", subBar, "RIGHT", -2, 0)
    subHint:SetJustifyH("RIGHT")
    subHint:SetWordWrap(false)
    f.profsSubHint = subHint

    local cratesBar = CreateFrame("Frame", nil, inset)
    cratesBar:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -164)
    cratesBar:SetSize(632, 22)
    cratesBar:Hide()
    f.cratesBar = cratesBar

    local bCAll = ns.CreateFlatButton(cratesBar, 74, 22, "DEFAULT")
    bCAll:SetPoint("LEFT", 0, 0)
    bCAll:SetScript("OnClick", function()
        ns.EnsureSettings().cratesFilter = "ALL"
        ns.RefreshUI()
    end)
    f.btnCrateAll = bCAll

    local bCBig = ns.CreateFlatButton(cratesBar, 114, 22, "DEFAULT")
    bCBig:SetPoint("LEFT", bCAll, "RIGHT", 4, 0)
    bCBig:SetScript("OnClick", function()
        ns.EnsureSettings().cratesFilter = "BIG"
        ns.RefreshUI()
    end)
    f.btnCrateBig = bCBig

    local bCOwn = ns.CreateFlatButton(cratesBar, 102, 22, "DEFAULT")
    bCOwn:SetPoint("LEFT", bCBig, "RIGHT", 4, 0)
    bCOwn:SetScript("OnClick", function()
        ns.EnsureSettings().cratesFilter = "OWNED"
        ns.RefreshUI()
    end)
    f.btnCrateOwned = bCOwn

    local bCTgt = ns.CreateFlatButton(cratesBar, 118, 22, "DEFAULT")
    bCTgt:SetPoint("LEFT", bCOwn, "RIGHT", 6, 0)
    bCTgt:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        local steps = { 240, 480, 1000, 0 }
        local cur = tonumber(s.cratesTargetFavor)
        if cur == nil then cur = 240 end
        local nxt = 240
        for i, v in ipairs(steps) do
            if v == cur then
                nxt = steps[(i % #steps) + 1]
                break
            end
        end
        s.cratesTargetFavor = nxt
        ns.RefreshUI()
    end)
    SetBtnTooltip(bCTgt, nil, "TIP_CRATES_TARGET")
    f.btnCrateTarget = bCTgt

    local cbCOwn = CreateFrame("CheckButton", "MykolaCbCratesOwned", cratesBar, "UICheckButtonTemplate")
    cbCOwn:SetSize(20, 20)
    cbCOwn:SetPoint("LEFT", bCTgt, "RIGHT", 6, 0)
    cbCOwn:SetHitRectInsets(0, -86, 0, 0)
    cbCOwn.text = cbCOwn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbCOwn.text:SetPoint("LEFT", cbCOwn, "RIGHT", 1, 0)
    cbCOwn:SetScript("OnClick", function(self)
        ns.EnsureSettings().cratesUseOwned = self:GetChecked() and true or false
        ns.RefreshUI()
    end)
    SetBtnTooltip(cbCOwn, nil, "TIP_PROFS_OWNED")
    f.cbCrateOwned = cbCOwn

    local profsBar = CreateFrame("Frame", nil, inset)
    profsBar:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -164)
    profsBar:SetSize(632, 22)
    profsBar:Hide()
    f.profsBar = profsBar

    local bPick = ns.CreateFlatButton(profsBar, 174, 22, "DEFAULT")
    bPick:SetPoint("LEFT", 0, 0)
    bPick:SetScript("OnClick", function(self)
        if not ns.GetSavedProfCalcKey then return end
        local curKey = ns.GetSavedProfCalcKey()
        local items = {}
        for _, p in ipairs(ns.PROF_CALC_LIST or {}) do
            local rk = ns.GetProfRank and ns.GetProfRank(p.line) or 0
            local rkStr = (rk and rk > 0) and string.format(" (%d/300)", rk) or " (1-300)"
            local mark = (p.key == curKey) and "|cff44ee66[+]|r " or "|cff777777[ ]|r "
            table.insert(items, {
                label = mark .. ns.GetProfCalcTitle(p) .. rkStr,
                onSelect = function()
                    ns.SetSavedProfCalcKey(p.key)
                    ns.RefreshUI()
                end,
            })
        end
        ShowDropdownItems(self, items)
    end)
    f.btnProfPick = bPick

    local bRange = ns.CreateFlatButton(profsBar, 116, 22, "DEFAULT")
    bRange:SetPoint("LEFT", bPick, "RIGHT", 4, 0)
    bRange:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.profCalcFromZero = not (s.profCalcFromZero == true)
        ns.RefreshUI()
    end)
    SetBtnTooltip(bRange, nil, "TIP_PROFS_RANGE")
    f.btnProfRange = bRange

    local bView = ns.CreateFlatButton(profsBar, 94, 22, "DEFAULT")
    bView:SetPoint("LEFT", bRange, "RIGHT", 4, 0)
    bView:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.profCalcView = (s.profCalcView == "STEPS") and "SHOP" or "STEPS"
        ns.RefreshUI()
    end)
    SetBtnTooltip(bView, nil, "TIP_PROFS_VIEW")
    f.btnProfView = bView

    local cbBuf = CreateFrame("CheckButton", "MykolaCbProfsBuffer", profsBar, "UICheckButtonTemplate")
    cbBuf:SetSize(20, 20)
    cbBuf:SetPoint("LEFT", bView, "RIGHT", 6, 0)
    cbBuf:SetHitRectInsets(0, -56, 0, 0)
    cbBuf.text = cbBuf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbBuf.text:SetPoint("LEFT", cbBuf, "RIGHT", 1, 0)
    cbBuf:SetScript("OnClick", function(self)
        ns.EnsureSettings().profCalcBuffer = self:GetChecked() and true or false
        ns.RefreshUI()
    end)
    SetBtnTooltip(cbBuf, nil, "TIP_PROFS_BUF")
    f.cbProfBuf = cbBuf

    local cbOwn = CreateFrame("CheckButton", "MykolaCbProfsOwned", profsBar, "UICheckButtonTemplate")
    cbOwn:SetSize(20, 20)
    cbOwn:SetPoint("LEFT", cbBuf.text, "RIGHT", 6, 0)
    cbOwn:SetHitRectInsets(0, -86, 0, 0)
    cbOwn.text = cbOwn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbOwn.text:SetPoint("LEFT", cbOwn, "RIGHT", 1, 0)
    cbOwn:SetScript("OnClick", function(self)
        ns.EnsureSettings().profCalcUseOwned = self:GetChecked() and true or false
        ns.RefreshUI()
    end)
    SetBtnTooltip(cbOwn, nil, "TIP_PROFS_OWNED")
    f.cbProfOwned = cbOwn

    local bCopy = ns.CreateFlatButton(inset, 312, 26, "BLUE")
    bCopy:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bCopy:SetScript("OnClick", function()
        HideOverrideMenu()
        if ns.EnsureSettings().profSubTab == "CRATES" then
            if ns.BuildWaylaidCrateShoppingText and ns.ShowCustomExportModal then
                local r = cratesReport or (ns.EvaluateAllWaylaidCrates and ns.EvaluateAllWaylaidCrates())
                local sel = r and r.selected
                local ttl = sel and string.format("%s x%d", sel.name or "?", sel.cratesNeeded or 1) or ns.L("PROFS_SUB_CRATES")
                ns.ShowCustomExportModal(ttl, ns.BuildWaylaidCrateShoppingText(r))
            end
        elseif ns.BuildProfShoppingText and ns.ShowCustomExportModal then
            local plan = profPlan or (ns.EvaluateProfLevelingPlan and ns.EvaluateProfLevelingPlan())
            local ttl = plan and string.format("%s (%d -> %d)", plan.title or "?", plan.fromSkill or 1, plan.toSkill or 300) or ns.L("TAB_PROFS")
            ns.ShowCustomExportModal(ttl, ns.BuildProfShoppingText(plan))
        end
    end)
    SetBtnTooltip(bCopy, nil, "TIP_PROFS_COPY")
    bCopy:Hide()
    f.btnProfsCopy = bCopy

    local bAuc = ns.CreateFlatButton(inset, 312, 26, "GREEN")
    bAuc:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bAuc:SetScript("OnClick", function()
        HideOverrideMenu()
        if ns.EnsureSettings().profSubTab == "CRATES" then
            if ns.ExportSelectedCrateToAuctionator then
                ns.ExportSelectedCrateToAuctionator(cratesReport)
            end
        elseif ns.ExportProfPlanToAuctionator then
            local plan = profPlan or (ns.EvaluateProfLevelingPlan and ns.EvaluateProfLevelingPlan())
            ns.ExportProfPlanToAuctionator(plan)
        end
    end)
    SetBtnTooltip(bAuc, nil, "TIP_PROFS_AUC")
    bAuc:Hide()
    f.btnProfsAuc = bAuc
end

function ns.CreateMainFrame()
    if mainFrame then return mainFrame end

    local rs = ns.EnsureSettings()
    if rs.rememberLastTab ~= false and RESTORABLE_TABS[rs.lastTab] then
        activeTab = rs.lastTab
        prevNonSettingsTab = rs.lastTab
        if activeTab == "LOCKOUTS" and RequestRaidInfo then pcall(RequestRaidInfo) end
    end

    local f, inset = CreateShellFrame()
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) HideOverrideMenu() self:StartMoving() end)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "MykolaMainFrame")
    end

    -- Header Info Lines (vertically centered 10px top / 10px bottom between title bar & Inset; right-aligned at -21px)
    local profText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    profText:SetPoint("TOPLEFT", f, "TOPLEFT", 68, -34)
    profText:SetPoint("RIGHT", f, "TOPRIGHT", -21, 0)
    profText:SetJustifyH("LEFT")
    profText:SetWordWrap(false)
    f.profText = profText

    local profHit = CreateFrame("Frame", nil, f)
    profHit:SetPoint("TOPLEFT", f, "TOPLEFT", 66, -32)
    profHit:SetPoint("TOPRIGHT", f, "TOPRIGHT", -21, -32)
    profHit:SetHeight(18)
    profHit:EnableMouse(true)
    profHit:SetScript("OnEnter", function(self)
        local lines = ns.GetProfTooltipLines and ns.GetProfTooltipLines()
        if not (lines and #lines > 0) then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText(ns.L("TIP_HEADER_PROFS_TITLE"), 1, 0.85, 0.25)
        for _, p in ipairs(lines) do
            GameTooltip:AddDoubleLine(p.name or "?", string.format("%d / %d", p.rank or 0, p.max or 0), 0.92, 0.88, 0.78, 0.55, 0.95, 0.65)
        end
        GameTooltip:Show()
    end)
    profHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local goldText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    goldText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -21, -54)
    goldText:SetJustifyH("RIGHT")
    goldText:SetWordWrap(false)
    f.goldText = goldText

    local stateText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stateText:SetPoint("TOPLEFT", f, "TOPLEFT", 68, -54)
    stateText:SetPoint("RIGHT", goldText, "LEFT", -10, 0)
    stateText:SetJustifyH("LEFT")
    stateText:SetWordWrap(false)
    f.stateText = stateText

    -- 2-Row Wide Illustrated Banner Cards inside Inset (152x58, 8px rhythm: Row 1 -8..-66, Row 2 -74..-132)
    f.tabs = {}
    local tabRows = {
        { "ITEMS", "TAILS", "PROFS", "LOCKOUTS" },
        { "ROUTE", "BARS",  "BUILDS", "BIS" },
    }
    for rIdx, rowKeys in ipairs(tabRows) do
        local yOff = (rIdx == 1) and -8 or -74
        for cIdx, k in ipairs(rowKeys) do
            local tb = CreateFrame("Button", nil, inset, "BackdropTemplate")
            tb:SetSize(152, 58)
            tb:SetPoint("TOPLEFT", inset, "TOPLEFT", 8 + (cIdx - 1) * 160, yOff)
            tb:SetBackdrop({
                bgFile   = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Buttons\\WHITE8X8",
                edgeSize = 1,
            })

            local art = tb:CreateTexture(nil, "ARTWORK", nil, 0)
            art:SetPoint("TOPLEFT", tb, "TOPLEFT", 1, -1)
            art:SetPoint("BOTTOMRIGHT", tb, "BOTTOMRIGHT", -1, 1)
            art:SetTexture(TAB_BANNERS[k] or ns.ICON_FALLBACK)
            art:SetTexCoord(0.0, 1.0, 0.05, 0.796)
            tb.art = art

            local hl = tb:CreateTexture(nil, "HIGHLIGHT")
            hl:SetPoint("TOPLEFT", 1, -1)
            hl:SetPoint("BOTTOMRIGHT", -1, 1)
            hl:SetColorTexture(1.0, 0.88, 0.50, 0.14)
            hl:SetBlendMode("ADD")

            local plaque = tb:CreateTexture(nil, "ARTWORK", nil, 1)
            plaque:SetPoint("BOTTOMLEFT", tb, "BOTTOMLEFT", 1, 1)
            plaque:SetPoint("BOTTOMRIGHT", tb, "BOTTOMRIGHT", -1, 1)
            plaque:SetHeight(19)
            plaque:SetColorTexture(0.05, 0.04, 0.03, 0.78)
            tb.plaque = plaque

            local plaqueTop = tb:CreateTexture(nil, "ARTWORK", nil, 2)
            plaqueTop:SetPoint("TOPLEFT", plaque, "TOPLEFT", 0, 0)
            plaqueTop:SetPoint("TOPRIGHT", plaque, "TOPRIGHT", 0, 0)
            plaqueTop:SetHeight(1)
            plaqueTop:SetColorTexture(0.42, 0.33, 0.20, 0.75)
            tb.plaqueTop = plaqueTop

            local tfs = tb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            tfs:SetPoint("LEFT", plaque, "LEFT", 4, 0)
            tfs:SetPoint("RIGHT", plaque, "RIGHT", -4, 0)
            tfs:SetJustifyH("CENTER")
            tfs:SetWordWrap(false)
            tfs:SetShadowOffset(1, -1)
            tfs:SetShadowColor(0, 0, 0, 0.95)
            if tb.SetFontString then tb:SetFontString(tfs) end
            tb:SetText(ns.L("TAB_" .. (k == "ITEMS" and "ITEMS_MENU" or k)) or k)
            if ns.ApplyFont then ns.ApplyFont(tfs, "SMALL") end
            ApplyTabCardVisual(tb, false)

            tb:SetScript("OnClick", function(self)
                if k == "ITEMS" then
                    if overrideMenu then overrideMenu:Hide() end
                    local vN = #(currentBuckets.VENDOR or {})
                    local aN = #(currentBuckets.AUCTION or {})
                    local kN = #(currentBuckets.KEEP or {})
                    local vMoney = (currentTotals and currentTotals.VENDOR and currentTotals.VENDOR > 0) and (" - " .. ns.FormatMoneyPlain(currentTotals.VENDOR)) or ""
                    local aMoney = (currentTotals and currentTotals.AUCTION and currentTotals.AUCTION > 0) and (" - " .. ns.FormatMoneyPlain(currentTotals.AUCTION)) or ""
                    ShowDropdownItems(self, {
                        {
                            label = ((activeTab == "VENDOR") and "|cff44ee66[+]|r " or "|cff777777[ ]|r ") .. string.format("%s (%d)%s", ns.L("TAB_VENDOR"), vN, vMoney),
                            onSelect = function() activeTab = "VENDOR"; prevNonSettingsTab = "VENDOR"; ns.SaveSnapshot("TAB_SWITCH"); ns.RefreshUI() end,
                        },
                        {
                            label = ((activeTab == "AUCTION") and "|cff44ee66[+]|r " or "|cff777777[ ]|r ") .. string.format("%s (%d)%s", ns.L("TAB_AUCTION"), aN, aMoney),
                            onSelect = function() activeTab = "AUCTION"; prevNonSettingsTab = "AUCTION"; ns.SaveSnapshot("TAB_SWITCH"); ns.RefreshUI() end,
                        },
                        {
                            label = ((activeTab == "KEEP") and "|cff44ee66[+]|r " or "|cff777777[ ]|r ") .. string.format("%s (%d)", ns.L("TAB_KEEP"), kN),
                            onSelect = function() activeTab = "KEEP"; prevNonSettingsTab = "KEEP"; ns.SaveSnapshot("TAB_SWITCH"); ns.RefreshUI() end,
                        },
                    })
                    return
                end
                HideOverrideMenu()
                activeTab = k
                prevNonSettingsTab = k
                if k == "LOCKOUTS" and RequestRaidInfo then pcall(RequestRaidInfo) end
                ns.SaveSnapshot("TAB_SWITCH")
                ns.RefreshUI()
            end)
            f.tabs[k] = tb
        end
    end

    -- Select-All Checkbox + Search + Compact Toggles + Override Pill
    local cbAll = CreateFrame("CheckButton", "MykolaCbSelectAll", inset, "UICheckButtonTemplate")
    cbAll:SetSize(20, 20)
    cbAll:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -142)
    cbAll:SetScript("OnClick", function(self)
        local wantChecked = self:GetChecked() and true or false
        for _, it in ipairs(f.visibleList or currentBuckets[activeTab] or {}) do
            SetRowChecked(it, wantChecked)
        end
        ns.RefreshUI()
    end)
    cbAll:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("TIP_SELECT_ALL"), 1, 0.88, 0.45, true)
        GameTooltip:Show()
    end)
    cbAll:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.cbSelectAll = cbAll

    local okSB, sb = pcall(CreateFrame, "EditBox", "MykolaSearchBox", inset, "SearchBoxTemplate")
    if not (okSB and sb) then
        sb = CreateFrame("EditBox", "MykolaSearchBox", inset, "InputBoxTemplate")
        sb.placeholder = sb:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        sb.placeholder:SetPoint("LEFT", 4, 0)
    end
    sb:SetSize(136, 20)
    sb:SetPoint("LEFT", cbAll, "RIGHT", 6, 0)
    sb:SetAutoFocus(false)
    sb:HookScript("OnTextChanged", function(self)
        searchQuery = self:GetText() or ""
        if self.placeholder then
            self.placeholder:SetShown(searchQuery == "")
        end
        ns.RefreshUI()
    end)
    sb:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    f.searchBox = sb

    local cbPoor = CreateFrame("CheckButton", "MykolaCbPoor", inset, "UICheckButtonTemplate")
    cbPoor:SetSize(20, 20)
    cbPoor:SetPoint("LEFT", sb, "RIGHT", 6, 0)
    cbPoor:SetHitRectInsets(0, -68, 0, 0)
    cbPoor.text = cbPoor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbPoor.text:SetPoint("LEFT", cbPoor, "RIGHT", 1, 0)
    cbPoor:SetScript("OnClick", function(self)
        ns.EnsureSettings().includePoorGrey = self:GetChecked() and true or false
        ns.RefreshUI()
    end)
    f.cbPoor = cbPoor

    local cbSpices = CreateFrame("CheckButton", "MykolaCbSpices", inset, "UICheckButtonTemplate")
    cbSpices:SetSize(20, 20)
    cbSpices:SetPoint("LEFT", cbPoor.text, "RIGHT", 6, 0)
    cbSpices:SetHitRectInsets(0, -48, 0, 0)
    cbSpices.text = cbSpices:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbSpices.text:SetPoint("LEFT", cbSpices, "RIGHT", 1, 0)
    cbSpices:SetScript("OnClick", function(self)
        ns.EnsureSettings().includeVendorSpices = self:GetChecked() and true or false
        ns.RefreshUI()
    end)
    f.cbSpices = cbSpices

    local cbOverlays = CreateFrame("CheckButton", "MykolaCbOverlays", inset, "UICheckButtonTemplate")
    cbOverlays:SetSize(20, 20)
    cbOverlays:SetPoint("LEFT", cbSpices.text, "RIGHT", 6, 0)
    cbOverlays:SetHitRectInsets(0, -56, 0, 0)
    cbOverlays.text = cbOverlays:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbOverlays.text:SetPoint("LEFT", cbOverlays, "RIGHT", 1, 0)
    cbOverlays:SetScript("OnClick", function(self)
        ns.EnsureSettings().showBagOverlays = self:GetChecked() and true or false
        if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
        ns.RefreshUI()
    end)
    cbOverlays:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("TIP_OVERLAYS"), 1, 0.88, 0.45, true)
        GameTooltip:Show()
    end)
    cbOverlays:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.cbOverlays = cbOverlays

    local cbQuest = CreateFrame("CheckButton", "MykolaCbQuestMarkers", inset, "UICheckButtonTemplate")
    cbQuest:SetSize(20, 20)
    cbQuest:SetPoint("LEFT", sb, "RIGHT", 6, 0)
    cbQuest:SetHitRectInsets(0, -108, 0, 0)
    cbQuest.text = cbQuest:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbQuest.text:SetPoint("LEFT", cbQuest, "RIGHT", 1, 0)
    cbQuest:SetScript("OnClick", function(self)
        ns.EnsureSettings().showQuestMarkers = self:GetChecked() and true or false
        if ns.RefreshBagOverlays then ns.RefreshBagOverlays() end
        ns.RefreshUI()
    end)
    SetBtnTooltip(cbQuest, nil, "TIP_QUEST_MARKERS")
    cbQuest:Hide()
    f.cbQuestMarkers = cbQuest

    local bClearOvr = ns.CreateFlatButton(inset, 84, 20, "RED")
    bClearOvr:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -8, -142)
    bClearOvr:SetScript("OnClick", function()
        HideOverrideMenu()
        ns.ClearAllOverrides()
    end)
    SetBtnTooltip(bClearOvr, nil, "TIP_CLEAR_OVR")
    bClearOvr:Hide()
    f.btnClearOvr = bClearOvr

    -- Bars Tab Specific Toggles (reuses the same clean filter strip!)
    local cbBarOv = CreateFrame("CheckButton", "MykolaCbBarOverlays", inset, "UICheckButtonTemplate")
    cbBarOv:SetSize(20, 20)
    cbBarOv:SetPoint("LEFT", sb, "RIGHT", 6, 0)
    cbBarOv:SetHitRectInsets(0, -86, 0, 0)
    cbBarOv.text = cbBarOv:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbBarOv.text:SetPoint("LEFT", cbBarOv, "RIGHT", 1, 0)
    cbBarOv:SetScript("OnClick", function(self)
        ns.EnsureSettings().showBarOverlays = self:GetChecked() and true or false
        if ns.RefreshBarOverlays then ns.RefreshBarOverlays() end
    end)
    SetBtnTooltip(cbBarOv, nil, "TIP_BAR_OVERLAYS")
    cbBarOv:Hide()
    f.cbBarOverlays = cbBarOv

    local cbBarDown = CreateFrame("CheckButton", "MykolaCbBarDownranks", inset, "UICheckButtonTemplate")
    cbBarDown:SetSize(20, 20)
    cbBarDown:SetPoint("LEFT", cbBarOv.text, "RIGHT", 8, 0)
    cbBarDown:SetHitRectInsets(0, -72, 0, 0)
    cbBarDown.text = cbBarDown:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbBarDown.text:SetPoint("LEFT", cbBarDown, "RIGHT", 1, 0)
    cbBarDown:SetScript("OnClick", function(self)
        ns.EnsureSettings().showDownranksInList = self:GetChecked() and true or false
        ns.RefreshUI()
    end)
    SetBtnTooltip(cbBarDown, nil, "TIP_BAR_DOWNRANKS")
    cbBarDown:Hide()
    f.cbBarDownranks = cbBarDown

    local bClearIgn = ns.CreateFlatButton(inset, 84, 20, "RED")
    bClearIgn:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -8, -142)
    bClearIgn:SetScript("OnClick", function()
        HideOverrideMenu()
        if ns.ResetIgnoredBarSlots then ns.ResetIgnoredBarSlots() end
    end)
    SetBtnTooltip(bClearIgn, nil, "TIP_BAR_RESET_IGN")
    bClearIgn:Hide()
    f.btnClearBarIgn = bClearIgn

    -- Builds Tab Strip (reuses the same filter strip cleanly!)
    local buildsBar = CreateFrame("Frame", nil, inset)
    buildsBar:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -140)
    buildsBar:SetSize(632, 24)
    buildsBar:Hide()
    f.buildsBar = buildsBar

    local bClass = ns.CreateFlatButton(buildsBar, 112, 22, "DEFAULT")
    bClass:SetPoint("LEFT", 0, 0)
    bClass:SetScript("OnClick", function(self)
        local cur = ns.GetPreviewClass and ns.GetPreviewClass() or "PRIEST"
        local items = {}
        for _, cls in ipairs(ns.CLASS_ORDER or {}) do
            local mark = (cls == cur) and "|cff44ee66[+]|r " or "|cff777777[ ]|r "
            table.insert(items, {
                label = mark .. ns.GetClassDisplayName(cls),
                onSelect = function()
                    if ns.SetPreviewClass then ns.SetPreviewClass(cls) end
                    ns.RefreshUI()
                end,
            })
        end
        ShowDropdownItems(self, items)
    end)
    f.btnBuildClass = bClass

    local bPreset = ns.CreateFlatButton(buildsBar, 256, 22, "DEFAULT")
    bPreset:SetPoint("LEFT", bClass, "RIGHT", 6, 0)
    bPreset:SetScript("OnClick", function(self)
        local curCls = ns.GetPreviewClass and ns.GetPreviewClass() or "PRIEST"
        local selID = ns.GetSelectedBuildID and ns.GetSelectedBuildID(curCls)
        local items = {}
        for _, b in ipairs(ns.GetBuildsForClass and ns.GetBuildsForClass(curCls) or {}) do
            local mark = (b.id == selID) and "|cff44ee66[+]|r " or "|cff777777[ ]|r "
            table.insert(items, {
                label = mark .. string.format("[%s] %s", b.role or "?", ns.GetBuildTitle(b)),
                onSelect = function()
                    if ns.SelectTalentBuild then ns.SelectTalentBuild(b.id, curCls) end
                    ns.RefreshUI()
                end,
            })
        end
        ShowDropdownItems(self, items)
    end)
    f.btnBuildPreset = bPreset

    local bImp = ns.CreateFlatButton(buildsBar, 74, 22, "BLUE")
    bImp:SetPoint("LEFT", bPreset, "RIGHT", 6, 0)
    bImp:SetScript("OnClick", function()
        HideOverrideMenu()
        if ns.ShowTalentImportModal then
            local curCls = ns.GetPreviewClass and ns.GetPreviewClass() or "PRIEST"
            ns.ShowTalentImportModal(curCls, function(parsed)
                if parsed and parsed.classFile and ns.SetPreviewClass then
                    ns.SetPreviewClass(parsed.classFile)
                end
            end)
        end
    end)
    f.btnBuildImport = bImp

    local bDel = ns.CreateFlatButton(buildsBar, 22, 22, "RED")
    bDel:SetPoint("LEFT", bImp, "RIGHT", 4, 0)
    bDel:SetText("X")
    bDel:SetScript("OnClick", function()
        local curCls = ns.GetPreviewClass and ns.GetPreviewClass() or "PRIEST"
        local selID = ns.GetSelectedBuildID and ns.GetSelectedBuildID(curCls)
        if selID and ns.DeleteCustomBuild then
            ns.DeleteCustomBuild(curCls, selID)
            ns.RefreshUI()
        end
    end)
    bDel:Hide()
    f.btnBuildDelete = bDel

    local cbTOv = CreateFrame("CheckButton", "MykolaCbMainTalentOverlays", buildsBar, "UICheckButtonTemplate")
    cbTOv:SetSize(20, 20)
    cbTOv:SetPoint("LEFT", bDel, "RIGHT", 4, 0)
    cbTOv:SetHitRectInsets(0, -64, 0, 0)
    cbTOv.text = cbTOv:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbTOv.text:SetPoint("LEFT", cbTOv, "RIGHT", 1, 0)
    cbTOv:SetScript("OnClick", function(self)
        ns.EnsureSettings().showTalentOverlays = self:GetChecked() and true or false
        if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
    end)
    SetBtnTooltip(cbTOv, nil, "TIP_TALENT_OVERLAYS")
    f.cbTalentOverlays = cbTOv

    local bisBar = CreateFrame("Frame", nil, inset)
    bisBar:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -140)
    bisBar:SetSize(632, 24)
    bisBar:Hide()
    f.bisBar = bisBar

    local bBisPhase = ns.CreateFlatButton(bisBar, 94, 22, "DEFAULT")
    bBisPhase:SetPoint("LEFT", 0, 0)
    bBisPhase:SetScript("OnClick", function(self)
        local cur = (ns.GetSavedBisPhase and ns.GetSavedBisPhase()) or "P0"
        local items = {
            {
                label = ((cur == "P0") and "|cff44ee66[+]|r " or "|cff777777[ ]|r ") .. ns.L("BIS_PHASE_P0"),
                onSelect = function()
                    if ns.SetSavedBisPhase then ns.SetSavedBisPhase("P0") end
                    ns.RefreshUI()
                end,
            },
            {
                label = ((cur == "P1") and "|cff44ee66[+]|r " or "|cff777777[ ]|r ") .. "|cffc586ff" .. ns.L("BIS_PHASE_P1") .. "|r",
                onSelect = function()
                    if ns.SetSavedBisPhase then ns.SetSavedBisPhase("P1") end
                    ns.RefreshUI()
                end,
            },
        }
        ShowDropdownItems(self, items)
    end)
    SetBtnTooltip(bBisPhase, nil, "BIS_TIP_PHASE")
    f.btnBisPhase = bBisPhase

    local bBisClass = ns.CreateFlatButton(bisBar, 94, 22, "DEFAULT")
    bBisClass:SetPoint("LEFT", bBisPhase, "RIGHT", 4, 0)
    bBisClass:SetScript("OnClick", function(self)
        if not ns.GetSavedBisClassAndSpec then return end
        local cur = ns.GetSavedBisClassAndSpec() or "PRIEST"
        local items = {}
        for _, cls in ipairs(ns.CLASS_ORDER or {}) do
            local mark = (cls == cur) and "|cff44ee66[+]|r " or "|cff777777[ ]|r "
            table.insert(items, {
                label = mark .. ns.GetClassDisplayName(cls),
                onSelect = function()
                    if ns.SetSavedBisSelection then ns.SetSavedBisSelection(cls, nil) end
                    ns.RefreshUI()
                end,
            })
        end
        ShowDropdownItems(self, items)
    end)
    f.btnBisClass = bBisClass

    local bBisSpec = ns.CreateFlatButton(bisBar, 136, 22, "DEFAULT")
    bBisSpec:SetPoint("LEFT", bBisClass, "RIGHT", 4, 0)
    bBisSpec:SetScript("OnClick", function(self)
        if not ns.GetSavedBisClassAndSpec then return end
        local curCls, curSpec = ns.GetSavedBisClassAndSpec()
        local items = {}
        for _, sp in ipairs(ns.GetBisSpecsForClass(curCls)) do
            local mark = (sp.key == curSpec) and "|cff44ee66[+]|r " or "|cff777777[ ]|r "
            table.insert(items, {
                label = mark .. string.format("[%s] %s", sp.role or "?", ns.GetBisSpecTitle(sp)),
                onSelect = function()
                    if ns.SetSavedBisSelection then ns.SetSavedBisSelection(curCls, sp.key) end
                    ns.RefreshUI()
                end,
            })
        end
        ShowDropdownItems(self, items)
    end)
    f.btnBisSpec = bBisSpec

    local bBisSlot = ns.CreateFlatButton(bisBar, 94, 22, "DEFAULT")
    bBisSlot:SetPoint("LEFT", bBisSpec, "RIGHT", 4, 0)
    bBisSlot:SetScript("OnClick", function(self)
        if not ns.PREBIS_SLOT_ORDER then return end
        local items = {
            {
                label = ((bisSlotFilter == "ALL") and "|cff44ee66[+]|r " or "|cff777777[ ]|r ") .. ns.L("BIS_SLOT_ALL"),
                onSelect = function() bisSlotFilter = "ALL"; ns.RefreshUI() end,
            },
        }
        for _, sk in ipairs(ns.PREBIS_SLOT_ORDER or {}) do
            local mark = (sk == bisSlotFilter) and "|cff44ee66[+]|r " or "|cff777777[ ]|r "
            table.insert(items, {
                label = mark .. ns.GetBisSlotLabel(sk),
                onSelect = function() bisSlotFilter = sk; ns.RefreshUI() end,
            })
        end
        ShowDropdownItems(self, items)
    end)
    f.btnBisSlot = bBisSlot

    local cbBisVer = CreateFrame("CheckButton", "MykolaCbBisVerified", bisBar, "UICheckButtonTemplate")
    cbBisVer:SetSize(20, 20)
    cbBisVer:SetPoint("LEFT", bBisSlot, "RIGHT", 6, 0)
    cbBisVer:SetHitRectInsets(0, -86, 0, 0)
    cbBisVer.text = cbBisVer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbBisVer.text:SetPoint("LEFT", cbBisVer, "RIGHT", 1, 0)
    cbBisVer:SetScript("OnClick", function(self)
        ns.EnsureSettings().bisHideUnconfirmed = self:GetChecked() and true or false
        ns.RefreshUI()
    end)
    SetBtnTooltip(cbBisVer, nil, "TIP_BIS_VERIFIED")
    f.cbBisVerified = cbBisVer

    local cbBisTips = CreateFrame("CheckButton", "MykolaCbBisTips", bisBar, "UICheckButtonTemplate")
    cbBisTips:SetSize(20, 20)
    cbBisTips:SetPoint("LEFT", cbBisVer.text, "RIGHT", 6, 0)
    cbBisTips:SetHitRectInsets(0, -86, 0, 0)
    cbBisTips.text = cbBisTips:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbBisTips.text:SetPoint("LEFT", cbBisTips, "RIGHT", 1, 0)
    cbBisTips:SetScript("OnClick", function(self)
        ns.EnsureSettings().showBisTooltips = self:GetChecked() and true or false
        ns.RefreshUI()
    end)
    SetBtnTooltip(cbBisTips, nil, "TIP_BIS_TIPS")
    f.cbBisTips = cbBisTips

    -- Route Tab Strip (reuses the same filter strip cleanly!)
    local routeBar = CreateFrame("Frame", nil, inset)
    routeBar:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -140)
    routeBar:SetSize(632, 24)
    routeBar:Hide()
    f.routeBar = routeBar

    local cbRouteAll = CreateFrame("CheckButton", "MykolaCbRouteAll", routeBar, "UICheckButtonTemplate")
    cbRouteAll:SetSize(20, 20)
    cbRouteAll:SetPoint("LEFT", 2, 0)
    cbRouteAll:SetHitRectInsets(0, -40, 0, 0)
    cbRouteAll.text = cbRouteAll:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbRouteAll.text:SetPoint("LEFT", cbRouteAll, "RIGHT", 1, 0)
    cbRouteAll:SetScript("OnClick", function(self)
        ns.EnsureSettings().routeShowIncomplete = self:GetChecked() and true or false
        ns.RefreshUI()
    end)
    SetBtnTooltip(cbRouteAll, nil, "TIP_ROUTE_ALL")
    f.cbRouteAll = cbRouteAll

    local cbRouteCont = CreateFrame("CheckButton", "MykolaCbRouteCont", routeBar, "UICheckButtonTemplate")
    cbRouteCont:SetSize(20, 20)
    cbRouteCont:SetPoint("LEFT", cbRouteAll.text, "RIGHT", 10, 0)
    cbRouteCont:SetHitRectInsets(0, -40, 0, 0)
    cbRouteCont.text = cbRouteCont:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbRouteCont.text:SetPoint("LEFT", cbRouteCont, "RIGHT", 1, 0)
    cbRouteCont:SetScript("OnClick", function(self)
        ns.EnsureSettings().routeSameContinent = self:GetChecked() and true or false
        ns.RefreshUI()
    end)
    SetBtnTooltip(cbRouteCont, nil, "TIP_ROUTE_CONT")
    f.cbRouteCont = cbRouteCont

    local cbRoutePin = CreateFrame("CheckButton", "MykolaCbRoutePin", routeBar, "UICheckButtonTemplate")
    cbRoutePin:SetSize(20, 20)
    cbRoutePin:SetPoint("LEFT", cbRouteCont.text, "RIGHT", 10, 0)
    cbRoutePin:SetHitRectInsets(0, -32, 0, 0)
    cbRoutePin.text = cbRoutePin:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbRoutePin.text:SetPoint("LEFT", cbRoutePin, "RIGHT", 1, 0)
    cbRoutePin:SetScript("OnClick", function(self)
        local on = self:GetChecked() and true or false
        ns.EnsureSettings().routeSetWaypoint = on
        if (not on) and ns.ClearRouteWaypoint then
            ns.ClearRouteWaypoint()
        end
        ns.RefreshUI()
    end)
    SetBtnTooltip(cbRoutePin, nil, "TIP_ROUTE_PIN")
    f.cbRoutePin = cbRoutePin

    local bFlights = ns.CreateFlatButton(routeBar, 104, 22, "DEFAULT")
    bFlights:SetPoint("RIGHT", 0, 0)
    bFlights:SetScript("OnClick", function()
        HideOverrideMenu()
        if ns.ImportExternalKnownFlights then ns.ImportExternalKnownFlights() end
        ns.RefreshUI()
    end)
    bFlights:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("TIP_ROUTE_FLIGHTS"), 1, 0.88, 0.45, true)
        if ns.GetKnownFlightSummary then
            local kc, tc, _, knownList, missingList = ns.GetKnownFlightSummary()
            if knownList and #knownList > 0 then
                local names = {}
                for i = 1, math.min(#knownList, 28) do
                    table.insert(names, FpEntryLabel(knownList[i]))
                end
                if #knownList > 28 then table.insert(names, string.format("+%d", #knownList - 28)) end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(string.format("%s (%d/%d)", ns.L("TIP_ROUTE_FLIGHTS_OPEN"), kc or 0, tc or 0), 0.35, 0.92, 0.50, true)
                GameTooltip:AddLine(table.concat(names, ", "), 0.78, 0.94, 0.82, true)
            end
            if missingList and #missingList > 0 then
                local mNames = {}
                for i = 1, math.min(#missingList, 28) do
                    table.insert(mNames, FpEntryLabel(missingList[i]))
                end
                if #missingList > 28 then table.insert(mNames, string.format("+%d", #missingList - 28)) end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(string.format("%s (%d)", ns.L("TIP_ROUTE_FLIGHTS_MISS"), #missingList), 1.0, 0.65, 0.22, true)
                GameTooltip:AddLine(table.concat(mNames, ", "), 0.96, 0.80, 0.55, true)
            end
        end
        GameTooltip:Show()
    end)
    bFlights:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.btnRouteFlights = bFlights

    local bSortMode = ns.CreateFlatButton(routeBar, 92, 22, "DEFAULT")
    bSortMode:SetPoint("RIGHT", bFlights, "LEFT", -4, 0)
    bSortMode:SetScript("OnClick", function()
        HideOverrideMenu()
        local s = ns.EnsureSettings()
        s.routeChainMode = not (s.routeChainMode == true)
        ns.RefreshUI()
    end)
    SetBtnTooltip(bSortMode, nil, "TIP_ROUTE_MODE")
    f.btnRouteSortMode = bSortMode

    local bRouteCat = ns.CreateFlatButton(routeBar, 102, 22, "DEFAULT")
    bRouteCat:SetPoint("RIGHT", bSortMode, "LEFT", -4, 0)
    bRouteCat:SetScript("OnClick", function()
        HideOverrideMenu()
        local s = ns.EnsureSettings()
        local order = { "ALL", "SPECIAL", "WRIT", "WEEKLY" }
        local cur = s.routeCatFilter or "ALL"
        local nxt = "ALL"
        for i, v in ipairs(order) do
            if v == cur then
                nxt = order[(i % #order) + 1]
                break
            end
        end
        s.routeCatFilter = nxt
        ns.RefreshUI()
    end)
    SetBtnTooltip(bRouteCat, nil, "TIP_ROUTE_CAT")
    f.btnRouteCat = bRouteCat

    -- Scrollable List Container
    local listBox = CreateFrame("Frame", nil, inset, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -172)
    listBox:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 42)
    listBox:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true,
        tileSize = 8,
        edgeSize = 10,
        insets   = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    listBox:SetBackdropColor(0.06, 0.05, 0.04, 0.88)
    listBox:SetBackdropBorderColor(0.45, 0.34, 0.18, 0.70)
    f.listBox = listBox

    local scrollFrame = CreateFrame("ScrollFrame", "MykolaScrollFrame", listBox)
    scrollFrame:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -21, 6)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(605, ROW_H)
    scrollFrame:SetScrollChild(scrollChild)
    f.scrollChild = scrollChild

    local _, refreshScroll = ns.AttachForeverScrollBar(listBox, scrollFrame, scrollChild, ROW_H)
    f.refreshScroll = refreshScroll

    local emptyText = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 0)
    f.emptyText = emptyText

    -- Contextual Strictly One-Way Action Buttons
    -- 1. VENDOR tab
    local bPullV = ns.CreateFlatButton(inset, 312, 26, "GREEN")
    bPullV:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bPullV:SetScript("OnClick", function()
        HideOverrideMenu()
        local sel = GetSelectedIDsFor("VENDOR", "BANK", false)
        ns.PullCategoryFromBank("VENDOR", false, sel)
    end)
    SetBtnTooltip(bPullV, nil, "TIP_PULL_VENDOR")
    f.btnPullVendor = bPullV

    local bSellV = ns.CreateFlatButton(inset, 312, 26, "RED")
    bSellV:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bSellV:SetScript("OnClick", function()
        HideOverrideMenu()
        local sel = GetSelectedIDsFor("VENDOR", "BAG", false)
        ns.SellVendorJunk(sel)
    end)
    SetBtnTooltip(bSellV, nil, "TIP_SELL_VENDOR")
    f.btnSellVendor = bSellV

    -- 2. AUCTION tab (Pull from Bank OR Deposit to Bank — strictly separate 1-way!)
    local bPullAH = ns.CreateFlatButton(inset, 312, 26, "BLUE")
    bPullAH:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bPullAH:SetScript("OnClick", function()
        HideOverrideMenu()
        local sel = GetSelectedIDsFor("AUCTION", "BANK", false)
        ns.PullCategoryFromBank("AUCTION", false, sel)
    end)
    SetBtnTooltip(bPullAH, nil, "TIP_PULL_AH")
    f.btnPullAH = bPullAH

    local bDepAH = ns.CreateFlatButton(inset, 312, 26, "GREEN")
    bDepAH:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bDepAH:SetScript("OnClick", function()
        HideOverrideMenu()
        local sel = GetSelectedIDsFor("AUCTION", "BAG", false)
        ns.DepositCategoryToBank("AUCTION", sel)
    end)
    SetBtnTooltip(bDepAH, nil, "TIP_DEPOSIT_BANK")
    f.btnDepositAH = bDepAH

    -- 3. KEEP tab (Deposit Bags -> Bank OR Pull Bank -> Bags — strictly separate 1-way!)
    local bDepKeep = ns.CreateFlatButton(inset, 312, 26, "GREEN")
    bDepKeep:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bDepKeep:SetScript("OnClick", function()
        HideOverrideMenu()
        local sel = GetSelectedIDsFor("KEEP", "BAG", true)
        ns.DepositCategoryToBank("KEEP", sel)
    end)
    SetBtnTooltip(bDepKeep, nil, "TIP_DEPOSIT_KEEP")
    f.btnDepositKeep = bDepKeep

    local bPullKeep = ns.CreateFlatButton(inset, 312, 26, "BLUE")
    bPullKeep:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bPullKeep:SetScript("OnClick", function()
        HideOverrideMenu()
        local sel = GetSelectedIDsFor("KEEP", "BANK", false)
        ns.PullCategoryFromBank("KEEP", false, sel)
    end)
    SetBtnTooltip(bPullKeep, nil, "TIP_PULL_KEEP")
    f.btnPullKeep = bPullKeep

    -- 4. TAILS tab (Pull leftovers from Bank OR Deposit forgotten quest items to Bank — strictly 1-way!)
    local bPullTails = ns.CreateFlatButton(inset, 312, 26, "GOLD")
    bPullTails:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bPullTails:SetScript("OnClick", function()
        HideOverrideMenu()
        local sel = GetSelectedIDsFor("TAILS", "BANK", false)
        ns.PullCategoryFromBank("TAILS", false, sel)
    end)
    SetBtnTooltip(bPullTails, nil, "TIP_PULL_TAILS")
    bPullTails:Hide()
    f.btnPullTails = bPullTails

    local bDepTails = ns.CreateFlatButton(inset, 312, 26, "DEFAULT")
    bDepTails:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bDepTails:SetScript("OnClick", function()
        HideOverrideMenu()
        local sel = GetSelectedIDsFor("TAILS", "BAG", false)
        ns.DepositCategoryToBank("TAILS", sel)
    end)
    SetBtnTooltip(bDepTails, nil, "TIP_DEPOSIT_TAILS")
    bDepTails:Hide()
    f.btnDepositTails = bDepTails

    -- 5. BARS tab (Safe out-of-combat 1-click upgrade OR rescan!)
    local bBarUpg = ns.CreateFlatButton(inset, 312, 26, "GREEN")
    bBarUpg:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bBarUpg:SetScript("OnClick", function()
        HideOverrideMenu()
        local sel = GetSelectedBarSlots()
        if ns.UpgradeSelectedBarSlots then
            ns.UpgradeSelectedBarSlots(sel)
        end
    end)
    SetBtnTooltip(bBarUpg, nil, "TIP_BAR_UPGRADE")
    bBarUpg:Hide()
    f.btnBarUpgrade = bBarUpg

    local bBarRescan = ns.CreateFlatButton(inset, 312, 26, "DEFAULT")
    bBarRescan:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bBarRescan:SetScript("OnClick", function()
        HideOverrideMenu()
        if ns.ScanActionBars then ns.ScanActionBars() end
        if ns.RefreshBarOverlays then ns.RefreshBarOverlays() end
        ns.RefreshUI()
    end)
    SetBtnTooltip(bBarRescan, nil, "TIP_BAR_RESCAN")
    bBarRescan:Hide()
    f.btnBarRescan = bBarRescan

    -- 6. BUILDS tab (Open Talents Window | Save My Build | Export v2 Code!)
    local bOpenTal = ns.CreateFlatButton(inset, 205, 26, "GREEN")
    bOpenTal:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bOpenTal:SetScript("OnClick", function()
        HideOverrideMenu()
        if InCombatLockdown and InCombatLockdown() then
            print(ns.L("PREFIX_WARN") .. ns.L("ERR_COMBAT"))
            return
        end
        if type(ToggleTalentFrame) == "function" then
            pcall(ToggleTalentFrame)
        elseif PlayerSpellsUtil and type(PlayerSpellsUtil.TogglePlayerSpellsFrame) == "function" then
            pcall(PlayerSpellsUtil.TogglePlayerSpellsFrame, 2)
        elseif PlayerSpellsFrame then
            pcall(PlayerSpellsFrame.Show, PlayerSpellsFrame)
        end
    end)
    SetBtnTooltip(bOpenTal, nil, "TIP_OPEN_TALENTS")
    bOpenTal:Hide()
    f.btnOpenTalents = bOpenTal

    local bSaveMy = ns.CreateFlatButton(inset, 206, 26, "GOLD")
    bSaveMy:SetPoint("LEFT", bOpenTal, "RIGHT", 8, 0)
    bSaveMy:SetScript("OnClick", function()
        HideOverrideMenu()
        local pCls = ns.GetPlayerClassFile and ns.GetPlayerClassFile() or "PRIEST"
        local code = ns.ExportCurrentTalentsToCode and ns.ExportCurrentTalentsToCode(pCls) or ""
        if not code or code == "" then
            print(ns.L("PREFIX_WARN") .. ns.L("TALENT_SAVE_EMPTY"))
            return
        end
        if ns.ShowTalentImportModal then
            ns.ShowTalentImportModal(pCls, function(parsed)
                if parsed and parsed.classFile and ns.SetPreviewClass then
                    ns.SetPreviewClass(parsed.classFile)
                end
            end, code)
            local nameBox = rawget(_G, "MykolaTalentImportName")
            if nameBox and nameBox.SetFocus then
                nameBox:SetFocus()
            end
        end
    end)
    SetBtnTooltip(bSaveMy, nil, "TIP_SAVE_MY_BUILD")
    bSaveMy:Hide()
    f.btnSaveMyBuild = bSaveMy

    local bExpBuild = ns.CreateFlatButton(inset, 205, 26, "BLUE")
    bExpBuild:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bExpBuild:SetScript("OnClick", function()
        HideOverrideMenu()
        local curCls = ns.GetPreviewClass and ns.GetPreviewClass() or "PRIEST"
        local bID = ns.GetSelectedBuildID and ns.GetSelectedBuildID(curCls)
        local b = ns.GetBuildByID and ns.GetBuildByID(curCls, bID)
        local code = b and (ns.ExportBuildToCode and ns.ExportBuildToCode(b) or (ns.ExportBuildToUrl and ns.ExportBuildToUrl(b))) or ""
        if ns.ShowTalentImportModal then
            ns.ShowTalentImportModal(curCls, nil, code)
        end
    end)
    SetBtnTooltip(bExpBuild, nil, "TIP_EXPORT_BUILD")
    bExpBuild:Hide()
    f.btnExportBuild = bExpBuild

    -- 7. ROUTE tab
    local bRoutePin = ns.CreateFlatButton(inset, 312, 26, "GREEN")
    bRoutePin:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bRoutePin:SetScript("OnClick", function()
        HideOverrideMenu()
        local target
        for _, it in ipairs(f.visibleList or {}) do
            if it.rowType == "ROUTE_QUEST" then
                target = it
                break
            elseif it.rowType == "ROUTE_LOC" and it.firstQ then
                target = it.firstQ
                break
            end
        end
        if target and ns.SetRouteWaypoint then
            ns.SetRouteWaypoint(target, true)
        end
    end)
    bRoutePin:SetScript("OnEnter", function(self)
        local pinOn = (ns.EnsureSettings().routeSetWaypoint ~= false)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(self:GetText(), 1, 0.82, 0)
        GameTooltip:AddLine(ns.L(pinOn and "TIP_ROUTE_PIN_NEAREST" or "TIP_ROUTE_SHOW_NEAREST"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    bRoutePin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bRoutePin:Hide()
    f.btnRoutePinNearest = bRoutePin

    local bRouteRef = ns.CreateFlatButton(inset, 312, 26, "DEFAULT")
    bRouteRef:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bRouteRef:SetScript("OnClick", function()
        HideOverrideMenu()
        if ns.ImportExternalKnownFlights then ns.ImportExternalKnownFlights() end
        ns.SaveSnapshot("ROUTE_REFRESH")
        ns.RefreshUI()
    end)
    SetBtnTooltip(bRouteRef, nil, "TIP_ROUTE_REFRESH")
    bRouteRef:Hide()
    f.btnRouteRefresh = bRouteRef

    -- 8. BIS tab (Reset to own spec OR Toggle Top-2 vs All Alternatives!)
    local bBisMine = ns.CreateFlatButton(inset, 312, 26, "DEFAULT")
    bBisMine:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bBisMine:SetScript("OnClick", function()
        HideOverrideMenu()
        bisSlotFilter = "ALL"
        if ns.ResetBisSelectionToMine then ns.ResetBisSelectionToMine() end
        ns.RefreshUI()
    end)
    SetBtnTooltip(bBisMine, nil, "TIP_BIS_MINE")
    bBisMine:Hide()
    f.btnBisMine = bBisMine

    local bBisAlts = ns.CreateFlatButton(inset, 312, 26, "DEFAULT")
    bBisAlts:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bBisAlts:SetScript("OnClick", function()
        HideOverrideMenu()
        local s = ns.EnsureSettings()
        s.bisShowAllAlts = not (s.bisShowAllAlts == true)
        ns.RefreshUI()
    end)
    SetBtnTooltip(bBisAlts, nil, "TIP_BIS_ALTS")
    bBisAlts:Hide()
    f.btnBisAlts = bBisAlts

    -- 9. PROFS tab (Profession Leveling & AH Cost Calculator)
    CreateProfsControls(f, inset, SetBtnTooltip)

    -- 10. SETTINGS tab (Language, Typography, Overlays, Auctionator Thresholds & Gear Off-Spec)
    if ns.CreateSettingsPane then
        ns.CreateSettingsPane(f, inset, SetBtnTooltip)
    end

    -- 10b. FAQ & Visual Color Legend tab
    if ns.CreateFaqPane then
        ns.CreateFaqPane(f, inset)
    end

    -- 11. LOCKOUTS tab (Account-Wide Raid Lockouts, Profession CDs & Weekly Quests)
    if ns.CreateLockoutsPane then
        ns.CreateLockoutsPane(f, inset, SetBtnTooltip)
    end

    -- Bottom Footer Strip (exact 8px visible gap around 24px buttons aligned with 21px inner rails!)
    local bSettings = ns.CreateFlatButton(f, 82, 24, "DEFAULT")
    bSettings:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 21, 13)
    bSettings:SetScript("OnClick", function()
        HideOverrideMenu()
        if activeTab == "SETTINGS" then
            activeTab = prevNonSettingsTab or "VENDOR"
        else
            if activeTab ~= "FAQ" then
                prevNonSettingsTab = activeTab
            end
            activeTab = "SETTINGS"
        end
        ns.SaveSnapshot("TAB_SWITCH")
        ns.RefreshUI()
    end)
    SetBtnTooltip(bSettings, nil, "TIP_SETTINGS_BTN")
    f.btnSettings = bSettings

    local bFaq = ns.CreateFlatButton(f, 26, 24, "DEFAULT")
    bFaq:SetPoint("LEFT", bSettings, "RIGHT", 4, 0)
    bFaq:SetText("?")
    bFaq:SetScript("OnClick", function()
        HideOverrideMenu()
        if activeTab == "FAQ" then
            activeTab = prevNonSettingsTab or "VENDOR"
        else
            if activeTab ~= "SETTINGS" and activeTab ~= "FAQ" then
                prevNonSettingsTab = activeTab
            end
            activeTab = "FAQ"
        end
        ns.SaveSnapshot("TAB_SWITCH")
        ns.RefreshUI()
    end)
    SetBtnTooltip(bFaq, nil, "TIP_FAQ_BTN")
    f.btnFaq = bFaq

    local bReload = ns.CreateFlatButton(f, 134, 24, "GOLD")
    bReload:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -21, 13)
    bReload:SetScript("OnClick", function()
        HideOverrideMenu()
        ns.SaveSnapshot("RELOAD")
        print(ns.L("PREFIX") .. ns.L("MSG_SAVED_RELOAD"))
        ReloadUI()
    end)
    SetBtnTooltip(bReload, nil, "TIP_RELOAD")
    f.btnReload = bReload

    local bAI = ns.CreateFlatButton(f, 118, 24, "BLUE")
    bAI:SetPoint("RIGHT", bReload, "LEFT", -6, 0)
    bAI:SetScript("OnClick", function() HideOverrideMenu() ns.ShowExportModal() end)
    SetBtnTooltip(bAI, nil, "TIP_AI_EXPORT")
    f.btnAI = bAI

    local summaryText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("LEFT", bFaq, "RIGHT", 10, 0)
    summaryText:SetPoint("RIGHT", bAI, "LEFT", -10, 0)
    summaryText:SetJustifyH("LEFT")
    summaryText:SetWordWrap(false)
    f.summaryText = summaryText

    f:SetScript("OnShow", ns.RefreshUI)
    f:SetScript("OnHide", HideOverrideMenu)
    mainFrame = f
    return f
end

function ns.IsMainWindowShown()
    return mainFrame and mainFrame:IsShown() or false
end

function ns.ToggleMainFrame()
    local f = ns.CreateMainFrame()
    if f:IsShown() then
        HideOverrideMenu()
        f:Hide()
    else
        ns.SaveSnapshot("TOGGLE_OPEN")
        f:Show()
    end
end

function ns.ShowMainFrameTab(tabKey)
    local f = ns.CreateMainFrame()
    activeTab = tabKey or activeTab
    if activeTab ~= "SETTINGS" and activeTab ~= "FAQ" then
        prevNonSettingsTab = activeTab
    end
    if activeTab == "LOCKOUTS" and RequestRaidInfo then
        pcall(RequestRaidInfo)
    end
    if not f:IsShown() then
        ns.SaveSnapshot("TAB_OPEN")
        f:Show()
    else
        ns.RefreshUI()
    end
end
