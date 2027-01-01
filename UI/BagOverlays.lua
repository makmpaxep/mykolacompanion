-- UI/BagOverlays.lua: Border-Only Skill-Up Highlights + Spec Gear/Food/Recipe Markers on Bags, Bank & Tooltips
local _, ns = ...

local DIFF = ns.DIFF
local F_TIER = ns.FOOD_TIER
local Q_TIER = ns.QUEST_TAIL_TIER
local EDGE = 2
local FRAMES_MAX = 13
local BANK_SLOTS = 28
local BAG_ADDON_PREFIXES = { "BagnonContainerItem", "BagnonItemSlot", "BagnonBankItem" }
local addonAdapters = {
    bagnonHooked        = {},
    bagnonUpgradeHooked = {},
    bagnonButtons       = setmetatable({}, { __mode = "k" }),
    baganatorInit       = false,
    elvHooked           = false,
}

local hooksInstalled = false
local hookedBankObjs = {}
local tooltipHooked  = false
local activeOverlays = {}
local activeFoodCorners = {}
local activeQuestCorners = {}
local activeGearCorners = {}
local activeBagTints = {}
local activeMerchantCorners = {}
local btnOverlays = setmetatable({}, { __mode = "k" })
local activeShowQuest = true
local activeShowRecipes = true
local activeShowBagTint = true
local activeShowGear = true
local bagTintCache = {}
local merchantHooksInstalled = false
local merchantRetryPending = false

local PAPERDOLL_SLOTS = {
    { btn = "CharacterHeadSlot",          id = 1 },
    { btn = "CharacterNeckSlot",          id = 2 },
    { btn = "CharacterShoulderSlot",      id = 3 },
    { btn = "CharacterBackSlot",          id = 15 },
    { btn = "CharacterChestSlot",         id = 5 },
    { btn = "CharacterWristSlot",         id = 9 },
    { btn = "CharacterHandsSlot",         id = 10 },
    { btn = "CharacterWaistSlot",         id = 6 },
    { btn = "CharacterLegsSlot",          id = 7 },
    { btn = "CharacterFeetSlot",          id = 8 },
    { btn = "CharacterFinger0Slot",       id = 11 },
    { btn = "CharacterFinger1Slot",       id = 12 },
    { btn = "CharacterTrinket0Slot",      id = 13 },
    { btn = "CharacterTrinket1Slot",      id = 14 },
    { btn = "CharacterMainHandSlot",      id = 16 },
    { btn = "CharacterSecondaryHandSlot", id = 17 },
    { btn = "CharacterRangedSlot",        id = 18 },
}

local function GetSlotItemID(bag, slot)
    if type(bag) ~= "number" or type(slot) ~= "number" or slot <= 0 then
        return nil
    end
    if C_Container and C_Container.GetContainerItemID then
        local ok, id = pcall(C_Container.GetContainerItemID, bag, slot)
        if ok and id then return id end
    elseif GetContainerItemID then
        local ok, id = pcall(GetContainerItemID, bag, slot)
        if ok and id then return id end
    end
    return nil
end

local function SafeCallNum(obj, methodName)
    local fn = obj and obj[methodName]
    if type(fn) ~= "function" then return nil end
    local ok, val = pcall(fn, obj)
    if ok and type(val) == "number" then return val end
    return nil
end

local function SafePosNum(obj, methodName)
    local val = SafeCallNum(obj, methodName)
    if val and val > 0 then return val end
    return nil
end

local function PosField(obj, fieldName)
    local val = obj and obj[fieldName]
    if type(val) == "number" and val > 0 then return val end
    return nil
end

local function ReadSlotNumber(btn)
    if not btn then return nil end
    -- BagBrother / Bagnon / Combuctor: GetSlot() returns (bag, slot), so GetID() is authoritative!
    if type(btn.GetBag) == "function" then
        local idSlot = SafePosNum(btn, "GetID")
        if idSlot then return idSlot end
    end
    local slot = SafePosNum(btn, "GetSlotID")
        or PosField(btn, "slotID")
        or SafePosNum(btn, "GetContainerSlotID")
    if slot then return slot end
    if type(btn.GetSlot) == "function" then
        local ok, a, b = pcall(btn.GetSlot, btn)
        if ok then
            if type(b) == "number" and b > 0 then
                return b
            elseif type(a) == "number" and a > 0 then
                return a
            end
        end
    end
    return SafePosNum(btn, "GetID")
        or PosField(btn, "slotIndex")
        or PosField(btn, "slot")
end

local function ReadExplicitBag(btn)
    if not btn then return nil end
    local bag = SafeCallNum(btn, "GetBagID")
        or (type(btn.bagID) == "number" and btn.bagID)
        or (type(btn.bag) == "number" and btn.bag)
        or (type(btn.containerID) == "number" and btn.containerID)
        or SafeCallNum(btn, "GetBankTabID")
        or (type(btn.bankTabID) == "number" and btn.bankTabID)
        or SafeCallNum(btn, "GetBag")
        or SafeCallNum(btn, "GetContainerID")
    if type(bag) == "number" then
        return bag
    end
    local parent = btn.GetParent and btn:GetParent()
    if parent then
        bag = SafeCallNum(parent, "GetBagID")
            or (type(parent.bagID) == "number" and parent.bagID)
            or (type(parent.bag) == "number" and parent.bag)
            or SafeCallNum(parent, "GetBankTabID")
            or (type(parent.bankTabID) == "number" and parent.bankTabID)
        if type(bag) == "number" then
            return bag
        end
        local bf = rawget(_G, "BankFrame")
        local bsf = rawget(_G, "BankSlotsFrame")
        local ui = rawget(_G, "UIParent")
        if parent ~= bf and parent ~= bsf and parent ~= ui then
            local pid = SafeCallNum(parent, "GetID")
            if type(pid) == "number" and pid ~= 0 then
                return pid
            end
        end
    end
    return nil
end

local function ReadBagAndSlotFromLocation(loc)
    if not (loc and type(loc.GetBagAndSlot) == "function") then
        return nil, nil
    end
    local ok, b, s = pcall(loc.GetBagAndSlot, loc)
    if ok and type(b) == "number" and type(s) == "number" and s > 0 then
        return b, s
    end
    return nil, nil
end

local function GetButtonBagAndSlot(btn, fallbackBag)
    if not btn then return nil, nil end

    -- 1. Authoritative ItemLocation on 16001 Combined Bags & BankPanel
    if type(btn.GetItemLocation) == "function" then
        local okLoc, loc = pcall(btn.GetItemLocation, btn)
        if okLoc and loc then
            local lb, ls = ReadBagAndSlotFromLocation(loc)
            if lb ~= nil and ls ~= nil then
                return lb, ls
            end
        end
    end
    if btn.itemLocation then
        local lb, ls = ReadBagAndSlotFromLocation(btn.itemLocation)
        if lb ~= nil and ls ~= nil then
            return lb, ls
        end
    end

    -- 2. Blizzard ContainerFrameItemButtonMixin GetSlotAndBagID
    if type(btn.GetSlotAndBagID) == "function" then
        local ok, s, b = pcall(btn.GetSlotAndBagID, btn)
        if ok and type(b) == "number" and type(s) == "number" and s > 0 then
            return b, s
        end
    end

    -- 3. Combined Bags native GetBagID + GetID (matches PawnBags)
    local bagID = SafeCallNum(btn, "GetBagID")
    local idSlot = SafePosNum(btn, "GetID")
    if type(bagID) == "number" and idSlot then
        return bagID, idSlot
    end

    -- 4. Classic / Bagnon / Bank fallback
    local slot = ReadSlotNumber(btn)
    local bag = ReadExplicitBag(btn)
    if type(bag) ~= "number" and type(fallbackBag) == "number" then
        bag = fallbackBag
    end
    return bag, slot
end

local function ResolveItemIDFromLocation(loc)
    if not loc then return nil end
    if type(loc.GetBagAndSlot) == "function" then
        local okBS, b, s = pcall(loc.GetBagAndSlot, loc)
        if okBS then
            local id = GetSlotItemID(b, s)
            if id then return id end
        end
    end
    if C_Item and C_Item.GetItemID then
        local okId, lid = pcall(C_Item.GetItemID, loc)
        if okId and type(lid) == "number" and lid > 0 then
            return lid
        end
    end
    return nil
end

local function ResolveButtonItemID(btn, fallbackBag)
    if not btn then return nil end

    -- 0. BagBrother / Bagnon / Combuctor: authoritative (GetBag(), GetID()) — return nil directly for empty slots!
    if type(btn.GetBag) == "function" then
        local bBag = SafeCallNum(btn, "GetBag")
        if type(bBag) ~= "number" and type(btn.bag) == "number" then
            bBag = btn.bag
        end
        local bSlot = SafePosNum(btn, "GetID")
        if type(bBag) == "number" and bSlot then
            return GetSlotItemID(bBag, bSlot)
        end
        return nil
    end

    -- 1. Explicit per-button / parent bag + positive slot
    local slot = ReadSlotNumber(btn)
    local explicitBag = ReadExplicitBag(btn)
    if type(explicitBag) == "number" and slot then
        local itemID = GetSlotItemID(explicitBag, slot)
        if itemID then return itemID end
    end

    -- 2. Modern 16001 ItemLocation (method or field)
    if type(btn.GetItemLocation) == "function" then
        local okLoc, loc = pcall(btn.GetItemLocation, btn)
        if okLoc and loc then
            local lid = ResolveItemIDFromLocation(loc)
            if lid then return lid end
        end
    end
    if btn.itemLocation then
        local lid = ResolveItemIDFromLocation(btn.itemLocation)
        if lid then return lid end
    end

    -- 3. Direct itemID / itemLink cached on the button
    local directID = SafePosNum(btn, "GetItemID") or PosField(btn, "itemID")
    if directID then
        return directID
    end
    local link
    if type(btn.GetItemLink) == "function" then
        local okLink, retLink = pcall(btn.GetItemLink, btn)
        if okLink and type(retLink) == "string" then
            link = retLink
        end
    end
    link = link
        or (type(btn.itemLink) == "string" and btn.itemLink)
        or (type(btn.link) == "string" and btn.link)
    if type(link) == "string" then
        local lid = tonumber(link:match("item:(%d+)"))
        if lid and lid > 0 then return lid end
    end

    -- 4. Classic fallback (e.g. BankFrameItem1..28 -> bag -1)
    local bag, finalSlot = GetButtonBagAndSlot(btn, fallbackBag)
    return GetSlotItemID(bag, finalSlot)
end

local function MakeEdge(frame, p1, p2, w, h)
    local t = frame:CreateTexture(nil, "OVERLAY", nil, 7)
    t:SetColorTexture(1, 1, 1, 1)
    t:SetPoint(p1, frame, p1, 0, 0)
    t:SetPoint(p2, frame, p2, 0, 0)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    return t
end

-- Border-ONLY overlay (NO corner square!)
local function GetOrCreateOverlay(btn)
    local st = btnOverlays[btn]
    if st and st.skill then return st.skill end

    local o = CreateFrame("Frame", nil, btn)
    o:SetAllPoints(btn)
    if o.SetFrameLevel and btn.GetFrameLevel then
        o:SetFrameLevel((tonumber(btn:GetFrameLevel()) or 1) + 14)
    end
    if o.EnableMouse then
        o:EnableMouse(false)
    end

    o.edges = {
        MakeEdge(o, "TOPLEFT",    "TOPRIGHT",    nil,  EDGE),
        MakeEdge(o, "BOTTOMLEFT", "BOTTOMRIGHT", nil,  EDGE),
        MakeEdge(o, "TOPLEFT",    "BOTTOMLEFT",  EDGE, nil),
        MakeEdge(o, "TOPRIGHT",   "BOTTOMRIGHT", EDGE, nil),
    }
    o:Hide()
    if not st then st = {}; btnOverlays[btn] = st end
    st.skill = o
    return o
end

local function ApplyBorderColor(overlay, color)
    for _, edge in ipairs(overlay.edges) do
        edge:SetColorTexture(color[1], color[2], color[3], color[4] or 0.95)
    end
end

-- Shared corner-square factory: food/cooking/recipes use configurable TOPRIGHT/TOPLEFT, quest tails stay BOTTOMLEFT
local function GetMarkerCorner()
    local s = ns.EnsureSettings and ns.EnsureSettings()
    return (s and s.markerCorner == "TOPLEFT") and "TOPLEFT" or "TOPRIGHT"
end

