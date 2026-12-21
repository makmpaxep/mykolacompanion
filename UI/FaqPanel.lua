-- UI/FaqPanel.lua: Visual Color Legend, Nuances FAQ & Controls Cheatsheet
local _, ns = ...

local function MakeEdge(frame, p1, p2, w, h, color)
    local t = frame:CreateTexture(nil, "OVERLAY", nil, 7)
    t:SetColorTexture(color[1], color[2], color[3], color[4] or 0.96)
    t:SetPoint(p1, frame, p1, 0, 0)
    t:SetPoint(p2, frame, p2, 0, 0)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    return t
end

local function DrawSquare(parent, point, offX, offY, color, rimColor)
    local sq = CreateFrame("Frame", nil, parent)
    sq:SetSize(9, 9)
    sq:SetPoint(point, parent, point, offX, offY)

    local bg = sq:CreateTexture(nil, "OVERLAY", nil, 6)
    bg:SetAllPoints(sq)
    if rimColor then
        bg:SetColorTexture(rimColor[1], rimColor[2], rimColor[3], 0.98)
    else
        bg:SetColorTexture(0, 0, 0, 0.94)
    end

    local fill = sq:CreateTexture(nil, "OVERLAY", nil, 7)
    fill:SetSize(7, 7)
    fill:SetPoint("CENTER", sq, "CENTER", 0, 0)
    fill:SetColorTexture(color[1], color[2], color[3], color[4] or 1.0)
    return sq
end

