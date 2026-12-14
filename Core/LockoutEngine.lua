-- Core/LockoutEngine.lua: Account-Wide Raid Lockouts, Profession CDs & Weekly Quests Tracker (WoW Forever 16001)
local _, ns = ...

ns.LOCKOUT_RAIDS = {
    {
        key   = "ONY",
        mapID = 249,
        phase = "P1",
        short = { en = "ONY", ru = "ОНЯ", uk = "ОНІ" },
        name  = { en = "Onyxia's Lair", ru = "Логово Ониксии", uk = "Лігво Оніксії" },
        pats  = { "onyxia", "оникс", "онікс" },
    },
    {
        key   = "BDP",
        mapID = 3052,
        phase = "P1",
        short = { en = "BAR", ru = "БАР", uk = "БАР" },
        name  = { en = "The Barrow Deeps", ru = "Курганные недра", uk = "Курганні нетрі" },
        pats  = { "barrow", "курган" },
    },
    {
        key   = "HYJ",
        mapID = 2981,
        phase = "P1",
        short = { en = "HYJ", ru = "ХИД", uk = "ГІД" },
        name  = { en = "Hyjal Summit", ru = "Вершина Хиджала", uk = "Вершина Гіджала" },
        pats  = { "hyjal", "хиджал", "гіджал" },
    },
    {
        key   = "MC",
        mapID = 409,
        phase = "ALL",
        short = { en = "MC", ru = "ОН", uk = "ВН" },
        name  = { en = "Molten Core", ru = "Огненные Недра", uk = "Вогняні Нетрі" },
        pats  = { "molten core", "огненные недра", "вогняні нетрі" },
    },
    {
        key   = "BWL",
        mapID = 469,
        phase = "ALL",
        short = { en = "BWL", ru = "ЛКТ", uk = "ЛКТ" },
        name  = { en = "Blackwing Lair", ru = "Логово Крыла Тьмы", uk = "Лігво Крила Темряви" },
        pats  = { "blackwing", "крыла тьмы", "крила темряви" },
    },
    {
        key   = "ZG",
        mapID = 309,
        phase = "ALL",
        short = { en = "ZG", ru = "ЗГ", uk = "ЗГ" },
        name  = { en = "Zul'Gurub", ru = "Зул'Гуруб", uk = "Зул'Гуруб" },
        pats  = { "zul'gurub", "зул'гуруб" },
    },
    {
        key   = "AQ20",
        mapID = 509,
        phase = "ALL",
        short = { en = "AQ20", ru = "АК20", uk = "АК20" },
        name  = { en = "Ruins of Ahn'Qiraj", ru = "Руины Ан'Киража", uk = "Руїни Ан'Кіража" },
        pats  = { "ruins of ahn", "руины ан", "руїни ан" },
    },
    {
        key   = "AQ40",
        mapID = 531,
        phase = "ALL",
        short = { en = "AQ40", ru = "АК40", uk = "АК40" },
        name  = { en = "Ahn'Qiraj Temple", ru = "Храм Ан'Киража", uk = "Храм Ан'Кіража" },
        pats  = { "ahn'qiraj", "temple of ahn", "ан'кираж", "ан'кіраж" },
    },
    {
        key   = "NAX",
        mapID = 533,
        phase = "ALL",
        short = { en = "NAX", ru = "НАКС", uk = "НАКС" },
        name  = { en = "Naxxramas", ru = "Наксрамас", uk = "Наксрамас" },
        pats  = { "naxxramas", "наксрамас" },
    },
}

