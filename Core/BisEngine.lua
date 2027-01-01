-- Core\BisEngine.lua: Standalone WoW Forever Level-60 Pre-Raid BiS Engine
local _, ns = ...

local CLASS_TREE_TO_BIS = {
    PRIEST  = { [1] = "PRIEST_HOLY",    [2] = "PRIEST_HOLY",     [3] = "PRIEST_SHADOW" },
    WARRIOR = { [1] = "WARRIOR_ARMS",   [2] = "WARRIOR_FURY",    [3] = "WARRIOR_TANK" },
    PALADIN = { [1] = "PALADIN_HOLY",   [2] = "PALADIN_TANK",    [3] = "PALADIN_RET" },
    HUNTER  = { [1] = "HUNTER_PVE",     [2] = "HUNTER_PVE",      [3] = "HUNTER_PVE" },
    ROGUE   = { [1] = "ROGUE_ASSASSIN", [2] = "ROGUE_COMBAT",    [3] = "ROGUE_COMBAT" },
    SHAMAN  = { [1] = "SHAMAN_ELE",     [2] = "SHAMAN_ENH",      [3] = "SHAMAN_RESTO" },
    MAGE    = { [1] = "MAGE_ARCANE",    [2] = "MAGE_FIRE",       [3] = "MAGE_FROST" },
    WARLOCK = { [1] = "WARLOCK_PVE",    [2] = "WARLOCK_PVE",     [3] = "WARLOCK_PVE" },
    DRUID   = { [1] = "DRUID_BALANCE",  [2] = "DRUID_FERAL",     [3] = "DRUID_RESTO" },
}

local SRC_COLORS = {
    drop   = { 0.45, 0.80, 1.00 },
    vendor = { 1.00, 0.78, 0.25 },
    quest  = { 0.38, 0.92, 0.55 },
    craft  = { 0.82, 0.68, 1.00 },
    world  = { 0.92, 0.62, 0.38 },
}

local QUALITY_HEX = {
    [2] = "1eff00",
    [3] = "0070dd",
    [4] = "a335ee",
    [5] = "ff8000",
}

local reverseItemIndex = nil
local specLookupCache  = nil

local function GetPlayerFactionShort()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Alliance" then return "A" end
    if f == "Horde" then return "H" end
    return nil
end

local function NormalizeBisItemName(nameOrLink)
    if type(nameOrLink) ~= "string" or nameOrLink == "" then return nil end
    local s = nameOrLink:match("%[(.-)%]") or nameOrLink
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$") or ""
    if s == "" then return nil end
    s = ns.Utf8Lower and ns.Utf8Lower(s) or string.lower(s)
    s = s:gsub("ё", "е")
    return s
end