local function GetOrCreateCornerMarker(btn, propName, point, offX, offY)
    local st = btnOverlays[btn]
    local c = st and st[propName]
    if c then
        if c._pt ~= point then
            c:ClearAllPoints()
            c:SetPoint(point, btn, point, offX, offY)
            c._pt = point
        end
        return c
    end

    c = CreateFrame("Frame", nil, btn)
    c:SetSize(10, 10)
    c:SetPoint(point, btn, point, offX, offY)
    c._pt = point
    if c.SetFrameLevel and btn.GetFrameLevel then
        c:SetFrameLevel((tonumber(btn:GetFrameLevel()) or 1) + 15)
    end
    if c.EnableMouse then
        c:EnableMouse(false)
    end

    local bg = c:CreateTexture(nil, "OVERLAY", nil, 6)
    bg:SetAllPoints(c)
    bg:SetColorTexture(0, 0, 0, 0.92)
    c.bg = bg

    local fill = c:CreateTexture(nil, "OVERLAY", nil, 7)
    fill:SetSize(8, 8)
    fill:SetPoint("CENTER", c, "CENTER", 0, 0)
    fill:SetColorTexture(0.12, 0.90, 1.00, 1.00)
    c.fill = fill

    c:Hide()
    if not st then st = {}; btnOverlays[btn] = st end
    st[propName] = c
    return c
end

local function CreateGearSquare(parent, offX)
    local sq = CreateFrame("Frame", nil, parent)
    sq:SetSize(9, 9)
    sq:SetPoint("TOPLEFT", parent, "TOPLEFT", offX, 0)
    if sq.EnableMouse then sq:EnableMouse(false) end

    local bg = sq:CreateTexture(nil, "OVERLAY", nil, 6)
    bg:SetAllPoints(sq)
    bg:SetColorTexture(0, 0, 0, 0.92)
    sq.bg = bg

    local fill = sq:CreateTexture(nil, "OVERLAY", nil, 7)
    fill:SetSize(7, 7)
    fill:SetPoint("CENTER", sq, "CENTER", 0, 0)
    sq.fill = fill

    sq:Hide()
    return sq
end

local function GetOrCreateGearMarker(btn, point)
    local pt = point or GetMarkerCorner()
    local ox = (pt == "TOPRIGHT") and -1 or 1
    local st = btnOverlays[btn]
    local gc = st and st.gear
    if gc then
        if gc._pt ~= pt then
            gc:ClearAllPoints()
            gc:SetPoint(pt, btn, pt, ox, -1)
            gc._pt = pt
        end
        return gc
    end

    gc = CreateFrame("Frame", nil, btn)
    gc:SetSize(20, 10)
    gc:SetPoint(pt, btn, pt, ox, -1)
    gc._pt = pt
    if gc.SetFrameLevel and btn.GetFrameLevel then
        gc:SetFrameLevel((tonumber(btn:GetFrameLevel()) or 1) + 15)
    end
    if gc.EnableMouse then gc:EnableMouse(false) end

    gc.c1 = CreateGearSquare(gc, 0)
    gc.c2 = CreateGearSquare(gc, 10)
    gc:Hide()
    if not st then st = {}; btnOverlays[btn] = st end
    st.gear = gc
    return gc
end

local function ApplyGearSquare(sq, color, isFuture)
    local rim = isFuture and ns.GEAR_SPEC_COLORS and ns.GEAR_SPEC_COLORS.FUTURE_RIM
    if rim then
        sq.bg:SetColorTexture(rim[1], rim[2], rim[3], 0.98)
    else
        sq.bg:SetColorTexture(0, 0, 0, 0.92)
    end
    sq.fill:SetColorTexture(color[1], color[2], color[3], color[4] or 1.00)
    sq:Show()
end

local function GetOrCreateBagTint(btn)
    local st = btnOverlays[btn]
    if st and st.tint then return st.tint end

    local tex = btn:CreateTexture(nil, "BACKGROUND", nil, 7)
    tex:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    tex:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    tex:Hide()
    if not st then st = {}; btnOverlays[btn] = st end
    st.tint = tex
    return tex
end

local function GetBagTintColor(bag)
    if type(bag) ~= "number" then return nil end
    local cached = bagTintCache[bag]
    if cached ~= nil then
        return (cached ~= false) and cached or nil
    end

    local color = nil
    local reagentBankID = (Enum and Enum.BagIndex and Enum.BagIndex.Reagentbank) or rawget(_G, "REAGENTBANK_CONTAINER")
    local reagentBagID = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or ns.REAGENT_BAG or 5
    if bag == reagentBagID or (type(reagentBankID) == "number" and bag == reagentBankID) then
        color = ns.BAG_REAGENT_TINT
    elseif bag >= 1 then
        local getFree = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
        local band = bit and bit.band
        if getFree and band then
            local ok, _, bagFamily = pcall(getFree, bag)
            if ok and type(bagFamily) == "number" and bagFamily > 0 then
                for _, entry in ipairs(ns.BAG_FAMILY_TINTS or {}) do
                    if band(bagFamily, entry.mask) ~= 0 then
                        color = entry.color
                        break
                    end
                end
                if not color and bag <= 4 and band(bagFamily, 0x7900) == 0 then
                    color = ns.BAG_CUSTOM_TINT
                end
            end
        end
    end

    bagTintCache[bag] = color or false
    return color
end

local function UpdateButton(btn, fallbackBag, profRanks, enabled, showFood, equipSlot)
    if not btn then return end
    local st = btnOverlays[btn]
    local existing = st and st.skill
    local existingFood = st and st.food
    local existingQuest = st and st.quest
    local existingGear = st and st.gear
    local existingTint = st and st.tint

    if btn.IsShown and not btn:IsShown() then
        if existing then existing:Hide() end
        if existingFood then existingFood:Hide() end
        if existingQuest then existingQuest:Hide() end
        if existingGear then existingGear:Hide() end
        if existingTint then existingTint:Hide() end
        return
    end

    local itemID
    if equipSlot and GetInventoryItemID then
        local okId, eqId = pcall(GetInventoryItemID, "player", equipSlot)
        if okId then itemID = eqId end
    else
        itemID = ResolveButtonItemID(btn, fallbackBag)
    end

    -- 0. Specialty container slot tint (works on empty slots too & even if skill borders are disabled)
    --    For Bagnon/Combuctor: opaque empty-slot texture sits on BORDER above BACKGROUND,
    --    so tint ONLY empty slots on ARTWORK (never tint filled item icons!).
    local isBagnonBtn = (type(btn.GetBag) == "function")
    local shownTint = false
    if activeShowBagTint and not equipSlot and not btn.isBag and not btn.InventorySlotName then
        if (not isBagnonBtn) or (not itemID) then
            local slotBag = ReadExplicitBag(btn)
            if type(slotBag) ~= "number" and type(fallbackBag) == "number" then
                slotBag = fallbackBag
            end
            local tColor = GetBagTintColor(slotBag)
            if tColor then
                local tex = GetOrCreateBagTint(btn)
                if tex.SetDrawLayer then
                    if isBagnonBtn then
                        tex:SetDrawLayer("ARTWORK", 1)
                    else
                        tex:SetDrawLayer("BACKGROUND", 7)
                    end
                end
                local alpha = isBagnonBtn and math.min(0.42, (tColor[4] or 0.30) + 0.08) or (tColor[4] or 0.24)
                tex:SetColorTexture(tColor[1], tColor[2], tColor[3], alpha)
                tex:Show()
                activeBagTints[tex] = true
                shownTint = true
            end
        end
    end
    if not shownTint and existingTint then
        existingTint:Hide()
    end

    if not enabled and not activeShowGear then
        if existing then existing:Hide() end
        if existingFood then existingFood:Hide() end
        if existingQuest then existingQuest:Hide() end
        if existingGear then existingGear:Hide() end
        return
    end

    if not itemID then
        if existing then existing:Hide() end
        if existingFood then existingFood:Hide() end
        if existingQuest then existingQuest:Hide() end
        if existingGear then existingGear:Hide() end
        return
    end

    -- 1. Profession skill-up border
    local shownSkill = false
    if enabled and not equipSlot and ns.IsCraftReagentItem(itemID) then
        local profEval = ns.EvaluateItemSkillUp(itemID, profRanks)
        local diff = (profEval and profEval.diff) or DIFF.NONE
        local color = ns.DIFF_COLORS and ns.DIFF_COLORS[diff]
        if color then
            local o = GetOrCreateOverlay(btn)
            ApplyBorderColor(o, color)
            o:Show()
            activeOverlays[o] = true
            shownSkill = true
        end
    end
    if not shownSkill and existing then
        existing:Hide()
    end

    -- 2. Independent corner square (TOPRIGHT default / TOPLEFT option) for class/spec-relevant food, cooking, OR unlearned recipes
    local mCorner = GetMarkerCorner()
    local mOffX = (mCorner == "TOPRIGHT") and -1 or 1
    local shownFood = false
    if enabled and not equipSlot and showFood and ns.EvaluateFoodForPlayer then
        local foodEval = ns.EvaluateFoodForPlayer(itemID)
        local fColor = foodEval and foodEval.tier and foodEval.tier > (F_TIER and F_TIER.NONE or 0)
            and ns.FOOD_TIER_COLORS and ns.FOOD_TIER_COLORS[foodEval.tier]
        if fColor then
            local fc = GetOrCreateCornerMarker(btn, "food", mCorner, mOffX, -1)
            fc.fill:SetColorTexture(fColor[1], fColor[2], fColor[3], fColor[4] or 1.0)
            fc:Show()
            activeFoodCorners[fc] = true
            shownFood = true
        end
    end
    if enabled and not equipSlot and not shownFood and activeShowRecipes and ns.EvaluateRecipeForPlayer then
        local getInst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        local recipeClass = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
        if getInst and select(6, getInst(itemID)) == recipeClass then
            local bag, finalSlot = GetButtonBagAndSlot(btn, fallbackBag)
            local recEval = ns.EvaluateRecipeForPlayer(itemID, nil, nil, nil, bag, finalSlot)
            local rColor = recEval and recEval.tier and recEval.tier > (F_TIER and F_TIER.NONE or 0)
                and ns.FOOD_TIER_COLORS and ns.FOOD_TIER_COLORS[recEval.tier]
            if rColor then
                local fc = GetOrCreateCornerMarker(btn, "food", mCorner, mOffX, -1)
                fc.fill:SetColorTexture(rColor[1], rColor[2], rColor[3], rColor[4] or 1.0)
                fc:Show()
                activeFoodCorners[fc] = true
                shownFood = true
            end
        end
    end
    if not shownFood and existingFood then
        existingFood:Hide()
    end

    -- 3. Independent Bottom-Left square for completed quest leftovers (Red) or forgotten quest items (Yellow)
    local shownQuest = false
    if enabled and not equipSlot and activeShowQuest and ns.EvaluateQuestItem then
        local qEval = ns.EvaluateQuestItem(itemID)
        local qColor = qEval and qEval.tier and qEval.tier > (Q_TIER and Q_TIER.NONE or 0)
            and ns.QUEST_TAIL_COLORS and ns.QUEST_TAIL_COLORS[qEval.tier]
        if qColor then
            local qc = GetOrCreateCornerMarker(btn, "quest", "BOTTOMLEFT", 1, 1)
            qc.fill:SetColorTexture(qColor[1], qColor[2], qColor[3], qColor[4] or 1.0)
            qc:Show()
            activeQuestCorners[qc] = true
            shownQuest = true
        end
    end
    if not shownQuest and existingQuest then
        existingQuest:Hide()
    end

    -- 4. Independent Corner Dual-Spec Best-Owned Gear Markers (Cyan = Active, Violet = Off-Spec, Gold rim = Future)
    local shownGear = false
    if activeShowGear and not shownFood and ns.GetGearMarkForSlot then
        local gBag, gSlot = nil, nil
        if not equipSlot then
            gBag, gSlot = GetButtonBagAndSlot(btn, fallbackBag)
        end
        local gMark = ns.GetGearMarkForSlot(gBag, gSlot, equipSlot)
        local gCols = ns.GEAR_SPEC_COLORS
        if gMark and gCols and (gMark.active or gMark.off) then
            local gc = GetOrCreateGearMarker(btn, mCorner)
            gc.c1:ClearAllPoints()
            gc.c2:ClearAllPoints()
            if gMark.active and gMark.off then
                if mCorner == "TOPRIGHT" then
                    gc.c1:SetPoint("TOPRIGHT", gc, "TOPRIGHT", -10, 0)
                    gc.c2:SetPoint("TOPRIGHT", gc, "TOPRIGHT", 0, 0)
                else
                    gc.c1:SetPoint("TOPLEFT", gc, "TOPLEFT", 0, 0)
                    gc.c2:SetPoint("TOPLEFT", gc, "TOPLEFT", 10, 0)
                end
                ApplyGearSquare(gc.c1, gCols.ACTIVE, gMark.activeFuture)
                ApplyGearSquare(gc.c2, gCols.OFF, gMark.offFuture)
            else
                if mCorner == "TOPRIGHT" then
                    gc.c1:SetPoint("TOPRIGHT", gc, "TOPRIGHT", 0, 0)
                else
                    gc.c1:SetPoint("TOPLEFT", gc, "TOPLEFT", 0, 0)
                end
                if gMark.active then
                    ApplyGearSquare(gc.c1, gCols.ACTIVE, gMark.activeFuture)
                else
                    ApplyGearSquare(gc.c1, gCols.OFF, gMark.offFuture)
                end
                gc.c2:Hide()
            end
            gc:Show()
            activeGearCorners[gc] = true
            shownGear = true
        end
    end
    if not shownGear and existingGear then
        existingGear:Hide()
    end
