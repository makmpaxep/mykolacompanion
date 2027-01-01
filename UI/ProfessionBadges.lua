-- UI/ProfessionBadges.lua: Bags + Bank Reagent Badges in Blizzard Professions Recipe List
local _, ns = ...

local BANK_ICON = "Interface\\Minimap\\Tracking\\Banker"

local mixinHooked     = false
local listMixinHooked = false
local scrollBoxHooked = false
local registryHooked  = false
local addonLoadHooked = false

local cacheDirty        = true
local cachedBagCounts   = {}
local cachedBankCounts  = {}
local cachedNames       = {}
local cachedIsStale     = true
local schematicCache    = {}
local pendingTimer      = nil
local pendingSpecRetry  = false
local specMapDirty      = true
local specWinners       = {}
local specWinnerProf    = nil
local pendingSpecItems  = {}

local SPEC_TIER_LOC = {
    [4] = "TIP_REC_TIER_PRIMARY",
    [3] = "TIP_REC_TIER_ALT",
    [2] = "TIP_REC_TIER_FEAST",
    [1] = "TIP_REC_TIER_SECONDARY",
}

local function GetInventoryCounts()
    if not cacheDirty then
        return cachedBagCounts, cachedBankCounts, cachedNames, cachedIsStale
    end

    cachedBagCounts  = {}
    cachedBankCounts = {}
    cachedNames      = {}

    -- Live scan of ALL player bags including WoW Forever Reagent Bag (5)
    for _, it in ipairs(ns.ScanBagsDetailed()) do
        if it.id then
            cachedBagCounts[it.id] = (cachedBagCounts[it.id] or 0) + (it.count or 1)
            if it.name and not cachedNames[it.id] then
                cachedNames[it.id] = it.name
            end
        end
    end

    -- Live bank if open, else cached bank items
    if ns.IsBankOpen and ns.IsBankOpen() then
        cachedIsStale = false
        for _, it in ipairs(ns.ScanBankDetailed()) do
            if it.id then
                cachedBankCounts[it.id] = (cachedBankCounts[it.id] or 0) + (it.count or 1)
                if it.name and not cachedNames[it.id] then
                    cachedNames[it.id] = it.name
                end
            end
        end
    else
        cachedIsStale = true
        if MykolaCharacterData and type(MykolaCharacterData.bankItems) == "table" then
            for _, it in ipairs(MykolaCharacterData.bankItems) do
                if it.id then
                    cachedBankCounts[it.id] = (cachedBankCounts[it.id] or 0) + (it.count or 1)
                    if it.name and not cachedNames[it.id] then
                        cachedNames[it.id] = it.name
                    end
                end
            end
        end
    end

    cacheDirty = false
    return cachedBagCounts, cachedBankCounts, cachedNames, cachedIsStale
end

local function GetCachedSchematic(recipeID)
    local cached = schematicCache[recipeID]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end
    if not (C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic) then
        return nil
    end
    local ok, sch = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    if ok and type(sch) == "table" then
        schematicCache[recipeID] = sch
        return sch
    end
    schematicCache[recipeID] = false
    return nil
end

