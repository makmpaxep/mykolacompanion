-- Core/WaylaidCratesEngine.lua: Live Auctionator Ranking & Shopping List for WoW Forever Waylaid Crates
local _, ns = ...

local function BuildOwnedCountMap()
    local counts = {}
    if C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID then
        local bagList = (ns.GetBagIDs and ns.GetBagIDs()) or { 0, 1, 2, 3, 4, 5 }
        for _, bag in ipairs(bagList) do
            local nSlots = C_Container.GetContainerNumSlots(bag) or 0
            for slot = 1, nSlots do
                local iid = C_Container.GetContainerItemID(bag, slot)
                if iid and iid > 0 then
                    local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
                    local cnt = (info and tonumber(info.stackCount)) or 1
                    counts[iid] = (counts[iid] or 0) + cnt
                end
            end
        end
    end
    local bankList = nil
    if ns.IsBankOpen and ns.IsBankOpen() and ns.ScanBankDetailed then
        bankList = ns.ScanBankDetailed()
    elseif MykolaCharacterData and type(MykolaCharacterData.bankItems) == "table" then
        bankList = MykolaCharacterData.bankItems
    end
    if type(bankList) == "table" then
        for _, it in ipairs(bankList) do
            if it and it.id and it.id > 0 then
                counts[it.id] = (counts[it.id] or 0) + (tonumber(it.count) or 1)
            end
        end
    end
    return counts
end

local function GetWaylaidItemInfo(itemID, dbEntry)
    dbEntry = dbEntry or {}
    local lang = ns.GetLang and ns.GetLang() or "uk"
    local meta = (ns.GetItemMeta and ns.GetItemMeta(itemID)) or {}
    local fb = (lang == "en" and dbEntry.en)
        or (lang == "ru" and (dbEntry.ru or dbEntry.en))
        or (dbEntry.uk or dbEntry.ru or dbEntry.en)
        or ("#" .. tostring(itemID))

    local name
    if lang == "en" and dbEntry.en and dbEntry.en ~= "" then
        name = dbEntry.en
    elseif lang == "uk" and dbEntry.uk and dbEntry.uk ~= "" then
        name = dbEntry.uk
    else
        name = (meta.name and meta.name ~= "") and meta.name or fb
    end

    if (not meta.name) and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end

    local clientName = (meta.name and meta.name ~= "") and meta.name
        or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID))
        or (dbEntry.en and dbEntry.en ~= "" and ("Waylaid Crate: " .. dbEntry.en))
        or name

    local shortName = name
        :gsub("^Перехваченный ящик:%s*", "")
        :gsub("^Перехоплена скриня:%s*", "")
        :gsub("^Загублена скриня:%s*", "")
        :gsub("^Waylaid Crate:%s*", "")
    if shortName == "" then shortName = name end

    local q = meta.quality or dbEntry.q or 1
    local hex = (q == 2 and "1eff00") or (q == 3 and "0070dd") or (q == 4 and "a335ee") or "ffffff"
    local icon = (meta.icon and meta.icon ~= ns.ICON_FALLBACK and meta.icon)
        or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID))
        or ns.ICON_FALLBACK

    return {
        id         = itemID,
        name       = name,
        shortName  = shortName,
        clientName = clientName,
        link       = meta.link,
        q          = q,
        hex        = hex,
        icon       = icon,
    }
end

function ns.GetWaylaidTurnInInfo()
    local lang = ns.GetLang and ns.GetLang() or "uk"
    local facFull = UnitFactionGroup and UnitFactionGroup("player")
    local key = (facFull == "Horde") and "H" or "A"
    local ti = ns.WAYLAID_TURNIN and ns.WAYLAID_TURNIN[key]
    if not ti then return nil end
    local function Pick(t)
        return (t and (t[lang] or t.en or t.ru or t.uk)) or "?"
    end
    return {
        facKey = key,
        npc    = Pick(ti.npc),
        zone   = Pick(ti.zone),
        fac    = Pick(ti.fac),
        x      = ti.x or 0,
        y      = ti.y or 0,
    }
