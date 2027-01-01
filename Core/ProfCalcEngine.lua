-- Core\ProfCalcEngine.lua: Dynamic WoW Forever 1-300 Profession Leveling & AH Cost Calculator
local _, ns = ...

local profMetaByKey = nil

local function EnsureProfMetaMap()
    if profMetaByKey then return profMetaByKey end
    profMetaByKey = {}
    for _, p in ipairs(ns.PROF_CALC_LIST or {}) do
        profMetaByKey[p.key] = p
    end
    return profMetaByKey
end

function ns.GetProfCalcMeta(profKey)
    local map = EnsureProfMetaMap()
    return map[profKey]
end

function ns.GetProfCalcTitle(profOrKey)
    local meta = (type(profOrKey) == "table") and profOrKey or ns.GetProfCalcMeta(profOrKey)
    if not meta then return tostring(profOrKey or "?") end
    return ns.L(meta.titleKey)
end

local function GetPlayerProfRankSafe(lineID)
    if not (lineID and ns.GetProfRank) then return 0, 0 end
    local r, m = ns.GetProfRank(lineID)
    return tonumber(r) or 0, tonumber(m) or 0
end

function ns.GetDefaultProfCalcKey()
    local list = ns.PROF_CALC_LIST or {}
    local bestUnderCap, firstKnown = nil, nil
    for _, p in ipairs(list) do
        local r = GetPlayerProfRankSafe(p.line)
        if r > 0 then
            if not firstKnown then firstKnown = p.key end
            if r < 300 and not bestUnderCap then
                bestUnderCap = p.key
            end
        end
    end
    return bestUnderCap or firstKnown or (list[1] and list[1].key) or "ENCHANTING"
end

function ns.GetSavedProfCalcKey()
    local s = ns.EnsureSettings()
    local key = s.profCalcKey
    if key and ns.GetProfCalcMeta(key) then
        return key
    end
    return ns.GetDefaultProfCalcKey()
end

function ns.SetSavedProfCalcKey(profKey)
    if not ns.GetProfCalcMeta(profKey) then return end
    ns.EnsureSettings().profCalcKey = profKey
end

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

local function LocalizeProfSrcUk(raw)
    if not raw or raw == "" then return "" end
    return raw
        :gsub("Выкройка, продавец:", "Викрійка, торговець:")
        :gsub("Рецепт, продавец:", "Рецепт, торговець:")
        :gsub("Учебник, продавец:", "Підручник, торговець:")
        :gsub("Формула, продавец:", "Формула, торговець:")
        :gsub("Чертеж, продавец:", "Креслення, торговець:")
        :gsub("Нужен в сумках", "Потрібен у сумках")
        :gsub("Тренер", "Тренер")
        :gsub(" или ", " або ")
        :gsub(" и еще ", " і ще ")
        :gsub("Лунная поляна", "Місячна галявина")
        :gsub("Восточные Чумные земли", "Східні Чумні землі")
        :gsub("Западные Чумные земли", "Західні Чумні землі")
        :gsub("Гора Хиджал", "Гора Гіджал")
        :gsub("Зимние Ключи", "Зимові Ключі")
        :gsub("Забытый Город", "Забуте Місто")
        :gsub("Тернистая долина", "Терниста долина")
        :gsub("Лесоречье", "Лісоріччя")
        :gsub("Танарис", "Танаріс")
        :gsub("Ясеневый лес", "Ясенів ліс")
        :gsub("Болотина", "Болотина")
        :gsub("Пыльные топи", "Пилові топи")
        :gsub("Выкройка: мир%. дроп / Аукцион", "Викрійка: світ. дроп / Аукціон")
        :gsub("Чертеж: мир%. дроп / Аукцион", "Креслення: світ. дроп / Аукціон")
        :gsub("мир%. дроп / Аукцион", "світ. дроп / Аукціон")
end