local function CreateSlotPreview(parent, kind)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetSize(24, 24)
    box:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    box:SetBackdropColor(0.11, 0.10, 0.09, 0.96)
    box:SetBackdropBorderColor(0.42, 0.34, 0.22, 0.85)

    local gearCols = ns.GEAR_SPEC_COLORS or {}
    local foodCols = ns.FOOD_TIER_COLORS or {}
    local qCols    = ns.QUEST_TAIL_COLORS or {}
    local diffCols = ns.DIFF_COLORS or {}

    local cCyan   = gearCols.ACTIVE     or { 0.12, 0.90, 1.00, 1.00 }
    local cViolet = gearCols.OFF        or { 0.78, 0.45, 1.00, 1.00 }
    local cGold   = gearCols.FUTURE_RIM or { 1.00, 0.80, 0.18, 1.00 }
    local cFeast  = foodCols[ns.FOOD_TIER and ns.FOOD_TIER.FEAST or 2]     or { 1.00, 0.78, 0.14, 1.00 }
    local cSec    = foodCols[ns.FOOD_TIER and ns.FOOD_TIER.SECONDARY or 1] or { 0.55, 0.76, 0.96, 0.95 }
    local cRed    = qCols[ns.QUEST_TAIL_TIER and ns.QUEST_TAIL_TIER.TAIL or 2]      or { 1.00, 0.22, 0.18, 1.00 }
    local cYellow = qCols[ns.QUEST_TAIL_TIER and ns.QUEST_TAIL_TIER.FORGOTTEN or 1] or { 1.00, 0.80, 0.16, 1.00 }

    if kind == "SPEC_ACTIVE" then
        DrawSquare(box, "TOPRIGHT", -1, -1, cCyan)
    elseif kind == "SPEC_OFF" then
        DrawSquare(box, "TOPRIGHT", -1, -1, cViolet)
    elseif kind == "SPEC_BOTH" then
        DrawSquare(box, "TOPRIGHT", -11, -1, cCyan)
        DrawSquare(box, "TOPRIGHT", -1, -1, cViolet)
    elseif kind == "SPEC_FUTURE" then
        DrawSquare(box, "TOPRIGHT", -1, -1, cCyan, cGold)
    elseif kind == "FOOD_FEAST" then
        DrawSquare(box, "TOPRIGHT", -1, -1, cFeast)
    elseif kind == "FOOD_SEC" then
        DrawSquare(box, "TOPRIGHT", -1, -1, cSec)
    elseif kind == "QUEST_TAIL" then
        DrawSquare(box, "BOTTOMLEFT", 1, 1, cRed)
    elseif kind == "QUEST_FORGOTTEN" then
        DrawSquare(box, "BOTTOMLEFT", 1, 1, cYellow)
    elseif kind == "PROF_BORDER" then
        local cOrg = diffCols[ns.DIFF and ns.DIFF.ORANGE or 3] or { 1.00, 0.36, 0.10, 0.96 }
        local cYel = diffCols[ns.DIFF and ns.DIFF.YELLOW or 2] or { 1.00, 0.86, 0.10, 0.96 }
        local cGrn = diffCols[ns.DIFF and ns.DIFF.GREEN  or 1] or { 0.25, 0.85, 0.28, 0.96 }
        MakeEdge(box, "TOPLEFT",    "TOPRIGHT",    nil, 2, cOrg)
        MakeEdge(box, "TOPLEFT",    "BOTTOMLEFT",  2, nil, cOrg)
        MakeEdge(box, "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2, cYel)
        MakeEdge(box, "TOPRIGHT",   "BOTTOMRIGHT", 2, nil, cGrn)
    elseif kind == "BAR_BORDER" then
        local cBar = { 1.00, 0.28, 0.10, 0.96 }
        MakeEdge(box, "TOPLEFT",    "TOPRIGHT",    nil, 2, cBar)
        MakeEdge(box, "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2, cBar)
        MakeEdge(box, "TOPLEFT",    "BOTTOMLEFT",  2, nil, cBar)
        MakeEdge(box, "TOPRIGHT",   "BOTTOMRIGHT", 2, nil, cBar)
    elseif kind == "BAG_TINT" then
        local cTint = ns.BAG_REAGENT_TINT or { 0.10, 0.84, 0.92, 0.30 }
        local fill = box:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
        fill:SetColorTexture(cTint[1], cTint[2], cTint[3], 0.42)
    end

    return box
end

local SPEC_SWATCH_DEFS = {
    { kind = "SPEC_ACTIVE", titleKey = "FAQ_SW_ACTIVE_TITLE", descKey = "FAQ_SW_ACTIVE_DESC", col = { 0.20, 0.92, 1.00 } },
    { kind = "SPEC_OFF",    titleKey = "FAQ_SW_OFF_TITLE",    descKey = "FAQ_SW_OFF_DESC",    col = { 0.82, 0.54, 1.00 } },
    { kind = "SPEC_BOTH",   titleKey = "FAQ_SW_BOTH_TITLE",   descKey = "FAQ_SW_BOTH_DESC",   col = { 0.56, 0.84, 1.00 } },
    { kind = "SPEC_FUTURE", titleKey = "FAQ_SW_FUTURE_TITLE", descKey = "FAQ_SW_FUTURE_DESC", col = { 1.00, 0.82, 0.26 } },
    { kind = "FOOD_FEAST",  titleKey = "FAQ_SW_FEAST_TITLE",  descKey = "FAQ_SW_FEAST_DESC",  col = { 1.00, 0.80, 0.22 } },
    { kind = "FOOD_SEC",    titleKey = "FAQ_SW_SEC_TITLE",    descKey = "FAQ_SW_SEC_DESC",    col = { 0.60, 0.80, 0.98 } },
}

local OTHER_SWATCH_DEFS = {
    { kind = "QUEST_TAIL",      titleKey = "FAQ_SW_QTAIL_TITLE", descKey = "FAQ_SW_QTAIL_DESC", col = { 1.00, 0.34, 0.28 } },
    { kind = "QUEST_FORGOTTEN", titleKey = "FAQ_SW_QFORG_TITLE", descKey = "FAQ_SW_QFORG_DESC", col = { 1.00, 0.82, 0.24 } },
    { kind = "PROF_BORDER",     titleKey = "FAQ_SW_PROF_TITLE",  descKey = "FAQ_SW_PROF_DESC",  col = { 1.00, 0.56, 0.22 } },
    { kind = "BAR_BORDER",      titleKey = "FAQ_SW_BAR_TITLE",   descKey = "FAQ_SW_BAR_DESC",   col = { 1.00, 0.38, 0.22 } },
    { kind = "BAG_TINT",        titleKey = "FAQ_SW_TINT_TITLE",  descKey = "FAQ_SW_TINT_DESC",  col = { 0.26, 0.88, 0.90 } },
}

local QA_DEFS = {
    { qKey = "FAQ_Q1", aKey = "FAQ_A1" },
    { qKey = "FAQ_Q2", aKey = "FAQ_A2" },
    { qKey = "FAQ_Q3", aKey = "FAQ_A3" },
    { qKey = "FAQ_Q4", aKey = "FAQ_A4" },
    { qKey = "FAQ_Q5", aKey = "FAQ_A5" },
}

local function BuildSwatchRow(parent, def)
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetWidth(596)
    row:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    row:SetBackdropColor(0.08, 0.07, 0.05, 0.72)
    row:SetBackdropBorderColor(0.28, 0.22, 0.14, 0.55)

    row.preview = CreateSlotPreview(row, def.kind)
    row.preview:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -5)

    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 38, -5)
    row.title:SetWidth(548)
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false)
    row.title:SetTextColor(def.col[1], def.col[2], def.col[3])
    row.titleKey = def.titleKey

    row.desc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.desc:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -2)
    row.desc:SetWidth(548)
    row.desc:SetJustifyH("LEFT")
    row.desc:SetJustifyV("TOP")
    row.desc:SetWordWrap(true)
    row.desc:SetTextColor(0.84, 0.81, 0.74)
    row.descKey = def.descKey
    return row