local function ExtractBisBonusID(uid)
    if type(uid) ~= "string" then return nil end
    local idPart, sufPart = uid:match("^(%d+):(%d+)$")
    if not (idPart and sufPart) then return nil end
    if #sufPart > #idPart and sufPart:sub(1, #idPart) == idPart then
        return tonumber(sufPart:sub(#idPart + 1))
    end
    return tonumber(sufPart)
end

local function LinkHasBonusID(link, bonusID)
    if type(link) ~= "string" or not bonusID then return false end
    local body = link:match("item:([^|]+)")
    if not body then return false end
    local parts = {}
    for seg in (body .. ":"):gmatch("([^:]*):") do
        table.insert(parts, seg)
    end
    -- Standard 16001 itemString: parts[13] = numBonusIDs, parts[14..13+n] = bonusIDs
    local nBonus = tonumber(parts[13]) or 0
    for i = 14, 13 + nBonus do
        if tonumber(parts[i]) == bonusID then
            return true
        end
    end
    return false
end

function ns.DoesItemMatchBisUid(uid, itemNameOrLink)
    if type(uid) ~= "string" or not uid:find(":", 1, true) then
        return true
    end
    local bonusID = ExtractBisBonusID(uid)
    if bonusID and LinkHasBonusID(itemNameOrLink, bonusID) then
        return true
    end
    local entry = ns.PREBIS_ITEMS and ns.PREBIS_ITEMS[uid]
    if not entry then return false end
    local norm = NormalizeBisItemName(itemNameOrLink)
    if not norm then return false end
    if entry.ru and NormalizeBisItemName(entry.ru) == norm then return true end
    if entry.en and NormalizeBisItemName(entry.en) == norm then return true end
    return false
end

local function EnsureSpecLookup()
    if specLookupCache then return specLookupCache end
    specLookupCache = {}
    for _, sp in ipairs(ns.PREBIS_SPECS or {}) do
        specLookupCache[sp.key] = sp
    end
    return specLookupCache
end

local function EnsureReverseIndex()
    if reverseItemIndex then return reverseItemIndex end
    reverseItemIndex = {}
    local catalog = ns.PREBIS_ITEMS or {}
    local function IndexPhase(sourceLists, phaseTag)
        for specKey, slots in pairs(sourceLists or {}) do
            for slotKey, list in pairs(slots) do
                for _, ref in ipairs(list) do
                    local item = catalog[ref.u]
                    if item and item.id then
                        local bucket = reverseItemIndex[item.id]
                        if not bucket then
                            bucket = {}
                            reverseItemIndex[item.id] = bucket
                        end
                        table.insert(bucket, {
                            specKey = specKey,
                            slotKey = slotKey,
                            uid     = ref.u,
                            rank    = ref.r or 99,
                            panel   = ref.p and true or false,
                            phase   = phaseTag,
                            isP1    = (item.p1 and true or false),
                            side    = item.side or "",
                            unconf  = item.unconf and true or false,
                        })
                    end
                end
            end
        end
    end
    IndexPhase(ns.PREBIS_PHASE1, "P1")
    IndexPhase(ns.PREBIS_LISTS, "P0")
    return reverseItemIndex
end

function ns.GetBisSpecsForClass(classFile)
    local out = {}
    for _, sp in ipairs(ns.PREBIS_SPECS or {}) do
        if sp.classFile == classFile then
            table.insert(out, sp)
        end
    end
    return out
end

function ns.GetBisSpecInfo(specKey)
    local map = EnsureSpecLookup()
    return map[specKey]
end

function ns.GetBisSpecTitle(specOrKey)
    local info = (type(specOrKey) == "table") and specOrKey or ns.GetBisSpecInfo(specOrKey)
    if not info then return tostring(specOrKey or "?") end
    return ns.L(info.titleKey)
end

function ns.GetBisSlotLabel(slotKey)
    return ns.L("BIS_SLOT_" .. tostring(slotKey))
end

local function DetectPlayerDefaultBisSpec(classFile)
    local playerCls = ns.GetPlayerClassFile and ns.GetPlayerClassFile() or "PRIEST"
    classFile = classFile or playerCls

    if classFile == playerCls then
        -- 1. Check live spent talent tabs first (exact current spec!)
        local bestTree, bestPts = nil, 0
        local liveTabs = MykolaCharacterData and MykolaCharacterData.talents and MykolaCharacterData.talents.tabs
        if type(liveTabs) ~= "table" and ns.ScanTalents then
            local t = ns.ScanTalents()
            liveTabs = t and t.tabs
        end
        if type(liveTabs) == "table" then
            for idx, tab in ipairs(liveTabs) do
                local pts = tonumber(tab and tab.points) or 0
                if pts > bestPts then
                    bestPts = pts
                    bestTree = idx
                end
            end
        end
        if bestTree and CLASS_TREE_TO_BIS[classFile] and CLASS_TREE_TO_BIS[classFile][bestTree] then
            if classFile == "DRUID" and bestTree == 2 and ns.GetActiveGearSpecKey then
                local okG, gSpec = pcall(ns.GetActiveGearSpecKey)
                if okG and gSpec == "DRUID_TANK" then
                    return "DRUID_TANK"
                end
            end
            return CLASS_TREE_TO_BIS[classFile][bestTree]
        end

        -- 2. Fallback to selected TalentBuildsDB preset
        if ns.GetSelectedBuildID and ns.PREBIS_BUILD_TO_SPEC then
            local bID = ns.GetSelectedBuildID(classFile)
            if bID and ns.PREBIS_BUILD_TO_SPEC[bID] then
                return ns.PREBIS_BUILD_TO_SPEC[bID]
            end
        end
    end

    local list = ns.GetBisSpecsForClass(classFile)
    return list[1] and list[1].key or "PRIEST_SHADOW"
end

function ns.GetSavedBisPhase()
    local s = ns.EnsureSettings()
    return (s.bisPhase == "P1") and "P1" or "P0"
end

function ns.SetSavedBisPhase(phase)
    local s = ns.EnsureSettings()
    s.bisPhase = (phase == "P1") and "P1" or "P0"
end

function ns.GetSavedBisClassAndSpec()
    local s = ns.EnsureSettings()
    local cls = s.bisClass
    if not cls or #(ns.GetBisSpecsForClass(cls)) == 0 then
        cls = ns.GetPlayerClassFile and ns.GetPlayerClassFile() or "PRIEST"
    end
    local byCls = type(s.bisSpecByClass) == "table" and s.bisSpecByClass or nil
    local specKey = byCls and byCls[cls] or nil
    if specKey == "WARRIOR_DPS" then
        specKey = "WARRIOR_ARMS"
        byCls[cls] = specKey
    end
    local valid = specKey and ns.GetBisSpecInfo(specKey)
    if not (valid and valid.classFile == cls) then
        specKey = DetectPlayerDefaultBisSpec(cls)
    end
    return cls, specKey, ns.GetBisSpecInfo(specKey)
end

function ns.SetSavedBisSelection(classFile, specKey)
    local s = ns.EnsureSettings()
    if type(s.bisSpecByClass) ~= "table" then
        s.bisSpecByClass = {}
    end
    if classFile and #(ns.GetBisSpecsForClass(classFile)) > 0 then
        s.bisClass = classFile
    end
    local curCls = s.bisClass or (ns.GetPlayerClassFile and ns.GetPlayerClassFile()) or "PRIEST"
    if specKey then
        local info = ns.GetBisSpecInfo(specKey)
        if info then
            s.bisClass = info.classFile
            s.bisSpecByClass[info.classFile] = info.key
        end
    else
        if not s.bisSpecByClass[curCls] then
            s.bisSpecByClass[curCls] = DetectPlayerDefaultBisSpec(curCls)
        end
    end
end

function ns.ResetBisSelectionToMine()
    local s = ns.EnsureSettings()
    local playerCls = ns.GetPlayerClassFile and ns.GetPlayerClassFile() or "PRIEST"
    s.bisClass = nil
    if type(s.bisSpecByClass) == "table" then
        s.bisSpecByClass[playerCls] = nil
    end
end

function ns.IsBisCustomSelection()
    local cls, specKey = ns.GetSavedBisClassAndSpec()
    local playerCls = ns.GetPlayerClassFile and ns.GetPlayerClassFile() or "PRIEST"
    if cls ~= playerCls then return true end
    return specKey ~= DetectPlayerDefaultBisSpec(playerCls)
end

function ns.GetPlayerOwnedGearMap()
    local owned = {}
    local ownedByName = {}
    local ownedLinks = {}
    local function RecordOwned(iid, nameOrLink, state)
        if not (iid and iid > 0) then return end
        if not owned[iid] then
            owned[iid] = state
        end
        if type(nameOrLink) == "string" and nameOrLink:find("item:", 1, true) then
            ownedLinks[iid] = ownedLinks[iid] or {}
            table.insert(ownedLinks[iid], { link = nameOrLink, state = state })
        end
        local norm = NormalizeBisItemName(nameOrLink)
        if norm then
            ownedByName[iid] = ownedByName[iid] or {}
            if not ownedByName[iid][norm] then
                ownedByName[iid][norm] = state
            end
        end
    end

    -- 1. Equipped slots (1..18)
    if GetInventoryItemID then
        for slot = 1, 18 do
            local iid = GetInventoryItemID("player", slot)
            if iid and iid > 0 then
                local link = GetInventoryItemLink and GetInventoryItemLink("player", slot) or nil
                RecordOwned(iid, link, "EQUIPPED")
            end
        end
    end
    -- 2. Bags (use ns.GetBagIDs so ReagentBag 5 is always scanned)
    if C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID then
        local bagList = (ns.GetBagIDs and ns.GetBagIDs()) or { 0, 1, 2, 3, 4, 5 }
        for _, bag in ipairs(bagList) do
            local nSlots = C_Container.GetContainerNumSlots(bag) or 0
            for slot = 1, nSlots do
                local iid = C_Container.GetContainerItemID(bag, slot)
                if iid and iid > 0 then
                    local link = C_Container.GetContainerItemLink and C_Container.GetContainerItemLink(bag, slot) or nil
                    RecordOwned(iid, link, "BAG")
                end
            end
        end
    end
    -- 3. Bank (live if open, otherwise cached SavedVariables bankItems)
    local bankList = nil
    if ns.IsBankOpen and ns.IsBankOpen() and ns.ScanBankDetailed then
        bankList = ns.ScanBankDetailed()
    elseif MykolaCharacterData and type(MykolaCharacterData.bankItems) == "table" then
        bankList = MykolaCharacterData.bankItems
    end
    if type(bankList) == "table" then
        for _, it in ipairs(bankList) do
            local iid = it and it.id
            if iid and iid > 0 then
                RecordOwned(iid, it.link or it.name, "BANK")
            end
        end
    end
    return owned, ownedByName, ownedLinks
end

local function FormatLocalizedSource(entry, lang)
    if not entry then return "" end
    local raw = (lang == "en") and (entry.sEn or entry.sRu or "") or (entry.sRu or entry.sEn or "")
    if lang == "uk" and raw ~= "" then
        raw = raw
            :gsub("Мировой дроп / Аукцион", "Світовий дроп / Аукціон")
            :gsub("Квест %(данж%):", "Квест (данж):")
            :gsub("Пиратская Бухта %(Пикс%)", "Пір. Бухта (Пікс)")
            :gsub("Пиратская Бухта", "Пір. Бухта")
            :gsub("Реалов", "Реалів")
            :gsub("Реала", "Реалів")
            :gsub("Реал([%s%)%.,])", "Реалів%1")
            :gsub("Реал$", "Реалів")
            :gsub("Портняжное дело", "Портняжка")
            :gsub("Кузнечное дело", "Ковальство")
            :gsub("Кожевничество", "Шкірництво")
            :gsub("Инженерное дело", "Інженерія")
            :gsub("Алхимия", "Алхімія")
            :gsub("Наложение чар", "Інчант")
            :gsub("Репутация:", "Репутація:")
            :gsub("Нужна репутация", "Потрібна репутація")
            :gsub("у фракции", "у фракції")
            :gsub("Дружелюбие", "Дружелюбність")
            :gsub("Уважение", "Повага")
            :gsub("Почтение", "Шанування")
            :gsub("Превознесение", "Піднесення")
            :gsub("Задание:", "Квест:")
            :gsub("Продавец:", "Продавець:")
            :gsub("Требуется:", "Потрібно:")
            :gsub("Тр:", "Потр:")
            :gsub("Выкройка:", "Викрійка:")
            :gsub("Чертёж:", "Креслення:")
            :gsub("Чертёж в мире", "Креслення у світі")
            :gsub("Терраса Создателя", "Тераса Творця")
            :gsub("Терраса Творцов", "Тераса Творця")
            :gsub("Терраса Ваятеля", "Тераса Творця")
            :gsub("Логово Ониксии", "Лігво Оніксії")
            :gsub("Вершина Хиджала", "Вершина Гіджала")
            :gsub("Могильные глубины", "Обитель")
            :gsub("Крепость Чёрной Пасти", "Фортеця Чорної Пащі")
            :gsub("Крепость Блэкмау", "Фортеця Чорної Пащі")
            :gsub("Рейды Фазы 1", "Рейди Фази 1")
            :gsub("Токен Перчаток Т1", "Токен Рукавиць Т1")
            :gsub("Токен Поножей Т1", "Токен Поножів Т1")
            :gsub("Ониксия", "Оніксія")
            :gsub("Дикий Король", "Дикий Король")
            :gsub("Следопыт Тиховетр", "Слідопит Тиховітер")
            :gsub("Трэш", "Треш")
            :gsub("Храм Атал'Хаккар", "Храм Атал'Хаккар")
            :gsub("Случайный суффикс", "Випадк. суфікс")
            :gsub("Игра выбирает его", "Обирається грою")
            :gsub("суфф%.", "суф.")
            :gsub("Обычные противники", "Звичайні моби")
            :gsub("убийств", "вбивств")
            :gsub("убийства", "вбивства")
            :gsub("из (%d+)", "з %1")
            :gsub("с уровня", "з рівня")
            :gsub("Альянс", "Альянс")
            :gsub("Орда", "Орда")
            :gsub("уровень", "рівень")
    end
    return raw
end

function ns.GetBisItemDisplay(uid, entry)
    entry = entry or (ns.PREBIS_ITEMS and ns.PREBIS_ITEMS[uid])
    if not entry then
        return { name = tostring(uid), hex = "ffffff", icon = ns.ICON_FALLBACK, src = "" }
    end
    local lang = ns.GetLang and ns.GetLang() or "uk"
    local clientLoc = GetLocale and GetLocale() or "enUS"
    local hasSuffix = type(uid) == "string" and uid:find(":", 1, true) ~= nil
    local meta = ns.GetItemMeta and ns.GetItemMeta(entry.id) or {}
    local fallbackName = (lang == "en") and (entry.en or entry.ru) or (entry.ru or entry.en)
    local preferDb = hasSuffix or (lang == "en" and clientLoc ~= "enUS" and clientLoc ~= "enGB" and entry.en and entry.en ~= "")
    local dispName = preferDb and fallbackName or (meta.name or fallbackName)
    if (not dispName or dispName == "") and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, entry.id)
    end
    local q = meta.quality or entry.q or 3
    local hex = QUALITY_HEX[q] or "ffffff"
    local icon = (meta.icon and meta.icon ~= ns.ICON_FALLBACK and meta.icon)
        or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(entry.id))
        or ns.ICON_FALLBACK
    local bonusID = hasSuffix and ExtractBisBonusID(uid) or nil
    local itemLink = (bonusID and string.format("item:%d::::::::60::::1:%d", entry.id, bonusID)) or meta.link
    return {
        id      = entry.id,
        name    = dispName or ("#" .. tostring(entry.id)),
        link    = itemLink,
        hex     = hex,
        q       = q,
        icon    = icon,
        src     = FormatLocalizedSource(entry, lang),
        srcCol  = SRC_COLORS[entry.st or "drop"] or SRC_COLORS.drop,
        srcType = entry.st or "drop",
    }