local function LocalizeProfStepNameUk(raw)
    if not raw or raw == "" then return "" end
    return raw
        :gsub("^Чары для ", "Чари для ")
        :gsub("^Бинты из ", "Бинти з ")
        :gsub("^Плотные бинты из ", "Щільні бинти з ")
        :gsub("^Жезл из ", "Жезл із ")
        :gsub("рунной ткани", "рунної тканини")
        :gsub("магической ткани", "магічної тканини")
        :gsub("шелковой ткани", "шовкової тканини")
        :gsub("льняной ткани", "лляної тканини")
        :gsub("шерсти", "вовни")
        :gsub("истинного серебра", "істинного срібла")
        :gsub("Бронзовый", "Бронзовий")
        :gsub("Железный", "Залізний")
        :gsub("Медный", "Мідний")
        :gsub("Серебряный", "Срібний")
        :gsub("Золотой", "Золотий")
        :gsub("Мифриловый", "Міфриловий")
        :gsub("Ториевый", "Торієвий")
        :gsub("Грубый", "Грубий")
        :gsub("Тяжелый", "Важкий")
        :gsub("Твёрдый", "Твердий")
        :gsub("Твердый", "Твердий")
        :gsub("Плотный", "Щільний")
        :gsub("Черные", "Чорні")
        :gsub("Перчатки", "Рукавички")
        :gsub("перчатки", "рукавички")
        :gsub("Сапоги", "Чоботи")
        :gsub("сапоги", "чоботи")
        :gsub("Наручи", "Наручі")
        :gsub("наручи", "наручі")
        :gsub("Повязка", "Пов'язка")
        :gsub("Отмычка", "Відмичка")
        :gsub("зелье", "зілля")
        :gsub("Зелье", "Зілля")
        :gsub("маны", "мани")
        :gsub("здоровья", "здоров'я")
        :gsub("защиты", "захисту")
        :gsub("Сильный", "Сильний")
        :gsub("Малое", "Мале")
        :gsub("Большое", "Велике")
        :gsub("эликсир", "еліксир")
        :gsub("Эликсир", "Еліксир")
        :gsub("настой", "настій")
        :gsub("Настой", "Настій")
        :gsub("слиток", "зливок")
        :gsub("Слиток", "Зливок")
        :gsub("динамит", "динаміт")
        :gsub("граната", "граната")
        :gsub("точило", "точило")
        :gsub("шлифовальный камень", "шліфувальний камінь")
        :gsub("Толстая кожа", "Товста шкіра")
        :gsub("Жесткая кожа", "Жорстка шкіра")
        :gsub("Грубая кожа", "Груба шкіра")
        :gsub("Тонкая кожа", "Тонка шкіра")
end

local function GetMatDisplay(itemID)
    local cat = (ns.PROF_CALC_ITEMS and ns.PROF_CALC_ITEMS[itemID]) or {}
    local lang = ns.GetLang and ns.GetLang() or "uk"
    local meta = ns.GetItemMeta and ns.GetItemMeta(itemID) or {}
    local fallback = (lang == "en") and (cat.en or cat.ru) or (cat.ru or cat.en)
    local name
    if lang == "en" and cat.en and cat.en ~= "" then
        name = cat.en
    else
        name = meta.name or fallback or ("#" .. tostring(itemID))
    end
    if (not meta.name) and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
    local q = meta.quality or cat.q or 1
    local hex = (q == 2 and "1eff00") or (q == 3 and "0070dd") or (q == 4 and "a335ee") or "ffffff"
    local icon = (meta.icon and meta.icon ~= ns.ICON_FALLBACK and meta.icon)
        or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID))
        or ns.ICON_FALLBACK
    return {
        id         = itemID,
        name       = name,
        clientName = (meta.name and meta.name ~= "") and meta.name or ((C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)) or name),
        link       = meta.link,
        q          = q,
        hex        = hex,
        icon       = icon,
        kind       = cat.kind or "ah",
        vp         = cat.vp or 0,
        sellPrice  = meta.sellPrice or 0,
    }
end