ns.LOCKOUT_PROF_CDS = {
    {
        key      = "MOONCLOTH",
        line     = ns.SKILL.TAILORING,
        minRank  = 230,
        spells   = { 18560 },
        short    = { en = "MOON", ru = "ЛУН", uk = "МІС" },
        name     = { en = "Mooncloth (95h)", ru = "Луноткань (95ч)", uk = "Місячна тканина (95г)" },
        namePats = { "mooncloth", "луноткань", "місячн" },
    },
    {
        key      = "TRANSMUTE",
        line     = ns.SKILL.ALCHEMY,
        minRank  = 225,
        spells   = { 17187, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, 11479, 11480, 25146 },
        short    = { en = "XMUT", ru = "ТРАНС", uk = "ТРАНС" },
        name     = { en = "Transmute (23-47h)", ru = "Трансмутация (23-47ч)", uk = "Трансмутація (23-47г)" },
        namePats = { "transmute", "трансмут" },
    },
    {
        key      = "SALT",
        line     = ns.SKILL.LEATHERWORKING,
        minRank  = 250,
        items    = { 15846 },
        short    = { en = "SALT", ru = "СОЛЬ", uk = "СІЛЬ" },
        name     = { en = "Salt Shaker (71h)", ru = "Солонка (71ч)", uk = "Сільничка (71г)" },
    },
    {
        key              = "SNOW",
        line             = ns.SKILL.ENGINEERING,
        minRank          = 190,
        items            = { 17716 },
        requireItemOwned = true,
        short            = { en = "SNOW", ru = "СНЕГ", uk = "СНІГ" },
        name             = { en = "Snowmaster 9000 (23h)", ru = "Снегодел 9000 (23ч)", uk = "Снігороб 9000 (23г)" },
    },
}

local RAID_BY_MAP = {}
for _, r in ipairs(ns.LOCKOUT_RAIDS) do
    if r.mapID then
        RAID_BY_MAP[r.mapID] = r
    end
end

local function EnsureAccountStore()
    if type(MykolaAccountData) ~= "table" then
        MykolaAccountData = {}
    end
    if type(MykolaAccountData.chars) ~= "table" then
        MykolaAccountData.chars = {}
    end
    return MykolaAccountData
end

local function GetCurrentCharKey()
    local name = UnitName and UnitName("player") or nil
    if not name or name == "" or name == "Unknown" then
        return nil
    end
    local realm = GetRealmName and GetRealmName() or "Forever"
    return tostring(name) .. "-" .. tostring(realm or "Forever"), name, realm or "Forever"
end

function ns.GetLockoutLocalized(tbl)
    if type(tbl) ~= "table" then return tostring(tbl or "?") end
    local lang = (ns.GetLang and ns.GetLang()) or "en"
    return tbl[lang] or tbl.en or tbl.ru or tbl.uk or "?"
end

function ns.FormatLockoutDuration(secs)
    secs = math.floor(tonumber(secs) or 0)
    if secs <= 0 then
        return ns.L("LOCK_STATUS_READY")
    end
    if secs < 60 then
        return ns.L("LOCK_DUR_LT1M")
    end
    local d = math.floor(secs / 86400)
    local h = math.floor((secs % 86400) / 3600)
    local m = math.floor((secs % 3600) / 60)
    if d > 0 then
        return ns.L("LOCK_DUR_DH", d, h)
    end
    return ns.L("LOCK_DUR_HM", h, m)
end

local function ComputeClockRemaining(startTime, duration)
    startTime = tonumber(startTime) or 0
    duration  = tonumber(duration) or 0
    if startTime <= 0 or duration < 600 then
        return 0
    end
    local nowGt = GetTime and GetTime() or 0
    if nowGt <= 0 then return 0 end
    local rem = (startTime + duration) - nowGt
    if rem > duration + 5 then
        -- Handle rollover edge cases safely
        return 0
    end
    return (rem > 0) and rem or 0
end

local function GetSpellRemaining(spellID)
    if not spellID then return 0 end
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
        if ok and type(info) == "table" then
            return ComputeClockRemaining(info.startTime, info.duration)
        end
    end
    if GetSpellCooldown then
        local ok, startTime, duration = pcall(GetSpellCooldown, spellID)
        if ok then
            return ComputeClockRemaining(startTime, duration)
        end
    end
    return 0
end

local function GetItemRemaining(itemID)
    if not itemID then return 0 end
    if C_Container and C_Container.GetItemCooldown then
        local ok, startTime, duration = pcall(C_Container.GetItemCooldown, itemID)
        if ok then
            return ComputeClockRemaining(startTime, duration)
        end
    end
    if GetItemCooldown then
        local ok, startTime, duration = pcall(GetItemCooldown, itemID)
        if ok then
            return ComputeClockRemaining(startTime, duration)
        end
    end
    return 0
