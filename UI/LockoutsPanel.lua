-- UI/LockoutsPanel.lua: Account-Wide Raid Lockouts, Real Dungeons (2 Continents), Craft CDs & Weeklies
local _, ns = ...

local LOCK_ROW_H = 28
local HDR_H      = 26
local MAX_COLS   = 12

local function ShowHeaderTooltip(btn)
    if not btn or not btn.colSpec then return end
    GameTooltip:SetOwner(btn, "ANCHOR_TOP")
    GameTooltip:AddLine(btn.colSpec.full or btn.colSpec.short or "?", 1, 0.85, 0.25)
    if btn.colSpec.kind == "REAL" then
        local secDay = ns.GetSecondsUntilDailyReset and ns.GetSecondsUntilDailyReset() or 0
        if secDay > 0 and ns.FormatLockoutDuration then
            GameTooltip:AddLine(ns.L("LOCK_DAILY_RESET_FMT", ns.FormatLockoutDuration(secDay)), 0.78, 0.88, 0.96)
        end
        GameTooltip:AddLine(ns.L("LOCK_TIP_REALS_NOTE"), 0.72, 0.80, 0.72, true)
    elseif btn.colSpec.kind == "RAID" or btn.colSpec.kind == "WEEKLY" then
        local secReset = ns.GetSecondsUntilWeeklyReset and ns.GetSecondsUntilWeeklyReset() or 0
        if secReset > 0 and ns.FormatLockoutDuration then
            GameTooltip:AddLine(ns.L("LOCK_RESET_FMT", ns.FormatLockoutDuration(secReset)), 0.78, 0.88, 0.96)
        end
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
    if type(rec.reals) == "table" and (tonumber(rec.reals.owned) or 0) > 0 then
        GameTooltip:AddLine(ns.L("LOCK_REALS_OWNED_FMT", rec.reals.owned or 0, rec.reals.cap or 165), 1.0, 0.86, 0.40)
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

local function CreateHeaderStrip(parent)
    local hdrBar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    hdrBar:SetSize(605, HDR_H)
    hdrBar:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    hdrBar:SetBackdropColor(0.14, 0.11, 0.08, 0.95)
    hdrBar:SetBackdropBorderColor(0.36, 0.28, 0.16, 0.85)

    local charHdr = hdrBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    charHdr:SetPoint("LEFT", hdrBar, "LEFT", 6, 0)
    charHdr:SetWidth(118)
    charHdr:SetJustifyH("LEFT")
    charHdr:SetWordWrap(false)
    if ns.ApplyFont then ns.ApplyFont(charHdr, "SMALL") end
    hdrBar.charHdr = charHdr

    hdrBar.hdrBtns = {}
    for c = 1, MAX_COLS do
        local hb = CreateFrame("Button", nil, hdrBar)
        hb:SetSize(44, 22)
        local txt = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        txt:SetAllPoints()
        txt:SetJustifyH("CENTER")
        txt:SetWordWrap(false)
        if ns.ApplyFont then ns.ApplyFont(txt, "SMALL") end
        hb.txt = txt
        hb:SetScript("OnEnter", ShowHeaderTooltip)
        hb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        hb:Hide()
        hdrBar.hdrBtns[c] = hb
    end
    return hdrBar
end

local function PopulateHeaderStrip(hdrBar, leftTitle, cols, colW, cellW)
    if hdrBar.charHdr then
        hdrBar.charHdr:SetText("|cffffd700" .. (leftTitle or "?") .. "|r")
    end
    for c = 1, MAX_COLS do
        local hb = hdrBar.hdrBtns[c]
        local col = cols[c]
        if col then
            local xPos = 126 + (c - 1) * colW
            hb:SetSize(cellW, 22)
            hb:ClearAllPoints()
            hb:SetPoint("LEFT", hdrBar, "LEFT", xPos, 0)
            hb.txt:SetText("|cfff0d890" .. (col.short or "?") .. "|r")
            hb.colSpec = col
            hb:Show()
        else
            hb.colSpec = nil
            hb:Hide()
        end
    end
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
            cell:SetBackdropColor(0.46, 0.12, 0.12, 0.92)
            cell:SetBackdropBorderColor(0.84, 0.28, 0.26, 0.95)
        else
            cell:SetBackdropColor(0.42, 0.23, 0.09, 0.92)
            cell:SetBackdropBorderColor(0.88, 0.54, 0.22, 0.95)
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
        cell.txt:SetTextColor(0.44, 0.80, 0.54)
        cell:SetBackdropColor(0.09, 0.18, 0.11, 0.72)
        cell:SetBackdropBorderColor(0.24, 0.44, 0.28, 0.68)
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_OPEN_DESC"), r = 0.45, g = 0.92, b = 0.55 })
    end
