-- UI\TalentOverlays.lua: Non-intrusive overlays on Blizzard_PlayerSpells.TalentsFrame + Import Modal
local _, ns = ...

local EDGE = 2
local hookedTalentsFrame = false
local tipHooked = false
local advisorBar = nil
local sidePanel = nil
local reopenTab = nil
local buildMenu = nil
local importFrame = nil
local trackedButtons = setmetatable({}, { __mode = "k" })
local buttonOverlays = setmetatable({}, { __mode = "k" })
local talentTipAdded = setmetatable({}, { __mode = "k" })

local function ElevateOverlayFrame(frame, psf, tf, offset)
    if not frame then return end
    local psfStrata = (psf and psf.GetFrameStrata and psf:GetFrameStrata()) or "MEDIUM"
    local psfLv = (psf and psf.GetFrameLevel and tonumber(psf:GetFrameLevel())) or 1
    local tfLv = (tf and tf.GetFrameLevel and tonumber(tf:GetFrameLevel())) or 1
    local lv = math.max(psfLv, tfLv) + (offset or 40)
    if frame.SetFrameStrata then frame:SetFrameStrata(psfStrata) end
    if frame.SetFrameLevel then frame:SetFrameLevel(lv) end
    return lv
end

local function SetCrispFont(fs, size, flags)
    if not (fs and fs.GetFont and fs.SetFont) then return end
    local fontPath = (ns.GetFontPath and ns.GetFontPath()) or select(1, fs:GetFont()) or STANDARD_TEXT_FONT
    if fontPath then
        local ok = pcall(fs.SetFont, fs, fontPath, size, flags or "")
        if not ok and STANDARD_TEXT_FONT then
            pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, size, flags or "")
        end
    end
end

local function MakeEdge(parent, p1, p2, w, h)
    local t = parent:CreateTexture(nil, "OVERLAY", nil, 5)
    t:SetPoint(p1, parent, p1, 0, 0)
    t:SetPoint(p2, parent, p2, 0, 0)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    return t
end

local function GetOrCreateTalentOverlay(btn)
    local o = buttonOverlays[btn]
    if o then return o end

    o = CreateFrame("Frame", nil, btn)
    local anchor = btn.Icon or btn.icon or btn
    o:SetPoint("TOPLEFT", anchor, "TOPLEFT", -2, 2)
    o:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 2, -2)
    if o.SetFrameLevel and btn.GetFrameLevel then
        o:SetFrameLevel((tonumber(btn:GetFrameLevel()) or 1) + 8)
    end
    if o.EnableMouse then o:EnableMouse(false) end

    o.edges = {
        MakeEdge(o, "TOPLEFT",    "TOPRIGHT",    nil,  EDGE),
        MakeEdge(o, "BOTTOMLEFT", "BOTTOMRIGHT", nil,  EDGE),
        MakeEdge(o, "TOPLEFT",    "BOTTOMLEFT",  EDGE, nil),
        MakeEdge(o, "TOPRIGHT",   "BOTTOMRIGHT", EDGE, nil),
    }

    local pillBg = o:CreateTexture(nil, "OVERLAY", nil, 6)
    pillBg:SetHeight(14)
    pillBg:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", 1, 1)
    pillBg:SetColorTexture(0.05, 0.04, 0.03, 0.86)
    o.pillBg = pillBg

    local pill = o:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pill:SetDrawLayer("OVERLAY", 7)
    pill:SetPoint("LEFT", pillBg, "LEFT", 2, 0)
    SetCrispFont(pill, 11, "OUTLINE")
    o.pill = pill

    local nextBg = o:CreateTexture(nil, "OVERLAY", nil, 6)
    nextBg:SetSize(44, 14)
    nextBg:SetPoint("BOTTOM", o, "TOP", 0, 1)
    nextBg:SetColorTexture(0.14, 0.10, 0.02, 0.94)
    nextBg:Hide()
    o.nextBg = nextBg

    local nextTag = o:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nextTag:SetDrawLayer("OVERLAY", 7)
    nextTag:SetPoint("CENTER", nextBg, "CENTER", 0, 0)
    SetCrispFont(nextTag, 10, "OUTLINE")
    nextTag:SetText("|cffffd700" .. ns.L("TALENT_BADGE_NEXT") .. "|r")
    nextTag:Hide()
    o.nextTag = nextTag

    o:Hide()
    buttonOverlays[btn] = o
    trackedButtons[btn] = true
    return o
end

local function HideAllTalentOverlays()
    for btn in pairs(trackedButtons) do
        local o = buttonOverlays[btn]
        if o then o:Hide() end
    end
end

local function HideBuildMenu()
    if buildMenu then buildMenu:Hide() end
end

