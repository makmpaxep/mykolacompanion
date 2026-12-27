-- Core/Classifier.lua: All-Professions Skill-Up Classifier & Smart Auctionator Net-Profit Engine
local _, ns = ...

local DIFF = ns.DIFF

local function ResolveDBText(entry, keyField, argField, fallbackKey, fallbackArg)
    if entry and entry[keyField] then
        if argField and entry[argField] ~= nil then
            return ns.L(entry[keyField], entry[argField])
        end
        return ns.L(entry[keyField])
    end
    if entry and entry.reason then
        return entry.reason
    end
    if fallbackKey then
        if fallbackArg ~= nil then
            return ns.L(fallbackKey, fallbackArg)
        end
        return ns.L(fallbackKey)
    end
    return ""
end

-- Estimate 24h Auction House deposit (uses live C_AuctionHouse if available, else 30% of vendor stack min 1s)
function ns.EstimateAHDeposit(itemID, count, vendorUnit)
    count = math.max(1, tonumber(count) or 1)
    vendorUnit = tonumber(vendorUnit) or 0
    if C_AuctionHouse and C_AuctionHouse.CalculateCommodityDeposit and itemID then
        local ok, dep = pcall(C_AuctionHouse.CalculateCommodityDeposit, itemID, 2, count)
        if ok and type(dep) == "number" and dep > 0 then
            return dep
        end
    end
    local settings = ns.EnsureSettings()
    local rate = settings.ahDepositRate or 0.30
    local est = math.floor(vendorUnit * count * rate)
    return math.max(100, est)
end

-- Evaluate whether selling on the Auction House is genuinely profitable vs Vendor after 5% AH cut & deposit risk.
function ns.EvaluateAuctionProfit(itemID, count, vendorUnit, ahUnit)
    count = math.max(1, tonumber(count) or 1)
    vendorUnit = tonumber(vendorUnit) or 0
    if not ahUnit or ahUnit <= 0 then
        return {
            hasPrice    = false,
            profitable  = false,
            vendorStack = vendorUnit * count,
            grossStack  = 0,
            afterCut    = 0,
            deposit     = 0,
            netGain     = 0,
            safeGain    = 0,
        }
    end

    local settings    = ns.EnsureSettings()
    local cutRate     = settings.ahCutRate or 0.05
    local minProfit   = settings.ahMinProfitCopper or 500
    local minRatio    = settings.ahMinVendorRatio or 1.25

    local vendorStack = vendorUnit * count
    local grossStack  = ahUnit * count
    local afterCut    = math.floor(grossStack * (1 - cutRate))
    local deposit     = ns.EstimateAHDeposit(itemID, count, vendorUnit)
    local netGain     = afterCut - vendorStack
    -- Account for deposit risk (e.g. if item needs 1 relist, half deposit as safety cushion)
    local safeGain    = netGain - math.floor(deposit * 0.5)

    local beatsVendor = (afterCut > vendorStack) and (vendorUnit == 0 or ahUnit >= math.floor(vendorUnit * minRatio))
    local profitable  = beatsVendor and (safeGain >= minProfit)

    return {
        hasPrice    = true,
        profitable  = profitable,
        vendorStack = vendorStack,
        grossStack  = grossStack,
        afterCut    = afterCut,
        deposit     = deposit,
        netGain     = netGain,
        safeGain    = safeGain,
    }
end

local function FormatSkillReason(profEval)
    if not profEval or not profEval.bestName then return "" end
    local hex = ns.GetDiffHex(profEval.diff)
    local diffLbl = "|cff" .. hex .. ns.L(ns.GetDiffLabelKey(profEval.diff)) .. "|r"
    if profEval.diff == DIFF.FUTURE then
        return ns.L("REASON_PROF_FUTURE", profEval.bestName, profEval.nextLearn or 1, profEval.maxGrey or 300)
    end
    return ns.L("REASON_PROF_SKILLUP", profEval.bestName, diffLbl, profEval.maxGrey or 300)
