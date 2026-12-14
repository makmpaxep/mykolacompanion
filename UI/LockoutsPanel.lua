-- UI/LockoutsPanel.lua: Account-Wide Raid Lockouts, Profession CDs & Weekly Quests Matrix
local _, ns = ...

local LOCK_ROW_H = 28
local MAX_COLS   = 12

local function ShowHeaderTooltip(btn)
    if not btn or not btn.colSpec then return end
    GameTooltip:SetOwner(btn, "ANCHOR_TOP")
    GameTooltip:AddLine(btn.colSpec.full or btn.colSpec.short or "?", 1, 0.85, 0.25)
    local secReset = ns.GetSecondsUntilWeeklyReset and ns.GetSecondsUntilWeeklyReset() or 0
    if btn.colSpec.kind == "RAID" and secReset > 0 and ns.FormatLockoutDuration then
        GameTooltip:AddLine(ns.L("LOCK_RESET_FMT", ns.FormatLockoutDuration(secReset)), 0.78, 0.88, 0.96)
    elseif btn.colSpec.kind == "WEEKLY" and secReset > 0 and ns.FormatLockoutDuration then
        GameTooltip:AddLine(ns.L("LOCK_RESET_FMT", ns.FormatLockoutDuration(secReset)), 0.78, 0.88, 0.96)
    end
    GameTooltip:Show()
end

local function ShowCharTooltip(btn)
    if not btn or not btn.charEntry then return end
    local rec = btn.charEntry.data or {}
    local classKey = tostring(rec.class or "PRIEST"):upper()
    local cc = (RAID_CLASS_COLORS and RAID_CLASS_COLORS[classKey]) or { r = 1, g = 0.85, b = 0.35 }
    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
    GameTooltip:AddLine(string.format("%s  (%s)", btn.charEntry.charKey or rec.name or "?", tostring(rec.level or "?")), cc.r, cc.g, cc.b)
    if rec.profSummary and rec.profSummary ~= "" and rec.profSummary ~= "-" then
        GameTooltip:AddLine(rec.profSummary, 0.92, 0.86, 0.70, true)
    end
    local updated = tonumber(rec.updatedAt) or 0
    if updated > 0 then
        local age = math.max(0, (time and time() or updated) - updated)
        local ageTxt = (age < 60) and ns.L("LOCK_DUR_LT1M") or ns.FormatLockoutDuration(age)
        GameTooltip:AddLine(ns.L("LOCK_TIP_LAST_SEEN", ageTxt), 0.62, 0.62, 0.62)
    end
    GameTooltip:Show()
end

local function ShowCellTooltip(cell)
    if not cell or not cell.tipTitle then return end
    GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
    GameTooltip:AddLine(cell.tipTitle, 1, 0.85, 0.25)
    for _, ln in ipairs(cell.tipLines or {}) do
        GameTooltip:AddLine(ln.text or "", ln.r or 0.9, ln.g or 0.9, ln.b or 0.9, true)
    end
    GameTooltip:Show()
end

local function EnsureLockRow(pane, idx)
    pane.rows = pane.rows or {}
    local row = pane.rows[idx]
    if row then return row end

    row = CreateFrame("Frame", nil, pane.scrollChild)
    row:SetSize(605, LOCK_ROW_H - 2)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    row.bg = bg

    local charBtn = CreateFrame("Button", nil, row)
    charBtn:SetSize(120, LOCK_ROW_H - 2)
    charBtn:SetPoint("LEFT", row, "LEFT", 2, 0)
    charBtn:SetScript("OnEnter", ShowCharTooltip)
    charBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local icon = charBtn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", 2, 0)
    charBtn.icon = icon

    local nameTxt = charBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameTxt:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    nameTxt:SetPoint("RIGHT", charBtn, "RIGHT", -2, 0)
    nameTxt:SetJustifyH("LEFT")
    nameTxt:SetWordWrap(false)
    if ns.ApplyFont then ns.ApplyFont(nameTxt, "SMALL") end
    charBtn.nameTxt = nameTxt
    row.charBtn = charBtn

    row.cells = {}
    for c = 1, MAX_COLS do
        local cell = CreateFrame("Button", nil, row, "BackdropTemplate")
        cell:SetSize(44, 22)
        cell:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })
        cell:SetBackdropColor(0.14, 0.14, 0.14, 0.85)
        cell:SetBackdropBorderColor(0.32, 0.28, 0.22, 0.70)
        local txt = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("LEFT", 2, 0)
        txt:SetPoint("RIGHT", -2, 0)
        txt:SetJustifyH("CENTER")
        txt:SetWordWrap(false)
        if ns.ApplyFont then ns.ApplyFont(txt, "TINY") end
        cell.txt = txt
        cell:SetScript("OnEnter", ShowCellTooltip)
        cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cell:Hide()
        row.cells[c] = cell
    end

    pane.rows[idx] = row
    return row