end

local function PlayerHasItemAnywhere(itemID)
    if not itemID then return false end
    if C_Item and C_Item.GetItemCount then
        local ok, cnt = pcall(C_Item.GetItemCount, itemID, true)
        if ok and (tonumber(cnt) or 0) > 0 then return true end
    elseif GetItemCount then
        local ok, cnt = pcall(GetItemCount, itemID, true)
        if ok and (tonumber(cnt) or 0) > 0 then return true end
    end
    return false
end

local function PlayerKnowsSpell(spellID)
    if not spellID then return false end
    if IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, spellID)
        if ok and known then return true end
    end
    if IsSpellKnown then
        local ok, known = pcall(IsSpellKnown, spellID)
        if ok and known then return true end
    end
    return false
end

function ns.GetSecondsUntilWeeklyReset()
    if C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset then
        local ok, sec = pcall(C_DateAndTime.GetSecondsUntilWeeklyReset)
        if ok and type(sec) == "number" and sec > 0 then
            return sec
        end
    end
    return 0
end

local function MatchRaidEntry(instanceID, name)
    if instanceID and RAID_BY_MAP[instanceID] then
        return RAID_BY_MAP[instanceID]
    end
    local low = ns.Utf8Lower and ns.Utf8Lower(name or "") or string.lower(name or "")
    for _, r in ipairs(ns.LOCKOUT_RAIDS) do
        for _, pat in ipairs(r.pats or {}) do
            if low:find(pat, 1, true) then
                return r
            end
        end
    end
    return nil
end

local function MatchProfCdByRecipeName(rName)
    local low = ns.Utf8Lower and ns.Utf8Lower(rName or "") or string.lower(rName or "")
    for _, p in ipairs(ns.LOCKOUT_PROF_CDS) do
        for _, pat in ipairs(p.namePats or {}) do
            if low:find(pat, 1, true) then
                return p
            end
        end
    end
    return nil
end

local function IsWeeklyQuestTitle(title)
    local low = ns.Utf8Lower and ns.Utf8Lower(title or "") or string.lower(title or "")
    return low:find("высокий спрос", 1, true)
        or low:find("in demand", 1, true)
        or low:find("високий попит", 1, true)
        or low:find("[weekly]", 1, true)
end

local function ScanTradeSkillCooldowns(profCds, extraCds, now)
    if not (C_TradeSkillUI and C_TradeSkillUI.IsTradeSkillReady and C_TradeSkillUI.GetAllRecipeIDs) then
        return
    end
    local okReady, ready = pcall(C_TradeSkillUI.IsTradeSkillReady)
    if not (okReady and ready) then return end
    if C_TradeSkillUI.IsTradeSkillGuild then
        local okG, isG = pcall(C_TradeSkillUI.IsTradeSkillGuild)
        if okG and isG then return end
    end
    if C_TradeSkillUI.IsTradeSkillLinked then
        local okL, isL = pcall(C_TradeSkillUI.IsTradeSkillLinked)
        if okL and isL then return end
    end

    local profName = "?"
    if C_TradeSkillUI.GetTradeSkillLine then
        local okLn, _, dName = pcall(C_TradeSkillUI.GetTradeSkillLine)
        if okLn and dName and dName ~= "" then profName = dName end
    end

    local okIds, recipeIDs = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if not (okIds and type(recipeIDs) == "table") then return end

    for _, rid in ipairs(recipeIDs) do
        local okInf, info = pcall(C_TradeSkillUI.GetRecipeInfo, rid)
        if okInf and type(info) == "table" and info.learned and C_TradeSkillUI.GetRecipeCooldown then
            local okCd, cdSec = pcall(C_TradeSkillUI.GetRecipeCooldown, rid)
            cdSec = okCd and tonumber(cdSec) or nil
            if cdSec and cdSec >= 600 then
                local matched = MatchProfCdByRecipeName(info.name)
                if matched then
                    local cur = profCds[matched.key]
                    if cur then
                        cur.eligible = true
                        cur.expire   = now + cdSec
                        cur.srcName  = info.name
                    end
                elseif cdSec >= 3600 then
                    extraCds[rid] = {
                        name   = info.name or ("Recipe #" .. tostring(rid)),
                        expire = now + cdSec,
                        prof   = profName,
                    }
                end
            end
        end
    end