function ns.EvaluateProfLevelingPlan(opts)
    opts = opts or {}
    local s = ns.EnsureSettings()
    local profKey = opts.profKey or ns.GetSavedProfCalcKey()
    local meta = ns.GetProfCalcMeta(profKey)
    if not meta then return nil end

    local lang = ns.GetLang and ns.GetLang() or "uk"
    local playerRank, playerMax = GetPlayerProfRankSafe(meta.line)
    local fromZeroOpt = s.profCalcFromZero == true
    if opts.fromZero ~= nil then fromZeroOpt = (opts.fromZero == true) end
    local fromZero = fromZeroOpt or (playerRank <= 0) or (playerRank >= 300)
    local fromSkill = fromZero and 1 or playerRank
    local toSkill = 300
    local useBuffer = (s.profCalcBuffer ~= false)
    if opts.useBuffer ~= nil then useBuffer = (opts.useBuffer ~= false) end
    local useOwned = (s.profCalcUseOwned ~= false)
    if opts.useOwned ~= nil then useOwned = (opts.useOwned ~= false) end

    local owned = BuildOwnedCountMap()
    local rawSteps = (ns.PROF_CALC_STEPS and ns.PROF_CALC_STEPS[profKey]) or {}

    local activeSteps = {}
    local madePool = {}
    -- Pre-credit owned intermediate items when player wants existing stock subtracted
    if useOwned then
        for _, st in ipairs(rawSteps) do
            if st.madeId and st.madeId > 0 and (owned[st.madeId] or 0) > 0 then
                madePool[st.madeId] = owned[st.madeId]
            end
        end
    end
    local totalCrafts = 0
    local matOrder = {}
    local matNeed = {}

    local function AddMatNeed(iid, qty)
        if qty <= 0 then return end
        if not matNeed[iid] then
            matNeed[iid] = 0
            table.insert(matOrder, iid)
        end
        matNeed[iid] = matNeed[iid] + qty
    end

    for _, st in ipairs(rawSteps) do
        local include = false
        local crafts = 0
        if st.rod then
            if st.s >= fromSkill then
                include = true
                crafts = 1
            end
        elseif st.e > fromSkill then
            include = true
            local avg = st.c or 1
            if st.s < fromSkill and st.e > st.s then
                local ratio = (st.e - fromSkill) / (st.e - st.s)
                avg = math.max(1, math.ceil(avg * ratio))
            end
            crafts = useBuffer and math.ceil(avg * 1.20) or avg
        end

        if include and crafts > 0 then
            totalCrafts = totalCrafts + crafts
            if st.madeId and st.madeId > 0 then
                madePool[st.madeId] = (madePool[st.madeId] or 0) + (crafts * (st.madeY or 1))
            end

            local stepMats = {}
            for _, m in ipairs(st.mats or {}) do
                local rawNeed = crafts * (m.q or 1)
                local poolAvail = madePool[m.id] or 0
                local usedPool = 0
                if poolAvail > 0 then
                    usedPool = math.min(poolAvail, rawNeed)
                    madePool[m.id] = poolAvail - usedPool
                end
                local netNeed = rawNeed - usedPool
                if netNeed > 0 then
                    AddMatNeed(m.id, netNeed)
                end
                local md = GetMatDisplay(m.id)
                table.insert(stepMats, {
                    id   = m.id,
                    name = md.name,
                    q    = m.q or 1,
                    tot  = rawNeed,
                })
            end

            local dispName = (lang == "en") and (st.en or st.ru) or (st.ru or st.en)
            local dispSrc = (lang == "en") and (st.srcEn or st.srcRu) or (st.srcRu or st.srcEn)
            if lang == "uk" then
                dispName = LocalizeProfStepNameUk(dispName)
                dispSrc = LocalizeProfSrcUk(dispSrc)
            end
            table.insert(activeSteps, {
                s      = math.max(st.s, st.rod and st.s or fromSkill),
                e      = st.e,
                isRod  = st.rod and true or false,
                crafts = crafts,
                name   = dispName or "?",
                src    = dispSrc or "",
                mats   = stepMats,
            })
        end
    end

    local ahList = {}
    local vendorList = {}
    local totalAhCopper = 0
    local totalVendorCopper = 0
    local missingPriceCount = 0

    for _, iid in ipairs(matOrder) do
        local needQty = matNeed[iid] or 0
        if needQty > 0 then
            local md = GetMatDisplay(iid)
            local haveQty = useOwned and (owned[iid] or 0) or 0
            local buyQty = math.max(0, needQty - haveQty)
            local isVendor = (md.kind == "vendor")
            local isBop = (md.kind == "bop")
            local unitCopper = 0
            local hasPrice = false

            if isVendor then
                unitCopper = (md.vp > 0 and md.vp) or ((md.sellPrice > 0) and (md.sellPrice * 4)) or 0
                hasPrice = (unitCopper > 0)
            elseif not isBop then
                local ah = ns.GetLiveAHPrice and ns.GetLiveAHPrice(iid, md.link)
                if ah and ah > 0 then
                    unitCopper = ah
                    hasPrice = true
                elseif buyQty > 0 then
                    missingPriceCount = missingPriceCount + 1
                end
            end

            local lineCopper = buyQty * unitCopper
            if isVendor then
                totalVendorCopper = totalVendorCopper + lineCopper
            else
                totalAhCopper = totalAhCopper + lineCopper
            end

            local entry = {
                id         = iid,
                name       = md.name,
                clientName = md.clientName,
                link       = md.link,
                hex        = md.hex,
                icon       = md.icon,
                isVendor   = isVendor,
                isBop      = isBop,
                needQty    = needQty,
                haveQty    = haveQty,
                buyQty     = buyQty,
                unitCopper = unitCopper,
                lineCopper = lineCopper,
                hasPrice   = hasPrice,
            }
            if isVendor then
                table.insert(vendorList, entry)
            else
                table.insert(ahList, entry)
            end
        end
    end

    table.sort(ahList, function(a, b)
        if a.buyQty > 0 ~= (b.buyQty > 0) then return a.buyQty > 0 end
        if a.lineCopper ~= b.lineCopper then return a.lineCopper > b.lineCopper end
        return a.needQty > b.needQty
    end)
    table.sort(vendorList, function(a, b)
        if a.buyQty > 0 ~= (b.buyQty > 0) then return a.buyQty > 0 end
        return a.needQty > b.needQty
    end)

    return {
        profKey           = profKey,
        meta              = meta,
        title             = ns.GetProfCalcTitle(meta),
        playerRank        = playerRank,
        playerMax         = playerMax,
        fromSkill         = fromSkill,
        toSkill           = toSkill,
        fromZero          = fromZero,
        useBuffer         = useBuffer,
        useOwned          = useOwned,
        totalCrafts       = totalCrafts,
        ahList            = ahList,
        vendorList        = vendorList,
        steps             = activeSteps,
        totalAhCopper     = totalAhCopper,
        totalVendorCopper = totalVendorCopper,
        totalCopper       = totalAhCopper + totalVendorCopper,
        missingPriceCount = missingPriceCount,
        aucReady          = ns.IsAuctionatorReady and ns.IsAuctionatorReady() or false,
    }