-- Evaluate whether at least ONE required reagent is present in Bags OR Bank.
-- Prevents pure vendor consumables (e.g. Refreshing Spring Water / Spices) from falsely lighting up
-- recipes that also require non-vendor primary reagents unless at least 1 primary reagent is owned.
local function EvaluateRecipeReagents(recipeID, bagCounts, bankCounts, itemNames)
    local schematic = GetCachedSchematic(recipeID)
    if not schematic or type(schematic.reagentSlotSchematics) ~= "table" then
        return nil
    end

    local basicType = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
    local fillers   = ns.VENDOR_FILLERS or {}

    local allMats        = {}
    local seenItem       = {}
    local minBagCrafts   = math.huge
    local minTotalCrafts = math.huge
    local hasBasicSlot   = false

    local hasPrimarySlot       = false
    local hasAnyPrimaryOwned   = false
    local hasAnyOwnedAtAll     = false
    local hasAnyPrimaryBank    = false
    local hasAnyBankAtAll      = false

    for _, slot in ipairs(schematic.reagentSlotSchematics) do
        local qtyReq = slot.quantityRequired or 0
        local typeOk = (basicType == nil)
                    or (slot.reagentType == nil)
                    or (slot.reagentType == basicType)
        if typeOk and qtyReq > 0 and type(slot.reagents) == "table" and #slot.reagents > 0 then
            hasBasicSlot = true
            local slotBags  = 0
            local slotTotal = 0
            for _, r in ipairs(slot.reagents) do
                local itemID = r.itemID
                if itemID then
                    local inBags = bagCounts[itemID] or 0
                    local inBank = bankCounts[itemID] or 0
                    slotBags  = slotBags + inBags
                    slotTotal = slotTotal + inBags + inBank

                    local isPrimary = not fillers[itemID]
                    if isPrimary then
                        hasPrimarySlot = true
                        if (inBags + inBank) > 0 then hasAnyPrimaryOwned = true end
                        if inBank > 0 then hasAnyPrimaryBank = true end
                    end
                    if (inBags + inBank) > 0 then hasAnyOwnedAtAll = true end
                    if inBank > 0 then hasAnyBankAtAll = true end

                    if not seenItem[itemID] then
                        seenItem[itemID] = true
                        local meta = ns.GetItemMeta(itemID)
                        table.insert(allMats, {
                            id     = itemID,
                            name   = meta.name or itemNames[itemID] or ("Item#" .. itemID),
                            inBags = inBags,
                            inBank = inBank,
                            needed = qtyReq,
                        })
                    end
                end
            end
            local bCrafts = math.floor(slotBags / qtyReq)
            local tCrafts = math.floor(slotTotal / qtyReq)
            if bCrafts < minBagCrafts then minBagCrafts = bCrafts end
            if tCrafts < minTotalCrafts then minTotalCrafts = tCrafts end
        end
    end

    if not hasBasicSlot or #allMats == 0 then
        return nil
    end

    local shouldShow = hasPrimarySlot and hasAnyPrimaryOwned or (not hasPrimarySlot and hasAnyOwnedAtAll)
    if not shouldShow then
        return nil
    end

    local bagCrafts   = (minBagCrafts < math.huge) and minBagCrafts or 0
    local totalCrafts = (minTotalCrafts < math.huge) and minTotalCrafts or 0
    local hasBank     = hasPrimarySlot and (hasAnyPrimaryBank or (totalCrafts > bagCrafts)) or hasAnyBankAtAll

    return {
        hasBank         = hasBank,
        craftableInBags = (bagCrafts >= 1),
        craftableTotal  = (totalCrafts >= 1),
        bagCrafts       = bagCrafts,
        totalCrafts     = totalCrafts,
        mats            = allMats,
    }
end

local function GetSkillUpWidget(row)
    if row.SkillUps and row.SkillUps.IsShown and row.SkillUps:IsShown() then
        return row.SkillUps
    end
    if row.Difficulty and row.Difficulty.IsShown and row.Difficulty:IsShown() then
        return row.Difficulty
    end
    if row.DifficultyIcon and row.DifficultyIcon.IsShown and row.DifficultyIcon:IsShown() then
        return row.DifficultyIcon
    end
    return nil
end

local function GetLabelWidget(row)
    return row.Label or row.Text or row.Name
end