end

function ns.ScanCharacterLockouts(reason, turnedInQuestID)
    local charKey, name, realm = GetCurrentCharKey()
    if not charKey then return end

    local store = EnsureAccountStore()
    local now = time and time() or 0
    local prev = store.chars[charKey] or {}

    local classEn
    if UnitClass then
        local _, en = UnitClass("player")
        classEn = en
    end
    local level = UnitLevel and UnitLevel("player") or (prev.level or 1)
    local faction = UnitFactionGroup and UnitFactionGroup("player") or (prev.faction or "Alliance")
    local profSummary = ns.GetPrimaryProfSummary and ns.GetPrimaryProfSummary(false, true) or (prev.profSummary or "-")

    local rec = {
        name        = name,
        realm       = realm,
        class       = (classEn and classEn ~= "" and classEn) or prev.class or "PRIEST",
        level       = level,
        faction     = faction,
        profSummary = profSummary,
        updatedAt   = now,
        raids       = {},
        profCDs     = {},
        extraCraftCDs = {},
        weekly      = type(prev.weekly) == "table" and prev.weekly or { active = {}, done = {} },
    }

    -- 1. Raid Lockouts (GetSavedInstanceInfo matched by instanceID first, then name)
    if GetNumSavedInstances and GetSavedInstanceInfo then
        local numSaved = GetNumSavedInstances() or 0
        for i = 1, numSaved do
            local rName, instID, reset, diff, locked, _, _, isRaid, maxPlayers, diffName, numEncounters, encounterProgress, _, instanceID = GetSavedInstanceInfo(i)
            if locked and (tonumber(reset) or 0) > 0 and rName then
                local matched = MatchRaidEntry(instanceID, rName)
                local rKey = matched and matched.key or ("MAP_" .. tostring(instanceID or rName))
                rec.raids[rKey] = {
                    expire     = now + reset,
                    killed     = tonumber(encounterProgress) or 0,
                    total      = tonumber(numEncounters) or 0,
                    instID     = instID,
                    mapID      = instanceID,
                    name       = rName,
                    customName = (not matched) and rName or nil,
                    maxPlayers = maxPlayers,
                    diffName   = diffName,
                    isRaid     = (isRaid == true),
                }
            end
        end
    end

    -- 2. Profession Cooldowns (Mooncloth, Transmutes, Salt Shaker, Snowmaster + Extra TradeSkillUI CDs)
    local profByLine, isLiveProfs
    if ns.ReadProfessions then
        local pb, _, live = ns.ReadProfessions()
        profByLine, isLiveProfs = pb, live
    end
    profByLine = profByLine or {}
    if (not isLiveProfs or next(profByLine) == nil) and MykolaCharacterData and type(MykolaCharacterData.profByLine) == "table" then
        profByLine = MykolaCharacterData.profByLine
    end

    local prevProfCDs = type(prev.profCDs) == "table" and prev.profCDs or {}
    for _, def in ipairs(ns.LOCKOUT_PROF_CDS) do
        local pInfo = profByLine and profByLine[def.line]
        local rank = pInfo and (tonumber(pInfo.rank) or 0) or 0
        local eligible = (rank >= (def.minRank or 0))
        if not eligible and def.spells then
            for _, sid in ipairs(def.spells) do
                if PlayerKnowsSpell(sid) then
                    eligible = true
                    break
                end
            end
        end
        if eligible and def.requireItemOwned and def.items then
            local hasAny = false
            for _, iid in ipairs(def.items) do
                if PlayerHasItemAnywhere(iid) then
                    hasAny = true
                    break
                end
            end
            if not hasAny then
                -- Keep visible if on CD or already owned previously
                local prevEntry = prevProfCDs[def.key]
                eligible = (prevEntry and prevEntry.eligible and (prevEntry.expire or 0) > now) and true or false
            end
        end

        local rem = 0
        if def.spells then
            for _, sid in ipairs(def.spells) do
                local r = GetSpellRemaining(sid)
                if r > rem then rem = r end
            end
        end
        if def.items then
            for _, iid in ipairs(def.items) do
                local r = GetItemRemaining(iid)
                if r > rem then rem = r end
            end
        end

        local prevEntry = prevProfCDs[def.key]
        local expire = 0
        if rem > 0 then
            expire = now + rem
        elseif prevEntry and (tonumber(prevEntry.expire) or 0) > now then
            -- Preserve cached trade-skill CD if spell cooldown wasn't directly exposed, unless spell reports explicitly ready when known
            local spellKnown = false
            if def.spells then
                for _, sid in ipairs(def.spells) do
                    if PlayerKnowsSpell(sid) then spellKnown = true break end
                end
            end
            if not spellKnown then
                expire = tonumber(prevEntry.expire) or 0
            end
        end

        rec.profCDs[def.key] = {
            eligible = eligible and true or false,
            rank     = rank,
            expire   = expire,
            srcName  = prevEntry and prevEntry.srcName or nil,
        }
    end

    -- Preserve valid cached extraCraftCDs before refreshing from open TradeSkillUI
    if type(prev.extraCraftCDs) == "table" then
        for rid, cd in pairs(prev.extraCraftCDs) do
            if type(cd) == "table" and (tonumber(cd.expire) or 0) > now then
                rec.extraCraftCDs[rid] = cd
            end
        end
    end
    ScanTradeSkillCooldowns(rec.profCDs, rec.extraCraftCDs, now)

    -- 3. Weekly Quests Tracking
    local wk = rec.weekly
    if type(wk.active) ~= "table" then wk.active = {} end
    if type(wk.done) ~= "table" then wk.done = {} end
    if (tonumber(wk.resetAt) or 0) > 0 and now >= wk.resetAt then
        wk.done = {}
        wk.resetAt = 0
    end
    local secReset = ns.GetSecondsUntilWeeklyReset()
    if secReset > 0 then
        wk.resetAt = now + secReset
    end

    local prevActiveByID = {}
    for _, aq in ipairs(wk.active) do
        if aq.id then prevActiveByID[aq.id] = aq end
    end
    if turnedInQuestID then
        local matchedPrev = prevActiveByID[turnedInQuestID]
        local qTitle = matchedPrev and matchedPrev.title
        if (not qTitle) and C_QuestLog and C_QuestLog.GetTitleForQuestID then
            local okT, t = pcall(C_QuestLog.GetTitleForQuestID, turnedInQuestID)
            if okT and t then qTitle = t end
        end
        if matchedPrev or (qTitle and IsWeeklyQuestTitle(qTitle)) then
            local alreadyDone = false
            for _, dq in ipairs(wk.done) do
                if dq.id == turnedInQuestID then alreadyDone = true break end
            end
            if not alreadyDone then
                table.insert(wk.done, { id = turnedInQuestID, title = qTitle or ("Quest #" .. tostring(turnedInQuestID)) })
            end
        end
    end

    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        local numQ = C_QuestLog.GetNumQuestLogEntries() or 0
        if numQ > 0 then
            local activeList = {}
            for i = 1, numQ do
                local okI, qInfo = pcall(C_QuestLog.GetInfo, i)
                if okI and type(qInfo) == "table" and not qInfo.isHeader and qInfo.questID then
                    if qInfo.frequency == 2 or IsWeeklyQuestTitle(qInfo.title) then
                        local isComp = C_QuestLog.IsComplete and C_QuestLog.IsComplete(qInfo.questID) or false
                        table.insert(activeList, {
                            id       = qInfo.questID,
                            title    = qInfo.title or ("Quest #" .. tostring(qInfo.questID)),
                            complete = isComp and true or false,
                        })
                    end
                end
            end
            wk.active = activeList
        end
    end

    store.chars[charKey] = rec
    store.lastUpdated = now
    return rec