end

function ns.BuildProfCalcRows()
    local s = ns.EnsureSettings()
    local plan = ns.EvaluateProfLevelingPlan()
    if not plan then return {}, nil end

    local rows = {}
    local viewMode = s.profCalcView or "SHOP"

    table.insert(rows, {
        rowType = "PROFS_SUM",
        plan    = plan,
    })

    if viewMode == "STEPS" then
        for idx, st in ipairs(plan.steps or {}) do
            table.insert(rows, {
                rowType = "PROFS_STEP",
                idx     = idx,
                step    = st,
                plan    = plan,
            })
        end
    else
        for _, m in ipairs(plan.ahList or {}) do
            table.insert(rows, {
                rowType = "PROFS_MAT",
                id      = m.id,
                name    = m.name,
                link    = m.link,
                hex     = m.hex,
                icon    = m.icon,
                mat     = m,
                plan    = plan,
            })
        end
        for _, m in ipairs(plan.vendorList or {}) do
            table.insert(rows, {
                rowType = "PROFS_MAT",
                id      = m.id,
                name    = m.name,
                link    = m.link,
                hex     = m.hex,
                icon    = m.icon,
                mat     = m,
                plan    = plan,
            })
        end
    end

    return rows, plan
end

function ns.BuildProfShoppingText(plan)
    plan = plan or ns.EvaluateProfLevelingPlan()
    if not plan then return "" end
    local lines = {}
    local function Add(str) table.insert(lines, str) end
    local bufTag = plan.useBuffer and " (+20%)" or ""
    Add(string.format("### %s: %d -> %d%s | ~%d %s",
        plan.title or "?", plan.fromSkill or 1, plan.toSkill or 300, bufTag,
        plan.totalCrafts or 0, ns.L("PROFS_CRAFTS_WORD")))
    Add(ns.L("PROFS_EXPORT_SUM_LINE",
        ns.FormatMoneyPlain(plan.totalAhCopper or 0),
        ns.FormatMoneyPlain(plan.totalVendorCopper or 0),
        ns.FormatMoneyPlain(plan.totalCopper or 0)))

    if #(plan.ahList or {}) > 0 then
        Add("")
        Add(ns.L("PROFS_EXPORT_SEC_AH"))
        for _, m in ipairs(plan.ahList) do
            local priceTxt = m.hasPrice and ns.FormatMoneyPlain(m.lineCopper) or ns.L("PROFS_NO_AH_SHORT")
            Add(ns.L("PROFS_EXPORT_MAT_LINE", m.name, m.needQty, m.haveQty, m.buyQty, priceTxt))
        end
    end

    if #(plan.vendorList or {}) > 0 then
        Add("")
        Add(ns.L("PROFS_EXPORT_SEC_NPC"))
        for _, m in ipairs(plan.vendorList) do
            local priceTxt = m.hasPrice and ns.FormatMoneyPlain(m.lineCopper) or "-"
            Add(ns.L("PROFS_EXPORT_MAT_LINE", m.name, m.needQty, m.haveQty, m.buyQty, priceTxt))
        end
    end

    if #(plan.steps or {}) > 0 then
        Add("")
        Add(ns.L("PROFS_EXPORT_SEC_STEPS"))
        for _, st in ipairs(plan.steps) do
            local rng = st.isRod and string.format("[%d]", st.s) or string.format("[%d-%d]", st.s, st.e)
            Add(string.format("- %s %s (~%dx) — %s", rng, st.name, st.crafts, st.src))
        end
    end

    return table.concat(lines, "\n")