end

local function ScanContainerFrame(fr, fallbackIdx, profRanks, enabled, showFood, fallbackBag, seen)
    if not (fr and fr.IsShown and fr:IsShown()) then return false end

    if type(fallbackBag) ~= "number" and fr ~= rawget(_G, "ContainerFrameCombinedBags") then
        local frID = SafeCallNum(fr, "GetID")
        if type(frID) == "number" then
            fallbackBag = frID
        end
    end

    local function Visit(btn)
        if type(btn) == "table" and (not seen or not seen[btn]) then
            if seen then seen[btn] = true end
            UpdateButton(btn, fallbackBag, profRanks, enabled, showFood)
            return true
        end
        return false
    end

    if type(fr.ForEachFrame) == "function" then
        local visitedAny = false
        pcall(fr.ForEachFrame, fr, function(btn)
            if Visit(btn) then visitedAny = true end
        end)
        if visitedAny then return true end
    end

    if fr.EnumerateValidItems then
        local ok, iter, state, init = pcall(fr.EnumerateValidItems, fr)
        if ok and type(iter) == "function" then
            local visitedAny = false
            for a, b in iter, state, init do
                local btn = (type(b) == "table" and b) or (type(a) == "table" and a)
                if Visit(btn) then visitedAny = true end
            end
            if visitedAny then return true end
        end
    end

    if type(fr.Items) == "table" then
        local visitedAny = false
        for _, btn in ipairs(fr.Items) do
            if Visit(btn) then visitedAny = true end
        end
        if visitedAny then return true end
    end

    if fr.itemButtonPool and fr.itemButtonPool.EnumerateActive then
        local ok, iter, state, init = pcall(fr.itemButtonPool.EnumerateActive, fr.itemButtonPool)
        if ok and type(iter) == "function" then
            local visitedAny = false
            for a, b in iter, state, init do
                local btn = (type(b) == "table" and b) or (type(a) == "table" and a)
                if Visit(btn) then visitedAny = true end
            end
            if visitedAny then return true end
        end
    end

    local bagID = fr.GetID and fr:GetID()
    if type(bagID) ~= "number" or not fallbackIdx then return false end
    local size = tonumber(fr.size)
    if not size then
        local getN = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
        size = getN and tonumber(getN(bagID)) or 0
    end
    local prefix = "ContainerFrame" .. fallbackIdx .. "Item"
    for j = 1, size do
        local btn = rawget(_G, prefix .. j)
        if btn then
            Visit(btn)
        end
    end
    return true
end

local function IsNonSlotBankChrome(obj, name)
    if obj.isBag or obj.InventorySlotName then return true end
    if type(name) ~= "string" then return false end
    if name:find("Close", 1, true) or name:find("Purchase", 1, true)
        or name:find("Sort", 1, true) or name:find("Search", 1, true)
        or name:find("Money", 1, true) then
        return true
    end
    if name:match("^BankFrameBag%d+$") or name:match("Tab%d+$") or name:match("TabButton%d*$") then
        return true
    end
    return false
end

local function IsLikelyBankItemButton(obj)
    if not obj or not (obj.IsShown and obj:IsShown()) then return false end
    local name = obj.GetName and obj:GetName()
    if IsNonSlotBankChrome(obj, name) then return false end

    local isBtn = (obj.IsObjectType and (obj:IsObjectType("Button") or obj:IsObjectType("CheckButton")))
        or (type(obj.GetItemLocation) == "function")
        or (obj.itemLocation ~= nil)
        or (type(obj.GetBagID) == "function")
        or (type(obj.GetItemID) == "function")
    if not isBtn then return false end

    local hasSlotCue = (type(obj.GetBagID) == "function")
        or (type(obj.GetItemLocation) == "function")
        or (obj.itemLocation ~= nil)
        or (type(obj.GetBankTabID) == "function")
        or (type(obj.GetItemID) == "function")
        or (type(obj.itemID) == "number")
        or (type(obj.slotID) == "number")
        or (type(obj.slotIndex) == "number")
        or (obj.icon ~= nil)
        or (obj.Icon ~= nil)
        or (obj.IconBorder ~= nil)
        or (obj.Count ~= nil)
        or (type(obj.UpdateTooltip) == "function")
    if not hasSlotCue then return false end

    local w = obj.GetWidth and obj:GetWidth() or 0
    return w >= 16 and w <= 64
end

local function ScanBankChildren(frame, fallbackBag, profRanks, enabled, showFood, seen, depth)
    if not frame or depth > 10 or seen[frame] then return end
    seen[frame] = true
    if frame.IsShown and not frame:IsShown() then return end

    if frame.EnumerateValidItems or type(frame.Items) == "table" or frame.itemButtonPool or type(frame.ForEachFrame) == "function" then
        ScanContainerFrame(frame, nil, profRanks, enabled, showFood, fallbackBag, seen)
    end
    if type(frame.GetFrames) == "function" then
        local okF, frames = pcall(frame.GetFrames, frame)
        if okF and type(frames) == "table" then
            for _, child in ipairs(frames) do
                if IsLikelyBankItemButton(child) and not seen[child] then
                    seen[child] = true
                    UpdateButton(child, fallbackBag, profRanks, enabled, showFood)
                else
                    ScanBankChildren(child, fallbackBag, profRanks, enabled, showFood, seen, depth + 1)
                end
            end
        end
    end

    if type(frame.GetChildren) == "function" then
        local n = frame.GetNumChildren and frame:GetNumChildren() or 0
        if n > 0 then
            for i = 1, n do
                local child = select(i, frame:GetChildren())
                if child then
                    if IsLikelyBankItemButton(child) and not seen[child] then
                        seen[child] = true
                        UpdateButton(child, fallbackBag, profRanks, enabled, showFood)
                    else
                        ScanBankChildren(child, fallbackBag, profRanks, enabled, showFood, seen, depth + 1)
                    end
                end
            end
        end
    end
end

function ns.DebugBankHierarchy()
    local bf = rawget(_G, "BankFrame")
    if not bf then
        print("|cff00ccff[Mykola]|r BankFrame = nil")
        return
    end
    local utilCount = 0
    if type(rawget(_G, "ContainerFrameUtil_EnumerateContainerFrames")) == "function" then
        local okU, iter, s, init = pcall(_G.ContainerFrameUtil_EnumerateContainerFrames)
        if okU and type(iter) == "function" then
            for _ in iter, s, init do utilCount = utilCount + 1 end
        end
    end
    print(string.format("|cff00ccff[Mykola BankDebug]|r shown=%s children=%s BankPanel=%s BankSlots=%s Item1=%s utilFrames=%d",
        tostring(bf:IsShown()), tostring(bf.GetNumChildren and bf:GetNumChildren() or 0),
        tostring(bf.BankPanel ~= nil), tostring(rawget(_G, "BankSlotsFrame") ~= nil),
        tostring(rawget(_G, "BankFrameItem1") ~= nil), utilCount))
    local seen = {}
    local found = 0
    local function Probe(fr, d)
        if not fr or d > 8 or seen[fr] or found >= 6 then return end
        seen[fr] = true
        if IsLikelyBankItemButton(fr) then
            found = found + 1
            local b, s = GetButtonBagAndSlot(fr, -1)
            local iid = ResolveButtonItemID(fr, -1)
            local p = fr.GetParent and fr:GetParent()
            local pname = p and p.GetName and p:GetName() or "<anon>"
            print(string.format("  btn#%d d=%d name=%s parent=%s bag=%s slot=%s id=%s getID=%s hasLoc=%s",
                found, d, tostring(fr.GetName and fr:GetName() or "<anon>"), tostring(pname),
                tostring(b), tostring(s), tostring(iid),
                tostring(SafeCallNum(fr, "GetID")),
                tostring(type(fr.GetItemLocation) == "function" or fr.itemLocation ~= nil)))
            return
        end
        if type(fr.GetChildren) == "function" then
            local n = fr.GetNumChildren and fr:GetNumChildren() or 0
            for i = 1, n do
                Probe(select(i, fr:GetChildren()), d + 1)
            end
        end
    end
    Probe(bf, 0)
    if found == 0 then
        local dumpSeen, dumped = {}, 0
        local function DumpTree(fr, d)
            if not fr or d > 6 or dumpSeen[fr] or dumped >= 24 then return end
            dumpSeen[fr] = true
            if fr.IsShown and not fr:IsShown() then return end
            dumped = dumped + 1
            local w = tonumber(fr.GetWidth and fr:GetWidth() or 0) or 0
            local h = tonumber(fr.GetHeight and fr:GetHeight() or 0) or 0
            print(string.format("  d=%d name=%s type=%s id=%s %.0fx%.0f enum=%s items=%s frames=%s",
                d, tostring(fr.GetName and fr:GetName() or "<anon>"),
                tostring(fr.GetObjectType and fr:GetObjectType() or "?"),
                tostring(SafeCallNum(fr, "GetID")), w, h,
                tostring(type(fr.EnumerateValidItems) == "function"),
                tostring(type(fr.Items) == "table"),
                tostring(type(fr.GetFrames) == "function" or type(fr.ForEachFrame) == "function")))
            if type(fr.GetChildren) == "function" then
                local n = fr.GetNumChildren and fr:GetNumChildren() or 0
                for i = 1, math.min(n, 20) do
                    DumpTree(select(i, fr:GetChildren()), d + 1)
                end
            end
        end
        DumpTree(bf, 0)
    end
end