end

function ns.EvaluateWaylaidCrate(crateDef, ownedMap)
    if not crateDef then return nil end
    ownedMap = ownedMap or BuildOwnedCountMap()
    local favor = math.max(1, tonumber(crateDef.favor) or 1)
    local ci = GetWaylaidItemInfo(crateDef.id, crateDef)
    local cratePrice = (ns.GetLiveAHPrice and ns.GetLiveAHPrice(crateDef.id, ci.link)) or 0
    local hasCratePrice = cratePrice > 0
    local crateOwned = ownedMap[crateDef.id] or 0

    local options = {}
    local bestOwnedOpt = nil
    for _, o in ipairs(crateDef.opts or {}) do
        local mDb = ns.WAYLAID_MAT_NAMES and ns.WAYLAID_MAT_NAMES[o.id] or {}
        local mi = GetWaylaidItemInfo(o.id, mDb)
        local qty = math.max(1, tonumber(o.q) or 1)
        local unitCopper = (ns.GetLiveAHPrice and ns.GetLiveAHPrice(o.id, mi.link)) or 0
        local hasPrice = unitCopper > 0
        local matCopper = unitCopper * qty
        local haveQty = ownedMap[o.id] or 0
        local setsOwned = math.floor(haveQty / qty)
        local totalCopper = cratePrice + matCopper
        local perFavor = hasPrice and math.floor((totalCopper / favor) + 0.5) or 0
        local fillPerFavor = hasPrice and math.floor((matCopper / favor) + 0.5) or 0

        local opt = {
            id           = o.id,
            qty          = qty,
            name         = mi.name,
            clientName   = mi.clientName,
            link         = mi.link,
            icon         = mi.icon,
            hex          = mi.hex,
            unitCopper   = unitCopper,
            hasPrice     = hasPrice,
            matCopper    = matCopper,
            totalCopper  = totalCopper,
            perFavor     = perFavor,
            fillPerFavor = fillPerFavor,
            haveQty      = haveQty,
            setsOwned    = setsOwned,
        }
        table.insert(options, opt)
    end

    table.sort(options, function(a, b)
        if a.hasPrice ~= b.hasPrice then return a.hasPrice end
        if a.hasPrice and a.matCopper ~= b.matCopper then return a.matCopper < b.matCopper end
        return (a.id or 0) < (b.id or 0)
    end)

    for _, opt in ipairs(options) do
        if (opt.setsOwned or 0) > 0 then
            bestOwnedOpt = opt
            break
        end
    end

    local bestOpt = options[1]
    local hasFullPrice = hasCratePrice and bestOpt and bestOpt.hasPrice
    local totalCopper = hasFullPrice and (cratePrice + bestOpt.matCopper) or 0
    local perFavor = hasFullPrice and math.floor((totalCopper / favor) + 0.5) or 0
    local fillPerFavor = (bestOpt and bestOpt.hasPrice) and math.floor((bestOpt.matCopper / favor) + 0.5) or 0

    return {
        id            = crateDef.id,
        tier          = crateDef.tier,
        q             = ci.q,
        hex           = ci.hex,
        icon          = ci.icon,
        link          = ci.link,
        name          = ci.name,
        shortName     = ci.shortName,
        clientName    = ci.clientName,
        favor         = favor,
        cratePrice    = cratePrice,
        hasCratePrice = hasCratePrice,
        crateOwned    = crateOwned,
        options       = options,
        bestOpt       = bestOpt,
        bestOwnedOpt  = bestOwnedOpt,
        hasFullPrice  = hasFullPrice,
        totalCopper   = totalCopper,
        perFavor      = perFavor,
        fillPerFavor  = fillPerFavor,
    }
end