end

function ns.ExportProfPlanToAuctionator(plan)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.CreateShoppingList) then
        local msg = ns.L("ERR_PROFS_NO_AUC_API")
        print(ns.L("PREFIX_WARN") .. msg)
        return false, msg
    end

    plan = plan or ns.EvaluateProfLevelingPlan()
    if not plan then return false, "no plan" end

    local terms = {}
    for _, m in ipairs(plan.ahList or {}) do
        local searchName = (m.clientName and m.clientName ~= "") and m.clientName or m.name
        if (not m.isBop) and (m.buyQty or 0) > 0 and searchName and searchName ~= "" then
            local termStr = nil
            if api.ConvertToSearchString then
                local okS, conv = pcall(api.ConvertToSearchString, "MykolaCompanion", {
                    searchString = searchName,
                    isExact      = true,
                    quantity     = m.buyQty,
                })
                if okS and type(conv) == "string" and conv ~= "" then
                    termStr = conv
                end
            end
            if not termStr then
                termStr = '"' .. searchName:gsub('"', '') .. '"'
            end
            table.insert(terms, termStr)
        end
    end

    if #terms == 0 then
        local msg = ns.L("MSG_PROFS_AUC_NOTHING")
        print(ns.L("PREFIX") .. msg)
        return false, msg
    end

    local listName = string.format("Mykola: %s (%d->%d)", plan.title or "Prof", plan.fromSkill or 1, plan.toSkill or 300)
    local okC, errC = pcall(api.CreateShoppingList, "MykolaCompanion", listName, terms)
    if not okC then
        print(ns.L("PREFIX_WARN") .. tostring(errC))
        return false, tostring(errC)
    end

    local ahOpen = (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
    if ahOpen and AuctionatorTabs_Shopping and AuctionatorTabs_Shopping.Click then
        pcall(AuctionatorTabs_Shopping.Click, AuctionatorTabs_Shopping)
    end

    print(ns.L("PREFIX") .. ns.L("MSG_PROFS_AUC_LIST_OK", listName, #terms))
    return true, listName
end
