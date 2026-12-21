-- Core/Actions.lua: Strictly One-Way Bank Pull/Deposit, Buyback-Capped Vendor Sell & Overrides
local _, ns = ...

local function GetNumSlots(bagID)
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(bagID) or 0
    elseif GetContainerNumSlots then
        return GetContainerNumSlots(bagID) or 0
    end
    return 0
end

local function GetBagFamily(bagID)
    if C_Container and C_Container.GetContainerNumFreeSlots then
        local _, family = C_Container.GetContainerNumFreeSlots(bagID)
        return family or 0
    elseif GetContainerNumFreeSlots then
        local _, family = GetContainerNumFreeSlots(bagID)
        return family or 0
    end
    return 0
end

local function SlotHasItem(bagID, slotID)
    if C_Container and C_Container.GetContainerItemInfo then
        return C_Container.GetContainerItemInfo(bagID, slotID) ~= nil
    elseif GetContainerItemID then
        return GetContainerItemID(bagID, slotID) ~= nil
    end
    return false
end

local function PickupSlot(bagID, slotID)
    if C_Container and C_Container.PickupContainerItem then
        C_Container.PickupContainerItem(bagID, slotID)
    elseif PickupContainerItem then
        PickupContainerItem(bagID, slotID)
    end
end

local function IsCraftingReagentItem(itemID, link)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if getInfo then
        local _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, isReagent = getInfo(link or itemID)
        if isReagent then return true end
    end
    return false
end

local function GetItemFamilySafe(itemID)
    local fn = (C_Item and C_Item.GetItemFamily) or GetItemFamily
    if fn and itemID then
        local ok, fam = pcall(fn, itemID)
        if ok and type(fam) == "number" then
            return fam
        end
    end
    return 0
end

local function CanFitInBag(bagID, bagFamily, itemID, link)
    local reagentBag = ns.REAGENT_BAG or 5
    local reagentBank = rawget(_G, "REAGENTBANK_CONTAINER") or (Enum and Enum.BagIndex and Enum.BagIndex.Reagentbank)
    if bagID == reagentBag or (reagentBank and bagID == reagentBank) then
        return IsCraftingReagentItem(itemID, link)
    end
    if bagFamily == 0 then
        return true
    end
    local itemFam = GetItemFamilySafe(itemID)
    if itemFam > 0 and bit and bit.band then
        return bit.band(itemFam, bagFamily) > 0
    end
    return false
end

-- Collect all verified empty slots across a given list of container IDs
local function CollectEmptySlots(bagList)
    local slots = {}
    for _, bagID in ipairs(bagList) do
        local num = GetNumSlots(bagID)
        if num > 0 then
            local fam = GetBagFamily(bagID)
            for slotID = 1, num do
                if not SlotHasItem(bagID, slotID) then
                    table.insert(slots, {
                        bag    = bagID,
                        slot   = slotID,
                        family = fam,
                        used   = false,
                    })
                end
            end
        end
    end
    return slots
end

-- Pick a compatible unused empty slot; prefers specialized reagent bag for crafting reagents first!
local function PopEmptySlot(emptySlots, itemID, link)
    local isReagent = IsCraftingReagentItem(itemID, link)
    if isReagent then
        for _, s in ipairs(emptySlots) do
            if not s.used and s.family ~= 0 and CanFitInBag(s.bag, s.family, itemID, link) and not SlotHasItem(s.bag, s.slot) then
                s.used = true
                return s.bag, s.slot, s
            end
        end
    end
    for _, s in ipairs(emptySlots) do
        if not s.used and CanFitInBag(s.bag, s.family, itemID, link) and not SlotHasItem(s.bag, s.slot) then
            s.used = true
            return s.bag, s.slot, s
        end
    end
    return nil, nil, nil
end

local function DeferredSaveSnapshot(reason)
    if C_Timer and C_Timer.After then
        C_Timer.After(0.45, function()
            if (not (InCombatLockdown and InCombatLockdown())) and ns.SaveSnapshot then
                ns.SaveSnapshot(reason)
            end
        end)
    elseif ns.SaveSnapshot then
        ns.SaveSnapshot(reason)
    end