local function CreateOrUpdateReopenTab(tf, psf, eval, showDrawer)
    if not reopenTab then
        local rb = CreateFrame("Button", "MykolaTalentReopenTab", tf, "BackdropTemplate")
        rb:SetSize(94, 28)
        rb:SetPoint("TOPLEFT", psf, "TOPRIGHT", 2, -26)
        rb:SetClampedToScreen(true)
        rb:EnableMouse(true)
        rb:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile     = true,
            tileSize = 8,
            edgeSize = 10,
            insets   = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        rb:SetBackdropColor(0.10, 0.08, 0.05, 0.96)
        rb:SetBackdropBorderColor(0.78, 0.60, 0.24, 0.98)

        local hl = rb:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1.0, 0.85, 0.35, 0.16)

        local ic = rb:CreateTexture(nil, "ARTWORK")
        ic:SetSize(18, 18)
        ic:SetPoint("LEFT", 6, 0)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        rb.icon = ic

        local lbl = rb:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetPoint("LEFT", ic, "RIGHT", 4, 0)
        lbl:SetPoint("RIGHT", -5, 0)
        lbl:SetJustifyH("CENTER")
        lbl:SetTextColor(1, 0.86, 0.35)
        SetCrispFont(lbl, 11)
        rb.lbl = lbl

        rb:SetScript("OnClick", function()
            ns.EnsureSettings().showTalentDrawer = true
            ns.RefreshTalentOverlays()
        end)
        rb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(ns.L("TALENT_DRAWER_TITLE"), 1, 0.85, 0.25)
            GameTooltip:Show()
        end)
        rb:SetScript("OnLeave", function() GameTooltip:Hide() end)

        reopenTab = rb
    end

    ElevateOverlayFrame(reopenTab, psf, tf, 600)
    reopenTab:SetShown(not showDrawer)
    if not showDrawer then
        local openLbl = ns.L("TALENT_DRAWER_OPEN"):gsub("%s*>>$", "")
        reopenTab.lbl:SetText("<< " .. openLbl)
        if eval and eval.build and ns.GetBuildIcon then
            reopenTab.icon:SetTexture(ns.GetBuildIcon(eval.build))
        else
            reopenTab.icon:SetTexture(ns.ICON_FALLBACK)
        end
    end
end