function ns.RefreshBagOverlays()
    local settings = ns.EnsureSettings()
    local enabled = settings.showBagOverlays ~= false
    local showFood = enabled and (settings.showFoodMarkers ~= false)
    activeShowQuest = enabled and (settings.showQuestMarkers ~= false)
    activeShowRecipes = (settings.showRecipeMarkers ~= false)
    activeShowBagTint = (settings.showSpecBagTint ~= false)
    activeShowGear = (settings.showGearSpecMarkers ~= false)
    bagTintCache = {}

    for o in pairs(activeOverlays) do
        o:Hide()
        activeOverlays[o] = nil
    end
    for fc in pairs(activeFoodCorners) do
        fc:Hide()
        activeFoodCorners[fc] = nil
    end
    for qc in pairs(activeQuestCorners) do
        qc:Hide()
        activeQuestCorners[qc] = nil
    end
    for gc in pairs(activeGearCorners) do
        gc:Hide()
        activeGearCorners[gc] = nil
    end
    for tex in pairs(activeBagTints) do
        tex:Hide()
        activeBagTints[tex] = nil
    end
    if not enabled and not activeShowBagTint and not activeShowGear then
        return
    end

    local maxFrames = math.max(FRAMES_MAX, tonumber(rawget(_G, "NUM_TOTAL_BAG_FRAMES")) or 0, tonumber(rawget(_G, "NUM_CONTAINER_FRAMES")) or 0)

    -- Fast bailout: if no bag, bank or character window is currently visible, do zero work!
    local combined = rawget(_G, "ContainerFrameCombinedBags")
    local bankFrame = rawget(_G, "BankFrame")
    local accountBank = rawget(_G, "AccountBankPanel")
    local charFrame = rawget(_G, "CharacterFrame")
    local hasAddonBtns = rawget(_G, BAG_ADDON_PREFIXES[1] .. "1")
        or rawget(_G, BAG_ADDON_PREFIXES[2] .. "1")
        or rawget(_G, BAG_ADDON_PREFIXES[3] .. "1")
    local elvBags = rawget(_G, "ElvUI_ContainerFrame")
    local elvBank = rawget(_G, "ElvUI_BankContainerFrame")
    local elvOpen = (elvBags and elvBags.IsShown and elvBags:IsShown())
        or (elvBank and elvBank.IsShown and elvBank:IsShown())
    local hasBagnonLive = false
    for btn in pairs(addonAdapters.bagnonButtons) do
        if btn and btn.IsShown and btn:IsShown() then
            hasBagnonLive = true
            break
        end
    end
    local anyOpen = (combined and combined:IsShown())
        or (bankFrame and bankFrame:IsShown())
        or (accountBank and accountBank:IsShown())
        or (activeShowGear and charFrame and charFrame:IsShown())
        or elvOpen
        or hasBagnonLive
        or hasAddonBtns
    if not anyOpen then
        for i = 1, maxFrames do
            local fr = rawget(_G, "ContainerFrame" .. i)
            if fr and fr:IsShown() then
                anyOpen = true
                break
            end
        end
    end
    if not anyOpen then
        return
    end

    if activeShowGear and ns.RefreshGearEval then
        ns.RefreshGearEval()
    end

    local profRanks = ns.GetProfRanksSnapshot()
    if activeShowGear and charFrame and charFrame:IsShown() then
        for _, entry in ipairs(PAPERDOLL_SLOTS) do
            local sbtn = rawget(_G, entry.btn)
            if sbtn and (not sbtn.IsShown or sbtn:IsShown()) then
                UpdateButton(sbtn, nil, profRanks, enabled, showFood, entry.id)
            end
        end
    end
    local seenContainers = {}

    if combined and combined:IsShown() then
        seenContainers[combined] = true
        ScanContainerFrame(combined, nil, profRanks, enabled, showFood)
    end

    local enumFrames = rawget(_G, "ContainerFrameUtil_EnumerateContainerFrames")
    if type(enumFrames) == "function" then
        local okE, iter, state, init = pcall(enumFrames)
        if okE and type(iter) == "function" then
            for a, b in iter, state, init do
                local fr = (type(b) == "table" and b) or (type(a) == "table" and a)
                if fr and fr.IsShown and fr:IsShown() and not seenContainers[fr] then
                    seenContainers[fr] = true
                    ScanContainerFrame(fr, nil, profRanks, enabled, showFood)
                end
            end
        end
    end

    for i = 1, maxFrames do
        local fr = rawget(_G, "ContainerFrame" .. i)
        if fr and fr:IsShown() and not seenContainers[fr] then
            seenContainers[fr] = true
            ScanContainerFrame(fr, i, profRanks, enabled, showFood)
        end
    end

    local mainBank = rawget(_G, "BANK_CONTAINER") or (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
    if bankFrame and bankFrame:IsShown() then
        local seenBank = {}
        for j = 1, 200 do
            local btn = rawget(_G, "BankFrameItem" .. j)
            if not btn and j > BANK_SLOTS then break end
            if btn and not seenBank[btn] then
                seenBank[btn] = true
                UpdateButton(btn, mainBank, profRanks, enabled, showFood)
            end
        end
        local bankSlots = rawget(_G, "BankSlotsFrame") or bankFrame.BankSlotsFrame
        if bankSlots and bankSlots:IsShown() then
            for j = 1, 200 do
                local btn = bankSlots["Item" .. j]
                if not btn and j > BANK_SLOTS then break end
                if btn and not seenBank[btn] then
                    seenBank[btn] = true
                    UpdateButton(btn, mainBank, profRanks, enabled, showFood)
                end
            end
        end
        local bankPanel = bankFrame.BankPanel
        if bankPanel and bankPanel:IsShown() then
            ScanContainerFrame(bankPanel, nil, profRanks, enabled, showFood, mainBank, seenBank)
        end
        -- Catch-all recursive walk for 16001 unified / tabbed BankFrame children
        ScanBankChildren(bankFrame, mainBank, profRanks, enabled, showFood, seenBank, 0)
    end

    if accountBank and accountBank:IsShown() then
        ScanBankChildren(accountBank, mainBank, profRanks, enabled, showFood, {}, 0)
    end

    -- Isolated adapters for popular bag addons (zero impact on Blizzard bags/bank)
    if next(addonAdapters.bagnonButtons) ~= nil then
        for btn in pairs(addonAdapters.bagnonButtons) do
            if btn and btn.IsShown and btn:IsShown() then
                local isCached = false
                if type(btn.IsCached) == "function" then
                    local okC, cVal = pcall(btn.IsCached, btn)
                    isCached = okC and (cVal == true)
                end
                if isCached then
                    local st = btnOverlays[btn]
                    if st then
                        if st.skill then st.skill:Hide() end
                        if st.food then st.food:Hide() end
                        if st.quest then st.quest:Hide() end
                        if st.gear then st.gear:Hide() end
                        if st.tint then st.tint:Hide() end
                    end
                else
                    if settings.hideBagnonUpgradeArrows == true then
                        if btn.UpgradeIcon then btn.UpgradeIcon:Hide() end
                    elseif type(btn.UpdateUpgradeIcon) == "function" then
                        pcall(btn.UpdateUpgradeIcon, btn)
                    end
                    local bBag = (type(btn.GetBag) == "function" and SafeCallNum(btn, "GetBag"))
                        or (type(btn.bag) == "number" and btn.bag)
                    local bSlot = SafePosNum(btn, "GetID")
                    if type(bBag) == "number" and bSlot then
                        UpdateButton(btn, bBag, profRanks, enabled, showFood)
                    else
                        local st = btnOverlays[btn]
                        if st then
                            if st.skill then st.skill:Hide() end
                            if st.food then st.food:Hide() end
                            if st.quest then st.quest:Hide() end
                            if st.gear then st.gear:Hide() end
                            if st.tint then st.tint:Hide() end
                        end
                    end
                end
            end
        end
    else
        for _, prefix in ipairs(BAG_ADDON_PREFIXES) do
            if rawget(_G, prefix .. "1") then
                for j = 1, 240 do
                    local btn = rawget(_G, prefix .. j)
                    if not btn then break end
                    if btn:IsShown() then
                        UpdateButton(btn, nil, profRanks, enabled, showFood)
                    end
                end
            end
        end
    end

    if elvBags and elvBags.IsShown and elvBags:IsShown() then
        local bagList = ns.GetBagIDs and ns.GetBagIDs() or { 0, 1, 2, 3, 4, 5 }
        for _, b in ipairs(bagList) do
            for s = 1, 40 do
                local btn = rawget(_G, "ElvUI_ContainerFrameBag" .. b .. "Slot" .. s)
                if not btn then break end
                if btn:IsShown() then
                    UpdateButton(btn, b, profRanks, enabled, showFood)
                end
            end
        end
    end
    if elvBank and elvBank.IsShown and elvBank:IsShown() then
        local bankBags = ns.GetBankBagIDs and ns.GetBankBagIDs() or { -1, 6, 7, 8, 9, 10, 11 }
        for _, b in ipairs(bankBags) do
            for s = 1, 98 do
                local btn = rawget(_G, "ElvUI_BankContainerFrameBag" .. b .. "Slot" .. s)
                if not btn then break end
                if btn:IsShown() then
                    UpdateButton(btn, b, profRanks, enabled, showFood)
                end
            end
        end
    end

    local bgn = rawget(_G, "Baganator")
    if bgn and bgn.API and type(bgn.API.RequestItemButtonsRefresh) == "function" then
        pcall(bgn.API.RequestItemButtonsRefresh)
    end
end

-- Item Tooltip Enrichment: shows exact profession skill-up color, AH/Vendor verdict, and class/spec food match
local function AppendFoodTooltip(tooltip, itemID)
    if not (ns.EvaluateFoodForPlayer and ns.FormatFoodEffectsText) then return end
    local foodEval = ns.EvaluateFoodForPlayer(itemID)
    if not foodEval then return end

    local effText = ns.FormatFoodEffectsText(foodEval.effects)
    if effText == "" then return end

    local labelKey = foodEval.isCooked and "TIP_FOOD_COOKED" or "TIP_FOOD_RAW"
    local tierKey  = "TIP_FOOD_TIER_OTHER"
    local r, g, b = 0.72, 0.72, 0.72

    if foodEval.tier == F_TIER.PRIMARY then
        tierKey = "TIP_FOOD_TIER_PRIMARY"
        r, g, b = 0.20, 0.92, 1.00
    elseif foodEval.tier == F_TIER.ALT_SPEC then
        tierKey = "TIP_FOOD_TIER_ALT"
        r, g, b = 0.82, 0.56, 1.00
    elseif foodEval.tier == F_TIER.FEAST then
        tierKey = "TIP_FOOD_TIER_FEAST"
        r, g, b = 1.00, 0.80, 0.20
    elseif foodEval.tier == F_TIER.SECONDARY then
        tierKey = foodEval.isSubTop and "TIP_FOOD_TIER_GOOD" or "TIP_FOOD_TIER_SECONDARY"
        r, g, b = 0.62, 0.82, 0.98
    end

    tooltip:AddLine(ns.L("PREFIX") .. ns.L(labelKey, effText, ns.L(tierKey)), r, g, b, true)
end

local function CollectLiveTooltipLines(tooltip)
    local tName = tooltip and tooltip.GetName and tooltip:GetName()
    local num = tooltip and tooltip.NumLines and tooltip:NumLines() or 0
    if not tName or num <= 0 then return nil end
    local lines = {}
    for i = 1, num do
        local lf = rawget(_G, tName .. "TextLeft" .. i)
        local rf = rawget(_G, tName .. "TextRight" .. i)
        local lt = (lf and lf.GetText and lf:GetText()) or ""
        local rt = (rf and rf.GetText and rf:GetText()) or ""
        if lt ~= "" or rt ~= "" then
            table.insert(lines, { lt, rt })
        end
    end
    return (#lines > 0) and lines or nil
end

local function AppendRecipeTooltip(tooltip, itemID, itemLink)
    if not (itemID and ns.EvaluateRecipeForPlayer) then return end
    local s = ns.EnsureSettings and ns.EnsureSettings()
    if s and s.showRecipeMarkers == false then return end

    local getInst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local recipeClass = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    if not (getInst and select(6, getInst(itemLink or itemID)) == recipeClass) then return end

    -- Do NOT pass live tooltip lines (polluted by other addons) into static recipe cache
    local rEval = ns.EvaluateRecipeForPlayer(itemID, itemLink, nil, nil)
    if not rEval then return end

    local profStr = (rEval.profName and rEval.profName ~= "" and rEval.profName) or ns.L("TAB_PROFS")
    if rEval.known then
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("TIP_REC_KNOWN", profStr), 0.38, 0.86, 0.45, true)
        return
    end
    if rEval.wrongArmor then
        local armStr = (rEval.armorLocKey and ns.L(rEval.armorLocKey))
            or (rEval.weaponType and ns.L("TIP_REC_WEAPON"))
            or "?"
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("TIP_REC_WRONG_ARMOR", profStr, armStr), 0.62, 0.62, 0.62, true)
        return
    end
    if rEval.rawTier and rEval.rawTier > (F_TIER and F_TIER.NONE or 0) then
        local tierKey = "TIP_REC_TIER_SECONDARY"
        local r, g, b = 0.62, 0.82, 0.98
        if rEval.rawTier == F_TIER.PRIMARY then
            tierKey = "TIP_REC_TIER_PRIMARY"
            r, g, b = 0.20, 0.92, 1.00
        elseif rEval.rawTier == F_TIER.ALT_SPEC then
            tierKey = "TIP_REC_TIER_ALT"
            r, g, b = 0.82, 0.56, 1.00
        elseif rEval.rawTier == F_TIER.FEAST then
            tierKey = "TIP_REC_TIER_FEAST"
            r, g, b = 1.00, 0.80, 0.20
        end
        if not rEval.ownProf then
            r, g, b = 0.72, 0.72, 0.78
        end
        local statStr = (rEval.matchedStat and ns.L(rEval.matchedStat)) or ns.L("REC_EFF_UTILITY")
        local msg = ns.L("TIP_REC_MATCH", profStr, ns.L(tierKey), statStr)
        if not rEval.ownProf then
            msg = msg .. "|cff999999" .. ns.L("TIP_REC_OTHER_PROF") .. "|r"
        elseif rEval.reqSkill and rEval.reqSkill > (rEval.profRank or 0) then
            msg = msg .. "|cffffaa44" .. ns.L("TIP_REC_NEED_SKILL", rEval.reqSkill, rEval.profRank or 0) .. "|r"
        end
        tooltip:AddLine(ns.L("PREFIX") .. msg, r, g, b, true)
    end
end

local function AppendQuestTailTooltip(tooltip, itemID)
    if not ns.EvaluateQuestItem then return end
    local qEval = ns.EvaluateQuestItem(itemID)
    if not (qEval and qEval.tier and qEval.tier > (Q_TIER and Q_TIER.NONE or 0)) then return end
    local qName = qEval.questTitle or ("#" .. tostring(qEval.questID or 0))
    if qEval.tier == Q_TIER.TAIL then
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("TIP_QUEST_TAIL_LINE", qName, qEval.questID or 0), 1.00, 0.34, 0.28, true)
    elseif (qEval.questLevel or 0) > 0 then
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("TIP_QUEST_FORGOTTEN_LVL_LINE", qName, qEval.questID or 0, qEval.questLevel), 1.00, 0.80, 0.22, true)
    else
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("TIP_QUEST_FORGOTTEN_LINE", qName, qEval.questID or 0), 1.00, 0.80, 0.22, true)
    end
end