end

local function BuildQaRow(parent, def)
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetWidth(596)
    row:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    row:SetBackdropColor(0.07, 0.06, 0.04, 0.74)
    row:SetBackdropBorderColor(0.32, 0.25, 0.15, 0.55)

    row.q = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.q:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -6)
    row.q:SetWidth(580)
    row.q:SetJustifyH("LEFT")
    row.q:SetWordWrap(true)
    row.q:SetTextColor(1.00, 0.84, 0.36)
    row.qKey = def.qKey

    row.a = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.a:SetPoint("TOPLEFT", row.q, "BOTTOMLEFT", 0, -3)
    row.a:SetWidth(580)
    row.a:SetJustifyH("LEFT")
    row.a:SetJustifyV("TOP")
    row.a:SetWordWrap(true)
    row.a:SetTextColor(0.86, 0.84, 0.78)
    row.aKey = def.aKey
    return row
end

function ns.CreateFaqPane(f, inset)
    local pane = CreateFrame("Frame", nil, inset, "BackdropTemplate")
    pane:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -140)
    pane:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    pane:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true,
        tileSize = 8,
        edgeSize = 10,
        insets   = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    pane:SetBackdropColor(0.06, 0.05, 0.04, 0.88)
    pane:SetBackdropBorderColor(0.45, 0.34, 0.18, 0.70)
    pane:Hide()
    f.faqPane = pane

    local sf = CreateFrame("ScrollFrame", nil, pane)
    sf:SetPoint("TOPLEFT", pane, "TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -20, 6)
    pane.scrollFrame = sf

    local sc = CreateFrame("Frame", nil, sf)
    sc:SetSize(602, 700)
    sf:SetScrollChild(sc)
    pane.scrollChild = sc

    if ns.AttachForeverScrollBar then
        local _, refreshScroll = ns.AttachForeverScrollBar(pane, sf, sc, 36)
        pane.refreshScroll = refreshScroll
    end

    local sec1 = sc:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sec1:SetWidth(596)
    sec1:SetJustifyH("LEFT")
    sec1:SetTextColor(0.98, 0.82, 0.34)
    pane.sec1 = sec1

    pane.specRows = {}
    for _, def in ipairs(SPEC_SWATCH_DEFS) do
        table.insert(pane.specRows, BuildSwatchRow(sc, def))
    end

    local sec2 = sc:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sec2:SetWidth(596)
    sec2:SetJustifyH("LEFT")
    sec2:SetTextColor(0.98, 0.82, 0.34)
    pane.sec2 = sec2

    pane.otherRows = {}
    for _, def in ipairs(OTHER_SWATCH_DEFS) do
        table.insert(pane.otherRows, BuildSwatchRow(sc, def))
    end

    local sec3 = sc:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sec3:SetWidth(596)
    sec3:SetJustifyH("LEFT")
    sec3:SetTextColor(0.98, 0.82, 0.34)
    pane.sec3 = sec3

    pane.qaRows = {}
    for _, def in ipairs(QA_DEFS) do
        table.insert(pane.qaRows, BuildQaRow(sc, def))
    end

    -- Moved Quick Controls & Slash Commands card from SettingsPanel
    local cheatBox = CreateFrame("Frame", nil, sc, "BackdropTemplate")
    cheatBox:SetWidth(596)
    cheatBox:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true,
        tileSize = 8,
        edgeSize = 10,
        insets   = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    cheatBox:SetBackdropColor(0.03, 0.03, 0.02, 0.78)
    cheatBox:SetBackdropBorderColor(0.42, 0.32, 0.17, 0.68)
    pane.cheatBox = cheatBox

    local cheatHdr = cheatBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cheatHdr:SetPoint("TOPLEFT", cheatBox, "TOPLEFT", 10, -8)
    cheatHdr:SetTextColor(1.0, 0.84, 0.36)
    pane.cheatHdr = cheatHdr

    local cheatLeft = cheatBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cheatLeft:SetPoint("TOPLEFT", cheatBox, "TOPLEFT", 10, -26)
    cheatLeft:SetWidth(286)
    cheatLeft:SetJustifyH("LEFT")
    cheatLeft:SetJustifyV("TOP")
    cheatLeft:SetTextColor(0.84, 0.88, 0.94)
    pane.cheatLeft = cheatLeft

    local cheatRight = cheatBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cheatRight:SetPoint("TOPLEFT", cheatBox, "TOPLEFT", 304, -26)
    cheatRight:SetWidth(282)
    cheatRight:SetJustifyH("LEFT")
    cheatRight:SetJustifyV("TOP")
    cheatRight:SetTextColor(0.88, 0.84, 0.72)
    pane.cheatRight = cheatRight
end

function ns.ApplyFaqFonts(f)
    local p = f and f.faqPane
    if not (p and ns.ApplyFont) then return end
    for _, fs in ipairs({ p.sec1, p.sec2, p.sec3, p.cheatHdr, p.cheatLeft, p.cheatRight }) do
        if fs then ns.ApplyFont(fs, "SMALL") end
    end
    for _, list in ipairs({ p.specRows or {}, p.otherRows or {} }) do
        for _, row in ipairs(list) do
            ns.ApplyFont(row.title, "SMALL")
            ns.ApplyFont(row.desc, "SMALL")
        end
    end
    for _, row in ipairs(p.qaRows or {}) do
        ns.ApplyFont(row.q, "SMALL")
        ns.ApplyFont(row.a, "SMALL")
    end
end

function ns.RefreshFaqPane(f)
    local p = f and f.faqPane
    if not p then return end

    local sc = p.scrollChild
    local y = 4

    local function PlaceHeader(fs, key)
        fs:SetText(ns.L(key))
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", sc, "TOPLEFT", 3, -y)
        local h = math.ceil(fs:GetStringHeight() or 14)
        y = y + h + 5
    end

    local function PlaceSwatchList(rows)
        for _, row in ipairs(rows) do
            row.title:SetText(ns.L(row.titleKey))
            row.desc:SetText(ns.L(row.descKey))
            local th = math.ceil(row.title:GetStringHeight() or 12)
            local dh = math.ceil(row.desc:GetStringHeight() or 12)
            local rowH = math.max(34, 5 + th + 2 + dh + 6)
            row:SetHeight(rowH)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", sc, "TOPLEFT", 3, -y)
            y = y + rowH + 4
        end
    end

    PlaceHeader(p.sec1, "FAQ_SEC_SPEC_COLORS")
    PlaceSwatchList(p.specRows)
    y = y + 6

    PlaceHeader(p.sec2, "FAQ_SEC_OTHER_MARKS")
    PlaceSwatchList(p.otherRows)
    y = y + 6

    PlaceHeader(p.sec3, "FAQ_SEC_NUANCES")
    for _, row in ipairs(p.qaRows) do
        row.q:SetText(ns.L(row.qKey))
        row.a:SetText(ns.L(row.aKey))
        local qh = math.ceil(row.q:GetStringHeight() or 12)
        local ah = math.ceil(row.a:GetStringHeight() or 14)
        local rowH = 6 + qh + 3 + ah + 7
        row:SetHeight(rowH)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", sc, "TOPLEFT", 3, -y)
        y = y + rowH + 5
    end
    y = y + 4

    p.cheatHdr:SetText(ns.L("SET_CHEATSHEET_HDR"))
    p.cheatLeft:SetText(ns.L("SET_CHEATSHEET_LEFT"))
    p.cheatRight:SetText(ns.L("SET_CHEATSHEET_RIGHT"))
    local lh = math.ceil(p.cheatLeft:GetStringHeight() or 48)
    local rh = math.ceil(p.cheatRight:GetStringHeight() or 48)
    local boxH = 26 + math.max(lh, rh) + 10
    p.cheatBox:SetHeight(boxH)
    p.cheatBox:ClearAllPoints()
    p.cheatBox:SetPoint("TOPLEFT", sc, "TOPLEFT", 3, -y)
    y = y + boxH + 8

    sc:SetHeight(math.max(420, y))
    if p.scrollFrame and p.scrollFrame.UpdateScrollChildRect then
        p.scrollFrame:UpdateScrollChildRect()
    end
    if type(p.refreshScroll) == "function" then
        p.refreshScroll()
    end
end