end

local function FillRaidCell(cell, col, rec, colW, now)
    local info = rec.raids and rec.raids[col.key]
    local exp = info and tonumber(info.expire) or 0
    local wide = (colW >= 105)
    cell.tipTitle = string.format("%s — %s", rec.name or "?", col.full or col.short or "?")
    cell.tipLines = {}

    if info and exp > now then
        local rem = exp - now
        local killed = tonumber(info.killed) or 0
        local total  = tonumber(info.total) or 0
        local bossStr = (total > 0) and string.format("%d/%d", killed, total) or ns.L("LOCK_STATUS_LOCKED")
        local durStr = ns.FormatLockoutDuration(rem)
        cell.txt:SetText(wide and (bossStr .. " (" .. durStr .. ")") or bossStr)
        cell.txt:SetTextColor(1.0, 0.90, 0.78)
        if total > 0 and killed >= total then
            cell:SetBackdropColor(0.55, 0.14, 0.14, 0.92)
            cell:SetBackdropBorderColor(0.88, 0.30, 0.28, 0.95)
        else
            cell:SetBackdropColor(0.48, 0.26, 0.10, 0.92)
            cell:SetBackdropBorderColor(0.92, 0.56, 0.22, 0.95)
        end
        if total > 0 then
            table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_BOSSES", killed, total), r = 1.0, g = 0.85, b = 0.40 })
        end
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_RESET_IN", durStr), r = 0.95, g = 0.72, b = 0.52 })
        if info.instID and tonumber(info.instID) and tonumber(info.instID) > 0 then
            table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_INST_ID", tostring(info.instID)), r = 0.65, g = 0.65, b = 0.65 })
        end
    else
        cell.txt:SetText(wide and ns.L("LOCK_STATUS_OPEN") or "-")
        cell.txt:SetTextColor(0.42, 0.78, 0.52)
        cell:SetBackdropColor(0.10, 0.18, 0.12, 0.70)
        cell:SetBackdropBorderColor(0.24, 0.42, 0.28, 0.65)
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_OPEN_DESC"), r = 0.45, g = 0.92, b = 0.55 })
    end
end

local function FillProfCell(cell, col, rec, now)
    local p = rec.profCDs and rec.profCDs[col.key]
    cell.tipTitle = string.format("%s — %s", rec.name or "?", col.full or col.short or "?")
    cell.tipLines = {}

    if type(p) ~= "table" or not p.eligible then
        cell.txt:SetText("-")
        cell.txt:SetTextColor(0.46, 0.46, 0.46)
        cell:SetBackdropColor(0.10, 0.09, 0.08, 0.55)
        cell:SetBackdropBorderColor(0.24, 0.22, 0.19, 0.45)
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_NO_PROF"), r = 0.65, g = 0.65, b = 0.65 })
        return
    end

    local exp = tonumber(p.expire) or 0
    if exp > now then
        local durStr = ns.FormatLockoutDuration(exp - now)
        cell.txt:SetText(durStr)
        cell.txt:SetTextColor(1.0, 0.80, 0.42)
        cell:SetBackdropColor(0.42, 0.25, 0.10, 0.88)
        cell:SetBackdropBorderColor(0.85, 0.55, 0.22, 0.90)
        if p.srcName then
            table.insert(cell.tipLines, { text = p.srcName, r = 1.0, g = 0.90, b = 0.55 })
        end
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_CD_DESC", durStr), r = 1.0, g = 0.72, b = 0.35 })
    else
        cell.txt:SetText(ns.L("LOCK_STATUS_READY"))
        cell.txt:SetTextColor(0.42, 0.98, 0.52)
        cell:SetBackdropColor(0.12, 0.34, 0.16, 0.88)
        cell:SetBackdropBorderColor(0.30, 0.82, 0.42, 0.90)
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_READY_DESC"), r = 0.42, g = 0.96, b = 0.52 })
    end