local function AppendForeverTooltip(tooltip, itemID)
    local s = ns.EnsureSettings and ns.EnsureSettings()
    if s and s.showForeverTooltips == false then return end
    local fi = ns.FOREVER_ITEMS and ns.FOREVER_ITEMS[itemID]
    if not fi then return end

    local kind = fi.kind
    if kind == "SECRET" or kind == "CURRENCY" or kind == "KEY" then
        local tagKey = "FOREVER_TAG_" .. kind
        tooltip:AddLine(ns.L("PREFIX") .. "|cffdd88ff[" .. ns.L(tagKey) .. "]|r " .. ns.L(fi.key), 0.96, 0.90, 0.72, true)
    elseif kind == "CAMP" then
        local pName = ns.L("PROF_NAME_" .. tostring(fi.prof or 0))
        tooltip:AddLine(ns.L("PREFIX") .. "|cff66ddff[" .. ns.L("FOREVER_TAG_CAMP", pName) .. "]|r " .. ns.L(fi.key), 0.88, 0.96, 1.00, true)
    elseif kind == "CAMP_BP" then
        local pName = ns.L("PROF_NAME_" .. tostring(fi.prof or 0))
        tooltip:AddLine(ns.L("PREFIX") .. "|cff66ddff[" .. ns.L("FOREVER_TAG_CAMP", pName) .. "]|r " .. ns.L("FI_CAMP_BLUEPRINT", pName, fi.skill or 140), 0.88, 0.96, 1.00, true)
    elseif kind == "FAVOR" then
        local pName = ns.L("PROF_NAME_" .. tostring(fi.prof or 0))
        tooltip:AddLine(ns.L("PREFIX") .. "|cffffcc66[" .. ns.L("FOREVER_TAG_FAVOR") .. "]|r " .. ns.L("FI_FAVOR_RECIPE", pName, fi.skill or 1, fi.favor or 30), 0.96, 0.88, 0.65, true)
    elseif kind == "STARTER" and fi.q then
        local lang = ns.GetLang and ns.GetLang() or "en"
        local qTitle = (lang ~= "en" and fi.ru and fi.ru ~= "" and fi.ru) or fi.en or ("#" .. tostring(fi.q))
        local facTag = ""
        local wrongFac = false
        if fi.fac == "A" or fi.fac == "H" then
            local facLabel = ns.L(fi.fac == "A" and "FI_FAC_A" or "FI_FAC_H")
            local pFacFull = UnitFactionGroup and UnitFactionGroup("player")
            local pFac = (pFacFull == "Alliance" and "A") or (pFacFull == "Horde" and "H") or nil
            if pFac and fi.fac ~= pFac then
                wrongFac = true
                facTag = "|cffff4444" .. ns.L("FI_FAC_WRONG", facLabel) .. "|r "
            else
                local facCol = (fi.fac == "A") and "|cff44aaff" or "|cffff6644"
                facTag = facCol .. ns.L("FI_FAC_ONLY", facLabel) .. "|r "
            end
        end
        local done = ns.IsQuestDone and ns.IsQuestDone(fi.q)
        if done then
            tooltip:AddLine(ns.L("PREFIX") .. facTag .. "|cff66ee88[" .. ns.L("FOREVER_TAG_STARTER") .. "]|r " .. ns.L("FI_STARTER_DONE", qTitle, fi.q), 0.55, 0.92, 0.60, true)
        else
            local lvlPart = (fi.lvl and fi.lvl > 0) and (", " .. ns.L("TALENT_LVL_SHORT", tostring(fi.lvl))) or ""
            local tagCol = wrongFac and "|cffff6666" or "|cff66ccff"
            local r, g, b = wrongFac and 1.00 or 0.80, wrongFac and 0.45 or 0.92, wrongFac and 0.45 or 1.00
            if fi.map and fi.x and fi.y then
                local zName = ns.GetRouteZoneDisplayName and ns.GetRouteZoneDisplayName(fi.map) or ("#" .. tostring(fi.map))
                local npcRow = fi.npc and fi.npc > 0 and ns.ROUTE_NPCS and ns.ROUTE_NPCS[fi.npc]
                local npcName = (npcRow and ((lang == "en" and npcRow.en) or npcRow.ru or npcRow.en)) or zName
                tooltip:AddLine(ns.L("PREFIX") .. facTag .. tagCol .. "[" .. ns.L("FOREVER_TAG_STARTER") .. "]|r " .. ns.L("FI_STARTER_TURNIN", qTitle, fi.q, lvlPart, npcName, zName, fi.x, fi.y), r, g, b, true)
            else
                tooltip:AddLine(ns.L("PREFIX") .. facTag .. tagCol .. "[" .. ns.L("FOREVER_TAG_STARTER") .. "]|r " .. ns.L("FI_STARTER_SIMPLE", qTitle, fi.q, lvlPart), r, g, b, true)
            end
            if fi.req and fi.req > 0 then
                local reqQty = tonumber(fi.qty) or 1
                local clientLoc = GetLocale and GetLocale() or "enUS"
                local enFallback = (fi.en or ""):gsub("^Craftsman's Writ:%s*", ""):gsub("%s*%[.-%]%s*$", "")
                local reqName
                if lang == "en" and clientLoc ~= "enUS" and clientLoc ~= "enGB" and enFallback ~= "" then
                    reqName = enFallback
                else
                    reqName = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(fi.req))
                        or (GetItemInfo and GetItemInfo(fi.req))
                end
                if not reqName or reqName == "" then
                    if C_Item and C_Item.RequestLoadItemDataByID then
                        pcall(C_Item.RequestLoadItemDataByID, fi.req)
                    end
                    reqName = (enFallback ~= "") and enFallback or ("#" .. tostring(fi.req))
                end
                local unitAH = ns.GetLiveAHPrice and ns.GetLiveAHPrice(fi.req) or nil
                local haveQty = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(fi.req, true))
                    or (GetItemCount and GetItemCount(fi.req, true)) or 0
                local haveTag = ""
                if haveQty > 0 then
                    local hCol = (haveQty >= reqQty) and "|cff55ee77" or "|cffffd166"
                    haveTag = hCol .. ns.L("FI_WRIT_REQ_HAVE", haveQty, reqQty) .. "|r"
                end
                if unitAH and unitAH > 0 then
                    local line
                    if reqQty > 1 then
                        line = ns.L("FI_WRIT_REQ_AH_MULTI", reqQty, reqName, ns.FormatMoneyPlain(unitAH * reqQty), ns.FormatMoneyPlain(unitAH))
                    else
                        line = ns.L("FI_WRIT_REQ_AH", reqName, ns.FormatMoneyPlain(unitAH))
                    end
                    tooltip:AddLine("  " .. line .. haveTag, 0.96, 0.86, 0.48, true)
                else
                    local displayName = (reqQty > 1) and (tostring(reqQty) .. "x " .. reqName) or reqName
                    tooltip:AddLine("  " .. ns.L("FI_WRIT_REQ_NO_AH", displayName) .. haveTag, 0.72, 0.72, 0.72, true)
                end
            end
        end
    end
end

local function AppendWaylaidCrateTooltip(tooltip, itemID)
    local s = ns.EnsureSettings and ns.EnsureSettings()
    if s and s.showForeverTooltips == false then return end
    local wc = ns.WAYLAID_CRATE_BY_ID and ns.WAYLAID_CRATE_BY_ID[itemID]
    if not (wc and ns.EvaluateWaylaidCrate) then return end
    local ev = ns.EvaluateWaylaidCrate(wc)
    if not ev then return end
    local best = ev.bestOpt
    if ev.hasFullPrice and best then
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("CRATE_TIP_BEST",
            ev.favor, best.qty, best.name, ns.FormatMoneyPlain(best.matCopper), ns.FormatMoneyPlain(ev.perFavor)),
            0.40, 0.95, 0.62, true)
    elseif best and best.hasPrice then
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("CRATE_TIP_FILL_ONLY",
            ev.favor, best.qty, best.name, ns.FormatMoneyPlain(best.matCopper), ns.FormatMoneyPlain(ev.fillPerFavor)),
            0.85, 0.92, 0.55, true)
    else
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("CRATE_TIP_NO_PRICE", ev.favor), 0.90, 0.80, 0.45, true)
    end
    if ev.bestOwnedOpt then
        local bo = ev.bestOwnedOpt
        tooltip:AddLine(ns.L("CRATE_TIP_OWNED_READY", bo.qty, bo.name, bo.haveQty), 0.35, 0.95, 0.55, true)
    end
    local ti = ns.GetWaylaidTurnInInfo and ns.GetWaylaidTurnInInfo()
    if ti then
        tooltip:AddLine(ns.L("CRATE_TIP_TURNIN", ti.npc, ti.zone, ti.x, ti.y), 0.72, 0.82, 0.94, true)
    end
end