end

-- Decide bucket for an obsolete / other-profession item using real Auctionator profitability + reagent safety!
local function DecideAuctionOrVendor(itemID, count, vendorUnit, ahUnit, isProtected, baseReason, fallbackVendorReason)
    local prof = ns.EvaluateAuctionProfit(itemID, count, vendorUnit, ahUnit)
    if prof.profitable then
        local gainStr = ns.FormatMoney(prof.netGain)
        local r = (baseReason and baseReason ~= "")
            and (baseReason .. " • " .. ns.L("REASON_AH_NET", gainStr))
            or ns.L("REASON_AH_NET_ONLY", gainStr)
        return "AUCTION", r, prof
    end

    if isProtected then
        -- NEVER send protected trade goods to Vendor!
        if not prof.hasPrice then
            return "AUCTION", (baseReason and baseReason ~= "" and (baseReason .. " • ") or "") .. ns.L("REASON_AH_NO_PRICE"), prof
        end
        -- Auctionator price exists, but profit after 5% cut + deposit is tiny or <= vendor:
        -- Don't recommend posting kopeks on AH — keep in bank/bags until stack grows!
        if prof.netGain <= 0 then
            return "KEEP", ns.L("REASON_AH_BELOW_VENDOR"), prof
        end
        return "KEEP", ns.L("REASON_AH_LOW_PROFIT", ns.FormatMoney(prof.netGain)), prof
    end

    -- Non-protected obsolete item (e.g., old cooking meat/fish, starter mote, poor grey junk)
    if vendorUnit <= 0 then
        return nil, nil, prof
    end
    if prof.hasPrice and prof.netGain > 0 then
        return "VENDOR", (fallbackVendorReason or baseReason or ns.L("REASON_OBSOLETE")) .. " (" .. ns.L("REASON_AH_SKIP_SMALL", ns.FormatMoney(prof.netGain)) .. ")", prof
    end
    return "VENDOR", fallbackVendorReason or baseReason or ns.L("REASON_OBSOLETE"), prof
end