end

local function FillWeeklyCell(cell, col, rec, now)
    local wk = rec.weekly or {}
    local wkValid = ((tonumber(wk.resetAt) or 0) <= 0 or now < wk.resetAt)
    local doneList   = wkValid and (type(wk.done) == "table" and wk.done or {}) or {}
    local activeList = type(wk.active) == "table" and wk.active or {}

    cell.tipTitle = string.format("%s — %s", rec.name or "?", col.full or ns.L("LOCK_COL_WEEKLY"))
    cell.tipLines = {}

    if #doneList > 0 then
        cell.txt:SetText(ns.L("LOCK_STATUS_DONE", #doneList))
        cell.txt:SetTextColor(0.50, 0.96, 0.72)
        cell:SetBackdropColor(0.14, 0.34, 0.24, 0.88)
        cell:SetBackdropBorderColor(0.32, 0.80, 0.58, 0.90)
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_WEEKLY_DONE"), r = 0.45, g = 0.95, b = 0.65 })
        for _, dq in ipairs(doneList) do
            table.insert(cell.tipLines, { text = "  [+] " .. (dq.title or "?"), r = 0.82, g = 0.95, b = 0.85 })
        end
    elseif #activeList > 0 then
        cell.txt:SetText(ns.L("LOCK_STATUS_LOG", #activeList))
        cell.txt:SetTextColor(0.62, 0.88, 1.0)
        cell:SetBackdropColor(0.14, 0.24, 0.38, 0.88)
        cell:SetBackdropBorderColor(0.36, 0.66, 0.95, 0.90)
    else
        cell.txt:SetText("-")
        cell.txt:SetTextColor(0.46, 0.46, 0.46)
        cell:SetBackdropColor(0.10, 0.09, 0.08, 0.55)
        cell:SetBackdropBorderColor(0.24, 0.22, 0.19, 0.45)
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_WEEKLY_NONE"), r = 0.65, g = 0.65, b = 0.65 })
    end

    if #activeList > 0 then
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_WEEKLY_ACTIVE"), r = 0.62, g = 0.88, b = 1.0 })
        for _, aq in ipairs(activeList) do
            local tag = aq.complete and "[OK] " or "[ ] "
            table.insert(cell.tipLines, { text = "  " .. tag .. (aq.title or "?"), r = 0.88, g = 0.92, b = 0.98 })
        end
    end
end

local function FillExtraCdCell(cell, col, rec, now)
    cell.tipTitle = string.format("%s — %s", rec.name or "?", col.full or ns.L("LOCK_COL_EXTRA"))
    cell.tipLines = {}
    local active = {}
    local soonest = nil
    for _, item in pairs(rec.extraCraftCDs or {}) do
        if type(item) == "table" and (tonumber(item.expire) or 0) > now then
            table.insert(active, item)
            if (not soonest) or item.expire < soonest then
                soonest = item.expire
            end
        end
    end
    if #active > 0 and soonest then
        cell.txt:SetText(ns.FormatLockoutDuration(soonest - now))
        cell.txt:SetTextColor(1.0, 0.82, 0.42)
        cell:SetBackdropColor(0.42, 0.25, 0.10, 0.88)
        cell:SetBackdropBorderColor(0.85, 0.55, 0.22, 0.90)
        for _, it in ipairs(active) do
            local dur = ns.FormatLockoutDuration(it.expire - now)
            table.insert(cell.tipLines, { text = string.format("%s (%s): %s", it.name or "?", it.prof or "?", dur), r = 1.0, g = 0.86, b = 0.52 })
        end
    else
        cell.txt:SetText("-")
        cell.txt:SetTextColor(0.46, 0.46, 0.46)
        cell:SetBackdropColor(0.10, 0.09, 0.08, 0.55)
        cell:SetBackdropBorderColor(0.24, 0.22, 0.19, 0.45)
    end
end

function ns.CreateLockoutsPane(f, inset, SetBtnTooltip)
    local bar = CreateFrame("Frame", nil, inset)
    bar:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -66)
    bar:SetSize(632, 24)
    bar:Hide()
    f.lockoutsBar = bar

    local bRaids = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    bRaids:SetSize(116, 22)
    bRaids:SetPoint("LEFT", 0, 0)
    bRaids:SetScript("OnClick", function()
        ns.EnsureSettings().lockoutsView = "RAIDS"
        ns.RefreshUI()
    end)
    f.btnLockRaids = bRaids

    local bProfs = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    bProfs:SetSize(156, 22)
    bProfs:SetPoint("LEFT", bRaids, "RIGHT", 4, 0)
    bProfs:SetScript("OnClick", function()
        ns.EnsureSettings().lockoutsView = "PROFS"
        ns.RefreshUI()
    end)
    f.btnLockProfs = bProfs

    local bPhase = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    bPhase:SetSize(118, 22)
    bPhase:SetPoint("LEFT", bProfs, "RIGHT", 8, 0)
    bPhase:SetScript("OnClick", function()
        local s = ns.EnsureSettings()
        s.lockoutsPhase = (s.lockoutsPhase == "P1") and "ALL" or "P1"
        ns.RefreshUI()
    end)
    f.btnLockPhase = bPhase

    local resetTxt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    resetTxt:SetPoint("RIGHT", bar, "RIGHT", -2, 0)
    resetTxt:SetJustifyH("RIGHT")
    resetTxt:SetWordWrap(false)
    f.lockResetText = resetTxt

    local pane = CreateFrame("Frame", nil, inset, "BackdropTemplate")
    pane:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -94)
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
    f.lockoutsPane = pane

    local hdrBar = CreateFrame("Frame", nil, pane)
    hdrBar:SetPoint("TOPLEFT", pane, "TOPLEFT", 5, -5)
    hdrBar:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -22, -5)
    hdrBar:SetHeight(26)
    local hdrBg = hdrBar:CreateTexture(nil, "BACKGROUND")
    hdrBg:SetAllPoints()
    hdrBg:SetColorTexture(0.14, 0.11, 0.07, 0.92)
    pane.hdrBar = hdrBar

    local charHdr = hdrBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    charHdr:SetPoint("LEFT", hdrBar, "LEFT", 6, 0)
    charHdr:SetWidth(118)
    charHdr:SetJustifyH("LEFT")
    charHdr:SetWordWrap(false)
    pane.charHdr = charHdr

    pane.hdrBtns = {}
    for c = 1, MAX_COLS do
        local hb = CreateFrame("Button", nil, hdrBar)
        hb:SetSize(44, 22)
        local txt = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        txt:SetAllPoints()
        txt:SetJustifyH("CENTER")
        txt:SetWordWrap(false)
        hb.txt = txt
        hb:SetScript("OnEnter", ShowHeaderTooltip)
        hb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        hb:Hide()
        pane.hdrBtns[c] = hb
    end

    local sf = CreateFrame("ScrollFrame", "MykolaLockoutsScrollFrame", pane)
    sf:SetPoint("TOPLEFT", pane, "TOPLEFT", 5, -33)
    sf:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -22, 5)
    pane.scrollFrame = sf

    local sc = CreateFrame("Frame", nil, sf)
    sc:SetSize(605, LOCK_ROW_H)
    sf:SetScrollChild(sc)
    pane.scrollChild = sc

    if ns.AttachForeverScrollBar then
        local _, refreshScroll = ns.AttachForeverScrollBar(pane, sf, sc, LOCK_ROW_H)
        pane.refreshScroll = refreshScroll
    end

    local bRef = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
    bRef:SetSize(310, 26)
    bRef:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bRef:SetScript("OnClick", function()
        if RequestRaidInfo then pcall(RequestRaidInfo) end
        if ns.ScanCharacterLockouts then ns.ScanCharacterLockouts("MANUAL") end
        ns.RefreshUI()
    end)
    if SetBtnTooltip then SetBtnTooltip(bRef, nil, "LOCK_TIP_REFRESH") end
    bRef:Hide()
    f.btnLockRefresh = bRef

    local bRem = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
    bRem:SetSize(310, 26)
    bRem:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    bRem:SetScript("OnClick", function(self)
        local chars = ns.GetLockoutCharacters and ns.GetLockoutCharacters() or {}
        local items = {}
        for _, c in ipairs(chars) do
            if not c.isCurrent then
                local d = c.data or {}
                table.insert(items, {
                    label = string.format("X  %s (Lv %d)", c.charKey or "?", d.level or 1),
                    onSelect = function()
                        if ns.DeleteLockoutCharacter and ns.DeleteLockoutCharacter(c.charKey) then
                            print(ns.L("PREFIX") .. ns.L("LOCK_REMOVED_MSG", c.charKey))
                            ns.RefreshUI()
                        end
                    end,
                })
            end
        end
        if #items == 0 then
            print(ns.L("PREFIX") .. ns.L("LOCK_NO_ALTS"))
            return
        end
        if ns.ShowDropdownMenu then
            ns.ShowDropdownMenu(self, items)
        end
    end)
    if SetBtnTooltip then SetBtnTooltip(bRem, nil, "LOCK_TIP_REMOVE_ALT") end
    bRem:Hide()
    f.btnLockRemoveAlt = bRem