end

function ns.GetLockoutCharacters()
    local store = EnsureAccountStore()
    local curKey = GetCurrentCharKey()
    local out = {}
    for k, rec in pairs(store.chars) do
        if type(rec) == "table" and rec.name then
            table.insert(out, {
                charKey   = k,
                isCurrent = (k == curKey),
                data      = rec,
            })
        end
    end
    table.sort(out, function(a, b)
        if a.isCurrent ~= b.isCurrent then
            return a.isCurrent
        end
        local la = tonumber(a.data.level) or 0
        local lb = tonumber(b.data.level) or 0
        if la ~= lb then
            return la > lb
        end
        return tostring(a.charKey) < tostring(b.charKey)
    end)
    return out
end

function ns.DeleteLockoutCharacter(charKey)
    if not charKey then return false end
    local curKey = GetCurrentCharKey()
    if charKey == curKey then return false end
    local store = EnsureAccountStore()
    if store.chars[charKey] then
        store.chars[charKey] = nil
        return true
    end
    return false
end

function ns.GetLockoutColumns(viewMode, phaseMode, chars)
    local now = time and time() or 0
    local cols = {}
    if viewMode == "PROFS" then
        for _, p in ipairs(ns.LOCKOUT_PROF_CDS) do
            table.insert(cols, {
                kind  = "PROF",
                key   = p.key,
                short = ns.GetLockoutLocalized(p.short),
                full  = ns.GetLockoutLocalized(p.name),
                def   = p,
            })
        end
        table.insert(cols, {
            kind  = "WEEKLY",
            key   = "WEEKLY",
            short = ns.L("LOCK_COL_WEEKLY_SHORT"),
            full  = ns.L("LOCK_COL_WEEKLY"),
        })
        local hasExtra = false
        for _, c in ipairs(chars or {}) do
            local ex = c.data and c.data.extraCraftCDs
            if type(ex) == "table" then
                for _, item in pairs(ex) do
                    if type(item) == "table" and (tonumber(item.expire) or 0) > now then
                        hasExtra = true
                        break
                    end
                end
            end
            if hasExtra then break end
        end
        if hasExtra then
            table.insert(cols, {
                kind  = "EXTRA_CD",
                key   = "EXTRA_CD",
                short = ns.L("LOCK_COL_EXTRA_SHORT"),
                full  = ns.L("LOCK_COL_EXTRA"),
            })
        end
        return cols
    end

    -- RAIDS view
    local seen = {}
    for _, r in ipairs(ns.LOCKOUT_RAIDS) do
        if phaseMode ~= "P1" or r.phase == "P1" then
            seen[r.key] = true
            table.insert(cols, {
                kind  = "RAID",
                key   = r.key,
                short = ns.GetLockoutLocalized(r.short),
                full  = ns.GetLockoutLocalized(r.name),
                def   = r,
            })
        end
    end

    -- Also append any active non-list / dynamic Forever raid lockouts present on characters
    local dynKeys = {}
    for _, c in ipairs(chars or {}) do
        for rKey, rVal in pairs((c.data and c.data.raids) or {}) do
            if not seen[rKey] and type(rVal) == "table" and (tonumber(rVal.expire) or 0) > now then
                seen[rKey] = true
                table.insert(dynKeys, { key = rKey, name = rVal.customName or rVal.name or rKey })
            end
        end
    end
    table.sort(dynKeys, function(a, b) return tostring(a.name) < tostring(b.name) end)
    for _, dk in ipairs(dynKeys) do
        local matched = nil
        for _, r in ipairs(ns.LOCKOUT_RAIDS) do
            if r.key == dk.key then matched = r break end
        end
        local shortTxt = matched and ns.GetLockoutLocalized(matched.short) or string.upper(string.sub(dk.name, 1, 4))
        local fullTxt  = matched and ns.GetLockoutLocalized(matched.name) or dk.name
        table.insert(cols, {
            kind  = "RAID",
            key   = dk.key,
            short = shortTxt,
            full  = fullTxt,
        })
    end
    return cols