local function AppendBisTooltip(tooltip, itemID, itemLink)
    if not (itemID and ns.GetItemBisMatches) then return end
    local s = ns.EnsureSettings and ns.EnsureSettings()
    if s and s.showBisTooltips == false then return end

    local nameRef = itemLink
    if not (type(nameRef) == "string" and nameRef:find("%[.-%]")) then
        local tName = tooltip and tooltip.GetName and tooltip:GetName()
        local fs = tName and _G[tName .. "TextLeft1"]
        local line1 = fs and fs.GetText and fs:GetText()
        if type(line1) == "string" and line1 ~= "" then
            nameRef = line1
        end
    end

    local matches = ns.GetItemBisMatches(itemID, nil, nameRef)
    if not (matches and #matches > 0) then return end

    local parts = {}
    local hasTop = false
    for i = 1, math.min(3, #matches) do
        local m = matches[i]
        local spTitle = ns.GetBisSpecTitle and ns.GetBisSpecTitle(m.specKey) or m.specKey
        local rankStr = (m.rank == 1 or m.panel) and "#1 BiS" or ns.L("BIS_BADGE_ALT", math.max(1, (m.rank or 2) - 1))
        if m.rank == 1 or m.panel then hasTop = true end
        table.insert(parts, string.format("%s (%s)", spTitle, rankStr))
    end
    local slotLbl = ns.GetBisSlotLabel and ns.GetBisSlotLabel(matches[1].slotKey) or matches[1].slotKey
    local hasP1 = false
    for i = 1, math.min(3, #matches) do
        if matches[i].isP1 and matches[i].phase == "P1" then
            hasP1 = true
            break
        end
    end
    local tagLbl = hasP1 and (ns.L("TIP_BIS_P1_TAG") or "P1 BiS") or (ns.L("TIP_BIS_P0_TAG") or "Pre-BiS")
    local tagColor = hasP1 and "|cffc586ff" or "|cffffd700"
    local colR, colG, colB = hasTop and 0.32 or 0.55, hasTop and 0.95 or 0.82, hasTop and 0.55 or 1.00
    tooltip:AddLine(string.format("%s%s[%s: %s]|r %s", ns.L("PREFIX"), tagColor, tagLbl, slotLbl, table.concat(parts, ", ")), colR, colG, colB, true)
end

local GEAR_SKIP_EQUIPLOC = {
    INVTYPE_BODY   = true,
    INVTYPE_TABARD = true,
    INVTYPE_BAG    = true,
    INVTYPE_QUIVER = true,
}

local function IsTooltipItemBound(tooltip, bindType)
    if bindType == 1 or bindType == 4 then
        return true
    end
    local tName = tooltip and tooltip.GetName and tooltip:GetName()
    if not tName then return false end
    local soulStr  = _G.ITEM_SOULBOUND
    local acctStr  = _G.ITEM_ACCOUNTBOUND
    local bnetStr  = _G.ITEM_BNETACCOUNTBOUND
    local questStr = _G.ITEM_BIND_QUEST
    local num = tooltip.NumLines and tooltip:NumLines() or 0
    for i = 2, math.min(num, 6) do
        local fs = _G[tName .. "TextLeft" .. i]
        local txt = fs and fs.GetText and fs:GetText()
        if txt and txt ~= "" then
            if (soulStr and txt == soulStr)
                or (acctStr and txt == acctStr)
                or (bnetStr and txt == bnetStr)
                or (questStr and txt == questStr) then
                return true
            end
        end
    end
    return false
end

local function GetDisenchantRangeInfo(itemLink, classID, quality, cutRate)
    local probRoot = Auctionator and Auctionator.Constants and Auctionator.Constants.DisenchantingProbability
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (probRoot and api and api.GetAuctionPriceByItemID and itemLink) then return nil end
    local byClass = probRoot[classID]
    local entries = byClass and byClass[quality]
    if not entries then return nil end

    local getIlvl = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    local ilvl = getIlvl and getIlvl(itemLink) or nil
    if not ilvl or ilvl <= 0 then return nil end

    local row = nil
    for _, entry in ipairs(entries) do
        if entry[1] and entry[2] and ilvl >= entry[1] and ilvl <= entry[2] then
            row = entry
            break
        end
    end
    if not row then return nil end

    local minNet, maxNet = nil, nil
    local matPct = {}
    local priceCache = {}
    for idx = 3, #row, 3 do
        local pct   = tonumber(row[idx]) or 0
        local qty   = tonumber(row[idx + 1]) or 0
        local matID = row[idx + 2]
        if pct > 0 and qty > 0 and matID then
            matPct[matID] = (matPct[matID] or 0) + pct
            local unit = priceCache[matID]
            if unit == nil then
                local ok, val = pcall(api.GetAuctionPriceByItemID, "MykolaCompanion", matID)
                unit = (ok and type(val) == "number" and val > 0) and val or 0
                priceCache[matID] = unit
            end
            if unit > 0 then
                local net = math.floor(unit * qty * (1 - cutRate))
                if not minNet or net < minNet then minNet = net end
                if not maxNet or net > maxNet then maxNet = net end
            end
        end
    end

    local topMatID, topPct = nil, 0
    for matID, pct in pairs(matPct) do
        if pct > topPct then
            topPct = pct
            topMatID = matID
        end
    end
    if not (topMatID and topPct > 0 and minNet and maxNet) then return nil end

    local getName = C_Item and C_Item.GetItemNameByID
    local matName = getName and getName(topMatID) or nil
    if (not matName or matName == "") and GetItemInfo then
        matName = GetItemInfo(topMatID)
    end
    if not matName or matName == "" then
        matName = "#" .. tostring(topMatID)
    end

    local rounded = math.floor(topPct + 0.5)
    local pctStr = (math.abs(topPct - rounded) < 0.05)
        and tostring(rounded)
        or string.format("%.1f", topPct)

    return {
        minNet  = minNet,
        maxNet  = maxNet,
        pctStr  = pctStr,
        matName = matName,
    }
end

local function FormatSpecGearSegment(det, isActive)
    if not det then return nil end
    local col = isActive and (det.isBest and "|cff20eaff" or "|cff90c8e8")
        or (det.isBest and "|cffd18fff" or "|cffb09cc8")
    local badge
    if det.isBest then
        if det.isBank then
            badge = ns.L("GEAR_TIP_BANK")
        elseif det.isFuture then
            badge = ns.L("GEAR_TIP_FUTURE_BEST", det.reqLevel or 60)
        elseif det.isEquipped then
            badge = ns.L("GEAR_TIP_BEST_EQ")
        else
            badge = ns.L("GEAR_TIP_BEST_BAG")
        end
    elseif det.isEquipped then
        badge = ns.L("GEAR_TIP_EQ")
    elseif type(det.deltaPct) == "number" then
        if det.deltaPct > 0 then
            badge = "|cff44ee88" .. ns.L("GEAR_TIP_BETTER_PCT", det.deltaPct) .. "|r"
        elseif det.deltaPct < 0 then
            badge = "|cffd87868" .. ns.L("GEAR_TIP_WORSE_PCT", math.abs(det.deltaPct)) .. "|r"
        else
            badge = "|cffcfc3ad" .. ns.L("GEAR_TIP_EQUAL") .. "|r"
        end
    else
        badge = "?"
    end
    if det.vs2HMode == "WITH_OH" then
        badge = badge .. " |cff909090" .. ns.L("GEAR_TIP_VS2H_OH") .. "|r"
    elseif det.vs2HMode == "NO_OH" then
        badge = badge .. " |cffffaa44" .. ns.L("GEAR_TIP_VS2H_NOOH") .. "|r"
    end
    if (not det.isBest) and det.isFuture and (det.reqLevel or 0) > 0 then
        badge = badge .. string.format(" (%s)", ns.L("TALENT_LVL_SHORT", tostring(det.reqLevel)))
    end
    return string.format("%s%s|r: %s", col, tostring(det.specTitle or "?"), badge)
end

local function ResolveTooltipOwnerLocKey(tooltip, itemID)
    if not (tooltip and tooltip.GetOwner and ns.MakeGearLocKey) then return nil end
    local owner = tooltip:GetOwner()
    if not owner then return nil end
    if owner.InventorySlotName and type(owner.GetID) == "function" then
        local eqSlot = owner:GetID()
        if type(eqSlot) == "number" and eqSlot > 0 then
            return ns.MakeGearLocKey(nil, nil, eqSlot)
        end
    end
    if not owner.isBag then
        local p = owner.GetParent and owner:GetParent()
        local fb = nil
        if p and (p == rawget(_G, "BankFrame") or p == rawget(_G, "BankSlotsFrame")) then
            fb = rawget(_G, "BANK_CONTAINER") or (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
        end
        local bag, slot = GetButtonBagAndSlot(owner, fb)
        if type(bag) == "number" and type(slot) == "number" and slot > 0 then
            local sid = GetSlotItemID(bag, slot)
            if sid and sid == itemID then
                return ns.MakeGearLocKey(bag, slot, nil)
            end
        end
    end
    return nil
end

local function AppendGearSpecTooltip(tooltip, itemID, itemLink)
    if not (itemID and ns.GetGearTooltipInfo) then return false, false end
    local locKey = ResolveTooltipOwnerLocKey(tooltip, itemID)
    local info = ns.GetGearTooltipInfo(itemID, itemLink, locKey)
    if not info then return false, false end

    local aSeg = FormatSpecGearSegment(info.active, true)
    local oSeg = FormatSpecGearSegment(info.off, false)
    local isEqAny = ((info.active and info.active.isEquipped) or (info.off and info.off.isEquipped)) and true or false
    if aSeg and oSeg then
        -- Render each spec on its own line so negative numbers never split across wrapped lines!
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("GEAR_TIP_PREFIX") .. " " .. aSeg, 0.90, 0.94, 1.00, true)
        tooltip:AddLine("  " .. oSeg, 0.90, 0.94, 1.00, true)
    elseif aSeg or oSeg then
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("GEAR_TIP_PREFIX") .. " " .. (aSeg or oSeg), 0.90, 0.94, 1.00, true)
    end
    return info.isBestAny and true or false, isEqAny
end

local function AppendGearDisenchantTooltip(tooltip, itemID, itemLink, keepSpecPiece)
    if ns.EnsureSettings and ns.EnsureSettings().showGearTooltips == false then return end
    local ref = itemLink or itemID
    if not ref then return end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getInfo then return end
    local _, infoLink, quality, _, _, _, _, _, equipLoc, _, sellPrice, classID, _, bindType = getInfo(ref)
    if not quality or quality < 2 or quality > 4 then return end
    local isWeapon = (classID == 2) or (Enum and Enum.ItemClass and classID == Enum.ItemClass.Weapon)
    local isArmor  = (classID == 4) or (Enum and Enum.ItemClass and classID == Enum.ItemClass.Armor)
    if not (isWeapon or isArmor) then return end
    if equipLoc and GEAR_SKIP_EQUIPLOC[equipLoc] then return end

    local settings = ns.EnsureSettings()
    local cutRate  = settings.ahCutRate or 0.05
    local vendVal  = tonumber(sellPrice) or 0
    local isBound  = IsTooltipItemBound(tooltip, bindType)

    local ranks    = ns.GetProfRanksSnapshot and ns.GetProfRanksSnapshot() or {}
    local enchRank = ranks[ns.SKILL and ns.SKILL.ENCHANTING or 333] or 0

    local deGross = 0
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if api then
        local useLink = infoLink or itemLink
        if useLink and api.GetDisenchantPriceByItemLink then
            local ok, val = pcall(api.GetDisenchantPriceByItemLink, "MykolaCompanion", useLink)
            if ok and type(val) == "number" and val > 0 then deGross = val end
        end
        if deGross == 0 and itemID and api.GetDisenchantPriceByItemID then
            local ok, val = pcall(api.GetDisenchantPriceByItemID, "MykolaCompanion", itemID)
            if ok and type(val) == "number" and val > 0 then deGross = val end
        end
    end
    local deNet = (deGross > 0) and math.floor(deGross * (1 - cutRate)) or 0
    if isBound and enchRank == 0 then
        deNet = 0
    end

    local ahNet = 0
    if not isBound and ns.GetLiveAHPrice and ns.EvaluateAuctionProfit then
        local ahUnit = ns.GetLiveAHPrice(itemID, infoLink or itemLink)
        if ahUnit and ahUnit > 0 then
            local ahEv = ns.EvaluateAuctionProfit(itemID, 1, vendVal, ahUnit)
            if ahEv and ahEv.hasPrice then
                ahNet = math.max(0, (ahEv.afterCut or 0) - math.floor((ahEv.deposit or 0) * 0.5))
            end
        end
    end

    if deNet <= 0 and ahNet <= 0 then return end

    local entries = {}
    if deNet > 0 then
        local txt = ns.L("TIP_GEAR_PART_DE", ns.FormatMoneyPlain(deNet))
        if enchRank == 0 then txt = txt .. ns.L("TIP_GEAR_NO_ENCH") end
        table.insert(entries, { kind = "DE", val = deNet, txt = txt })
    end
    if ahNet > 0 then
        table.insert(entries, { kind = "AUCTION", val = ahNet, txt = ns.L("TIP_GEAR_PART_AH", ns.FormatMoneyPlain(ahNet)) })
    end
    if vendVal > 0 then
        table.insert(entries, { kind = "VENDOR", val = vendVal, txt = ns.L("TIP_GEAR_PART_VENDOR", ns.FormatMoneyPlain(vendVal)) })
    end
    table.sort(entries, function(a, b) return a.val > b.val end)

    local bestKind = entries[1] and entries[1].kind or "VENDOR"
    local winKey, winHex
    if bestKind == "DE" then
        winKey, winHex = "TIP_GEAR_WIN_DE", "d966ff"
    elseif bestKind == "AUCTION" then
        winKey, winHex = "TIP_GEAR_WIN_AH", "44d4ff"
    else
        winKey, winHex = "TIP_GEAR_WIN_VENDOR", "ffaa22"
    end

    local parts = {}
    for idx, e in ipairs(entries) do
        local col = (idx == 1) and winHex or "a69d8c"
        table.insert(parts, "|cff" .. col .. e.txt .. "|r")
    end

    local isProtected = keepSpecPiece
    local keepTag = isProtected and (" |cff44ee88[" .. ns.L("TAB_KEEP") .. "]|r") or ""
    if isProtected then
        -- Neutral value summary on equipped / best-spec / BiS gear (never suggest vendoring/DE-ing it!)
        tooltip:AddLine(
            ns.L("PREFIX") .. table.concat(parts, " |cff6e6659/|r ") .. keepTag,
            0.84, 0.82, 0.76, true
        )
    else
        tooltip:AddLine(
            ns.L("PREFIX") .. "|cff" .. winHex .. ns.L(winKey) .. ":|r " .. table.concat(parts, " |cff6e6659/|r "),
            1, 1, 1, true
        )
    end

    if deNet > 0 then
        local deInfo = GetDisenchantRangeInfo(infoLink or itemLink or itemID, classID, quality, cutRate)
        if deInfo then
            local subLine
            if deInfo.maxNet > deInfo.minNet then
                subLine = ns.L(
                    "TIP_GEAR_DE_RANGE",
                    ns.FormatMoneyPlain(deInfo.minNet),
                    ns.FormatMoneyPlain(deInfo.maxNet),
                    deInfo.pctStr,
                    deInfo.matName
                )
            else
                subLine = ns.L("TIP_GEAR_DE_SINGLE", deInfo.pctStr, deInfo.matName)
            end
            tooltip:AddLine(subLine, 0.72, 0.70, 0.64, true)
        end
    end
end

local function AppendItemTooltip(tooltip, itemID, itemLink)
    if not (tooltip and itemID and ns.IsCraftReagentItem) then return end
    local isReagent = ns.IsCraftReagentItem(itemID)
    if isReagent then
        local profRanks = ns.GetProfRanksSnapshot()
        local profEval = ns.EvaluateItemSkillUp(itemID, profRanks)
        if profEval then
            if profEval.diff > DIFF.NONE and profEval.bestName then
                local hex = ns.GetDiffHex(profEval.diff)
                local diffTxt = "|cff" .. hex .. ns.L(ns.GetDiffLabelKey(profEval.diff)) .. "|r"
                local line
                if profEval.diff == DIFF.FUTURE then
                    line = ns.L("TIP_SKILL_FUTURE", profEval.bestName, profEval.bestRank or 0, profEval.nextLearn or 1, profEval.maxGrey or 300)
                else
                    line = ns.L("TIP_SKILL_ACTIVE", profEval.bestName, profEval.bestRank or 0, diffTxt, profEval.maxGrey or 300)
                end
                tooltip:AddLine(ns.L("PREFIX") .. line, 0.92, 0.88, 0.78, true)

                if profEval.matches and #profEval.matches > 1 then
                    for _, m in ipairs(profEval.matches) do
                        if m.line ~= profEval.bestLine then
                            local h2 = ns.GetDiffHex(m.diff)
                            local d2 = "|cff" .. h2 .. ns.L(ns.GetDiffLabelKey(m.diff)) .. "|r"
                            tooltip:AddLine("  • " .. m.name .. " (" .. (m.rank or 0) .. "): " .. d2, 0.78, 0.75, 0.68, true)
                            break
                        end
                    end
                end
            else
                local meta = ns.GetItemMeta(itemID, itemLink)
                local ovr = MykolaCharacterData and MykolaCharacterData.overrides and MykolaCharacterData.overrides[itemID]
                local cook = ns.COOKING_DB and ns.COOKING_DB[itemID]
                local ench = ns.ENCHANTING_DB and ns.ENCHANTING_DB[itemID]
                local cloth = ns.TAILORING_CLOTH_DB and ns.TAILORING_CLOTH_DB[itemID]
                local isBound = IsTooltipItemBound(tooltip, nil)
                local cookRank = profRanks[ns.SKILL.COOKING] or 0
                local enchRank = profRanks[ns.SKILL.ENCHANTING] or 0
                local tailRank = profRanks[ns.SKILL.TAILORING] or 0
                local faRank   = profRanks[ns.SKILL.FIRST_AID] or 0
                local isFLBWishMat = ns.GetFLBWishEntry and (ns.GetFLBWishEntry(itemID, itemLink) ~= nil)
                local isKeepMat = (ovr == "KEEP")
                    or isFLBWishMat
                    or (cook and cook.raidFood and cookRank > 0)
                    or (ench and ench.alwaysKeep and enchRank > 0)
                    or (cloth and cloth.alwaysKeep and (tailRank > 0 or faRank > 0))
                    or (ns.PROTECTED_CRAFT_MATS and ns.PROTECTED_CRAFT_MATS[itemID] and (tailRank > 0 or enchRank > 0))
                local isClassFoodKeep = false
                if (not isKeepMat) and cook and cookRank > 0 and (cook.maxGrey or 0) >= 250 and ns.EvaluateFoodForPlayer then
                    local fe = ns.EvaluateFoodForPlayer(itemID)
                    local feastTier = (F_TIER and F_TIER.FEAST) or 2
                    isClassFoodKeep = (fe and fe.tier and fe.tier >= feastTier) and true or false
                end
                local isProtectedMat = isClassFoodKeep
                    or (cook and cook.raidFood)
                    or (ns.IsProtectedTradeGood and ns.IsProtectedTradeGood(itemID, profRanks))
                local verdict
                if ovr == "VENDOR" then
                    verdict = "|cffff8066" .. ns.L("TAB_VENDOR") .. " [*]|r"
                elseif ovr == "AUCTION" then
                    verdict = "|cff55ccff" .. ns.L("TAB_AUCTION") .. " [*]|r"
                elseif isKeepMat then
                    verdict = "|cff44ee88" .. ns.L("TAB_KEEP") .. "|r"
                else
                    local stackCnt = 1
                    if tooltip.GetOwner then
                        local own = tooltip:GetOwner()
                        if own and type(own.GetID) == "function" and own.GetParent then
                            local b, sl = GetButtonBagAndSlot(own, nil)
                            if b and sl and C_Container and C_Container.GetContainerItemInfo then
                                local okC, ci = pcall(C_Container.GetContainerItemInfo, b, sl)
                                if okC and type(ci) == "table" and (ci.stackCount or 0) > 1 then
                                    stackCnt = ci.stackCount
                                end
                            end
                        end
                    end
                    local ahUnit = (not isBound) and ns.GetLiveAHPrice(itemID, itemLink) or 0
                    local ahEv = ns.EvaluateAuctionProfit(itemID, stackCnt, meta.sellPrice or 0, ahUnit)
                    if (not isBound) and ahEv.profitable then
                        verdict = "|cff55ccff" .. ns.L("TAB_AUCTION") .. " (+" .. ns.FormatMoneyPlain(ahEv.netGain) .. ")|r"
                    elseif isClassFoodKeep then
                        verdict = "|cff44ee88" .. ns.L("TAB_KEEP") .. "|r"
                    elseif isProtectedMat then
                        if (not isBound) and (not ahEv.hasPrice) then
                            verdict = "|cff55ccff" .. ns.L("TAB_AUCTION") .. "|r"
                        else
                            verdict = "|cff44ee88" .. ns.L("TAB_KEEP") .. "|r"
                        end
                    else
                        verdict = "|cffff8066" .. ns.L("TAB_VENDOR") .. "|r"
                    end
                end

                if profEval.outgrown and profEval.outgrownName then
                    tooltip:AddLine(ns.L("PREFIX") .. ns.L("TIP_SKILL_OUTGROWN", profEval.outgrownName, profEval.outgrownMax or 0, verdict), 0.78, 0.75, 0.68, true)
                else
                    tooltip:AddLine(ns.L("PREFIX") .. ns.L("TIP_SKILL_OTHER_PROF", verdict), 0.78, 0.75, 0.68, true)
                end
            end
        end
    end

    if ns.LIBRARY_BOOKS and ns.LIBRARY_BOOKS[itemID] then
        tooltip:AddLine(ns.L("PREFIX") .. ns.L("REASON_BOOK") .. " -> " .. ns.L("TAB_KEEP"), 1.00, 0.80, 0.32, true)
    end
    local isSpecBestGear, isEqGear = AppendGearSpecTooltip(tooltip, itemID, itemLink)
    local isBisMatch = false
    if itemID and ns.GetItemBisMatches then
        local nameRef = itemLink
        if (type(nameRef) ~= "string" or not nameRef:find("[", 1, true)) and tooltip and tooltip.GetName then
            local tName = tooltip:GetName()
            local fs1 = tName and _G[tName .. "TextLeft1"]
            local line1 = fs1 and fs1.GetText and fs1:GetText()
            if type(line1) == "string" and line1 ~= "" then
                nameRef = line1
            end
        end
        local bm = ns.GetItemBisMatches(itemID, nil, nameRef)
        if bm and #bm > 0 then isBisMatch = true end
    end
    local isFLBWish = (itemID and ns.GetFLBWishEntry and ns.GetFLBWishEntry(itemID, itemLink) ~= nil) and true or false
    AppendGearDisenchantTooltip(tooltip, itemID, itemLink, isSpecBestGear or isEqGear or isBisMatch or isFLBWish)
    AppendFoodTooltip(tooltip, itemID)
    AppendRecipeTooltip(tooltip, itemID, itemLink)
    local fi = ns.FOREVER_ITEMS and ns.FOREVER_ITEMS[itemID]
    local showForever = not (ns.EnsureSettings and ns.EnsureSettings().showForeverTooltips == false)
    if not (showForever and fi and fi.kind == "STARTER") then
        AppendQuestTailTooltip(tooltip, itemID)
    end
    AppendForeverTooltip(tooltip, itemID)
    AppendWaylaidCrateTooltip(tooltip, itemID)
    AppendBisTooltip(tooltip, itemID, itemLink)
end

local function InitTooltipHook()
    if tooltipHooked then return end
    tooltipHooked = true

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
            local itemID = data and data.id
            local link = data and data.hyperlink
            if (not itemID or not link) and tooltip.GetItem then
                local _, gLink, gID = tooltip:GetItem()
                link = link or gLink
                itemID = itemID or gID or (link and tonumber(link:match("item:(%d+)")))
            end
            if itemID then
                AppendItemTooltip(tooltip, itemID, link)
            end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(self)
            local _, link = self:GetItem()
            local itemID = link and tonumber(link:match("item:(%d+)"))
            if itemID then
                AppendItemTooltip(self, itemID, link)
            end
        end)
    end

    if type(rawget(_G, "GameTooltip_SetDefaultAnchor")) == "function" then
        hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tooltip, parent)
            if not (tooltip and tooltip.SetOwner and tooltip.SetAnchorType) then return end
            if tooltip.IsForbidden and tooltip:IsForbidden() then return end
            local mode = ns.EnsureSettings().cursorTooltip
            if mode == "RIGHT" then
                tooltip:SetOwner(parent or UIParent, "ANCHOR_NONE")
                tooltip:SetAnchorType("ANCHOR_CURSOR_RIGHT", 12, 12)
            elseif mode == "LEFT" then
                tooltip:SetOwner(parent or UIParent, "ANCHOR_NONE")
                tooltip:SetAnchorType("ANCHOR_CURSOR_LEFT", -12, 12)
            end
        end)
    end