local function CreateOrUpdateSidePanel(tf, eval)
    if not tf then return end
    local psf = rawget(_G, "PlayerSpellsFrame") or tf:GetParent() or tf
    if not sidePanel then
        local sp = CreateFrame("Frame", "MykolaTalentSidePanel", tf, "BackdropTemplate")
        sp:SetWidth(296)
        sp:EnableMouse(true)
        sp:SetClampedToScreen(true)
        sp:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile     = true,
            tileSize = 10,
            edgeSize = 12,
            insets   = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        sp:SetBackdropColor(0.06, 0.05, 0.04, 0.98)
        sp:SetBackdropBorderColor(0.68, 0.52, 0.24, 0.98)

        -- Solid opaque backing so underlying quest tracker never bleeds through
        local solidBg = sp:CreateTexture(nil, "BACKGROUND", nil, -1)
        solidBg:SetPoint("TOPLEFT", 3, -3)
        solidBg:SetPoint("BOTTOMRIGHT", -3, 3)
        solidBg:SetColorTexture(0.06, 0.05, 0.04, 0.98)

        -- Anchor right of PlayerSpellsFrame, clamped cleanly to screen
        sp:SetPoint("TOPLEFT", psf, "TOPRIGHT", 2, -24)
        sp:SetPoint("BOTTOMLEFT", psf, "BOTTOMRIGHT", 2, 16)

        local hdr = sp:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hdr:SetPoint("TOPLEFT", 10, -10)
        hdr:SetPoint("TOPRIGHT", -30, -10)
        hdr:SetJustifyH("LEFT")
        hdr:SetTextColor(1, 0.84, 0.35)
        SetCrispFont(hdr, 14)
        sp.hdr = hdr

        local closeSp = CreateFrame("Button", nil, sp, "UIPanelCloseButton")
        closeSp:SetSize(24, 24)
        closeSp:SetPoint("TOPRIGHT", -3, -3)
        closeSp:SetFrameLevel((sp:GetFrameLevel() or 1) + 15)
        closeSp:SetScript("OnClick", function()
            ns.EnsureSettings().showTalentDrawer = false
            ns.RefreshTalentOverlays()
        end)

        local specLbl = sp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        specLbl:SetPoint("TOPLEFT", 10, -30)
        specLbl:SetPoint("RIGHT", -10, 0)
        specLbl:SetJustifyH("LEFT")
        specLbl:SetTextColor(0.72, 0.88, 1.0)
        SetCrispFont(specLbl, 12)
        sp.specLbl = specLbl

        local topDiv = sp:CreateTexture(nil, "BORDER")
        topDiv:SetHeight(1)
        topDiv:SetPoint("TOPLEFT", 10, -48)
        topDiv:SetPoint("TOPRIGHT", -10, -48)
        topDiv:SetColorTexture(0.52, 0.40, 0.20, 0.55)

        sp.buildBtns = {}
        sp.stepBtns  = {}

        local stepHdr = sp:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        stepHdr:SetJustifyH("LEFT")
        stepHdr:SetTextColor(1, 0.86, 0.42)
        SetCrispFont(stepHdr, 13)
        sp.stepHdr = stepHdr

        local impSp = CreateFrame("Button", nil, sp, "UIPanelButtonTemplate")
        impSp:SetSize(134, 26)
        impSp:SetPoint("BOTTOMLEFT", 10, 10)
        if impSp.GetFontString then SetCrispFont(impSp:GetFontString(), 12) end
        impSp:SetScript("OnClick", function()
            ns.ShowTalentImportModal(ns.GetPlayerClassFile())
        end)
        sp.impBtn = impSp

        local mapSp = CreateFrame("Button", nil, sp, "UIPanelButtonTemplate")
        mapSp:SetSize(134, 26)
        mapSp:SetPoint("BOTTOMRIGHT", -10, 10)
        if mapSp.GetFontString then SetCrispFont(mapSp:GetFontString(), 12) end
        mapSp:SetScript("OnClick", function()
            if ns.ShowMainFrameTab then ns.ShowMainFrameTab("BUILDS") end
        end)
        sp.mapBtn = mapSp

        sidePanel = sp
    end

    ElevateOverlayFrame(sidePanel, psf, tf, 600)
    local settings = ns.EnsureSettings()
    local showDrawer = (settings.showTalentDrawer ~= false)
    CreateOrUpdateReopenTab(tf, psf, eval, showDrawer)
    sidePanel:SetShown(showDrawer)
    if not showDrawer then return end

    local classFile = ns.GetPlayerClassFile()
    local specIdx = (ns.GetActiveSpecIndex and ns.GetActiveSpecIndex()) or 1
    sidePanel.hdr:SetText(ns.L("TALENT_DRAWER_TITLE"))
    sidePanel.specLbl:SetText(ns.L("TALENT_SPEC_SYNC_FMT", specIdx, ns.GetClassDisplayName(classFile)))
    sidePanel.impBtn:SetText(ns.L("TALENT_BTN_IMPORT"))
    sidePanel.mapBtn:SetText(ns.L("TAB_BUILDS"))

    local builds = ns.GetBuildsForClass(classFile)
    local selID = ns.GetSelectedBuildID(classFile)
    for _, b in ipairs(sidePanel.buildBtns) do b:Hide() end

    local y = -55
    for idx, b in ipairs(builds) do
        local btn = sidePanel.buildBtns[idx]
        if not btn then
            btn = CreateFrame("Button", nil, sidePanel, "BackdropTemplate")
            btn:SetSize(276, 46)
            btn:SetBackdrop({
                bgFile   = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile     = true,
                tileSize = 8,
                edgeSize = 8,
                insets   = { left = 2, right = 2, top = 2, bottom = 2 },
            })
            local hl = btn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1.0, 0.85, 0.35, 0.12)

            local iconBorder = btn:CreateTexture(nil, "BORDER")
            iconBorder:SetSize(32, 32)
            iconBorder:SetPoint("LEFT", 7, 0)
            btn.iconBorder = iconBorder

            local icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetSize(30, 30)
            icon:SetPoint("CENTER", iconBorder, "CENTER", 0, 0)
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            btn.icon = icon

            local checkTex = btn:CreateTexture(nil, "OVERLAY")
            checkTex:SetSize(18, 18)
            checkTex:SetPoint("RIGHT", -7, 0)
            checkTex:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
            btn.checkTex = checkTex

            local titleTxt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            titleTxt:SetPoint("TOPLEFT", iconBorder, "TOPRIGHT", 8, -1)
            titleTxt:SetPoint("RIGHT", checkTex, "LEFT", -5, 0)
            titleTxt:SetJustifyH("LEFT")
            titleTxt:SetWordWrap(false)
            SetCrispFont(titleTxt, 12)
            btn.titleTxt = titleTxt

            local subTxt = btn:CreateFontString(nil, "OVERLAY", "GameFontDisable")
            subTxt:SetPoint("BOTTOMLEFT", iconBorder, "BOTTOMRIGHT", 8, 1)
            subTxt:SetPoint("RIGHT", checkTex, "LEFT", -5, 0)
            subTxt:SetJustifyH("LEFT")
            subTxt:SetWordWrap(false)
            SetCrispFont(subTxt, 11)
            btn.subTxt = subTxt

            btn:SetScript("OnEnter", function(self)
                if not self._buildObj then return end
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetText(ns.GetBuildTitle(self._buildObj), 1, 0.85, 0.25)
                GameTooltip:AddLine(ns.GetBuildSummary(self._buildObj), 0.92, 0.90, 0.82, true)
                GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

            sidePanel.buildBtns[idx] = btn
        end
        btn._buildObj = b
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", 10, y)
        local isSel = (b.id == selID)
        local rc = (ns.ROLE_COLORS and ns.ROLE_COLORS[b.role]) or { 0.85, 0.85, 0.85 }
        local rHex = string.format("%02x%02x%02x", math.floor(rc[1]*255), math.floor(rc[2]*255), math.floor(rc[3]*255))
        btn.icon:SetTexture(ns.GetBuildIcon and ns.GetBuildIcon(b) or ns.ICON_FALLBACK)
        btn.iconBorder:SetColorTexture(rc[1], rc[2], rc[3], 0.95)
        btn.checkTex:SetShown(isSel)

        if isSel then
            btn:SetBackdropColor(0.22, 0.18, 0.08, 0.96)
            btn:SetBackdropBorderColor(1.00, 0.80, 0.20, 1.00)
        else
            btn:SetBackdropColor(0.11, 0.09, 0.07, 0.90)
            btn:SetBackdropBorderColor(0.38, 0.30, 0.18, 0.72)
        end

        local rawTitle = ns.GetBuildTitle(b):gsub("%s*%([^)]*%)$", "")
        btn.titleTxt:SetText((isSel and "|cffffe588" or "|cffe8decb") .. rawTitle .. "|r")
        btn.subTxt:SetText(string.format("|cff%s%s|r  |cffbfb29a%s|r", rHex, b.role or "?", b.split or ""))
        btn:SetScript("OnClick", function()
            ns.SelectTalentBuild(b.id, classFile)
            if ns.RefreshUI then ns.RefreshUI() end
        end)
        btn:Show()
        y = y - 50
    end

    y = y - 6
    sidePanel.stepHdr:ClearAllPoints()
    sidePanel.stepHdr:SetPoint("TOPLEFT", 10, y)
    sidePanel.stepHdr:SetText(ns.L("TALENT_DRAWER_NEXT_HDR", eval and eval.matchedPts or 0, eval and eval.totalTarget or 51))
    y = y - 20

    for _, sb in ipairs(sidePanel.stepBtns) do sb:Hide() end
    local panelH = sidePanel:GetHeight() or 580
    local maxSteps = math.max(0, math.floor((panelH + y - 48) / 43))
    sidePanel.stepHdr:SetShown(maxSteps > 0)
    local shown = 0
    for _, st in ipairs((eval and eval.steps) or {}) do
        if not st.done then
            shown = shown + 1
            if shown > maxSteps then break end
            local sb = sidePanel.stepBtns[shown]
            if not sb then
                sb = CreateFrame("Button", nil, sidePanel, "BackdropTemplate")
                sb:SetSize(276, 40)
                sb:SetBackdrop({
                    bgFile   = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile     = true,
                    tileSize = 6,
                    edgeSize = 6,
                    insets   = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                local hl = sb:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints()
                hl:SetColorTexture(0.95, 0.80, 0.30, 0.12)

                local ib = sb:CreateTexture(nil, "BORDER")
                ib:SetSize(28, 28)
                ib:SetPoint("LEFT", 6, 0)
                sb.iconBorder = ib

                local ic = sb:CreateTexture(nil, "ARTWORK")
                ic:SetSize(26, 26)
                ic:SetPoint("CENTER", ib, "CENTER", 0, 0)
                ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                sb.icon = ic

                local rkTxt = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                rkTxt:SetPoint("TOPRIGHT", -7, -4)
                rkTxt:SetWidth(40)
                rkTxt:SetJustifyH("RIGHT")
                SetCrispFont(rkTxt, 12)
                sb.rkTxt = rkTxt

                local nmTxt = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                nmTxt:SetPoint("TOPLEFT", ib, "TOPRIGHT", 8, 0)
                nmTxt:SetPoint("RIGHT", rkTxt, "LEFT", -4, 0)
                nmTxt:SetJustifyH("LEFT")
                nmTxt:SetWordWrap(false)
                SetCrispFont(nmTxt, 12)
                sb.nmTxt = nmTxt

                local lvTxt = sb:CreateFontString(nil, "OVERLAY", "GameFontDisable")
                lvTxt:SetPoint("BOTTOMLEFT", ib, "BOTTOMRIGHT", 8, 0)
                lvTxt:SetPoint("RIGHT", -7, 0)
                lvTxt:SetJustifyH("LEFT")
                lvTxt:SetWordWrap(false)
                SetCrispFont(lvTxt, 11)
                sb.lvTxt = lvTxt

                sb:SetScript("OnEnter", function(self)
                    local d = self._stepObj
                    if not d then return end
                    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                    if d.spellID and GameTooltip.SetSpellByID then
                        pcall(GameTooltip.SetSpellByID, GameTooltip, d.spellID)
                    end
                    if GameTooltip:NumLines() == 0 then
                        GameTooltip:SetText(d.name or "?", 1, 0.85, 0.25)
                    end
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(string.format("%s#%d | %s %s (%d/%d)", ns.L("PREFIX"), d.idx or 0, ns.L("TALENT_LVL_TAG"), d.lvl or "?", d.cur or 0, d.target or 1), 1, 0.88, 0.45, true)
                    GameTooltip:Show()
                end)
                sb:SetScript("OnLeave", function() GameTooltip:Hide() end)

                sidePanel.stepBtns[shown] = sb
            end
            sb._stepObj = st
            sb:ClearAllPoints()
            sb:SetPoint("TOPLEFT", 10, y)
            sb.icon:SetTexture(ns.GetSpellIconTexture and ns.GetSpellIconTexture(st.spellID) or ns.ICON_FALLBACK)
            if st.isNext then
                sb:SetBackdropColor(0.20, 0.16, 0.06, 0.92)
                sb:SetBackdropBorderColor(1.00, 0.82, 0.15, 0.95)
                sb.iconBorder:SetColorTexture(1.00, 0.82, 0.12, 1.0)
                sb.nmTxt:SetText(string.format("|cffffd700#%d %s|r", st.idx, st.name))
                sb.rkTxt:SetText(string.format("|cffffd700%d/%d|r", st.cur, st.target))
                sb.lvTxt:SetText("|cffffd700" .. ns.L("TALENT_LVL_SHORT", st.lvl) .. "  " .. ns.L("TALENT_BAR_NEXT_NOW") .. "|r")
            else
                sb:SetBackdropColor(0.10, 0.08, 0.06, 0.80)
                sb:SetBackdropBorderColor(0.32, 0.28, 0.22, 0.55)
                sb.iconBorder:SetColorTexture(0.28, 0.78, 1.00, 0.85)
                sb.nmTxt:SetText(string.format("|cffd8ecff#%d %s|r", st.idx, st.name))
                sb.rkTxt:SetText(string.format("|cff9ad4ff%d/%d|r", st.cur, st.target))
                sb.lvTxt:SetText("|cffbfb29a" .. ns.L("TALENT_LVL_SHORT", st.lvl) .. "|r")
            end
            sb:Show()
            y = y - 43
        end
    end
end

local function ShowBuildMenu(anchorBtn, classFile)
    if not buildMenu then
        buildMenu = CreateFrame("Frame", "MykolaTalentBuildMenu", UIParent, "BackdropTemplate")
        buildMenu:SetFrameStrata("FULLSCREEN_DIALOG")
        buildMenu:SetFrameLevel(900)
        buildMenu:SetClampedToScreen(true)
        buildMenu:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile     = true,
            tileSize = 8,
            edgeSize = 10,
            insets   = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        buildMenu:SetBackdropColor(0.10, 0.08, 0.06, 0.97)
        buildMenu:SetBackdropBorderColor(0.62, 0.48, 0.22, 0.95)
        buildMenu.btns = {}
        buildMenu:SetScript("OnHide", function() end)
    end

    buildMenu:SetFrameStrata("FULLSCREEN_DIALOG")
    buildMenu:SetFrameLevel(900)

    if buildMenu:IsShown() and buildMenu._owner == anchorBtn then
        buildMenu:Hide()
        return
    end
    buildMenu._owner = anchorBtn

    for _, b in ipairs(buildMenu.btns) do b:Hide() end

    local builds = ns.GetBuildsForClass(classFile)
    local selID = ns.GetSelectedBuildID(classFile)
    local rowH = 28
    local w = 346
    for idx, b in ipairs(builds) do
        local btn = buildMenu.btns[idx]
        if not btn then
            btn = CreateFrame("Button", nil, buildMenu, "BackdropTemplate")
            btn:SetHeight(rowH - 2)
            local hl = btn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(0.90, 0.72, 0.28, 0.20)

            local ic = btn:CreateTexture(nil, "ARTWORK")
            ic:SetSize(20, 20)
            ic:SetPoint("LEFT", 6, 0)
            ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            btn.icon = ic

            local chk = btn:CreateTexture(nil, "OVERLAY")
            chk:SetSize(14, 14)
            chk:SetPoint("RIGHT", -6, 0)
            chk:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
            btn.checkTex = chk

            local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            txt:SetPoint("LEFT", ic, "RIGHT", 7, 0)
            txt:SetPoint("RIGHT", chk, "LEFT", -6, 0)
            txt:SetJustifyH("LEFT")
            txt:SetWordWrap(false)
            SetCrispFont(txt, 12)
            btn.txt = txt
            buildMenu.btns[idx] = btn
        end
        btn:SetWidth(w - 10)
        btn:SetPoint("TOPLEFT", buildMenu, "TOPLEFT", 5, -5 - (idx - 1) * rowH)
        local isSel = (b.id == selID)
        btn.icon:SetTexture(ns.GetBuildIcon and ns.GetBuildIcon(b) or ns.ICON_FALLBACK)
        btn.checkTex:SetShown(isSel)
        local rc = (ns.ROLE_COLORS and ns.ROLE_COLORS[b.role]) or { 0.85, 0.85, 0.85 }
        local rHex = string.format("%02x%02x%02x", math.floor(rc[1]*255), math.floor(rc[2]*255), math.floor(rc[3]*255))
        local title = ns.GetBuildTitle(b)
        btn.txt:SetText(string.format("|cff%s[%s]|r %s", rHex, b.role or "?", title))
        btn:SetScript("OnClick", function()
            buildMenu:Hide()
            ns.SelectTalentBuild(b.id, classFile)
            if ns.RefreshUI then ns.RefreshUI() end
        end)
        btn:Show()
    end

    buildMenu:SetSize(w, math.max(30, #builds * rowH + 10))
    buildMenu:ClearAllPoints()
    buildMenu:SetPoint("TOPLEFT", anchorBtn, "BOTTOMLEFT", 0, -2)
    buildMenu:Show()
end

function ns.ShowTalentImportModal(defaultClass, onImportedCallback, prefillText)
    if not importFrame then
        local f = CreateFrame("Frame", "MykolaTalentImportModal", UIParent, "BackdropTemplate")
        f:SetSize(460, 198)
        f:SetPoint("CENTER", 0, 40)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile     = true,
            tileSize = 12,
            edgeSize = 14,
            insets   = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        f:SetBackdropColor(0.10, 0.08, 0.06, 0.97)
        f:SetBackdropBorderColor(0.65, 0.50, 0.22, 0.96)
        if UISpecialFrames then
            table.insert(UISpecialFrames, "MykolaTalentImportModal")
        end

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetTextColor(1, 0.84, 0.35)
        f.title = title

        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -3, -3)
        close:SetFrameLevel((f:GetFrameLevel() or 1) + 15)
        close:SetScript("OnClick", function() f:Hide() end)

        local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOPLEFT", 12, -32)
        hint:SetPoint("RIGHT", -12, 0)
        hint:SetJustifyH("LEFT")
        hint:SetTextColor(0.84, 0.78, 0.66)
        f.hint = hint

        local nameLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        nameLbl:SetPoint("TOPLEFT", 12, -62)
        nameLbl:SetTextColor(1, 0.88, 0.52)
        f.nameLbl = nameLbl

        local nameBox = CreateFrame("EditBox", "MykolaTalentImportName", f, "InputBoxTemplate")
        nameBox:SetSize(196, 20)
        nameBox:SetPoint("LEFT", nameLbl, "RIGHT", 8, 0)
        nameBox:SetAutoFocus(false)
        f.nameBox = nameBox

        local btnFillCur = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        btnFillCur:SetSize(140, 20)
        btnFillCur:SetPoint("RIGHT", f, "RIGHT", -12, 0)
        btnFillCur:SetPoint("TOP", nameBox, "TOP", 0, 0)
        btnFillCur:SetScript("OnClick", function()
            local cls = ns.GetPlayerClassFile and ns.GetPlayerClassFile() or f._targetClass
            local code = ns.ExportCurrentTalentsToCode and ns.ExportCurrentTalentsToCode(cls) or ""
            if not code or code == "" then
                f.statusLbl:SetText("|cffffaa44" .. ns.L("TALENT_SAVE_EMPTY") .. "|r")
                return
            end
            f._targetClass = cls
            f.codeBox:SetText(code)
            f.statusLbl:SetText("")
            f.nameBox:SetFocus()
        end)
        f.btnFillCurrent = btnFillCur

        local codeLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        codeLbl:SetPoint("TOPLEFT", 12, -88)
        codeLbl:SetTextColor(1, 0.88, 0.52)
        f.codeLbl = codeLbl

        local codeBg = CreateFrame("Frame", nil, f, "BackdropTemplate")
        codeBg:SetPoint("TOPLEFT", 12, -104)
        codeBg:SetPoint("BOTTOMRIGHT", -12, 42)
        codeBg:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile     = true,
            tileSize = 8,
            edgeSize = 10,
            insets   = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        codeBg:SetBackdropColor(0.05, 0.04, 0.03, 0.95)
        codeBg:SetBackdropBorderColor(0.45, 0.34, 0.18, 0.85)

        local codeBox = CreateFrame("EditBox", "MykolaTalentImportCode", codeBg)
        codeBox:SetPoint("TOPLEFT", 6, -5)
        codeBox:SetPoint("BOTTOMRIGHT", -6, 5)
        codeBox:SetMultiLine(true)
        codeBox:SetAutoFocus(false)
        codeBox:SetFontObject(GameFontHighlightSmall)
        codeBox:SetScript("OnEscapePressed", function() f:Hide() end)
        f.codeBox = codeBox

        local statusLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusLbl:SetPoint("BOTTOMLEFT", 12, 16)
        statusLbl:SetPoint("RIGHT", -210, 0)
        statusLbl:SetJustifyH("LEFT")
        statusLbl:SetWordWrap(false)
        f.statusLbl = statusLbl

        local btnCancel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        btnCancel:SetSize(88, 22)
        btnCancel:SetPoint("BOTTOMRIGHT", -12, 11)
        btnCancel:SetScript("OnClick", function() f:Hide() end)
        f.btnCancel = btnCancel

        local btnApply = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        btnApply:SetSize(106, 22)
        btnApply:SetPoint("RIGHT", btnCancel, "LEFT", -6, 0)
        btnApply:SetScript("OnClick", function()
            local raw = f.codeBox:GetText() or ""
            local nm  = f.nameBox:GetText() or ""
            local parsed, errKey = ns.ImportCustomBuild(raw, f._targetClass, nm)
            if not parsed then
                f.statusLbl:SetText("|cffff5544" .. ns.L(errKey or "TALENT_IMPORT_BAD") .. "|r")
                return
            end
            f.statusLbl:SetText("|cff44ee66" .. ns.L("TALENT_IMPORT_OK", parsed.split) .. "|r")
            f:Hide()
            if f._callback then f._callback(parsed) end
            if ns.RefreshTalentOverlays then ns.RefreshTalentOverlays() end
            if ns.RefreshUI then ns.RefreshUI() end
        end)
        f.btnApply = btnApply

        importFrame = f
    end

    importFrame._targetClass = defaultClass or ns.GetPlayerClassFile()
    importFrame._callback = onImportedCallback
    importFrame.title:SetText(ns.L("TALENT_IMPORT_TITLE"))
    importFrame.hint:SetText(ns.L("TALENT_IMPORT_HINT"))
    importFrame.nameLbl:SetText(ns.L("TALENT_IMPORT_NAME_LBL"))
    importFrame.codeLbl:SetText(ns.L("TALENT_IMPORT_CODE_LBL"))
    importFrame.btnApply:SetText(ns.L("TALENT_IMPORT_APPLY"))
    importFrame.btnCancel:SetText(ns.L("EXP_CLOSE"))
    if importFrame.btnFillCurrent then
        importFrame.btnFillCurrent:SetText(ns.L("TALENT_BTN_USE_CURRENT"))
    end
    importFrame.nameBox:SetText("")
    importFrame.codeBox:SetText(prefillText or "")
    importFrame.statusLbl:SetText("")
    importFrame:Show()
    if prefillText and prefillText ~= "" then
        importFrame.codeBox:SetFocus()
        importFrame.codeBox:HighlightText()
    else
        importFrame.codeBox:SetFocus()
    end
end

local function CreateOrUpdateAdvisorBar(tf)
    if not tf then return nil end
    local psf = rawget(_G, "PlayerSpellsFrame") or tf:GetParent() or tf
    if not advisorBar then
        -- Anchor strictly between Spec tabs (Дополнительное <= ~324px) and Search box (Поиск ~812px), centered vertically with Search
        local bar = CreateFrame("Frame", "MykolaTalentAdvisorBar", tf, "BackdropTemplate")
        bar:SetHeight(26)
        bar:SetPoint("TOPLEFT", psf, "TOPLEFT", 384, -42)
        bar:SetPoint("TOPRIGHT", psf, "TOPRIGHT", -230, -42)
        bar:EnableMouse(true)
        bar:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile     = true,
            tileSize = 8,
            edgeSize = 10,
            insets   = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        bar:SetBackdropColor(0.09, 0.07, 0.05, 0.96)
        bar:SetBackdropBorderColor(0.62, 0.48, 0.22, 0.95)

        local barIcon = bar:CreateTexture(nil, "ARTWORK")
        barIcon:SetSize(18, 18)
        barIcon:SetPoint("LEFT", bar, "LEFT", 6, 0)
        barIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        bar.icon = barIcon

        local selBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        selBtn:SetSize(180, 20)
        selBtn:SetPoint("LEFT", barIcon, "RIGHT", 4, 0)
        if selBtn.GetFontString then SetCrispFont(selBtn:GetFontString(), 11) end
        selBtn:SetScript("OnClick", function(self)
            ShowBuildMenu(self, ns.GetPlayerClassFile())
        end)
        bar.selBtn = selBtn

        local drawerBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        drawerBtn:SetSize(72, 20)
        drawerBtn:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
        if drawerBtn.GetFontString then SetCrispFont(drawerBtn:GetFontString(), 11) end
        drawerBtn:SetScript("OnClick", function()
            local s = ns.EnsureSettings()
            s.showTalentDrawer = not (s.showTalentDrawer ~= false)
            ns.RefreshTalentOverlays()
        end)
        bar.drawerBtn = drawerBtn

        local impBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        impBtn:SetSize(64, 20)
        impBtn:SetPoint("RIGHT", drawerBtn, "LEFT", -4, 0)
        if impBtn.GetFontString then SetCrispFont(impBtn:GetFontString(), 11) end
        impBtn:SetScript("OnClick", function()
            HideBuildMenu()
            ns.ShowTalentImportModal(ns.GetPlayerClassFile())
        end)
        bar.impBtn = impBtn

        local cbOv = CreateFrame("CheckButton", "MykolaCbTalentOverlays", bar, "UICheckButtonTemplate")
        cbOv:SetSize(20, 20)
        cbOv:SetPoint("RIGHT", impBtn, "LEFT", -3, 0)
        cbOv:SetScript("OnClick", function(self)
            ns.EnsureSettings().showTalentOverlays = self:GetChecked() and true or false
            ns.RefreshTalentOverlays()
        end)
        cbOv:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(ns.L("TIP_TALENT_OVERLAYS"), 1, 0.88, 0.45, true)
            GameTooltip:Show()
        end)
        cbOv:SetScript("OnLeave", function() GameTooltip:Hide() end)
        bar.cbOv = cbOv

        local progTxt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        progTxt:SetPoint("LEFT", selBtn, "RIGHT", 7, 0)
        progTxt:SetPoint("RIGHT", cbOv, "LEFT", -5, 0)
        progTxt:SetJustifyH("LEFT")
        progTxt:SetWordWrap(false)
        SetCrispFont(progTxt, 11.5)
        bar.progTxt = progTxt

        bar:SetScript("OnHide", HideBuildMenu)
        advisorBar = bar
    end

    local barLv = ElevateOverlayFrame(advisorBar, psf, tf, 600) or 600
    for _, ctrl in ipairs({ advisorBar.selBtn, advisorBar.drawerBtn, advisorBar.impBtn, advisorBar.cbOv }) do
        if ctrl and ctrl.SetFrameLevel then
            ctrl:SetFrameLevel(barLv + 5)
        end
    end

    local eval = ns.EvaluateTalentPlan and ns.EvaluateTalentPlan(ns.GetPlayerClassFile())
    local settings = ns.EnsureSettings()
    local showDrawer = (settings.showTalentDrawer ~= false)
    advisorBar.cbOv:SetChecked(settings.showTalentOverlays ~= false)
    advisorBar.impBtn:SetText(ns.L("TALENT_BTN_IMPORT"))
    advisorBar.drawerBtn:SetText(showDrawer and ns.L("TALENT_DRAWER_HIDE") or ns.L("TALENT_DRAWER_OPEN"))
    if eval and eval.build then
        if advisorBar.icon then
            advisorBar.icon:SetTexture(ns.GetBuildIcon and ns.GetBuildIcon(eval.build) or ns.ICON_FALLBACK)
        end
        local shortTitle = ns.GetBuildTitle(eval.build):gsub("%s*%([^)]*%)$", "")
        advisorBar.selBtn:SetText(shortTitle .. " v")
        local nextStr = ""
        if eval.nextNodeID and eval.byNode[eval.nextNodeID] then
            local rec = eval.byNode[eval.nextNodeID]
            local label = (eval.unspentPts or 0) > 0 and ns.L("TALENT_BAR_NEXT_NOW") or ns.L("TALENT_BAR_NEXT_SOON")
            nextStr = string.format(" |cffffd700%s:|r |cfffff0b8%s|r", label, rec.name or "?")
        else
            nextStr = " |cff44ee66" .. ns.L("TALENT_BAR_COMPLETE") .. "|r"
        end
        advisorBar.progTxt:SetText(string.format("|cff88ee88%d/%d|r%s", eval.matchedPts or 0, eval.totalTarget or 51, nextStr))
    end
    CreateOrUpdateSidePanel(tf, eval)
    return eval
end

local function ApplyButtonOverlay(btn, eval, showOverlays)
    local getNode = btn and btn.GetNodeID
    local nodeID = (type(getNode) == "function" and btn:GetNodeID()) or (type(btn.nodeInfo) == "table" and btn.nodeInfo.ID)
    if not (showOverlays and eval and eval.byNode and nodeID) then
        if buttonOverlays[btn] then buttonOverlays[btn]:Hide() end
        return
    end
    local rec = eval.byNode[nodeID]
    if not rec then
        if buttonOverlays[btn] then buttonOverlays[btn]:Hide() end
        return
    end

    local o = GetOrCreateTalentOverlay(btn)
    local r, g, b, a = 0.28, 0.78, 1.00, 0.90
    if rec.state == "NEXT" then
        r, g, b, a = 1.00, 0.82, 0.12, 1.00
    elseif rec.state == "DONE" then
        r, g, b, a = 0.22, 0.88, 0.34, 0.86
    elseif rec.state == "EXTRA" then
        r, g, b, a = 1.00, 0.36, 0.20, 0.94
    end
    for _, edge in ipairs(o.edges) do
        edge:SetColorTexture(r, g, b, a)
    end

    local hex = "66ccff"
    if rec.state == "NEXT" then
        hex = "ffd700"
    elseif rec.state == "DONE" then
        hex = "44ee66"
    elseif rec.state == "EXTRA" then
        hex = "ff5533"
    end
    if rec.target and rec.target > 0 then
        SetCrispFont(o.pill, 11, "OUTLINE")
        o.pill:SetText(string.format("|cff%s%d/%d|r", hex, rec.cur or 0, rec.target))
    else
        SetCrispFont(o.pill, 11, "OUTLINE")
        o.pill:SetText(string.format("|cff%s+%d|r", hex, rec.cur or 0))
    end
    if o.pillBg and o.pill.GetStringWidth then
        local pw = math.max(22, math.floor((o.pill:GetStringWidth() or 18) + 6))
        o.pillBg:SetWidth(pw)
    end

    local isNext = (rec.state == "NEXT")
    if o.nextBg then o.nextBg:SetShown(isNext) end
    if o.nextTag then
        SetCrispFont(o.nextTag, 10, "OUTLINE")
        o.nextTag:SetText("|cffffd700" .. ns.L("TALENT_BADGE_NEXT") .. "|r")
        o.nextTag:SetShown(isNext)
    end
    o:Show()
end

function ns.RefreshTalentOverlays()
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    local psf = rawget(_G, "PlayerSpellsFrame")
    local tf = psf and psf.TalentsFrame
    if not (tf and tf.IsShown and tf:IsShown()) then
        HideAllTalentOverlays()
        return
    end

    local eval = CreateOrUpdateAdvisorBar(tf)
    local showOverlays = (ns.EnsureSettings().showTalentOverlays ~= false)
    if not showOverlays then
        HideAllTalentOverlays()
        return
    end

    if type(tf.EnumerateAllTalentButtons) == "function" then
        local ok, iter, state, k = pcall(tf.EnumerateAllTalentButtons, tf)
        if ok and iter then
            for btn in iter, state, k do
                ApplyButtonOverlay(btn, eval, true)
            end
            return
        end
    end

    local parent = tf.ButtonsParent or tf
    if parent and type(parent.GetChildren) == "function" then
        for _, child in ipairs({ parent:GetChildren() }) do
            if type(child.GetNodeID) == "function" or (type(child.nodeInfo) == "table" and child.nodeInfo.ID) then
                ApplyButtonOverlay(child, eval, true)
            end
        end
    end
end

local function FindHoveredTalentNodeID()
    local focus
    if type(GetMouseFoci) == "function" then
        local list = GetMouseFoci()
        focus = type(list) == "table" and list[1] or nil
    elseif type(GetMouseFocus) == "function" then
        focus = GetMouseFocus()
    end
    for _ = 1, 3 do
        if not focus then break end
        if type(focus.GetNodeID) == "function" then
            local ok, nid = pcall(focus.GetNodeID, focus)
            if ok and type(nid) == "number" then return nid end
        elseif type(focus.nodeInfo) == "table" and type(focus.nodeInfo.ID) == "number" then
            return focus.nodeInfo.ID
        end
        focus = focus.GetParent and focus:GetParent() or nil
    end
    return nil
end

local function AppendTalentTooltip(tooltip)
    if not (tooltip and not talentTipAdded[tooltip] and ns.GetTalentNodeAdvice) then return end
    local nodeID = FindHoveredTalentNodeID()
    if not nodeID then return end
    local rec, eval = ns.GetTalentNodeAdvice(nodeID)
    if not (rec and eval and eval.build) then return end
    talentTipAdded[tooltip] = true

    local buildTitle = ns.GetBuildTitle(eval.build)
    tooltip:AddLine(" ")
    if rec.state == "NEXT" then
        local msgKey = ((eval.unspentPts or 0) > 0) and "TIP_TALENT_NEXT_NOW" or "TIP_TALENT_NEXT_LVL"
        tooltip:AddLine(ns.L("PREFIX") .. "|cffffd700" .. ns.L(msgKey, rec.cur or 0, rec.target or 0, rec.lvl or "?") .. "|r", 1, 0.85, 0.25, true)
    elseif rec.state == "DONE" then
        tooltip:AddLine(ns.L("PREFIX") .. "|cff44ee66" .. ns.L("TIP_TALENT_DONE", rec.cur or 0, rec.target or 0, buildTitle) .. "|r", 0.35, 0.90, 0.45, true)
    elseif rec.state == "PLANNED" then
        tooltip:AddLine(ns.L("PREFIX") .. "|cff66ccff" .. ns.L("TIP_TALENT_PLANNED", rec.cur or 0, rec.target or 0, rec.lvl or "?", buildTitle) .. "|r", 0.45, 0.82, 1.0, true)
    elseif rec.state == "EXTRA" then
        tooltip:AddLine(ns.L("PREFIX") .. "|cffff6644" .. ns.L("TIP_TALENT_EXTRA", rec.cur or 0, rec.target or 0, buildTitle) .. "|r", 1.0, 0.48, 0.35, true)
    end
    if tooltip.IsShown and tooltip:IsShown() and tooltip.Show then
        tooltip:Show()
    end
end

local function InitTalentTooltipHook()
    if tipHooked then return end
    tipHooked = true
    if GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipCleared", function(self)
            talentTipAdded[self] = nil
        end)
        GameTooltip:HookScript("OnShow", function(self)
            AppendTalentTooltip(self)
        end)
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Spell then
        pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Spell, function(tooltip)
            if tooltip == GameTooltip then
                AppendTalentTooltip(tooltip)
            end
        end)
    end
    if GameTooltip and type(GameTooltip.SetTraitEntry) == "function" then
        hooksecurefunc(GameTooltip, "SetTraitEntry", function(self)
            AppendTalentTooltip(self)
        end)
    end
end

local function HookPlayerSpellsFrame()
    if hookedTalentsFrame then return end
    local psf = rawget(_G, "PlayerSpellsFrame")
    local tf = psf and psf.TalentsFrame
    if not tf then return end
    hookedTalentsFrame = true

    local function TriggerRefresh()
        if ns.InvalidateTalentCache then ns.InvalidateTalentCache() end
        if ns.ScheduleTalentOverlayRefresh then
            ns.ScheduleTalentOverlayRefresh(0.06)
        else
            ns.RefreshTalentOverlays()
        end
    end

    if tf.HookScript then
        tf:HookScript("OnShow", TriggerRefresh)
        tf:HookScript("OnHide", HideBuildMenu)
    end
    for _, fnName in ipairs({ "RefreshConfig", "UpdateTreeCurrencyInfo", "PurchaseRank", "RefundRank", "CommitConfig", "RollbackConfig" }) do
        if type(tf[fnName]) == "function" then
            hooksecurefunc(tf, fnName, TriggerRefresh)
        end
    end
    if tf:IsShown() then
        TriggerRefresh()
    end
end

function ns.InitTalentOverlays()
    InitTalentTooltipHook()
    if hookedTalentsFrame then return end

    local psf = rawget(_G, "PlayerSpellsFrame")
    if psf and psf.TalentsFrame then
        HookPlayerSpellsFrame()
        return
    end

    if EventUtil and type(EventUtil.ContinueOnAddOnLoaded) == "function" then
        pcall(EventUtil.ContinueOnAddOnLoaded, "Blizzard_PlayerSpells", HookPlayerSpellsFrame)
    end
end