end

-- Strictly one-way move: ONLY moves srcBag/srcSlot -> verified EMPTY dstBag/dstSlot (NEVER swaps!)
local function MoveToEmptySlot(srcBag, srcSlot, dstBag, dstSlot)
    if ClearCursor then ClearCursor() end
    PickupSlot(srcBag, srcSlot)
    if CursorHasItem and not CursorHasItem() then
        return false
    end
    PickupSlot(dstBag, dstSlot)
    if CursorHasItem and CursorHasItem() then
        -- Safety rollback if game rejected placement (e.g. bag family mismatch)
        PickupSlot(srcBag, srcSlot)
        if ClearCursor then ClearCursor() end
        return false
    end
    if ClearCursor then ClearCursor() end
    return true
end

function ns.CountFreeBagSlots()
    local bags = ns.GetBagIDs and ns.GetBagIDs() or { 0, 1, 2, 3, 4, 5 }
    return #CollectEmptySlots(bags)
end

function ns.UseBagSlot(bag, slot)
    if C_Container and C_Container.UseContainerItem then
        C_Container.UseContainerItem(bag, slot)
    elseif UseContainerItem then
        UseContainerItem(bag, slot)
    end
end

-- STRICTLY ONE-WAY: Bank -> Player Bags (NEVER touches player bags as source, NEVER swaps!)
-- selectedIDs: optional map { [itemID] = true } from UI checkboxes; nil = all items in bucket.
function ns.PullCategoryFromBank(targetBucket, onlyBooks, selectedIDs)
    if InCombatLockdown and InCombatLockdown() then
        print(ns.L("PREFIX_ERR") .. ns.L("ERR_COMBAT_LOCKED"))
        return
    end
    if not (BankFrame and BankFrame:IsShown()) then
        print(ns.L("PREFIX_ERR") .. ns.L("ERR_BANK_CLOSED"))
        return
    end

    local playerBags, playerBagSet = ns.GetBagIDs()
    local bankEntries = ns.ScanBankDetailed()
    local idTotals    = ns.BuildTotalsMap(bankEntries)
    local profRanks   = ns.GetProfRanksSnapshot()
    local emptyBags   = CollectEmptySlots(playerBags)
    local movedCount  = 0
    local movedNames  = {}
    local isFull      = false

    for _, entry in ipairs(bankEntries) do
        -- Double safety guard: NEVER pick up from a player bag!
        if not entry.isLocked and not playerBagSet[entry.bag] then
            local bucket, _, isBook = ns.ClassifyItem(entry, idTotals[entry.id], profRanks)
            local match = (onlyBooks and isBook) or (not onlyBooks and bucket == targetBucket)
            if match and (not selectedIDs or selectedIDs[entry.id]) then
                local dstBag, dstSlot, slotObj = PopEmptySlot(emptyBags, entry.id, entry.link)
                if not dstBag then
                    isFull = true
                elseif MoveToEmptySlot(entry.bag, entry.slot, dstBag, dstSlot) then
                    movedCount = movedCount + (entry.count or 1)
                    local nm = entry.name or ("Item#" .. entry.id)
                    movedNames[nm] = (movedNames[nm] or 0) + (entry.count or 1)
                elseif slotObj then
                    slotObj.used = false
                end
            end
        end
    end

    local label = onlyBooks and ns.L("LBL_CAT_BOOKS")
        or (targetBucket == "AUCTION" and ns.L("LBL_CAT_AUCTION"))
        or (targetBucket == "KEEP" and ns.L("LBL_CAT_KEEP"))
        or (targetBucket == "TAILS" and ns.L("LBL_CAT_TAILS"))
        or ns.L("LBL_CAT_VENDOR")

    if movedCount > 0 then
        print(ns.L("PREFIX_OK") .. ns.L("MSG_PULLED", label, movedCount))
        for nm, cnt in pairs(movedNames) do
            print("  • " .. nm .. " x" .. cnt)
        end
        if isFull then
            print(ns.L("PREFIX_WARN") .. ns.L("MSG_BAGS_FULL"))
        elseif onlyBooks then
            print(ns.L("PREFIX_OK") .. ns.L("MSG_DONE_BOOKS"))
        elseif targetBucket == "AUCTION" then
            print(ns.L("PREFIX_OK") .. ns.L("MSG_DONE_AUCTION"))
        elseif targetBucket == "VENDOR" then
            print(ns.L("PREFIX_OK") .. ns.L("MSG_DONE_VENDOR"))
        end
        DeferredSaveSnapshot("PULL_BANK")
    else
        print(ns.L("PREFIX") .. ns.L("MSG_NOTHING_BANK", label))
    end

    if ns.ScheduleRefresh then
        ns.ScheduleRefresh(0.30, "PULL_BANK")
    elseif ns.RefreshUI then
        ns.RefreshUI()
    end