end

function ns.GetLockoutBadgeStats()
    local chars = ns.GetLockoutCharacters()
    local now = time and time() or 0
    local st = {
        charCount      = #chars,
        activeRaids    = 0,
        readyProfs     = 0,
        cdProfs        = 0,
        weeklyDone     = 0,
        weeklyActive   = 0,
        curActiveRaids = 0,
        curReadyProfs  = 0,
    }
    for _, c in ipairs(chars) do
        local d = c.data or {}
        for _, r in pairs(d.raids or {}) do
            if type(r) == "table" and (tonumber(r.expire) or 0) > now then
                st.activeRaids = st.activeRaids + 1
                if c.isCurrent then st.curActiveRaids = st.curActiveRaids + 1 end
            end
        end
        for _, p in pairs(d.profCDs or {}) do
            if type(p) == "table" and p.eligible then
                if (tonumber(p.expire) or 0) > now then
                    st.cdProfs = st.cdProfs + 1
                else
                    st.readyProfs = st.readyProfs + 1
                    if c.isCurrent then st.curReadyProfs = st.curReadyProfs + 1 end
                end
            end
        end
        local wk = d.weekly or {}
        local wkValid = ((tonumber(wk.resetAt) or 0) <= 0 or now < wk.resetAt)
        if wkValid and type(wk.done) == "table" then
            st.weeklyDone = st.weeklyDone + #wk.done
        end
        if type(wk.active) == "table" then
            st.weeklyActive = st.weeklyActive + #wk.active
        end
    end
    return st
