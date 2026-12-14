-- UI/ExportModal.lua: WoW Forever-Styled Copy-friendly AI Context Export Window
local _, ns = ...

local exportFrame
local detailedMode = false
local customTitleText = nil
local customBodyText  = nil

local function FillExportText()
    if not exportFrame then return end
    local text = customBodyText or ns.BuildAIPromptText(detailedMode)
    exportFrame.editBox:SetText(text)
    if exportFrame.refreshScroll then
        exportFrame.refreshScroll()
    elseif exportFrame.scrollFrame and exportFrame.scrollFrame.UpdateScrollChildRect then
        exportFrame.scrollFrame:UpdateScrollChildRect()
    end
    exportFrame.editBox:SetCursorPosition(0)
    exportFrame.editBox:SetFocus()
    exportFrame.editBox:HighlightText()

    local titleStr = customTitleText or ns.L("EXP_TITLE")
    if exportFrame.SetTitle then
        exportFrame:SetTitle(titleStr)
    elseif exportFrame.title then
        exportFrame.title:SetText(titleStr)
    end
    if exportFrame.btnCompact then exportFrame.btnCompact:SetShown(customBodyText == nil) end
    if exportFrame.btnDetailed then exportFrame.btnDetailed:SetShown(customBodyText == nil) end
    if ns.ApplyFont then
        ns.ApplyFont(exportFrame.TitleText or exportFrame.title, "HEADER")
        ns.ApplyFont(exportFrame.editBox, "BODY")
        ns.ApplyFont(exportFrame.hint, "SMALL")
        ns.ApplyFont(exportFrame.btnCompact, "TAB")
        ns.ApplyFont(exportFrame.btnDetailed, "TAB")
        ns.ApplyFont(exportFrame.btnSelect, "TAB")
        ns.ApplyFont(exportFrame.btnClose, "TAB")
    end
    exportFrame.btnCompact:SetText((not detailedMode and "|cffffd700" or "|cffcfc3ad") .. ns.L("EXP_COMPACT") .. "|r")
    exportFrame.btnDetailed:SetText((detailedMode and "|cffffd700" or "|cffcfc3ad") .. ns.L("EXP_DETAILED") .. "|r")
    exportFrame.btnSelect:SetText(ns.L("EXP_SELECT_ALL"))
    exportFrame.btnClose:SetText(ns.L("EXP_CLOSE"))
    exportFrame.hint:SetText(ns.L("EXP_HINT"))
end

local function CreateExportShell()
    local okT, f = pcall(CreateFrame, "Frame", "MykolaExportModal", UIParent, "ButtonFrameTemplate")
    if okT and f then
        f:SetSize(540, 450)
        f:SetPoint("CENTER", 30, 10)
        if f.SetTitle then f:SetTitle("MykolaCompanion") end
        if ButtonFrameTemplate_HidePortrait then pcall(ButtonFrameTemplate_HidePortrait, f) end
        if ButtonFrameTemplate_HideButtonBar then pcall(ButtonFrameTemplate_HideButtonBar, f) end

        local inset = f.Inset
        if not inset then
            inset = CreateFrame("Frame", nil, f, "BackdropTemplate")
            f.Inset = inset
        end
        inset:ClearAllPoints()
        inset:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -28)
        inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 10)
        if ns.ApplyForeverWash then ns.ApplyForeverWash(f) end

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
        close:SetScript("OnClick", function() f:Hide() end)

        if f.TitleContainer then
            f.TitleContainer:EnableMouse(true)
            f.TitleContainer:SetHitRectInsets(0, 28, 0, 0)
            f.TitleContainer:RegisterForDrag("LeftButton")
            f.TitleContainer:SetScript("OnDragStart", function() f:StartMoving() end)
            f.TitleContainer:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
        end
        return f, inset
    end

    f = CreateFrame("Frame", "MykolaExportModal", UIParent, "BackdropTemplate")
    f:SetSize(540, 450)
    f:SetPoint("CENTER", 30, 10)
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

    local xBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    xBtn:SetPoint("TOPRIGHT", -3, -3)
    xBtn:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
    xBtn:SetScript("OnClick", function() f:Hide() end)

    local inset = CreateFrame("Frame", nil, f, "BackdropTemplate")
    inset:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -28)
    inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 10)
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

local function CreateExportModal()
    if exportFrame then return exportFrame end

    local f, inset = CreateExportShell()
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "MykolaExportModal")
    end

    local btnCompact = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
    btnCompact:SetSize(180, 22)
    btnCompact:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -8)
    btnCompact:SetScript("OnClick", function()
        detailedMode = false
        FillExportText()
    end)
    f.btnCompact = btnCompact

    local btnDetailed = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
    btnDetailed:SetSize(195, 22)
    btnDetailed:SetPoint("LEFT", btnCompact, "RIGHT", 8, 0)
    btnDetailed:SetScript("OnClick", function()
        detailedMode = true
        FillExportText()
    end)
    f.btnDetailed = btnDetailed

    local box = CreateFrame("Frame", nil, inset, "BackdropTemplate")
    box:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -36)
    box:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 38)
    box:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true,
        tileSize = 8,
        edgeSize = 10,
        insets   = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    box:SetBackdropColor(0.05, 0.04, 0.03, 0.94)
    box:SetBackdropBorderColor(0.45, 0.34, 0.18, 0.75)

    local sf = CreateFrame("ScrollFrame", "MykolaExportScrollFrame", box)
    sf:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -6)
    sf:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -22, 6)
    f.scrollFrame = sf

    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    if eb.SetMaxLetters then eb:SetMaxLetters(0) end
    eb:SetFontObject(GameFontHighlightSmall)
    eb:SetWidth(470)
    eb:SetScript("OnEscapePressed", function() f:Hide() end)
    sf:SetScrollChild(eb)
    f.editBox = eb

    if ns.AttachForeverScrollBar then
        local _, refreshScroll = ns.AttachForeverScrollBar(box, sf, eb, 24)
        f.refreshScroll = refreshScroll
        eb:SetScript("OnTextChanged", refreshScroll)
    else
        eb:SetScript("OnTextChanged", function() sf:UpdateScrollChildRect() end)
    end

    local btnClose = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
    btnClose:SetSize(92, 24)
    btnClose:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    btnClose:SetScript("OnClick", function() f:Hide() end)
    f.btnClose = btnClose

    local btnSelect = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
    btnSelect:SetSize(124, 24)
    btnSelect:SetPoint("RIGHT", btnClose, "LEFT", -6, 0)
    btnSelect:SetScript("OnClick", function()
        f.editBox:SetFocus()
        f.editBox:HighlightText()
    end)
    f.btnSelect = btnSelect

    local hint = inset:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", inset, "BOTTOMLEFT", 10, 20)
    hint:SetPoint("RIGHT", btnSelect, "LEFT", -8, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    f.hint = hint

    exportFrame = f
    return f
end

function ns.RefreshExportModal()
    if exportFrame and exportFrame:IsShown() then
        FillExportText()
    end
end

function ns.ShowExportModal()
    customTitleText = nil
    customBodyText  = nil
    local f = CreateExportModal()
    f:Show()
    FillExportText()
end

function ns.ShowCustomExportModal(titleStr, bodyStr)
    customTitleText = titleStr
    customBodyText  = bodyStr or ""
    local f = CreateExportModal()
    f:Show()
    FillExportText()
end