local function EnsureBadgeWidget(row)
    if row.MykolaBankBadge then
        return row.MykolaBankBadge
    end

    local b = CreateFrame("Button", nil, row)
    b:SetSize(12, 12)
    b:SetPoint("LEFT", row, "LEFT", 2, 0)
    b:SetFrameLevel((row:GetFrameLevel() or 1) + 5)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetTexture(BANK_ICON)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.tex = tex

    b:SetScript("OnClick", function(_, btn)
        if row.Click then
            row:Click(btn)
        end
    end)

    b:SetScript("OnEnter", function(self)
        local info = self.evalInfo
        if not info then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.L("PROF_BADGE_TITLE"))
        if info.craftableInBags then
            GameTooltip:AddLine(ns.L("PROF_BAG_CRAFTABLE", info.bagCrafts), 0.35, 0.95, 0.45)
            if info.totalCrafts > info.bagCrafts then
                GameTooltip:AddLine(ns.L("PROF_BANK_CRAFTABLE", info.totalCrafts), 1.0, 0.85, 0.28)
            end
        elseif info.craftableTotal then
            GameTooltip:AddLine(ns.L("PROF_BANK_CRAFTABLE", info.totalCrafts), 1.0, 0.85, 0.28)
        elseif info.hasBank then
            GameTooltip:AddLine(ns.L("PROF_BANK_PARTIAL"), 0.48, 0.84, 1.0)
        else
            GameTooltip:AddLine(ns.L("PROF_BAG_PARTIAL"), 0.55, 0.90, 0.78)
        end
        GameTooltip:AddLine(" ")
        for _, m in ipairs(info.mats) do
            local total = (m.inBags or 0) + (m.inBank or 0)
            local r, g, bl = 0.95, 0.45, 0.40
            if total >= (m.needed or 1) then
                r, g, bl = 0.35, 0.95, 0.45
            elseif total > 0 then
                r, g, bl = 1.0, 0.85, 0.35
            end
            GameTooltip:AddDoubleLine(
                m.name,
                ns.L("PROF_BANK_MAT_LINE", m.inBank or 0, m.inBags or 0, m.needed or 1),
                0.95, 0.90, 0.78,
                r, g, bl
            )
        end
        if self.isCached and info.hasBank then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(ns.L("PROF_BANK_CACHED_HINT"), 0.60, 0.60, 0.60, true)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    row.MykolaBankBadge = b
    return b
end

local function ExtractRecipeInfo(row, node)
    local ri = nil
    if type(node) == "table" then
        if type(node.data) == "table" and node.data.recipeInfo then
            ri = node.data.recipeInfo
        elseif node.recipeInfo then
            ri = node.recipeInfo
        end
    end
    if not ri and row and row.elementData then
        local ed = row.elementData
        ri = ed.recipeInfo or (type(ed.data) == "table" and ed.data.recipeInfo)
    end
    if not ri and row and row.GetElementData then
        local ok, n = pcall(function() return row:GetElementData() end)
        if ok and type(n) == "table" then
            ri = n.recipeInfo or (type(n.data) == "table" and n.data.recipeInfo)
        end
    end
    return ri and ri.recipeID or nil, ri
end