end

-- STRICTLY ONE-WAY: Player Bags -> Bank (NEVER touches bank as source, NEVER swaps!)
-- selectedIDs: optional map { [itemID] = true } from UI checkboxes; nil = all items in bucket (excluding books).
function ns.DepositCategoryToBank(targetBucket, selectedIDs)
    if InCombatLockdown and InCombatLockdown() then
        print(ns.L("PREFIX_ERR") .. ns.L("ERR_COMBAT_LOCKED"))
        return
    end
    if not (BankFrame and BankFrame:IsShown()) then
        print(ns.L("PREFIX_ERR") .. ns.L("ERR_BANK_CLOSED"))
        return
    end

    local bankBags, bankBagSet = ns.GetBankBagIDs()
    local bagEntries  = ns.ScanBagsDetailed()
    local idTotals    = ns.BuildTotalsMap(bagEntries)
    local profRanks   = ns.GetProfRanksSnapshot()
    local emptyBank   = CollectEmptySlots(bankBags)
    local movedCount  = 0
    local movedNames  = {}
    local isFull      = false

    for _, entry in ipairs(bagEntries) do
        -- Double safety guard: NEVER pick up from a bank bag!
        if not entry.isLocked and not bankBagSet[entry.bag] then
            local bucket, _, isBook = ns.ClassifyItem(entry, idTotals[entry.id], profRanks)
            if bucket == targetBucket and not isBook and (not selectedIDs or selectedIDs[entry.id]) then
                local dstBag, dstSlot, slotObj = PopEmptySlot(emptyBank, entry.id, entry.link)
                if not dstBag then
                    isFull = true
                elseif MoveToEmptySlot(entry.bag, entry.slot, dstBag, dstSlot) then
                    movedCount = movedCount + (entry.count or 1)
                    local nm = entry.name or ("Item#" .. entry.id)
                    movedNames[nm] = (movedNames[nm] or 0) + (entry.count or 1)
                elseif slotObj then
                    slotObj.used = false
                end
            end
        end
    end

    if movedCount > 0 then
        print(ns.L("PREFIX_OK") .. ns.L("MSG_DEPOSITED", movedCount))
        for nm, cnt in pairs(movedNames) do
            print("  • " .. nm .. " x" .. cnt)
        end
        if isFull then
            print(ns.L("PREFIX_WARN") .. ns.L("MSG_BANK_FULL"))
        end
        DeferredSaveSnapshot("DEPOSIT_BANK")
    else
        print(ns.L("PREFIX") .. ns.L("MSG_NOTHING_DEPOSIT"))
    end

    if ns.ScheduleRefresh then
        ns.ScheduleRefresh(0.30, "DEPOSIT_BANK")
    elseif ns.RefreshUI then
        ns.RefreshUI()
    end
end