end

function ns.ApplyLockoutsFonts(f)
    if not (f and ns.ApplyFont) then return end
    for _, btn in ipairs({ f.btnLockRaids, f.btnLockProfs, f.btnLockPhase, f.btnLockRefresh, f.btnLockRemoveAlt }) do
        if btn then ns.ApplyFont(btn, "TAB") end
    end
    if f.lockResetText then ns.ApplyFont(f.lockResetText, "SMALL") end
    local pane = f.lockoutsPane
    if not pane then return end
    if pane.charHdr then ns.ApplyFont(pane.charHdr, "SMALL") end
    for _, hb in ipairs(pane.hdrBtns or {}) do
        if hb.txt then ns.ApplyFont(hb.txt, "SMALL") end
    end
    for _, row in ipairs(pane.rows or {}) do
        if row.charBtn and row.charBtn.nameTxt then
            ns.ApplyFont(row.charBtn.nameTxt, "SMALL")
        end
        for _, cell in ipairs(row.cells or {}) do
            if cell.txt then ns.ApplyFont(cell.txt, "TINY") end
        end
    end
end

function ns.RefreshLockoutsPane(f)
    if not (f and f.lockoutsPane) then return end
    local s = ns.EnsureSettings()
    local viewMode  = (s.lockoutsView == "PROFS") and "PROFS" or "RAIDS"
    local phaseMode = (s.lockoutsPhase == "ALL") and "ALL" or "P1"

    if f.btnLockRaids then
        local pre = (viewMode == "RAIDS") and "|cffffd700" or "|cffcfc3ad"
        f.btnLockRaids:SetText(pre .. ns.L("LOCK_MODE_RAIDS") .. "|r")
    end
    if f.btnLockProfs then
        local pre = (viewMode == "PROFS") and "|cffffd700" or "|cffcfc3ad"
        f.btnLockProfs:SetText(pre .. ns.L("LOCK_MODE_PROFS") .. "|r")
    end
    if f.btnLockPhase then
        f.btnLockPhase:SetShown(viewMode == "RAIDS")
        f.btnLockPhase:SetText(ns.L(phaseMode == "P1" and "LOCK_PHASE_P1" or "LOCK_PHASE_ALL"))
    end
    if f.lockResetText then
        local secReset = ns.GetSecondsUntilWeeklyReset and ns.GetSecondsUntilWeeklyReset() or 0
        if secReset > 0 and ns.FormatLockoutDuration then
            f.lockResetText:SetText("|cff9ec4de" .. ns.L("LOCK_RESET_FMT", ns.FormatLockoutDuration(secReset)) .. "|r")
        else
            f.lockResetText:SetText("")
        end
    end
    if f.btnLockRefresh then f.btnLockRefresh:SetText(ns.L("LOCK_BTN_REFRESH")) end
    if f.btnLockRemoveAlt then f.btnLockRemoveAlt:SetText(ns.L("LOCK_BTN_REMOVE_ALT")) end

    local chars = ns.GetLockoutCharacters and ns.GetLockoutCharacters() or {}
    local cols  = ns.GetLockoutColumns and ns.GetLockoutColumns(viewMode, phaseMode, chars) or {}
    local colCount = math.min(MAX_COLS, math.max(1, #cols))
    local colW = math.floor(478 / colCount)
    local cellW = math.max(28, colW - 4)

    local pane = f.lockoutsPane
    if pane.charHdr then
        pane.charHdr:SetText("|cffffd700" .. ns.L("LOCK_COL_CHAR") .. "|r")
    end
    for c = 1, MAX_COLS do
        local hb = pane.hdrBtns[c]
        local col = cols[c]
        if col then
            local xPos = 126 + (c - 1) * colW
            hb:SetSize(cellW, 22)
            hb:ClearAllPoints()
            hb:SetPoint("LEFT", pane.hdrBar, "LEFT", xPos, 0)
            hb.txt:SetText("|cfff0d890" .. (col.short or "?") .. "|r")
            hb.colSpec = col
            hb:Show()
        else
            hb.colSpec = nil
            hb:Hide()
        end
    end

    local now = time and time() or 0
    for _, r in ipairs(pane.rows or {}) do
        r:Hide()
    end

    for idx, ch in ipairs(chars) do
        local row = EnsureLockRow(pane, idx)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(idx - 1) * LOCK_ROW_H)
        if ch.isCurrent then
            row.bg:SetColorTexture(0.20, 0.16, 0.09, 0.72)
        elseif idx % 2 == 1 then
            row.bg:SetColorTexture(0.12, 0.10, 0.08, 0.55)
        else
            row.bg:SetColorTexture(0.09, 0.08, 0.07, 0.42)
        end

        local rec = ch.data or {}
        local classKey = tostring(rec.class or "PRIEST"):upper()
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classKey]
        if coords then
            row.charBtn.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
            row.charBtn.icon:SetTexCoord(unpack(coords))
        else
            row.charBtn.icon:SetTexture(ns.ICON_FALLBACK)
            row.charBtn.icon:SetTexCoord(0, 1, 0, 1)
        end
        local cc = (RAID_CLASS_COLORS and RAID_CLASS_COLORS[classKey]) or { r = 0.9, g = 0.9, b = 0.9 }
        local lvlTag = (rec.level and rec.level < 60) and string.format(" |cffaaaaaa%d|r", rec.level) or ""
        row.charBtn.nameTxt:SetText((rec.name or "?") .. lvlTag)
        row.charBtn.nameTxt:SetTextColor(cc.r, cc.g, cc.b)
        row.charBtn.charEntry = ch

        for c = 1, MAX_COLS do
            local cell = row.cells[c]
            local col = cols[c]
            if col then
                local xPos = 126 + (c - 1) * colW
                cell:SetSize(cellW, 22)
                cell:ClearAllPoints()
                cell:SetPoint("LEFT", row, "LEFT", xPos, 0)
                if col.kind == "RAID" then
                    FillRaidCell(cell, col, rec, colW, now)
                elseif col.kind == "PROF" then
                    FillProfCell(cell, col, rec, now)
                elseif col.kind == "WEEKLY" then
                    FillWeeklyCell(cell, col, rec, now)
                elseif col.kind == "EXTRA_CD" then
                    FillExtraCdCell(cell, col, rec, now)
                end
                cell:Show()
            else
                cell:Hide()
            end
        end
        row:Show()
    end

    pane.scrollChild:SetHeight(math.max(LOCK_ROW_H, #chars * LOCK_ROW_H))
    if pane.refreshScroll then
        pane.refreshScroll()
    end
end