local function EnsureSpecMarkWidget(row)
    if row.MykolaSpecMark then
        return row.MykolaSpecMark
    end

    local m = CreateFrame("Button", nil, row)
    m:SetSize(9, 9)
    m:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    m:SetFrameLevel((row:GetFrameLevel() or 1) + 5)
    m:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local bg = m:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.04, 0.03, 0.92)
    m.bg = bg

    local fill = m:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    m.fill = fill

    m:SetScript("OnClick", function(_, btn)
        if row.Click then row:Click(btn) end
    end)
    m:SetScript("OnEnter", function(self)
        local t = self.specTier
        local key = t and SPEC_TIER_LOC[t]
        if not key then return end
        local txt = ns.L("PREFIX") .. ns.L(key)
        if self.specStatKey and self.specStatKey ~= "" then
            txt = txt .. " (" .. ns.L(self.specStatKey) .. ")"
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(txt, 1, 0.92, 0.65, true)
        GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    row.MykolaSpecMark = m
    return m
end

local function BuildSpecWinnerMap()
    local s = ns.EnsureSettings and ns.EnsureSettings()
    if s and s.showProfListSpecMarks == false then
        specWinners = {}
        specMapDirty = false
        return specWinners
    end

    local curProf = 0
    if C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo then
        local okB, bi = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if okB and type(bi) == "table" then
            curProf = bi.parentProfessionID or bi.professionID or 0
        end
    end

    if (not specMapDirty) and specWinnerProf == curProf then
        return specWinners
    end

    specWinners = {}
    specWinnerProf = curProf
    pendingSpecItems = {}
    specMapDirty = false

    if not (C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeInfo and ns.EvaluateCraftedRecipeForPlayer) then
        return specWinners
    end

    local okIDs, recipeIDs = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if not okIDs or type(recipeIDs) ~= "table" or #recipeIDs == 0 then
        return specWinners
    end

    local candidates = {}
    local maxScoreByGroup = {}
    local maxIlvlByGroup = {}
    local anyPending = false

    for _, rid in ipairs(recipeIDs) do
        local okI, info = pcall(C_TradeSkillUI.GetRecipeInfo, rid)
        if okI and type(info) == "table" and info.learned then
            local eval = ns.EvaluateCraftedRecipeForPlayer(rid, info, GetCachedSchematic(rid))
            if eval then
                if eval.pending and eval.outputItemID then
                    pendingSpecItems[eval.outputItemID] = true
                    anyPending = true
                end
                if eval.tier and eval.tier > 0 and eval.groupKey then
                    candidates[rid] = eval
                    local gk = eval.groupKey
                    local sc = eval.score or 0
                    if (not maxScoreByGroup[gk]) or sc > maxScoreByGroup[gk] then
                        maxScoreByGroup[gk] = sc
                    end
                    local ilv = eval.ilvl or 0
                    if (not maxIlvlByGroup[gk]) or ilv > maxIlvlByGroup[gk] then
                        maxIlvlByGroup[gk] = ilv
                    end
                end
            end
        end
    end

    for rid, eval in pairs(candidates) do
        local gk = eval.groupKey
        local keep = false
        if eval.isGear then
            local topIlvl = maxIlvlByGroup[gk] or 0
            local bisMatches = eval.outputItemID and ns.GetItemBisMatches and ns.GetItemBisMatches(eval.outputItemID)
            local isBiS = (type(bisMatches) == "table" and #bisMatches > 0)
            keep = isBiS or ((eval.ilvl or 0) >= (topIlvl - 3))
        else
            local topScore = maxScoreByGroup[gk] or 0
            keep = (eval.score or 0) >= topScore
        end
        if keep then
            specWinners[rid] = eval
        end
    end

    if anyPending and not pendingSpecRetry and C_Timer and C_Timer.After then
        pendingSpecRetry = true
        C_Timer.After(0.35, function()
            pendingSpecRetry = false
            specMapDirty = true
            ns.ScheduleProfessionBadgesRefresh(0.05)
        end)
    end

    return specWinners
end

local function GetCraftCountWidget(row)
    local cnt = row and (row.Count or row.CraftableCount)
    if cnt and cnt.IsShown and cnt:IsShown() then
        local txt = cnt.GetText and cnt:GetText()
        if type(txt) == "string" and txt ~= "" then
            return cnt
        end
    end
    return nil
end

local function ApplySpecVisuals(row, recipeID, reagentEval)
    if row.MykolaSpecMark then
        row.MykolaSpecMark:Hide()
    end

    local cnt = GetCraftCountWidget(row)
    local hasCount = (cnt ~= nil) or (reagentEval and reagentEval.craftableInBags == true)

    local s = ns.EnsureSettings and ns.EnsureSettings()
    if (s and s.showProfListSpecMarks == false) or not recipeID then
        return false, hasCount
    end

    local winners = BuildSpecWinnerMap()
    local eval = winners[recipeID]
    local tier = eval and eval.tier or 0
    if tier > 0 then
        local mark = EnsureSpecMarkWidget(row)
        local c = ns.FOOD_TIER_COLORS and ns.FOOD_TIER_COLORS[tier]
        if c and mark.fill then
            mark.fill:SetColorTexture(c[1], c[2], c[3], 1.0)
        end
        mark.specTier = tier
        mark.specStatKey = eval.stat
        mark:ClearAllPoints()
        if cnt then
            mark:SetPoint("RIGHT", cnt, "LEFT", -4, 0)
        elseif hasCount then
            mark:SetPoint("RIGHT", row, "RIGHT", -30, 0)
        else
            mark:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        end
        mark:Show()
        return true, hasCount
    end
    return false, hasCount
end

local SKILL_WIDGET_KEYS = { "SkillUps", "Difficulty", "DifficultyIcon" }

local function CapturePoints(widget)
    if not (widget and widget.GetNumPoints and widget.GetPoint) then return nil end
    local n = widget:GetNumPoints() or 0
    if n <= 0 then return nil end
    local pts = {}
    for i = 1, n do
        local p, rel, rp, x, y = widget:GetPoint(i)
        if p then
            pts[#pts + 1] = { p, rel, rp, x or 0, y or 0 }
        end
    end
    return (#pts > 0) and pts or nil
end

local function ApplyCapturedPoints(widget, pts, skipRight)
    if not (widget and pts) then return end
    widget:ClearAllPoints()
    for _, pt in ipairs(pts) do
        if not (skipRight and pt[1] == "RIGHT") then
            widget:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
        end
    end
end

local function CaptureNativeAnchors(row)
    if not row or row._mkbOrigCaptured then return end
    row._mkbOrigCaptured = true
    row._mkbOrigLabelPts = CapturePoints(GetLabelWidget(row))
    local skillPts = {}
    for _, key in ipairs(SKILL_WIDGET_KEYS) do
        local pts = CapturePoints(row[key])
        if pts then
            skillPts[key] = pts
        end
    end
    row._mkbOrigSkillPts = skillPts
end

local function RestoreRowWidgets(row, specShown, hasCount)
    local rightOff = (specShown and hasCount and -40) or (hasCount and -28) or -20
    if not row._mkbShifted and not row._mkbRightTrimmed then
        if specShown and row._mkbOrigLabelPts then
            local label = GetLabelWidget(row)
            if label then
                ApplyCapturedPoints(label, row._mkbOrigLabelPts, true)
                label:SetPoint("RIGHT", row, "RIGHT", rightOff, 0)
                row._mkbRightTrimmed = true
            end
        end
        return
    end
    row._mkbShifted = nil
    if row._mkbOrigSkillPts then
        for key, pts in pairs(row._mkbOrigSkillPts) do
            if row[key] then
                ApplyCapturedPoints(row[key], pts, false)
            end
        end
    elseif row.SkillUps then
        row.SkillUps:ClearAllPoints()
        row.SkillUps:SetPoint("LEFT", row, "LEFT", 4, 0)
    end
    local label = GetLabelWidget(row)
    if label then
        if row._mkbOrigLabelPts then
            if specShown then
                ApplyCapturedPoints(label, row._mkbOrigLabelPts, true)
                label:SetPoint("RIGHT", row, "RIGHT", rightOff, 0)
                row._mkbRightTrimmed = true
            else
                ApplyCapturedPoints(label, row._mkbOrigLabelPts, false)
                row._mkbRightTrimmed = nil
            end
        else
            row._mkbRightTrimmed = nil
            label:ClearAllPoints()
            label:SetPoint("LEFT", row, "LEFT", 20, 0)
            label:SetPoint("RIGHT", row, "RIGHT", rightOff, 0)
        end
    else
        row._mkbRightTrimmed = nil
    end
end

local function UpdateRecipeRow(row, node, bagCounts, bankCounts, itemNames, isCached)
    if not row then return end
    if row.MykolaBankBadge then
        row.MykolaBankBadge:Hide()
    end

    local recipeID = ExtractRecipeInfo(row, node)
    if recipeID then
        CaptureNativeAnchors(row)
    end
    local eval = recipeID and EvaluateRecipeReagents(recipeID, bagCounts, bankCounts, itemNames) or nil
    local specShown, hasCount = ApplySpecVisuals(row, recipeID, eval)

    if not recipeID or not eval then
        RestoreRowWidgets(row, specShown, hasCount)
        return
    end

    local badge = EnsureBadgeWidget(row)
    badge.evalInfo = eval
    badge.isCached = isCached

    badge.tex:SetTexture(BANK_ICON)
    if eval.hasBank then
        if eval.craftableTotal then
            badge.tex:SetVertexColor(1.0, 0.85, 0.25, 1.0) -- Bright gold: craftable with bank!
        else
            badge.tex:SetVertexColor(0.45, 0.84, 1.0, 0.95) -- Sky blue: partial mats in bank
        end
    else
        if eval.craftableInBags then
            badge.tex:SetVertexColor(0.32, 0.96, 0.45, 1.0) -- Bright green: craftable from bags!
        else
            badge.tex:SetVertexColor(0.50, 0.90, 0.78, 0.92) -- Soft mint: partial mats in bags
        end
    end

    badge:ClearAllPoints()
    badge:SetPoint("LEFT", row, "LEFT", 2, 0)
    badge:Show()

    local skillWidget = GetSkillUpWidget(row)
    local labelWidget = GetLabelWidget(row)
    local rightOff = (specShown and hasCount and -40) or (hasCount and -28) or -20
    if skillWidget then
        row._mkbShifted = true
        row._mkbRightTrimmed = nil
        skillWidget:ClearAllPoints()
        skillWidget:SetPoint("LEFT", row, "LEFT", 18, 0)
        if labelWidget then
            labelWidget:ClearAllPoints()
            labelWidget:SetPoint("LEFT", row, "LEFT", 46, 0)
            labelWidget:SetPoint("RIGHT", row, "RIGHT", rightOff, 0)
        end
    else
        RestoreRowWidgets(row, specShown, hasCount)
        if labelWidget then
            row._mkbShifted = true
            labelWidget:ClearAllPoints()
            labelWidget:SetPoint("LEFT", row, "LEFT", 18, 0)
            labelWidget:SetPoint("RIGHT", row, "RIGHT", rightOff, 0)
        end
    end
end

local function HookScrollBoxIfReady()
    if scrollBoxHooked then return end
    local pf = rawget(_G, "ProfessionsFrame")
    local scrollBox = pf and pf.CraftingPage and pf.CraftingPage.RecipeList and pf.CraftingPage.RecipeList.ScrollBox
    if not (scrollBox and scrollBox.RegisterCallback) then
        return
    end
    local evs = rawget(_G, "ScrollBoxListMixin") and ScrollBoxListMixin.Event
    if not evs then return end

    scrollBoxHooked = true
    if evs.OnAcquiredFrame then
        pcall(scrollBox.RegisterCallback, scrollBox, evs.OnAcquiredFrame, function(_, row, node)
            local bagCounts, bankCounts, itemNames, isCached = GetInventoryCounts()
            UpdateRecipeRow(row, node, bagCounts, bankCounts, itemNames, isCached)
        end, ns)
    end
    if evs.OnDataRangeChanged then
        pcall(scrollBox.RegisterCallback, scrollBox, evs.OnDataRangeChanged, function()
            ns.ScheduleProfessionBadgesRefresh(0.04)
        end, ns)
    end
end

function ns.RefreshProfessionBadges()
    cacheDirty = true
    specMapDirty = true
    ns.InitProfessionBadges()
    HookScrollBoxIfReady()

    local pf = rawget(_G, "ProfessionsFrame")
    if not (pf and pf.IsShown and pf:IsShown()) then
        return
    end

    -- Also feed live learned-recipe reagents & difficulties into ProfessionEngine!
    if ns.CaptureLiveProfessionRecipes then
        ns.CaptureLiveProfessionRecipes()
    end

    local scrollBox = pf.CraftingPage and pf.CraftingPage.RecipeList and pf.CraftingPage.RecipeList.ScrollBox
    if not (scrollBox and scrollBox.ForEachFrame) then
        return
    end

    BuildSpecWinnerMap()
    local bagCounts, bankCounts, itemNames, isCached = GetInventoryCounts()
    scrollBox:ForEachFrame(function(row)
        UpdateRecipeRow(row, nil, bagCounts, bankCounts, itemNames, isCached)
    end)
end

function ns.ScheduleProfessionBadgesRefresh(delay)
    if pendingTimer and pendingTimer.Cancel then
        pendingTimer:Cancel()
        pendingTimer = nil
    end
    if C_Timer and C_Timer.NewTimer then
        pendingTimer = C_Timer.NewTimer(delay or 0.06, function()
            pendingTimer = nil
            ns.RefreshProfessionBadges()
        end)
    else
        ns.RefreshProfessionBadges()
    end
end

-- Diagnostic slash command: /mykolabdg
local function DebugSelectedRecipe()
    local pf = rawget(_G, "ProfessionsFrame")
    if not pf then print("[MKB] ProfessionsFrame not loaded"); return end

    local page = pf.CraftingPage
    local selRecipeID = nil
    local list = page and page.RecipeList
    if list and list.selectionBehavior and list.selectionBehavior.GetSelectedElementData then
        local ed = list.selectionBehavior:GetSelectedElementData()
        if type(ed) == "table" then
            local ri = (type(ed.data) == "table" and ed.data.recipeInfo) or ed.recipeInfo
            selRecipeID = ri and ri.recipeID
        end
    end
    if not selRecipeID then
        local sf = page and page.SchematicForm
        local ri = sf and sf.recipeInfo
        selRecipeID = ri and ri.recipeID
    end
    if not selRecipeID then
        print("[MKB] No recipe selected — click a recipe, then run /mykolabdg")
        return
    end

    cacheDirty = true
    local bagCounts, bankCounts, itemNames = GetInventoryCounts()
    local eval = EvaluateRecipeReagents(selRecipeID, bagCounts, bankCounts, itemNames)
    print(string.format("[MKB] recipeID=%d hooks(mixin=%s list=%s scroll=%s) eval=%s",
        selRecipeID, tostring(mixinHooked), tostring(listMixinHooked), tostring(scrollBoxHooked), tostring(eval ~= nil)))
    if eval then
        for _, m in ipairs(eval.mats) do
            print(string.format("  • [%d] %s: bags=%d bank=%d need=%d", m.id, m.name, m.inBags, m.inBank, m.needed))
        end
    end
end

SLASH_MYKOLABDG1 = "/mykolabdg"
SlashCmdList["MYKOLABDG"] = DebugSelectedRecipe

local eventFrame = CreateFrame("Frame")
for _, evName in ipairs({
    "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
    "BAG_UPDATE_DELAYED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE",
    "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_LEVEL_UP", "TRAIT_CONFIG_UPDATED", "GET_ITEM_INFO_RECEIVED",
}) do
    pcall(eventFrame.RegisterEvent, eventFrame, evName)
end
eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "GET_ITEM_INFO_RECEIVED" then
        if arg1 and pendingSpecItems[arg1] then
            pendingSpecItems[arg1] = nil
            specMapDirty = true
            local pf = rawget(_G, "ProfessionsFrame")
            if pf and pf.IsShown and pf:IsShown() then
                ns.ScheduleProfessionBadgesRefresh(0.15)
            end
        end
        return
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
        schematicCache = {}
        specMapDirty = true
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_LEVEL_UP" or event == "TRAIT_CONFIG_UPDATED" then
        if ns.InvalidateRecipeCache then ns.InvalidateRecipeCache() end
        specMapDirty = true
        ns.ScheduleProfessionBadgesRefresh(0.15)
        return
    end
    cacheDirty = true
    ns.ScheduleProfessionBadgesRefresh(0.08)
end)

function ns.InitProfessionBadges()
    if not addonLoadHooked and EventUtil and EventUtil.ContinueOnAddOnLoaded then
        addonLoadHooked = true
        pcall(EventUtil.ContinueOnAddOnLoaded, "Blizzard_Professions", function()
            ns.InitProfessionBadges()
            ns.ScheduleProfessionBadgesRefresh(0.10)
        end)
        pcall(EventUtil.ContinueOnAddOnLoaded, "Blizzard_ProfessionsTemplates", function()
            ns.InitProfessionBadges()
            ns.ScheduleProfessionBadgesRefresh(0.10)
        end)
    end

    if not registryHooked and EventRegistry and EventRegistry.RegisterCallback then
        registryHooked = true
        pcall(EventRegistry.RegisterCallback, EventRegistry, "ProfessionsFrame.Show", function()
            schematicCache = {}
            specMapDirty = true
            ns.InitProfessionBadges()
            ns.ScheduleProfessionBadgesRefresh(0.06)
        end, ns)
        pcall(EventRegistry.RegisterCallback, EventRegistry, "Professions.ProfessionSelected", function()
            schematicCache = {}
            specMapDirty = true
            ns.InitProfessionBadges()
            ns.ScheduleProfessionBadgesRefresh(0.06)
        end, ns)
        pcall(EventRegistry.RegisterCallback, EventRegistry, "Professions.ShowSelectedCraftingPage", function()
            schematicCache = {}
            specMapDirty = true
            ns.ScheduleProfessionBadgesRefresh(0.06)
        end, ns)
    end

    local listMixin = rawget(_G, "ProfessionsRecipeListMixin")
    if not listMixinHooked and type(listMixin) == "table" and type(listMixin.Update) == "function" then
        listMixinHooked = true
        hooksecurefunc(listMixin, "Update", function()
            ns.ScheduleProfessionBadgesRefresh(0.04)
        end)
    end

    local mixin = rawget(_G, "ProfessionsRecipeListRecipeMixin")
    if not mixinHooked and type(mixin) == "table" and type(mixin.Init) == "function" then
        mixinHooked = true
        hooksecurefunc(mixin, "Init", function(row, node)
            local bagCounts, bankCounts, itemNames, isCached = GetInventoryCounts()
            UpdateRecipeRow(row, node, bagCounts, bankCounts, itemNames, isCached)
        end)
    end

    HookScrollBoxIfReady()
end