function ns.EvaluateAllWaylaidCrates()
    local s = ns.EnsureSettings()
    local ownedMap = BuildOwnedCountMap()
    local filterMode = s.cratesFilter or "ALL"
    local targetFavor = tonumber(s.cratesTargetFavor)
    if targetFavor == nil then targetFavor = 240 end
    local useOwned = (s.cratesUseOwned ~= false)
    local aucReady = (ns.IsAuctionatorReady and ns.IsAuctionatorReady()) and true or false

    local allEntries = {}
    for _, def in ipairs(ns.WAYLAID_CRATES or {}) do
        local ev = ns.EvaluateWaylaidCrate(def, ownedMap)
        if ev then
            table.insert(allEntries, ev)
        end
    end

    table.sort(allEntries, function(a, b)
        if a.hasFullPrice ~= b.hasFullPrice then return a.hasFullPrice end
        if a.hasFullPrice and a.perFavor ~= b.perFavor then return a.perFavor < b.perFavor end
        if a.favor ~= b.favor then return a.favor > b.favor end
        return a.id < b.id
    end)

    local pricedCount = 0
    for i, e in ipairs(allEntries) do
        if e.hasFullPrice then
            pricedCount = pricedCount + 1
            e.rank = pricedCount
        else
            e.rank = nil
        end

        local cratesNeeded = (targetFavor <= 0) and 1 or math.max(1, math.ceil(targetFavor / e.favor))
        local buyCrates = useOwned and math.max(0, cratesNeeded - (e.crateOwned or 0)) or cratesNeeded
        local best = e.bestOpt
        local needMats = best and (cratesNeeded * best.qty) or 0
        local haveMats = best and (best.haveQty or 0) or 0
        local buyMats = useOwned and math.max(0, needMats - haveMats) or needMats
        local planCopper = (buyCrates * (e.cratePrice or 0)) + (buyMats * ((best and best.unitCopper) or 0))

        e.cratesNeeded = cratesNeeded
        e.buyCrates    = buyCrates
        e.needMats     = needMats
        e.buyMats      = buyMats
        e.planFavor    = cratesNeeded * e.favor
        e.planCopper   = planCopper
        e.globalIdx    = i
    end

    local filtered = {}
    local viewRank = 0
    for _, e in ipairs(allEntries) do
        local keep = (filterMode == "BIG" and e.favor >= 30)
            or (filterMode == "OWNED" and ((e.crateOwned or 0) > 0 or e.bestOwnedOpt ~= nil))
            or (filterMode ~= "BIG" and filterMode ~= "OWNED")
        if keep then
            if e.hasFullPrice then
                viewRank = viewRank + 1
                e.viewRank = viewRank
            else
                e.viewRank = nil
            end
            table.insert(filtered, e)
        end
    end

    local selected = nil
    local selId = tonumber(s.cratesSelectedId)
    if selId then
        for _, e in ipairs(filtered) do
            if e.id == selId then
                selected = e
                break
            end
        end
    end
    if not selected and #filtered > 0 then
        selected = filtered[1]
    end

    return {
        allEntries   = allEntries,
        entries      = filtered,
        selected     = selected,
        bestEntry    = allEntries[1],
        pricedCount  = pricedCount,
        totalCount   = #allEntries,
        aucReady     = aucReady,
        filterMode   = filterMode,
        targetFavor  = targetFavor,
        useOwned     = useOwned,
        turnIn       = ns.GetWaylaidTurnInInfo(),
    }
end

function ns.BuildWaylaidCratesRows()
    local report = ns.EvaluateAllWaylaidCrates()
    local rows = {}
    table.insert(rows, {
        rowType = "CRATE_SUM",
        report  = report,
    })
    for _, e in ipairs(report.entries or {}) do
        table.insert(rows, {
            rowType = "CRATE_ITEM",
            id      = e.id,
            name    = e.name,
            link    = e.link,
            icon    = e.icon,
            hex     = e.hex,
            entry   = e,
            report  = report,
        })
    end
    return rows, report