end

function ns.GetFilteredSlotItems(specKey, slotKey, hideUnconf, respectFaction, phase)
    local srcTable = (phase == "P1" and ns.PREBIS_PHASE1) or ns.PREBIS_LISTS
    local lists = srcTable and srcTable[specKey]
    local rawList = lists and lists[slotKey] or {}
    local catalog = ns.PREBIS_ITEMS or {}
    local pSide = respectFaction and GetPlayerFactionShort() or nil
    local out = {}
    for _, ref in ipairs(rawList) do
        local entry = catalog[ref.u]
        if entry then
            local sideOk = (not pSide) or (entry.side == nil) or (entry.side == "") or (entry.side == pSide)
            local confOk = (not hideUnconf) or (not entry.unconf)
            if sideOk and confOk then
                table.insert(out, {
                    uid   = ref.u,
                    rank  = #out + 1,
                    panel = ref.p and true or false,
                    entry = entry,
                })
            end
        end
    end
    return out
end

function ns.BuildBisRows(opts)
    opts = opts or {}
    local s = ns.EnsureSettings()
    local cls, specKey, specInfo = ns.GetSavedBisClassAndSpec()
    local playerCls = ns.GetPlayerClassFile and ns.GetPlayerClassFile() or cls
    local isPlayerClass = (cls == playerCls)
    local phase = opts.phase or ns.GetSavedBisPhase()
    local hideUnconf = (s.bisHideUnconfirmed ~= false)
    local respectFaction = (s.bisFilterFaction ~= false)
    local slotFilter = opts.slotFilter or "ALL"
    local collapsedSlots = opts.collapsedSlots or {}
    local lowerFn = ns.Utf8Lower or string.lower
    local query = lowerFn(opts.query or "")
    local owned, ownedByName, ownedLinks = ns.GetPlayerOwnedGearMap()
    local function GetOwnedState(rec)
        local iid = rec and rec.entry and rec.entry.id
        if not iid then return nil end
        if rec.uid and rec.uid:find(":", 1, true) then
            local bonusID = ExtractBisBonusID(rec.uid)
            if bonusID and ownedLinks and ownedLinks[iid] then
                for _, oRec in ipairs(ownedLinks[iid]) do
                    if LinkHasBonusID(oRec.link, bonusID) then
                        return oRec.state
                    end
                end
            end
            local byN = ownedByName[iid]
            if not byN then return nil end
            local nRu = rec.entry.ru and NormalizeBisItemName(rec.entry.ru)
            local nEn = rec.entry.en and NormalizeBisItemName(rec.entry.en)
            return (nRu and byN[nRu]) or (nEn and byN[nEn]) or nil
        end
        return owned[iid]
    end

    local rows = {}
    local totalSlots = 0
    local bisOwnedSlots = 0
    local altOwnedSlots = 0

    local catalog = ns.PREBIS_ITEMS or {}
    for _, slotKey in ipairs(ns.PREBIS_SLOT_ORDER or {}) do
        if slotFilter == "ALL" or slotFilter == slotKey then
            local filtered = ns.GetFilteredSlotItems(specKey, slotKey, hideUnconf, respectFaction, phase)
            if #filtered > 0 then
                totalSlots = totalSlots + 1
                local topOwnedState = nil
                local anyOwnedState = nil
                for idx, rec in ipairs(filtered) do
                    local st = GetOwnedState(rec)
                    if st then
                        if not anyOwnedState then anyOwnedState = st end
                        if idx == 1 or rec.panel then
                            topOwnedState = st
                        end
                    end
                end
                if topOwnedState then
                    bisOwnedSlots = bisOwnedSlots + 1
                elseif anyOwnedState then
                    altOwnedSlots = altOwnedSlots + 1
                end

                local slotLabel = ns.GetBisSlotLabel(slotKey)
                local maxShow = (slotFilter ~= "ALL" or s.bisShowAllAlts == true) and #filtered or math.min(3, #filtered)
                local isCollapsed = (slotFilter == "ALL") and (collapsedSlots[slotKey] == true)

                local matchedChildren = {}
                local slotLabelMatch = (query == "") or lowerFn(slotLabel):find(query, 1, true) ~= nil
                for idx = 1, maxShow do
                    local rec = filtered[idx]
                    local disp = ns.GetBisItemDisplay(rec.uid, rec.entry)
                    local hay = lowerFn(
                        (disp.name or "") .. " " ..
                        (rec.entry.en or "") .. " " ..
                        (rec.entry.ru or "") .. " " ..
                        (disp.src or "") .. " " ..
                        (rec.entry.sEn or "")
                    )
                    if slotLabelMatch or hay:find(query, 1, true) then
                        table.insert(matchedChildren, {
                            rowType   = "BIS_ITEM",
                            slotKey   = slotKey,
                            slotLabel = slotLabel,
                            uid       = rec.uid,
                            id        = rec.entry.id,
                            link      = disp.link,
                            rank      = rec.rank,
                            isBis     = (rec.rank == 1 or rec.panel),
                            panel     = rec.panel,
                            easy      = rec.entry.easy and true or false,
                            rare      = rec.entry.rare and true or false,
                            unconf    = rec.entry.unconf and true or false,
                            side      = rec.entry.side or "",
                            name      = disp.name,
                            hex       = disp.hex,
                            icon      = disp.icon,
                            src       = disp.src,
                            srcCol    = disp.srcCol,
                            srcType   = disp.srcType,
                            owned     = GetOwnedState(rec),
                            entry     = rec.entry,
                            specKey   = specKey,
                            classFile = cls,
                            phase     = phase,
                            isRaid    = rec.entry.p1 and true or false,
                            isPlayerClass = isPlayerClass,
                        })
                    end
                end

                if #matchedChildren > 0 or slotLabelMatch then
                    local topEntry = filtered[1].entry
                    local topDisp = ns.GetBisItemDisplay(filtered[1].uid, topEntry)
                    table.insert(rows, {
                        rowType       = "BIS_SLOT",
                        slotKey       = slotKey,
                        slotLabel     = slotLabel,
                        isCollapsed   = isCollapsed,
                        totalAlts     = #filtered,
                        shownAlts     = #matchedChildren,
                        topOwnedState = topOwnedState,
                        anyOwnedState = anyOwnedState,
                        topName       = topDisp.name,
                        topHex        = topDisp.hex,
                        topIcon       = topDisp.icon,
                        topID         = topEntry.id,
                        phase         = phase,
                        isRaid        = topEntry.p1 and true or false,
                    })
                    if not isCollapsed then
                        for _, ch in ipairs(matchedChildren) do
                            table.insert(rows, ch)
                        end
                    end
                end
            end
        end
    end

    return rows, {
        classFile     = cls,
        specKey       = specKey,
        specInfo      = specInfo,
        phase         = phase,
        totalSlots    = totalSlots,
        bisOwnedSlots = bisOwnedSlots,
        altOwnedSlots = altOwnedSlots,
    }