end

function ns.GetLockoutPromptSummary()
    local charKey = GetCurrentCharKey()
    if not charKey then return nil end
    local store = EnsureAccountStore()
    local rec = store.chars[charKey]
    if type(rec) ~= "table" then return nil end

    local now = time and time() or 0
    local parts = {}

    local rParts = {}
    for _, r in ipairs(ns.LOCKOUT_RAIDS) do
        local info = rec.raids and rec.raids[r.key]
        if type(info) == "table" and (tonumber(info.expire) or 0) > now then
            local rem = info.expire - now
            local boss = ((tonumber(info.total) or 0) > 0) and string.format("%d/%d", info.killed or 0, info.total or 0) or "locked"
            table.insert(rParts, string.format("%s (%s, %dd %dh)", r.name.en, boss, math.floor(rem / 86400), math.floor((rem % 86400) / 3600)))
        end
    end
    for rKey, info in pairs(rec.raids or {}) do
        if type(info) == "table" and info.customName and (tonumber(info.expire) or 0) > now then
            local rem = info.expire - now
            table.insert(rParts, string.format("%s (%d/%d, %dd %dh)", info.customName, info.killed or 0, info.total or 0, math.floor(rem / 86400), math.floor((rem % 86400) / 3600)))
        end
    end
    if #rParts > 0 then
        table.insert(parts, "Raids: " .. table.concat(rParts, ", "))
    else
        table.insert(parts, "Raids: none locked")
    end

    local pParts = {}
    for _, def in ipairs(ns.LOCKOUT_PROF_CDS) do
        local p = rec.profCDs and rec.profCDs[def.key]
        if type(p) == "table" and p.eligible then
            local exp = tonumber(p.expire) or 0
            if exp > now then
                local rem = exp - now
                table.insert(pParts, string.format("%s (CD %dh %dm)", def.short.en, math.floor(rem / 3600), math.floor((rem % 3600) / 60)))
            else
                table.insert(pParts, def.short.en .. " READY")
            end
        end
    end
    if #pParts > 0 then
        table.insert(parts, "Prof CDs: " .. table.concat(pParts, ", "))
    end

    local wk = rec.weekly or {}
    local wkActive = type(wk.active) == "table" and #wk.active or 0
    local wkDone = ((tonumber(wk.resetAt) or 0) <= 0 or now < wk.resetAt) and type(wk.done) == "table" and #wk.done or 0
    if wkActive > 0 or wkDone > 0 then
        table.insert(parts, string.format("Weekly quests: %d done, %d in log", wkDone, wkActive))
    end

    return table.concat(parts, " | ")
end