-- STRICT SAFETY: Sell ONLY explicitly classified & checked VENDOR items from player bags, capped at 12 slots (Buyback)!
function ns.SellVendorJunk(selectedIDs)
    if InCombatLockdown and InCombatLockdown() then
        print(ns.L("PREFIX_ERR") .. ns.L("ERR_COMBAT_LOCKED"))
        return
    end
    if not (MerchantFrame and MerchantFrame:IsShown()) then
        print(ns.L("PREFIX_ERR") .. ns.L("ERR_VENDOR_CLOSED"))
        return
    end
    if ClearCursor then ClearCursor() end
    if BankFrame and BankFrame:IsShown() then
        print(ns.L("PREFIX_ERR") .. ns.L("ERR_BANK_AND_VEND"))
        return
    end

    local _, bankBagSet = ns.GetBankBagIDs()
    local bagEntries  = ns.ScanBagsDetailed()
    local idTotals    = ns.BuildTotalsMap(bagEntries)
    local profRanks   = ns.GetProfRanksSnapshot()
    local soldCount   = 0
    local soldSlots   = 0
    local totalCopper = 0
    local soldNames   = {}
    local hitCap      = false

    for _, entry in ipairs(bagEntries) do
        if not entry.isLocked and not bankBagSet[entry.bag] and (entry.sellPrice or 0) > 0 then
            local bucket = ns.ClassifyItem(entry, idTotals[entry.id], profRanks)
            if bucket == "VENDOR" and (not selectedIDs or selectedIDs[entry.id]) then
                if soldSlots >= ns.BUYBACK_LIMIT then
                    hitCap = true
                    break
                end
                ns.UseBagSlot(entry.bag, entry.slot)
                soldSlots = soldSlots + 1
                local cnt = entry.count or 1
                soldCount = soldCount + cnt
                totalCopper = totalCopper + (entry.sellPrice * cnt)
                local nm = entry.name or ("Item#" .. entry.id)
                soldNames[nm] = (soldNames[nm] or 0) + cnt
            end
        end
    end

    if soldCount > 0 then
        print(ns.L("PREFIX_OK") .. ns.L("MSG_SOLD", soldCount, soldSlots, ns.FormatMoney(totalCopper)))
        for nm, cnt in pairs(soldNames) do
            print("  • " .. nm .. " x" .. cnt)
        end
        if hitCap then
            print(ns.L("PREFIX_WARN") .. ns.L("MSG_BUYBACK_CAP"))
        end
        DeferredSaveSnapshot("SELL_JUNK")
    else
        print(ns.L("PREFIX") .. ns.L("MSG_NO_JUNK_BAGS"))
    end

    if ns.ScheduleRefresh then
        ns.ScheduleRefresh(0.30, "SELL_JUNK")
    elseif ns.RefreshUI then
        ns.RefreshUI()
    end
end

function ns.SetItemOverride(itemData, mode)
    ns.EnsureSettings()
    if not itemData or not itemData.id then return end

    if mode == "VENDOR" and (itemData.classID == 12 or (itemData.sellPrice or 0) <= 0) then
        print(ns.L("PREFIX_ERR") .. ns.L("MSG_OVR_NO_SELL"))
        return
    end

    local overrides = MykolaCharacterData.overrides
    if mode == nil then
        overrides[itemData.id] = nil
    else
        overrides[itemData.id] = mode
    end

    local modeLabel = (mode == "KEEP" and ns.L("OVR_KEEP"))
        or (mode == "AUCTION" and ns.L("OVR_AUCTION"))
        or (mode == "VENDOR" and ns.L("OVR_VENDOR"))
        or ns.L("OVR_AUTO")
    print(ns.L("PREFIX") .. ns.L("MSG_OVR_SET", itemData.name or ("#" .. itemData.id), modeLabel))

    if ns.ScheduleRefresh then
        ns.ScheduleRefresh(0.05, "OVERRIDE")
    elseif ns.RefreshUI then
        ns.RefreshUI()
    end
end

function ns.ClearAllOverrides()
    ns.EnsureSettings()
    local cnt = 0
    for k in pairs(MykolaCharacterData.overrides) do
        MykolaCharacterData.overrides[k] = nil
        cnt = cnt + 1
    end
    if cnt > 0 then
        print(ns.L("PREFIX") .. ns.L("MSG_OVR_CLEARED", cnt))
    end
    if ns.ScheduleRefresh then
        ns.ScheduleRefresh(0.05, "CLEAR_OVR")
    elseif ns.RefreshUI then
        ns.RefreshUI()
    end
end