end

function ns.BuildWaylaidCrateShoppingText(report)
    report = report or ns.EvaluateAllWaylaidCrates()
    local sel = report and report.selected
    if not sel then return "" end
    local best = sel.bestOpt
    local lines = {}
    table.insert(lines, string.format("### %s (+%d) x%d = +%d Favor", sel.name, sel.favor, sel.cratesNeeded, sel.planFavor))
    if sel.hasFullPrice then
        table.insert(lines, string.format("Cost/Favor: %s | Total: %s",
            ns.FormatMoneyPlain(sel.perFavor), ns.FormatMoneyPlain(sel.planCopper)))
    end
    table.insert(lines, string.format("- Crate: %s (#%d) — need %d, have %d, buy %d (%s)",
        sel.name, sel.id, sel.cratesNeeded, sel.crateOwned or 0, sel.buyCrates,
        sel.hasCratePrice and ns.FormatMoneyPlain(sel.buyCrates * sel.cratePrice) or "?"))
    if best then
        table.insert(lines, string.format("- Best mat: %s (#%d) — need %d, have %d, buy %d (%s)",
            best.name, best.id, sel.needMats, best.haveQty or 0, sel.buyMats,
            best.hasPrice and ns.FormatMoneyPlain(sel.buyMats * best.unitCopper) or "?"))
    end
    if report.turnIn then
        local ti = report.turnIn
        table.insert(lines, string.format("Turn-in: %s, %s [%.1f, %.1f]", ti.npc, ti.zone, ti.x, ti.y))
    end
    return table.concat(lines, "\n")
end

function ns.ExportSelectedCrateToAuctionator(report)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.CreateShoppingList) then
        local msg = ns.L("ERR_PROFS_NO_AUC_API")
        print(ns.L("PREFIX_WARN") .. msg)
        return false, msg
    end

    report = report or ns.EvaluateAllWaylaidCrates()
    local sel = report and report.selected
    if not sel then
        local msg = ns.L("EMPTY_CRATES_OWNED")
        print(ns.L("PREFIX") .. msg)
        return false, msg
    end

    local function MakeTerm(searchName, qty)
        if not searchName or searchName == "" or (qty or 0) <= 0 then return nil end
        if api.ConvertToSearchString then
            local okS, conv = pcall(api.ConvertToSearchString, "MykolaCompanion", {
                searchString = searchName,
                isExact      = true,
                quantity     = qty,
            })
            if okS and type(conv) == "string" and conv ~= "" then
                return conv
            end
        end
        return '"' .. searchName:gsub('"', '') .. '"'
    end

    local terms = {}
    if (sel.buyCrates or 0) > 0 then
        local t = MakeTerm(sel.clientName or sel.name, sel.buyCrates)
        if t then table.insert(terms, t) end
    end
    local best = sel.bestOpt
    if best and (sel.buyMats or 0) > 0 then
        local t = MakeTerm(best.clientName or best.name, sel.buyMats)
        if t then table.insert(terms, t) end
    end

    if #terms == 0 then
        local msg = ns.L("MSG_CRATES_AUC_NOTHING")
        print(ns.L("PREFIX") .. msg)
        return false, msg
    end

    local listName = string.format("Mykola: %s x%d", sel.name or "Crate", sel.cratesNeeded or 1)
    local okC, errC = pcall(api.CreateShoppingList, "MykolaCompanion", listName, terms)
    if not okC then
        print(ns.L("PREFIX_WARN") .. tostring(errC))
        return false, tostring(errC)
    end

    local ahOpen = (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
    if ahOpen and AuctionatorTabs_Shopping and AuctionatorTabs_Shopping.Click then
        pcall(AuctionatorTabs_Shopping.Click, AuctionatorTabs_Shopping)
    end

    print(ns.L("PREFIX") .. ns.L("MSG_CRATES_AUC_LIST_OK", listName, #terms))
    return true, listName
end