end

function ns.GetItemBisMatches(itemID, classFile, itemNameOrLink)
    if type(itemID) ~= "number" or itemID <= 0 then return nil end
    local idx = EnsureReverseIndex()
    local raw = idx[itemID]
    if not raw or #raw == 0 then return nil end

    local s = ns.EnsureSettings()
    local playerCls = classFile or (ns.GetPlayerClassFile and ns.GetPlayerClassFile()) or "PRIEST"
    local pSide = (s.bisFilterFaction ~= false) and GetPlayerFactionShort() or nil
    local hideUnconf = (s.bisHideUnconfirmed ~= false)

    local bestBySpec = {}
    local rankCache = {}
    for _, m in ipairs(raw) do
        local info = ns.GetBisSpecInfo(m.specKey)
        if info and info.classFile == playerCls then
            local sideOk = (not pSide) or (m.side == "") or (m.side == pSide)
            local confOk = (not hideUnconf) or (not m.unconf)
            local uidOk  = ns.DoesItemMatchBisUid(m.uid, itemNameOrLink)
            if sideOk and confOk and uidOk then
                -- Resolve exact filtered rank so tooltips ALWAYS match the BiS tab!
                local ck = m.phase .. ":" .. m.specKey .. ":" .. m.slotKey
                local rMap = rankCache[ck]
                if not rMap then
                    rMap = {}
                    local filt = ns.GetFilteredSlotItems(m.specKey, m.slotKey, hideUnconf, (s.bisFilterFaction ~= false), m.phase)
                    for _, fr in ipairs(filt) do
                        rMap[fr.uid] = fr.rank
                    end
                    rankCache[ck] = rMap
                end
                local filtRank = rMap[m.uid] or m.rank
                local cand = {
                    specKey = m.specKey,
                    slotKey = m.slotKey,
                    uid     = m.uid,
                    rank    = filtRank,
                    panel   = m.panel,
                    phase   = m.phase,
                    isP1    = m.isP1,
                }
                local prev = bestBySpec[m.specKey]
                local better = (not prev)
                    or (cand.rank < prev.rank)
                    or (cand.rank == prev.rank and cand.phase == "P1" and prev.phase ~= "P1")
                if better then
                    bestBySpec[m.specKey] = cand
                end
            end
        end
    end

    local out = {}
    for _, m in pairs(bestBySpec) do
        if m.rank <= 4 then
            table.insert(out, m)
        end
    end
    table.sort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return tostring(a.specKey) < tostring(b.specKey)
    end)
    return (#out > 0) and out or nil
end
