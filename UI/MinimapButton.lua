-- UI/MinimapButton.lua: Draggable Minimap Button (LMB Window / RMB Snapshot / Shift+RMB AI Export)
local _, ns = ...

local minimapButton

function ns.CreateMinimapButton()
    if minimapButton or not Minimap then return minimapButton end

    local btn = CreateFrame("Button", "MykolaMinimapButton", Minimap)
    btn:SetFrameStrata("MEDIUM")
    btn:SetSize(31, 31)
    btn:SetFrameLevel(8)
    btn:EnableMouse(true)
    btn:SetMovable(true)
    btn:RegisterForDrag("LeftButton")
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(24, 24)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("CENTER", btn, "CENTER", 0, 0)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetTexture(ns.MINIMAP_ICON)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    if icon.SetTexCoord then
        icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    end
    if btn.CreateMaskTexture then
        local okM, mask = pcall(btn.CreateMaskTexture, btn)
        if okM and mask then
            pcall(mask.SetTexture, mask, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(icon)
            if icon.AddMaskTexture then
                pcall(icon.AddMaskTexture, icon, mask)
            end
        end
    end
    btn.icon = icon

    local overlay = btn:CreateTexture(nil, "OVERLAY")
    overlay:SetSize(50, 50)
    overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    overlay:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)

    local highlight = btn:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(btn)
    highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    if highlight.SetBlendMode then
        highlight:SetBlendMode("ADD")
    end

    local function UpdatePosition(angle)
        local rad = math.rad(angle or 195)
        local mw = (Minimap.GetWidth and Minimap:GetWidth()) or 140
        local mh = (Minimap.GetHeight and Minimap:GetHeight()) or 140
        if mw < 100 then mw = 140 end
        if mh < 100 then mh = 140 end
        local w = mw / 2 + 8
        local h = mh / 2 + 8
        local x, y = math.cos(rad), math.sin(rad)
        if GetMinimapShape and GetMinimapShape() == "SQUARE" then
            local m = math.max(math.abs(x), math.abs(y))
            if m > 0 then
                x, y = x / m, y / m
            end
        end
        btn:ClearAllPoints()
        btn:SetPoint("CENTER", Minimap, "CENTER", x * w, y * h)
    end
    btn.UpdatePosition = UpdatePosition

    local settings = ns.EnsureSettings()
    UpdatePosition(settings.minimapAngle or 195)

    btn:SetScript("OnDragStart", function(self)
        self.isDragging = true
        self.draggedFar = false
        local startX, startY = GetCursorPosition()
        self:SetScript("OnUpdate", function()
            local curX, curY = GetCursorPosition()
            if math.abs(curX - startX) > 3 or math.abs(curY - startY) > 3 then
                self.draggedFar = true
            end
            local mx, my = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            if not (mx and my and scale and scale > 0) then
                return
            end
            local angle = math.deg(math.atan2((curY / scale) - my, (curX / scale) - mx))
            if angle < 0 then angle = angle + 360 end
            ns.EnsureSettings().minimapAngle = angle
            UpdatePosition(angle)
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        self.isDragging = false
        self:SetScript("OnUpdate", nil)
        if C_Timer and C_Timer.After then
            C_Timer.After(0.05, function() self.draggedFar = false end)
        else
            self.draggedFar = false
        end
    end)

    btn:SetScript("OnClick", function(self, mouseButton)
        if self.draggedFar then
            self.draggedFar = false
            return
        end
        if mouseButton == "LeftButton" then
            ns.ToggleMainFrame()
        elseif mouseButton == "RightButton" then
            if IsShiftKeyDown and IsShiftKeyDown() then
                ns.ShowExportModal()
            else
                if not (InCombatLockdown and InCombatLockdown()) then
                    ns.SaveSnapshot("RMB_SYNC")
                end
                if ns.IsMainWindowShown() then
                    ns.RefreshUI()
                end
                local b = ns.CollectCategorizedView()
                print(ns.L("PREFIX") .. ns.L("MM_RMB_SUMMARY", #b.VENDOR, #b.AUCTION, #b.KEEP))
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        if self.isDragging then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine(ns.L("MM_TITLE"))
        if not (InCombatLockdown and InCombatLockdown()) then
            local b, totals = ns.CollectCategorizedView()
            GameTooltip:AddDoubleLine(ns.L("MM_VENDOR"),  ns.L("MM_POS", #b.VENDOR,  ns.FormatMoney(totals.VENDOR)),  0.95, 0.55, 0.45, 1, 1, 1)
            GameTooltip:AddDoubleLine(ns.L("MM_AUCTION"), ns.L("MM_POS", #b.AUCTION, ns.FormatMoney(totals.AUCTION)), 0.45, 0.85, 1.0,  1, 1, 1)
            GameTooltip:AddDoubleLine(ns.L("MM_KEEP"),    tostring(#b.KEEP),                                        0.55, 0.88, 0.55, 1, 1, 1)
        end
        if ns.GetOutdatedBarCounts then
            local barForgot = ns.GetOutdatedBarCounts()
            if (barForgot or 0) > 0 then
                GameTooltip:AddDoubleLine(ns.L("MM_BARS"), ns.L("MM_BARS_VAL", barForgot), 1.0, 0.45, 0.25, 1, 1, 1)
            end
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L("MM_LMB"))
        GameTooltip:AddLine(ns.L("MM_RMB"))
        GameTooltip:AddLine(ns.L("MM_SRMB"))
        GameTooltip:AddLine(ns.L("MM_DRAG"))
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    minimapButton = btn
    if settings.minimapHidden then
        btn:Hide()
    end
    return btn
end

function ns.SetMinimapButtonShown(shown)
    local s = ns.EnsureSettings()
    s.minimapHidden = not shown
    local btn = minimapButton or (shown and ns.CreateMinimapButton and ns.CreateMinimapButton())
    if btn then
        if shown then btn:Show() else btn:Hide() end
    end
end

function ns.UpdateMinimapButtonPosition()
    if minimapButton and minimapButton.UpdatePosition then
        local settings = ns.EnsureSettings()
        minimapButton.UpdatePosition(settings.minimapAngle or 195)
    end
end