end

local function FillRealCell(cell, col, rec, dayStart, secDay)
    local def = col.def or {}
    local reals = type(rec.reals) == "table" and rec.reals or nil
    local sameDay = reals and (ns.IsSameResetDay and ns.IsSameResetDay(reals.dayStart, dayStart) or ((tonumber(reals.dayStart) or 0) == dayStart))
    local entry = sameDay and type(reals.dungeons) == "table" and reals.dungeons[col.key] or nil
    local cnt  = entry and (tonumber(entry.count) or 0) or 0
    local maxR = (entry and tonumber(entry.max)) or def.maxReals or 5

    cell.tipTitle = string.format("%s — %s", rec.name or "?", col.full or col.short or "?")
    cell.tipLines = {}

    if cnt >= maxR and maxR > 0 then
        cell.txt:SetText(string.format("%d/%d", cnt, maxR))
        cell.txt:SetTextColor(1.0, 0.88, 0.76)
        cell:SetBackdropColor(0.46, 0.13, 0.13, 0.92)
        cell:SetBackdropBorderColor(0.84, 0.28, 0.26, 0.95)
    elseif cnt > 0 then
        cell.txt:SetText(string.format("%d/%d", cnt, maxR))
        cell.txt:SetTextColor(1.0, 0.84, 0.42)
        cell:SetBackdropColor(0.40, 0.24, 0.09, 0.90)
        cell:SetBackdropBorderColor(0.86, 0.54, 0.22, 0.92)
    else
        cell.txt:SetText(string.format("0/%d", maxR))
        cell.txt:SetTextColor(0.48, 0.82, 0.56)
        cell:SetBackdropColor(0.09, 0.18, 0.11, 0.72)
        cell:SetBackdropBorderColor(0.24, 0.44, 0.28, 0.68)
    end

    if cnt > 0 then
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_REALS_DAY", cnt, maxR), r = 1.0, g = 0.84, b = 0.36 })
    else
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_REALS_NONE", maxR), r = 0.48, g = 0.92, b = 0.58 })
    end
    if reals and tonumber(reals.owned) then
        table.insert(cell.tipLines, { text = ns.L("LOCK_REALS_OWNED_FMT", reals.owned or 0, reals.cap or 165), r = 0.84, g = 0.90, b = 0.98 })
    end
    if secDay > 0 and ns.FormatLockoutDuration then
        table.insert(cell.tipLines, { text = ns.L("LOCK_DAILY_RESET_FMT", ns.FormatLockoutDuration(secDay)), r = 0.72, g = 0.72, b = 0.72 })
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
    elseif col.def and col.def.usesTradeSkillCD and p.scanned == false then
        cell.txt:SetText(ns.L("LOCK_STATUS_UNCHECKED"))
        cell.txt:SetTextColor(0.70, 0.82, 0.96)
        cell:SetBackdropColor(0.11, 0.16, 0.26, 0.85)
        cell:SetBackdropBorderColor(0.32, 0.48, 0.72, 0.85)
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_UNCHECKED"), r = 0.72, g = 0.86, b = 1.0 })
    else
        cell.txt:SetText(ns.L("LOCK_STATUS_READY"))
        cell.txt:SetTextColor(0.42, 0.98, 0.52)
        cell:SetBackdropColor(0.10, 0.30, 0.15, 0.88)
        cell:SetBackdropBorderColor(0.34, 0.74, 0.42, 0.90)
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
        cell:SetBackdropColor(0.12, 0.32, 0.22, 0.88)
        cell:SetBackdropBorderColor(0.32, 0.76, 0.54, 0.90)
        table.insert(cell.tipLines, { text = ns.L("LOCK_TIP_WEEKLY_DONE"), r = 0.45, g = 0.95, b = 0.65 })
        for _, dq in ipairs(doneList) do
            table.insert(cell.tipLines, { text = "  [+] " .. (dq.title or "?"), r = 0.82, g = 0.95, b = 0.85 })
        end
    elseif #activeList > 0 then
        cell.txt:SetText(ns.L("LOCK_STATUS_LOG", #activeList))
        cell.txt:SetTextColor(0.62, 0.88, 1.0)
        cell:SetBackdropColor(0.12, 0.22, 0.36, 0.88)
        cell:SetBackdropBorderColor(0.36, 0.62, 0.90, 0.90)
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
            if (not soonest) or item.expire < soonest then soonest = item.expire end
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

local function PopulateCharacterRow(row, ch, cols, colW, cellW, kindCtx)
    local rec = ch.data or {}
    if ch.isCurrent then
        row.bg:SetColorTexture(0.20, 0.16, 0.09, 0.72)
    elseif kindCtx.zebraIdx % 2 == 1 then
        row.bg:SetColorTexture(0.12, 0.10, 0.08, 0.55)
    else
        row.bg:SetColorTexture(0.09, 0.08, 0.07, 0.42)
    end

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
                FillRaidCell(cell, col, rec, colW, kindCtx.now)
            elseif col.kind == "REAL" then
                FillRealCell(cell, col, rec, kindCtx.dayStart, kindCtx.secDay)
            elseif col.kind == "PROF" then
                FillProfCell(cell, col, rec, kindCtx.now)
            elseif col.kind == "WEEKLY" then
                FillWeeklyCell(cell, col, rec, kindCtx.now)
            elseif col.kind == "EXTRA_CD" then
                FillExtraCdCell(cell, col, rec, kindCtx.now)
            end
            cell:Show()
        else
            cell:Hide()
        end
    end
    row:Show()
end

function ns.CreateLockoutsPane(f, inset, SetBtnTooltip)
    local bar = CreateFrame("Frame", nil, inset)
    bar:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -140)
    bar:SetSize(632, 24)
    bar:Hide()
    f.lockoutsBar = bar

    local bRaids = ns.CreateFlatButton(bar, 134, 22, "DEFAULT")
    bRaids:SetPoint("LEFT", 0, 0)
    bRaids:SetScript("OnClick", function(self)
        local s = ns.EnsureSettings()
        local curPhase = s.lockoutsPhase or "P1"
        local opts = {
            { phase = "P1",  key = "LOCK_PHASE_P1" },
            { phase = "P2",  key = "LOCK_PHASE_P2" },
            { phase = "P3",  key = "LOCK_PHASE_P3" },
            { phase = "ALL", key = "LOCK_PHASE_ALL" },
        }
        local items = {}
        for _, o in ipairs(opts) do
            local mark = (s.lockoutsView == "RAIDS" and curPhase == o.phase) and "|cff44ee66[+]|r " or "|cff777777[ ]|r "
            table.insert(items, {
                label = mark .. ns.L(o.key),
                onSelect = function()
                    local st = ns.EnsureSettings()
                    st.lockoutsView  = "RAIDS"
                    st.lockoutsPhase = o.phase
                    ns.RefreshUI()
                end,
            })
        end
        if ns.ShowDropdownMenu then
            ns.ShowDropdownMenu(self, items)
        end
    end)
    f.btnLockRaids = bRaids

    local bDungs = ns.CreateFlatButton(bar, 138, 22, "DEFAULT")
    bDungs:SetPoint("LEFT", bRaids, "RIGHT", 4, 0)
    bDungs:SetScript("OnClick", function()
        ns.EnsureSettings().lockoutsView = "DUNGEONS"
        ns.RefreshUI()
    end)
    f.btnLockDungeons = bDungs

    local bProfs = ns.CreateFlatButton(bar, 148, 22, "DEFAULT")
    bProfs:SetPoint("LEFT", bDungs, "RIGHT", 4, 0)
    bProfs:SetScript("OnClick", function()
        ns.EnsureSettings().lockoutsView = "PROFS"
        ns.RefreshUI()
    end)
    f.btnLockProfs = bProfs

    local resetTxt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    resetTxt:SetPoint("LEFT", bProfs, "RIGHT", 6, 0)
    resetTxt:SetPoint("RIGHT", bar, "RIGHT", -2, 0)
    resetTxt:SetJustifyH("RIGHT")
    resetTxt:SetWordWrap(false)
    f.lockResetText = resetTxt

    local pane = CreateFrame("Frame", nil, inset, "BackdropTemplate")
    pane:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -172)
    pane:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 42)
    pane:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true,
        tileSize = 8,
        edgeSize = 10,
        insets   = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    pane:SetBackdropColor(0.06, 0.05, 0.04, 0.90)
    pane:SetBackdropBorderColor(0.45, 0.34, 0.18, 0.72)
    pane:Hide()
    f.lockoutsPane = pane

    local hdrBar = CreateHeaderStrip(pane)
    hdrBar:SetPoint("TOPLEFT", pane, "TOPLEFT", 6, -6)
    hdrBar:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -21, -6)
    pane.hdrBar = hdrBar

    local sf = CreateFrame("ScrollFrame", "MykolaLockoutsScrollFrame", pane)
    sf:SetPoint("TOPLEFT", pane, "TOPLEFT", 6, -34)
    sf:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -21, 6)
    pane.scrollFrame = sf

    local sc = CreateFrame("Frame", nil, sf)
    sc:SetSize(605, LOCK_ROW_H)
    sf:SetScrollChild(sc)
    pane.scrollChild = sc

    pane.contHdrs = { CreateHeaderStrip(sc), CreateHeaderStrip(sc) }
    pane.contHdrs[1]:Hide()
    pane.contHdrs[2]:Hide()

    if ns.AttachForeverScrollBar then
        local _, refreshScroll = ns.AttachForeverScrollBar(pane, sf, sc, LOCK_ROW_H)
        pane.refreshScroll = refreshScroll
    end

    local bRef = ns.CreateFlatButton(inset, 205, 26, "GREEN")
    bRef:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    bRef:SetScript("OnClick", function()
        if RequestRaidInfo then pcall(RequestRaidInfo) end
        if ns.ScanCharacterLockouts then ns.ScanCharacterLockouts("MANUAL") end
        ns.RefreshUI()
    end)
    if SetBtnTooltip then SetBtnTooltip(bRef, nil, "LOCK_TIP_REFRESH") end
    bRef:Hide()
    f.btnLockRefresh = bRef

    local bLog = ns.CreateFlatButton(inset, 206, 26, "DEFAULT")
    bLog:SetPoint("LEFT", bRef, "RIGHT", 8, 0)
    bLog:SetScript("OnClick", function()
        if ns.ToggleCombatLoggingManual then
            ns.ToggleCombatLoggingManual()
        end
    end)
    bLog:SetScript("OnEnter", function(self)
        local active = ns.IsCombatLoggingActive and ns.IsCombatLoggingActive()
        local adv = ns.IsAdvancedCombatLogEnabled and ns.IsAdvancedCombatLogEnabled()
        local s = ns.EnsureSettings()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L("LOCK_TIP_LOG_TITLE"), 1, 0.85, 0.25)
        GameTooltip:AddLine(ns.L(active and "LOCK_TIP_LOG_STATE_ON" or "LOCK_TIP_LOG_STATE_OFF"),
            active and 1.0 or 0.72, active and 0.35 or 0.80, active and 0.30 or 0.72, true)
        GameTooltip:AddLine(ns.L("LOCK_TIP_LOG_ADV", adv and "ON" or "OFF"),
            adv and 0.45 or 1.0, adv and 0.92 or 0.65, adv and 0.55 or 0.30, true)
        GameTooltip:AddLine(ns.L("LOCK_TIP_LOG_AUTO",
            s.autoCombatLogRaid and "ON" or "OFF",
            s.autoCombatLogDungeons and "ON" or "OFF"), 0.82, 0.88, 0.96, true)
        GameTooltip:AddLine(ns.L("LOCK_TIP_LOG_PATH"), 0.65, 0.65, 0.65, true)
        GameTooltip:Show()
    end)
    bLog:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bLog:Hide()
    f.btnLockCombatLog = bLog

    local bRem = ns.CreateFlatButton(inset, 205, 26, "RED")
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
    for _, btn in ipairs({ f.btnLockRaids, f.btnLockDungeons, f.btnLockProfs, f.btnLockRefresh, f.btnLockCombatLog, f.btnLockRemoveAlt }) do
        if btn then ns.ApplyFont(btn, "TAB") end
    end
    if f.lockResetText then ns.ApplyFont(f.lockResetText, "SMALL") end
    local pane = f.lockoutsPane
    if not pane then return end
    local strips = { pane.hdrBar }
    for _, ch in ipairs(pane.contHdrs or {}) do table.insert(strips, ch) end
    for _, st in ipairs(strips) do
        if st and st.charHdr then ns.ApplyFont(st.charHdr, "SMALL") end
        for _, hb in ipairs((st and st.hdrBtns) or {}) do
            if hb.txt then ns.ApplyFont(hb.txt, "SMALL") end
        end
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
    local viewMode = (s.lockoutsView == "PROFS" or s.lockoutsView == "DUNGEONS") and s.lockoutsView or "RAIDS"
    local phaseMode = s.lockoutsPhase or "P1"
    if phaseMode ~= "P1" and phaseMode ~= "P2" and phaseMode ~= "P3" and phaseMode ~= "ALL" then
        phaseMode = "P1"
    end

    if f.btnLockRaids then
        local phKey = "LOCK_PHASE_SHORT_" .. phaseMode
        f.btnLockRaids:SetText(ns.L("LOCK_MODE_RAIDS") .. ": " .. ns.L(phKey) .. " v")
        ns.SetButtonVariant(f.btnLockRaids, (viewMode == "RAIDS") and "ACTIVE" or "DEFAULT")
    end
    if f.btnLockDungeons then
        f.btnLockDungeons:SetText(ns.L("LOCK_MODE_DUNGEONS"))
        ns.SetButtonVariant(f.btnLockDungeons, (viewMode == "DUNGEONS") and "ACTIVE" or "DEFAULT")
    end
    if f.btnLockProfs then
        f.btnLockProfs:SetText(ns.L("LOCK_MODE_PROFS"))
        ns.SetButtonVariant(f.btnLockProfs, (viewMode == "PROFS") and "ACTIVE" or "DEFAULT")
    end

    local chars = ns.GetLockoutCharacters and ns.GetLockoutCharacters() or {}
    local now = time and time() or 0
    local dayStart = ns.GetDailyResetStart and ns.GetDailyResetStart() or 0
    local secDay   = ns.GetSecondsUntilDailyReset and ns.GetSecondsUntilDailyReset() or 0
    local secWeek  = ns.GetSecondsUntilWeeklyReset and ns.GetSecondsUntilWeeklyReset() or 0

    if f.lockResetText then
        if viewMode == "DUNGEONS" then
            local owned = 0
            for _, c in ipairs(chars) do
                if c.isCurrent and c.data and c.data.reals then
                    owned = tonumber(c.data.reals.owned) or 0
                    break
                end
            end
            local dTxt = (secDay > 0) and ns.L("LOCK_DAILY_RESET_FMT", ns.FormatLockoutDuration(secDay)) or ""
            local oTxt = ns.L("LOCK_REALS_OWNED_FMT", owned, 165)
            f.lockResetText:SetText("|cff9ec4de" .. dTxt .. "|r  |cffffd700" .. oTxt .. "|r")
        elseif secWeek > 0 then
            f.lockResetText:SetText("|cff9ec4de" .. ns.L("LOCK_RESET_FMT", ns.FormatLockoutDuration(secWeek)) .. "|r")
        else
            f.lockResetText:SetText("")
        end
    end

    if f.btnLockRefresh then f.btnLockRefresh:SetText(ns.L("LOCK_BTN_REFRESH")) end
    if f.btnLockCombatLog then
        local logOn = ns.IsCombatLoggingActive and ns.IsCombatLoggingActive()
        f.btnLockCombatLog:SetText(ns.L(logOn and "LOCK_BTN_LOG_ON" or "LOCK_BTN_LOG_OFF"))
        if ns.SetButtonVariant then
            ns.SetButtonVariant(f.btnLockCombatLog, logOn and "RED" or "DEFAULT")
        end
    end
    if f.btnLockRemoveAlt then f.btnLockRemoveAlt:SetText(ns.L("LOCK_BTN_REMOVE_ALT")) end

    local pane = f.lockoutsPane
    for _, r in ipairs(pane.rows or {}) do r:Hide() end

    local kindCtx = { now = now, dayStart = dayStart, secDay = secDay, zebraIdx = 0 }

    if viewMode == "DUNGEONS" then
        pane.hdrBar:Hide()
        pane.scrollFrame:ClearAllPoints()
        pane.scrollFrame:SetPoint("TOPLEFT", pane, "TOPLEFT", 6, -6)
        pane.scrollFrame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -21, 6)

        local blocks = {
            { title = ns.L("LOCK_CONT_EK"),  cols = ns.GetRealDungeonColumns and ns.GetRealDungeonColumns("EK") or {} },
            { title = ns.L("LOCK_CONT_KAL"), cols = ns.GetRealDungeonColumns and ns.GetRealDungeonColumns("KAL") or {} },
        }

        local yOff = 0
        local rowPoolIdx = 0
        for bIdx, blk in ipairs(blocks) do
            local cols = blk.cols
            local colCount = math.min(MAX_COLS, math.max(1, #cols))
            local colW = math.floor(478 / colCount)
            local cellW = math.max(30, colW - 4)

            local hdr = pane.contHdrs[bIdx]
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", pane.scrollChild, "TOPLEFT", 0, -yOff)
            PopulateHeaderStrip(hdr, blk.title, cols, colW, cellW)
            hdr:Show()
            yOff = yOff + HDR_H + 2

            for idx, ch in ipairs(chars) do
                rowPoolIdx = rowPoolIdx + 1
                kindCtx.zebraIdx = idx
                local row = EnsureLockRow(pane, rowPoolIdx)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", pane.scrollChild, "TOPLEFT", 0, -yOff)
                PopulateCharacterRow(row, ch, cols, colW, cellW, kindCtx)
                yOff = yOff + LOCK_ROW_H
            end
            if bIdx == 1 then yOff = yOff + 10 end
        end

        pane.scrollChild:SetHeight(math.max(LOCK_ROW_H, yOff))
        if pane.refreshScroll then pane.refreshScroll() end
        return
    end

    -- Standard single-table layout (RAIDS or PROFS)
    pane.contHdrs[1]:Hide()
    pane.contHdrs[2]:Hide()
    pane.hdrBar:Show()
    pane.scrollFrame:ClearAllPoints()
    pane.scrollFrame:SetPoint("TOPLEFT", pane, "TOPLEFT", 6, -34)
    pane.scrollFrame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -21, 6)

    local cols = ns.GetLockoutColumns and ns.GetLockoutColumns(viewMode, phaseMode, chars) or {}
    local colCount = math.min(MAX_COLS, math.max(1, #cols))
    local colW = math.floor(478 / colCount)
    local cellW = math.max(28, colW - 4)
    PopulateHeaderStrip(pane.hdrBar, ns.L("LOCK_COL_CHAR"), cols, colW, cellW)

    for idx, ch in ipairs(chars) do
        kindCtx.zebraIdx = idx
        local row = EnsureLockRow(pane, idx)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", pane.scrollChild, "TOPLEFT", 0, -(idx - 1) * LOCK_ROW_H)
        PopulateCharacterRow(row, ch, cols, colW, cellW, kindCtx)
    end

    pane.scrollChild:SetHeight(math.max(LOCK_ROW_H, #chars * LOCK_ROW_H))
    if pane.refreshScroll then
        pane.refreshScroll()
    end
end