end

local function TriggerOverlaySoon()
    if ns.ScheduleOverlayRefresh then
        ns.ScheduleOverlayRefresh(0.08)
    else
        ns.RefreshBagOverlays()
    end
end

local function HookObjMethod(obj, methodName)
    if not (obj and type(obj[methodName]) == "function") then return end
    local key = tostring(obj) .. ":" .. methodName
    if hookedBankObjs[key] then return end
    hookedBankObjs[key] = true
    hooksecurefunc(obj, methodName, TriggerOverlaySoon)
end

local function HookGlobalFn(fnName)
    if type(rawget(_G, fnName)) ~= "function" or hookedBankObjs[fnName] then return end
    hookedBankObjs[fnName] = true
    hooksecurefunc(fnName, TriggerOverlaySoon)
end

function ns.EnsureBankOverlayHooks()
    local bf = rawget(_G, "BankFrame")
    if bf then
        if bf.HookScript and not hookedBankObjs["bf:OnShow"] then
            hookedBankObjs["bf:OnShow"] = true
            bf:HookScript("OnShow", TriggerOverlaySoon)
        end
        for _, mName in ipairs({ "UpdateItems", "Update", "Refresh", "OnEvent" }) do
            HookObjMethod(bf, mName)
        end
        local bp = bf.BankPanel
        if bp then
            if bp.HookScript and not hookedBankObjs["bp:OnShow"] then
                hookedBankObjs["bp:OnShow"] = true
                bp:HookScript("OnShow", TriggerOverlaySoon)
            end
            for _, mName in ipairs({ "RefreshAllItemsForSelectedTab", "GenerateItemSlotsForSelectedTab", "UpdateItems", "Update", "OnEvent" }) do
                HookObjMethod(bp, mName)
            end
        end
        local bs = bf.BankSlotsFrame or rawget(_G, "BankSlotsFrame")
        if bs then
            if bs.HookScript and not hookedBankObjs["bs:OnShow"] then
                hookedBankObjs["bs:OnShow"] = true
                bs:HookScript("OnShow", TriggerOverlaySoon)
            end
            for _, mName in ipairs({ "UpdateItems", "Update", "OnEvent" }) do
                HookObjMethod(bs, mName)
            end
        end
        local sb = bf.ScrollBox or (bp and bp.ScrollBox)
        if sb then
            HookObjMethod(sb, "Update")
            HookObjMethod(sb, "FullUpdate")
        end
    end

    for _, fnName in ipairs({ "BankFrameItemButton_Update", "BankFrame_Update", "BankFrame_OnShow", "ContainerFrame_Update" }) do
        HookGlobalFn(fnName)
    end
end

function ns.RefreshMerchantOverlays()
    for rc in pairs(activeMerchantCorners) do
        rc:Hide()
        activeMerchantCorners[rc] = nil
    end

    local s = ns.EnsureSettings and ns.EnsureSettings()
    if s and s.showRecipeMarkers == false then return end

    local mf = rawget(_G, "MerchantFrame")
    if not (mf and mf.IsShown and mf:IsShown()) then return end
    if (mf.selectedTab or 1) ~= 1 then return end
    if not ns.EvaluateRecipeForPlayer then return end

    local perPage = tonumber(rawget(_G, "MERCHANT_ITEMS_PER_PAGE")) or 10
    local page = tonumber(mf.page) or 1
    local getLink = rawget(_G, "GetMerchantItemLink")
    local getInst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local recipeClass = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    local needsRetry = false

    for i = 1, perPage do
        local btn = rawget(_G, "MerchantItem" .. i .. "ItemButton")
        if btn then
            local slotIdx = ((page - 1) * perPage) + i
            local link = getLink and getLink(slotIdx)
            local itemID = link and tonumber(link:match("item:(%d+)"))
            if itemID and getInst and select(6, getInst(link or itemID)) == recipeClass then
                local rEval = ns.EvaluateRecipeForPlayer(itemID, link, slotIdx)
                if rEval and rEval.pending then
                    needsRetry = true
                end
                local rColor = rEval and rEval.tier and rEval.tier > (F_TIER and F_TIER.NONE or 0)
                    and ns.FOOD_TIER_COLORS and ns.FOOD_TIER_COLORS[rEval.tier]
                if rColor then
                    local mPt = GetMarkerCorner()
                    local mOx = (mPt == "TOPRIGHT") and -1 or 1
                    local rc = GetOrCreateCornerMarker(btn, "recipe", mPt, mOx, -1)
                    rc.fill:SetColorTexture(rColor[1], rColor[2], rColor[3], rColor[4] or 1.0)
                    rc:Show()
                    activeMerchantCorners[rc] = true
                elseif btnOverlays[btn] and btnOverlays[btn].recipe then
                    btnOverlays[btn].recipe:Hide()
                end
            elseif btnOverlays[btn] and btnOverlays[btn].recipe then
                btnOverlays[btn].recipe:Hide()
            end
        end
    end

    if needsRetry and not merchantRetryPending and C_Timer and C_Timer.After then
        merchantRetryPending = true
        C_Timer.After(0.30, function()
            merchantRetryPending = false
            ns.RefreshMerchantOverlays()
        end)
    end