-- Returns: bucket ("VENDOR"|"AUCTION"|"KEEP"|nil), reason, isBook, ahPrice, isOverride, skillDiff, ahEval
function ns.ClassifyItem(entry, stackCountOverride, profRanks)
    local id          = entry.id
    local settings    = ns.EnsureSettings()
    local overrides   = (MykolaCharacterData and MykolaCharacterData.overrides) or {}
    local count       = stackCountOverride or entry.count or 1
    local vendorPrice = entry.sellPrice or 0
    local ahPrice     = ns.GetLiveAHPrice(id, entry.link)
    local isBookItem  = ns.LIBRARY_BOOKS[id] and true or false
    local ranks       = profRanks or ns.GetProfRanksSnapshot()
    local profEval    = ns.EvaluateItemSkillUp and ns.EvaluateItemSkillUp(id, ranks) or nil
    local skillDiff   = (profEval and profEval.diff) or DIFF.NONE
    local ahEval      = ns.EvaluateAuctionProfit(id, count, vendorPrice, ahPrice)

    -- 0. Personal Override (right-click override saved per itemID)
    local ovr = overrides[id]
    if ovr == "KEEP" or ovr == "AUCTION" or ovr == "VENDOR" then
        if ovr == "VENDOR" and (entry.classID == 12 or vendorPrice <= 0) then
            return "KEEP", ns.L("REASON_OVERRIDE"), isBookItem, ahPrice, true, skillDiff, ahEval
        end
        return ovr, ns.L("REASON_OVERRIDE"), isBookItem, ahPrice, true, skillDiff, ahEval
    end

    -- 1. Stormwind Library Books -> KEEP (isBook = true)
    if isBookItem then
        return "KEEP", ns.L("REASON_BOOK"), true, ahPrice, false, DIFF.NONE, ahEval
    end

    -- 2. Quest-protected items (while quest not completed)
    local qProt = ns.QUEST_PROTECTED[id]
    if qProt and not ns.IsQuestDone(qProt.q) then
        return "KEEP", ResolveDBText(qProt, "rKey", "rArg"), false, ahPrice, false, skillDiff, ahEval
    end

    -- 2b. Forever Leveling BiS Wish List protection (optional runtime API; never auto-vendor)
    local flbWish = ns.GetFLBWishEntry and ns.GetFLBWishEntry(id, entry.link)
    if flbWish then
        local wishReason = (flbWish.by and flbWish.by ~= "")
            and ns.L("REASON_FLB_WISH_ALT", flbWish.by)
            or ns.L("REASON_FLB_WISH")
        return "KEEP", wishReason, false, ahPrice, false, skillDiff, ahEval
    end

    -- 3. Active or Upcoming Leveling Reagent for ANY of the player's OWN professions (< 300)
    if profEval and profEval.diff > DIFF.NONE and ns.IsCraftReagentItem(id, entry.classID) then
        -- Special case: Enchanting starter mote 247786 becomes vendor trash after Enchanting 100
        local ench = ns.ENCHANTING_DB[id]
        if ench and ench.vendorAfter then
            local er = ranks[ns.SKILL.ENCHANTING] or 0
            if (er == 0 or er >= ench.vendorAfter) and vendorPrice > 0 then
                return "VENDOR", ResolveDBText(ench, "vendorKey"), false, ahPrice, false, DIFF.NONE, ahEval
            end
        end
        return "KEEP", FormatSkillReason(profEval), false, ahPrice, false, profEval.diff, ahEval
    end

    local cookRank = ranks[ns.SKILL.COOKING] or 0
    local enchRank = ranks[ns.SKILL.ENCHANTING] or 0
    local tailRank = ranks[ns.SKILL.TAILORING] or 0
    local faRank   = ranks[ns.SKILL.FIRST_AID] or 0

    -- 4. Endgame / Raid Food protection (keep for maxed or active crafters of that profession)
    local ench = ns.ENCHANTING_DB[id]
    if ench then
        if ench.vendorAfter then
            if (enchRank >= ench.vendorAfter or enchRank == 0) and vendorPrice > 0 then
                return "VENDOR", ResolveDBText(ench, "vendorKey"), false, ahPrice, false, DIFF.NONE, ahEval
            end
            return "KEEP", ResolveDBText(ench, "keepKey"), false, ahPrice, false, DIFF.ORANGE, ahEval
        end
        if ench.alwaysKeep and enchRank > 0 then
            return "KEEP", ResolveDBText(ench, "tierKey"), false, ahPrice, false, DIFF.NONE, ahEval
        end
        local base = (enchRank == 0) and ns.L("REASON_NO_ENCH") or ns.L("REASON_ENCH_OLD", enchRank)
        local b, r, ev = DecideAuctionOrVendor(id, count, vendorPrice, ahPrice, true, base)
        return b, r, false, ahPrice, false, DIFF.NONE, ev
    end

    local cloth = ns.TAILORING_CLOTH_DB[id]
    if cloth then
        local clothLabel = cloth.labelKey and ns.L(cloth.labelKey) or cloth.label or ""
        if cloth.alwaysKeep and (tailRank > 0 or faRank > 0) then
            return "KEEP", clothLabel, false, ahPrice, false, DIFF.NONE, ahEval
        end
        local base = ns.L("REASON_OLD_CLOTH", clothLabel)
        local b, r, ev = DecideAuctionOrVendor(id, count, vendorPrice, ahPrice, true, base)
        return b, r, false, ahPrice, false, DIFF.NONE, ev
    end

    local matKey = ns.PROTECTED_CRAFT_MATS[id]
    if matKey then
        if tailRank > 0 or enchRank > 0 then
            return "KEEP", ns.L(matKey), false, ahPrice, false, DIFF.NONE, ahEval
        end
        local b, r, ev = DecideAuctionOrVendor(id, count, vendorPrice, ahPrice, true, ns.L(matKey))
        return b, r, false, ahPrice, false, DIFF.NONE, ev
    end

    -- 5. Vendor Spices & Campfire Wood
    if ns.VENDOR_SPICES[id] then
        if settings.includeVendorSpices and vendorPrice > 0 then
            return "VENDOR", ns.L("REASON_SPICE_VEND"), false, ahPrice, false, DIFF.NONE, ahEval
        end
        return "KEEP", ns.L("REASON_SPICE_KEEP"), false, ahPrice, false, DIFF.NONE, ahEval
    end

    -- 6. Cooking Reagents (outgrown, maxed, or player has no Cooking)
    local cook = ns.COOKING_DB[id]
    if cook then
        if cook.raidFood and cookRank > 0 then
            return "KEEP", ResolveDBText(cook, "rKey", "rArg"), false, ahPrice, false, DIFF.NONE, ahEval
        end
        -- Protect 250+ cooking mats useful for ANY spec of the player's class (PRIMARY / ALT_SPEC) or group FEASTs
        local foodEval = (cookRank > 0 and (cook.maxGrey or 0) >= 250 and ns.EvaluateFoodForPlayer)
            and ns.EvaluateFoodForPlayer(id) or nil
        local feastTier = (ns.FOOD_TIER and ns.FOOD_TIER.FEAST) or 2
        local isClassFoodKeep = (foodEval and foodEval.tier and foodEval.tier >= feastTier) and true or false
        local isProt = (cook.raidFood or isClassFoodKeep) and true or false
        local vendReason = (cookRank == 0)
            and ns.L("REASON_NO_COOK")
            or ns.L("REASON_COOK_OLD", cook.maxGrey)
        local aucBase = ResolveDBText(cook, "rKey", "rArg", "REASON_COOK_AH")
        if isClassFoodKeep and not ahEval.profitable then
            local effTxt = ns.FormatFoodEffectsText and ns.FormatFoodEffectsText(foodEval.effects) or ""
            local reason = (aucBase ~= "" and effTxt ~= "") and (aucBase .. " • " .. effTxt) or (aucBase ~= "" and aucBase or effTxt)
            return "KEEP", reason, false, ahPrice, false, DIFF.NONE, ahEval
        end
        local b, r, ev = DecideAuctionOrVendor(id, count, vendorPrice, ahPrice, isProt, aucBase, vendReason)
        return b, r, false, ahPrice, false, DIFF.NONE, ev
    end

    -- 7. Other Protected Trade Goods (Herbs, Ores, Bars, Stones, Leather, Hides, Gems, Alchemy Fish, Elementals)
    local auc = ns.ALWAYS_AUCTION_DB[id]
    if auc then
        local base = ResolveDBText(auc, "rKey", "rArg")
        local b, r, ev = DecideAuctionOrVendor(id, count, vendorPrice, ahPrice, true, base)
        return b, r, false, ahPrice, false, DIFF.NONE, ev
    end

    -- 7b. Protected WoW Forever Waylaid Crates (Merchant's Favor — never auto-vendor!)
    local wc = ns.WAYLAID_CRATE_BY_ID and ns.WAYLAID_CRATE_BY_ID[id]
    if wc then
        local base = ns.L("REASON_WAYLAID_CRATE", wc.favor or 0)
        local b, r, ev = DecideAuctionOrVendor(id, count, vendorPrice, ahPrice, true, base)
        return b, r, false, ahPrice, false, DIFF.NONE, ev
    end

    -- 8. Any other known Trade Goods reagent (classID == 7) from RecipesDB that player outgrew or doesn't own the prof for
    -- SAFETY: Strictly require classID == 7 (Tradegoods) so consumables (potions/lures/bandages), gear, bags & recipes are NEVER touched!
    local isTradeGood = (entry.classID == 7) or (Enum and Enum.ItemClass and entry.classID == Enum.ItemClass.Tradegoods)
    if profEval and isTradeGood then
        local base
        if profEval.outgrown and profEval.outgrownName then
            base = ns.L("REASON_PROF_OUTGROWN", profEval.outgrownName, profEval.outgrownMax or 0)
        else
            base = ns.L("REASON_OTHER_PROF")
        end
        local b, r, ev = DecideAuctionOrVendor(id, count, vendorPrice, ahPrice, false, base, base)
        return b, r, false, ahPrice, false, DIFF.NONE, ev
    end

    -- Guard: never flag protected non-starter WoW Forever items (secrets, camp utilities, keys, currencies) as TAILS or VENDOR
    local fi = ns.FOREVER_ITEMS and ns.FOREVER_ITEMS[id]
    if fi and fi.protect and fi.kind ~= "STARTER" then
        return nil, nil, false, ahPrice, false, DIFF.NONE, ahEval
    end

    -- 9. Completed Quest Leftovers (TAIL) & Forgotten Quest Items (FORGOTTEN) -> separate TAILS tab (NEVER auto-vendored!)
    local qEval = ns.EvaluateQuestItem and ns.EvaluateQuestItem(id, entry)
    if qEval and qEval.tier and qEval.tier > 0 then
        local qName = qEval.questTitle or ("#" .. tostring(qEval.questID or 0))
        local rStr
        if qEval.tier == (ns.QUEST_TAIL_TIER and ns.QUEST_TAIL_TIER.TAIL or 2) then
            rStr = ns.L("REASON_QUEST_TAIL", qName, qEval.questID or 0)
        elseif (qEval.questLevel or 0) > 0 then
            rStr = ns.L("REASON_QUEST_FORGOTTEN_LVL", qName, qEval.questID or 0, qEval.questLevel)
        else
            rStr = ns.L("REASON_QUEST_FORGOTTEN", qName, qEval.questID or 0)
        end
        return "TAILS", rStr, false, ahPrice, false, DIFF.NONE, ahEval, qEval
    end

    -- Guard: never auto-vendor Quest items (classID 12) or uncompleted Forever item-starters
    if entry.classID == 12 then
        return nil, nil, false, ahPrice, false, DIFF.NONE, ahEval
    end
    if fi and fi.protect then
        if not (fi.kind == "STARTER" and fi.q and ns.IsQuestDone and ns.IsQuestDone(fi.q)) then
            return nil, nil, false, ahPrice, false, DIFF.NONE, ahEval
        end
    end

    -- 10. Gray Poor quality junk
    if entry.quality == 0 and vendorPrice > 0 and settings.includePoorGrey then
        return "VENDOR", ns.L("REASON_POOR_GREY"), false, ahPrice, false, DIFF.NONE, ahEval
    end

    return nil, nil, false, ahPrice, false, DIFF.NONE, ahEval
end

function ns.BuildTotalsMap(entries)
    local totals = {}
    for _, e in ipairs(entries) do
        totals[e.id] = (totals[e.id] or 0) + (e.count or 1)
    end
    return totals
end

function ns.CollectCategorizedView()
    local buckets = {
        VENDOR  = {},
        AUCTION = {},
        KEEP    = {},
        TAILS   = {},
    }
    local totalsCopper = { VENDOR = 0, AUCTION = 0, KEEP = 0, TAILS = 0 }
    local groups = {}
    local profRanks = ns.GetProfRanksSnapshot()

    local function AddEntries(entries, loc, isCached)
        local idTotals = ns.BuildTotalsMap(entries)
        for _, entry in ipairs(entries) do
            if ((entry.sellPrice or 0) == 0 and not entry.hasNoValue) or not entry.icon or entry.icon == ns.ICON_FALLBACK then
                local meta = ns.GetItemMeta(entry.id, entry.link)
                if not entry.hasNoValue then
                    entry.sellPrice = (entry.sellPrice and entry.sellPrice > 0) and entry.sellPrice or meta.sellPrice
                end
                entry.quality   = entry.quality or meta.quality or 1
                entry.icon      = (entry.icon and entry.icon ~= ns.ICON_FALLBACK) and entry.icon or meta.icon
                entry.link      = entry.link or meta.link
                entry.classID   = entry.classID or meta.classID
                if meta.name then entry.name = meta.name end
            end

            local bucket, reason, isBook, ahPrice, isOverride, skillDiff, ahEval, qEval = ns.ClassifyItem(entry, idTotals[entry.id], profRanks)
            if bucket and buckets[bucket] then
                local key = loc .. "|" .. entry.id .. "|" .. bucket
                local g = groups[key]
                if not g then
                    g = {
                        rowKey     = key,
                        id         = entry.id,
                        name       = entry.name,
                        link       = entry.link,
                        quality    = entry.quality or 1,
                        icon       = entry.icon or ns.ICON_FALLBACK,
                        count      = 0,
                        sellPrice  = entry.sellPrice or 0,
                        ahPrice    = ahPrice,
                        ahEval     = ahEval,
                        skillDiff  = skillDiff or DIFF.NONE,
                        questTier  = qEval and qEval.tier or 0,
                        questID    = qEval and qEval.questID,
                        questTitle = qEval and qEval.questTitle,
                        questLevel = qEval and qEval.questLevel,
                        bucket     = bucket,
                        reason     = reason,
                        isBook     = isBook,
                        isOverride = isOverride,
                        classID    = entry.classID,
                        loc        = loc,
                        isCached   = isCached,
                    }
                    groups[key] = g
                    table.insert(buckets[bucket], g)
                end
                g.count = g.count + (entry.count or 1)
            end
        end
    end

    AddEntries(ns.ScanBagsDetailed(), "BAG", false)

    if ns.IsBankOpen and ns.IsBankOpen() then
        AddEntries(ns.ScanBankDetailed(), "BANK", false)
    elseif MykolaCharacterData and type(MykolaCharacterData.bankItems) == "table" then
        local cachedBank = {}
        for _, it in ipairs(MykolaCharacterData.bankItems) do
            table.insert(cachedBank, { id = it.id, name = it.name, count = it.count or 1 })
        end
        AddEntries(cachedBank, "BANK", true)
    end

    for bName, list in pairs(buckets) do
        local sumCopper = 0
        for _, g in ipairs(list) do
            if bName == "VENDOR" then
                g.displayCopper = (g.sellPrice or 0) * g.count
            elseif bName == "AUCTION" then
                g.displayCopper = (g.ahEval and g.ahEval.afterCut and g.ahEval.afterCut > 0)
                    and g.ahEval.afterCut
                    or (((g.ahPrice or 0) > 0 and g.ahPrice or (g.sellPrice or 0)) * g.count)
            else
                g.displayCopper = ((g.ahPrice or 0) > 0 and g.ahPrice or (g.sellPrice or 0)) * g.count
            end
            sumCopper = sumCopper + (g.displayCopper or 0)
        end
        totalsCopper[bName] = sumCopper

        table.sort(list, function(a, b)
            if (a.isBook and true or false) ~= (b.isBook and true or false) then
                return a.isBook
            end
            if bName == "TAILS" and (a.questTier or 0) ~= (b.questTier or 0) then
                return (a.questTier or 0) > (b.questTier or 0)
            end
            if bName == "KEEP" and (a.skillDiff or 0) ~= (b.skillDiff or 0) then
                return (a.skillDiff or 0) > (b.skillDiff or 0)
            end
            if a.loc ~= b.loc then
                return a.loc == "BAG"
            end
            if (a.displayCopper or 0) ~= (b.displayCopper or 0) then
                return (a.displayCopper or 0) > (b.displayCopper or 0)
            end
            return (a.name or "") < (b.name or "")
        end)
    end

    return buckets, totalsCopper
end