end

function ns.EnsureMerchantOverlayHooks()
    if merchantHooksInstalled then return end
    merchantHooksInstalled = true

    local mf = rawget(_G, "MerchantFrame")
    if mf and mf.HookScript then
        mf:HookScript("OnShow", function()
            if C_Timer and C_Timer.After then
                C_Timer.After(0.05, ns.RefreshMerchantOverlays)
            else
                ns.RefreshMerchantOverlays()
            end
        end)
    end
    for _, fnName in ipairs({ "MerchantFrame_Update", "MerchantFrame_UpdateMerchantInfo", "MerchantFrame_UpdateBuybackInfo" }) do
        if type(rawget(_G, fnName)) == "function" then
            hooksecurefunc(fnName, function()
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.02, ns.RefreshMerchantOverlays)
                else
                    ns.RefreshMerchantOverlays()
                end
            end)
        end
    end
end

local function HideAllSlotOverlays(btn)
    local st = btn and btnOverlays[btn]
    if not st then return end
    if st.skill then st.skill:Hide() end
    if st.food then st.food:Hide() end
    if st.quest then st.quest:Hide() end
    if st.gear then st.gear:Hide() end
    if st.tint then st.tint:Hide() end
end

local function InitBagAddonAdapters()
    -- 1. Bagnon / Combuctor (BagBrother Item:Update hook)
    for _, addonKey in ipairs({ "Bagnon", "Combuctor" }) do
        local mod = rawget(_G, addonKey)
        local itemCls = mod and mod.Item
        if itemCls and type(itemCls.Update) == "function" and not addonAdapters.bagnonHooked[addonKey] then
            addonAdapters.bagnonHooked[addonKey] = true
            hooksecurefunc(itemCls, "Update", function(btn)
                if not btn then return end
                addonAdapters.bagnonButtons[btn] = true
                local isCached = false
                if type(btn.IsCached) == "function" then
                    local okC, cVal = pcall(btn.IsCached, btn)
                    isCached = okC and (cVal == true)
                end
                if isCached then
                    HideAllSlotOverlays(btn)
                    return
                end
                local settings = ns.EnsureSettings()
                if settings.hideBagnonUpgradeArrows == true and btn.UpgradeIcon then
                    btn.UpgradeIcon:Hide()
                end
                local enabled = settings.showBagOverlays ~= false
                local showFood = enabled and (settings.showFoodMarkers ~= false)
                activeShowQuest = enabled and (settings.showQuestMarkers ~= false)
                activeShowRecipes = (settings.showRecipeMarkers ~= false)
                activeShowBagTint = (settings.showSpecBagTint ~= false)
                activeShowGear = (settings.showGearSpecMarkers ~= false)
                local bBag = (type(btn.GetBag) == "function" and SafeCallNum(btn, "GetBag"))
                    or (type(btn.bag) == "number" and btn.bag)
                local bSlot = SafePosNum(btn, "GetID")
                if type(bBag) ~= "number" or not bSlot then
                    HideAllSlotOverlays(btn)
                    return
                end
                UpdateButton(btn, bBag, ns.GetProfRanksSnapshot(), enabled, showFood)
            end)
        end
        if itemCls and type(itemCls.UpdateUpgradeIcon) == "function" and not addonAdapters.bagnonUpgradeHooked[addonKey] then
            addonAdapters.bagnonUpgradeHooked[addonKey] = true
            hooksecurefunc(itemCls, "UpdateUpgradeIcon", function(btn)
                if btn and btn.UpgradeIcon and ns.EnsureSettings().hideBagnonUpgradeArrows == true then
                    btn.UpgradeIcon:Hide()
                end
            end)
        end
    end

    -- 2. Baganator official corner-widget API
    local bgn = rawget(_G, "Baganator")
    if bgn and bgn.API and type(bgn.API.RegisterCornerWidget) == "function" and not addonAdapters.baganatorInit then
        addonAdapters.baganatorInit = true
        local function MakeSquareWidget(parent)
            local w = CreateFrame("Frame", nil, parent)
            w:SetSize(9, 9)
            w.bg = w:CreateTexture(nil, "OVERLAY", nil, 6)
            w.bg:SetAllPoints(w)
            w.bg:SetColorTexture(0, 0, 0, 0.92)
            w.fill = w:CreateTexture(nil, "OVERLAY", nil, 7)
            w.fill:SetSize(7, 7)
            w.fill:SetPoint("CENTER", w, "CENTER", 0, 0)
            w:Hide()
            return w
        end
        local function IsOtherCharOrCached(itemDetails)
            if not itemDetails or not itemDetails.itemID or itemDetails.isCached then return true end
            if type(itemDetails.character) == "string" and itemDetails.character ~= "" and UnitName then
                local me = UnitName("player")
                if me and itemDetails.character ~= me and itemDetails.character:sub(1, #me + 1) ~= (me .. "-") then
                    return true
                end
            end
            return false
        end

        pcall(bgn.API.RegisterCornerWidget, "Mykola: Spec / Food / Recipe", "mykola_spec_food",
            function(widget, itemDetails)
                if IsOtherCharOrCached(itemDetails) then return false end
                local s = ns.EnsureSettings()
                local itemID = itemDetails.itemID
                -- Gear dual-spec marker takes priority when itemLocation is available
                if s.showGearSpecMarkers ~= false and ns.GetGearMarkForSlot and itemDetails.itemLocation then
                    local lb, ls = ReadBagAndSlotFromLocation(itemDetails.itemLocation)
                    if lb ~= nil and ls ~= nil then
                        local gMark = ns.GetGearMarkForSlot(lb, ls, nil)
                        local gCols = ns.GEAR_SPEC_COLORS
                        if gMark and gCols and (gMark.active or gMark.off) then
                            local col = gMark.active and gCols.ACTIVE or gCols.OFF
                            local fut = gMark.active and gMark.activeFuture or gMark.offFuture
                            local rim = fut and gCols.FUTURE_RIM
                            if rim then
                                widget.bg:SetColorTexture(rim[1], rim[2], rim[3], 0.98)
                            else
                                widget.bg:SetColorTexture(0, 0, 0, 0.92)
                            end
                            widget.fill:SetColorTexture(col[1], col[2], col[3], col[4] or 1)
                            return true
                        end
                    end
                end
                if s.showBagOverlays ~= false and s.showFoodMarkers ~= false and ns.EvaluateFoodForPlayer then
                    local fEval = ns.EvaluateFoodForPlayer(itemID)
                    local fc = fEval and fEval.tier and fEval.tier > (F_TIER and F_TIER.NONE or 0)
                        and ns.FOOD_TIER_COLORS and ns.FOOD_TIER_COLORS[fEval.tier]
                    if fc then
                        widget.bg:SetColorTexture(0, 0, 0, 0.92)
                        widget.fill:SetColorTexture(fc[1], fc[2], fc[3], fc[4] or 1)
                        return true
                    end
                end
                if s.showRecipeMarkers ~= false and ns.EvaluateRecipeForPlayer then
                    local getInst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
                    local recCls = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
                    if getInst and select(6, getInst(itemID)) == recCls then
                        local lb, ls = nil, nil
                        if itemDetails.itemLocation then
                            lb, ls = ReadBagAndSlotFromLocation(itemDetails.itemLocation)
                        end
                        local rEval = ns.EvaluateRecipeForPlayer(itemID, itemDetails.itemLink, nil, nil, lb, ls)
                        local rc = rEval and rEval.tier and rEval.tier > (F_TIER and F_TIER.NONE or 0)
                            and ns.FOOD_TIER_COLORS and ns.FOOD_TIER_COLORS[rEval.tier]
                        if rc then
                            widget.bg:SetColorTexture(0, 0, 0, 0.92)
                            widget.fill:SetColorTexture(rc[1], rc[2], rc[3], rc[4] or 1)
                            return true
                        end
                    end
                end
                return false
            end,
            MakeSquareWidget,
            { default_position = "top_right", priority = 1 }
        )

        pcall(bgn.API.RegisterCornerWidget, "Mykola: Quest Tail", "mykola_quest_tail",
            function(widget, itemDetails)
                if IsOtherCharOrCached(itemDetails) then return false end
                local s = ns.EnsureSettings()
                if s.showBagOverlays == false or s.showQuestMarkers == false or not ns.EvaluateQuestItem then
                    return false
                end
                local qEval = ns.EvaluateQuestItem(itemDetails.itemID)
                local qc = qEval and qEval.tier and qEval.tier > (Q_TIER and Q_TIER.NONE or 0)
                    and ns.QUEST_TAIL_COLORS and ns.QUEST_TAIL_COLORS[qEval.tier]
                if qc then
                    widget.bg:SetColorTexture(0, 0, 0, 0.92)
                    widget.fill:SetColorTexture(qc[1], qc[2], qc[3], qc[4] or 1)
                    return true
                end
                return false
            end,
            MakeSquareWidget,
            { default_position = "bottom_left", priority = 1 }
        )

        pcall(bgn.API.RegisterCornerWidget, "Mykola: Prof Skill-Up", "mykola_prof_skill",
            function(widget, itemDetails)
                if IsOtherCharOrCached(itemDetails) then return false end
                local s = ns.EnsureSettings()
                if s.showBagOverlays == false or not ns.IsCraftReagentItem or not ns.IsCraftReagentItem(itemDetails.itemID) then
                    return false
                end
                local pEval = ns.EvaluateItemSkillUp(itemDetails.itemID, ns.GetProfRanksSnapshot())
                local pc = pEval and pEval.diff and ns.DIFF_COLORS and ns.DIFF_COLORS[pEval.diff]
                if pc then
                    widget.bg:SetColorTexture(0, 0, 0, 0.92)
                    widget.fill:SetColorTexture(pc[1], pc[2], pc[3], pc[4] or 1)
                    return true
                end
                return false
            end,
            MakeSquareWidget,
            { default_position = "top_left", priority = 2 }
        )
    end

    -- 3. ElvUI Bags OnShow hooks
    if not addonAdapters.elvHooked then
        local elvBags = rawget(_G, "ElvUI_ContainerFrame")
        local elvBank = rawget(_G, "ElvUI_BankContainerFrame")
        if elvBags or elvBank then
            addonAdapters.elvHooked = true
            if elvBags and elvBags.HookScript then elvBags:HookScript("OnShow", TriggerOverlaySoon) end
            if elvBank and elvBank.HookScript then elvBank:HookScript("OnShow", TriggerOverlaySoon) end
        end
    end
end

function ns.InitBagOverlays()
    InitTooltipHook()
    ns.EnsureBankOverlayHooks()
    ns.EnsureMerchantOverlayHooks()
    InitBagAddonAdapters()
    if EventUtil and type(EventUtil.ContinueOnAddOnLoaded) == "function" then
        for _, nm in ipairs({ "Bagnon", "Combuctor", "Baganator", "ElvUI" }) do
            pcall(EventUtil.ContinueOnAddOnLoaded, nm, InitBagAddonAdapters)
        end
    end
    if hooksInstalled then return end
    hooksInstalled = true

    local TriggerSoon = TriggerOverlaySoon

    local cMixin = rawget(_G, "ContainerFrameMixin")
    if type(cMixin) == "table" and type(cMixin.UpdateItems) == "function" then
        hooksecurefunc(cMixin, "UpdateItems", TriggerSoon)
    end

    local combined = rawget(_G, "ContainerFrameCombinedBags")
    if combined and type(combined.UpdateItems) == "function" then
        hooksecurefunc(combined, "UpdateItems", TriggerSoon)
    end

    for i = 1, FRAMES_MAX do
        local fr = rawget(_G, "ContainerFrame" .. i)
        if fr and type(fr.UpdateItems) == "function" then
            hooksecurefunc(fr, "UpdateItems", TriggerSoon)
        elseif fr and fr.HookScript then
            fr:HookScript("OnShow", TriggerSoon)
        end
    end

    for _, fnName in ipairs({ "ToggleBag", "OpenBag", "OpenAllBags", "ToggleAllBags" }) do
        if type(rawget(_G, fnName)) == "function" then
            hooksecurefunc(fnName, TriggerSoon)
        end
    end

    if EventRegistry and EventRegistry.RegisterCallback then
        pcall(EventRegistry.RegisterCallback, EventRegistry, "ContainerFrame.OpenBag", TriggerSoon, ns)
    end

    local charFrame = rawget(_G, "CharacterFrame")
    if charFrame and charFrame.HookScript then
        charFrame:HookScript("OnShow", TriggerSoon)
    end
    HookGlobalFn("PaperDollItemSlotButton_Update")
end
