-- Core/LockoutEngine.lua: Account-Wide Raid Lockouts, Real Dungeons, Craft CDs & Weekly Quests (WoW Forever 16001)
local _, ns = ...

local REAL_ITEM_ID     = 226404
local REAL_CURRENCY_ID = 3469
local REAL_CAP         = 165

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
        pats  = { "barrow", "курган", "обител" },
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
        phase = "P2",
        short = { en = "MC", ru = "ОН", uk = "ВН" },
        name  = { en = "Molten Core", ru = "Огненные Недра", uk = "Вогняні Нетрі" },
        pats  = { "molten core", "огненные недра", "вогняні нетрі" },
    },
    {
        key   = "BWL",
        mapID = 469,
        phase = "P2",
        short = { en = "BWL", ru = "ЛКТ", uk = "ЛКТ" },
        name  = { en = "Blackwing Lair", ru = "Логово Крыла Тьмы", uk = "Лігво Крила Темряви" },
        pats  = { "blackwing", "крыла тьмы", "крила темряви" },
    },
    {
        key   = "ZG",
        mapID = 309,
        phase = "P2",
        short = { en = "ZG", ru = "ЗГ", uk = "ЗГ" },
        name  = { en = "Zul'Gurub", ru = "Зул'Гуруб", uk = "Зул'Гуруб" },
        pats  = { "zul'gurub", "зул'гуруб" },
    },
    {
        key   = "AQ20",
        mapID = 509,
        phase = "P3",
        short = { en = "AQ20", ru = "АК20", uk = "АК20" },
        name  = { en = "Ruins of Ahn'Qiraj", ru = "Руины Ан'Киража", uk = "Руїни Ан'Кіража" },
        pats  = { "ruins of ahn", "руины ан", "руїни ан" },
    },
    {
        key   = "AQ40",
        mapID = 531,
        phase = "P3",
        short = { en = "AQ40", ru = "АК40", uk = "АК40" },
        name  = { en = "Ahn'Qiraj Temple", ru = "Храм Ан'Киража", uk = "Храм Ан'Кіража" },
        pats  = { "ahn'qiraj", "temple of ahn", "ан'кираж", "ан'кіраж" },
    },
    {
        key   = "NAX",
        mapID = 533,
        phase = "P3",
        short = { en = "NAX", ru = "НАКС", uk = "НАКС" },
        name  = { en = "Naxxramas", ru = "Наксрамас", uk = "Наксрамас" },
        pats  = { "naxxramas", "наксрамас" },
    },
}

-- 12 WoW Forever dungeons dropping Tarnished Undermine Reals once per boss per day, grouped by continent
ns.LOCKOUT_REAL_DUNGEONS = {
    -- Eastern Kingdoms (7)
    {
        key = "ST", continent = "EK", mapID = 109, maxReals = 6, fdj = "Sunken Temple",
        short = { en = "ST", ru = "ЗХ", uk = "ЗХ" },
        name  = { en = "Sunken Temple", ru = "Затонувший храм", uk = "Затонулий храм" },
        pats  = { "sunken temple", "atal'hakkar", "затонувший", "затонулий", "атал'хаккар" },
    },
    {
        key = "BRD", continent = "EK", mapID = 230, maxReals = 11, fdj = "Blackrock Depths",
        short = { en = "BRD", ru = "БРД", uk = "БРД" },
        name  = { en = "Blackrock Depths", ru = "Глубины Чёрной горы", uk = "Глибини Чорної гори" },
        pats  = { "blackrock depths", "глубины черной", "глубины чёрной", "глибини чорної" },
    },
    {
        key = "LBRS", continent = "EK", mapID = 229, maxReals = 10, fdj = "Lower Blackrock Spire",
        short = { en = "LBRS", ru = "ЛБРС", uk = "ЛБРС" },
        name  = { en = "Lower Blackrock Spire", ru = "Нижняя часть пика Чёрной горы", uk = "Нижня частина піку Чорної гори" },
        pats  = { "lower blackrock", "нижн", "lbrs" },
    },
    {
        key = "UBRS", continent = "EK", mapID = 229, maxReals = 6, fdj = "Upper Blackrock Spire",
        short = { en = "UBRS", ru = "УБРС", uk = "УБРС" },
        name  = { en = "Upper Blackrock Spire", ru = "Верхняя часть пика Чёрной горы", uk = "Верхня частина піку Чорної гори" },
        pats  = { "upper blackrock", "верхн", "drakkisath", "драккисат", "драккісат", "ubrs", "rend", "ренд" },
    },
    {
        key = "SCHO", continent = "EK", mapID = 289, maxReals = 13, fdj = "Scholomance",
        short = { en = "SCHO", ru = "ШОЛО", uk = "ШОЛО" },
        name  = { en = "Scholomance", ru = "Некроситет", uk = "Некроситет" },
        pats  = { "scholomance", "некроситет" },
    },
    {
        key = "STR_L", continent = "EK", mapID = 329, maxReals = 8, fdj = "Stratholme: Living",
        short = { en = "STR:L", ru = "СТР:Ж", uk = "СТР:Ж" },
        name  = { en = "Stratholme: Living", ru = "Стратхольм (Живая)", uk = "Стратгольм (Жива)" },
        pats  = { "scarlet bastion", "алый бастион", "червоний бастіон", "balnazzar", "бальназзар", "canon master", "dathrohan" },
    },
    {
        key = "STR_U", continent = "EK", mapID = 329, maxReals = 7, fdj = "Stratholme: Undead",
        short = { en = "STR:U", ru = "СТР:Н", uk = "СТР:Н" },
        name  = { en = "Stratholme: Undead", ru = "Стратхольм (Нежить)", uk = "Стратгольм (Немертві)" },
        pats  = { "slaughter house", "gauntlet", "rivendare", "ривендер", "рамштайн", "ramstein", "baroness", "maleki", "nerub'enkan" },
    },
    -- Kalimdor (5)
    {
        key = "DM_E", continent = "KAL", mapID = 429, maxReals = 5, fdj = "Dire Maul: East",
        short = { en = "DM:E", ru = "ЗГ:В", uk = "ЗМ:С" },
        name  = { en = "Dire Maul: East", ru = "Забытый Город (Восток)", uk = "Забуте Місто (Схід)" },
        pats  = { "warpwood", "shrine of eldreth", "alzzin", "альззин", "zevrim", "pusillin", "hydrospawn", "lethtendris" },
    },
    {
        key = "DM_W", continent = "KAL", mapID = 429, maxReals = 5, fdj = "Dire Maul: West",
        short = { en = "DM:W", ru = "ЗГ:З", uk = "ЗМ:З" },
        name  = { en = "Dire Maul: West", ru = "Забытый Город (Запад)", uk = "Забуте Місто (Захід)" },
        pats  = { "capital gardens", "immo", "immol'thar", "бессмер", "tortheldrin", "тортхельдрин", "tendris", "illyanna", "kalendris" },
    },
    {
        key = "DM_N", continent = "KAL", mapID = 429, maxReals = 1, fdj = "Dire Maul: North",
        short = { en = "DM:N", ru = "ЗГ:С", uk = "ЗМ:П" },
        name  = { en = "Dire Maul: North", ru = "Забытый Город (Север)", uk = "Забуте Місто (Північ)" },
        pats  = { "gordok", "гордок", "tribute", "дань" },
    },
    {
        key = "BMH", continent = "KAL", mapID = 2974, maxReals = 7, fdj = "Blackmaw Hold",
        short = { en = "BMH", ru = "ЧЕРН", uk = "ЧОРН" },
        name  = { en = "Blackmaw Hold", ru = "Крепость Чёрной Пасти", uk = "Фортеця Чорної Пащі" },
        pats  = { "blackmaw", "черночрев", "черной пасти", "чорночерев", "чорної пащі" },
    },
    {
        key = "SHAP", continent = "KAL", mapID = 3001, maxReals = 10, fdj = "Shaper's Terrace",
        short = { en = "SHAP", ru = "ТЕРР", uk = "ТЕРР" },
        name  = { en = "Shaper's Terrace", ru = "Терраса Творцов", uk = "Тераса Творця" },
        pats  = { "shaper", "терраса творц", "тераса творц" },
    },
}

ns.LOCKOUT_PROF_CDS = {
    {
        key              = "MOONCLOTH",
        line             = ns.SKILL.TAILORING,
        minRank          = 230,
        spells           = { 18560 },
        usesTradeSkillCD = true,
        short            = { en = "MOON", ru = "ЛУН", uk = "МІС" },
        name             = { en = "Mooncloth (95h)", ru = "Луноткань (95ч)", uk = "Місячна тканина (95г)" },
        namePats         = { "mooncloth", "луноткань", "місячн" },
    },
    {
        key              = "TRANSMUTE",
        line             = ns.SKILL.ALCHEMY,
        minRank          = 225,
        spells           = { 17187, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, 11479, 11480 },
        usesTradeSkillCD = true,
        short            = { en = "XMUT", ru = "ТРАНС", uk = "ТРАНС" },
        name             = { en = "Transmute (23-47h)", ru = "Трансмутация (23-47ч)", uk = "Трансмутація (23-47г)" },
        namePats         = { "transmute", "трансмут" },
    },
    {
        key              = "SALT",
        line             = ns.SKILL.LEATHERWORKING,
        minRank          = 250,
        items            = { 15846 },
        requireItemOwned = true,
        short            = { en = "SALT", ru = "СОЛЬ", uk = "СІЛЬ" },
        name             = { en = "Salt Shaker (71h)", ru = "Солонка (71ч)", uk = "Сільничка (71г)" },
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
    if r.mapID then RAID_BY_MAP[r.mapID] = r end
end

local REAL_BY_KEY = {}
for _, d in ipairs(ns.LOCKOUT_REAL_DUNGEONS) do
    REAL_BY_KEY[d.key] = d
end

local function EnsureAccountStore()
    if type(MykolaAccountData) ~= "table" then MykolaAccountData = {} end
    if type(MykolaAccountData.chars) ~= "table" then MykolaAccountData.chars = {} end
    return MykolaAccountData
end

local function GetCurrentCharKey()
    local name = UnitName and UnitName("player") or nil
    if not name or name == "" or name == "Unknown" then return nil end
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
    if secs <= 0 then return ns.L("LOCK_STATUS_READY") end
    if secs < 60 then return ns.L("LOCK_DUR_LT1M") end
    local d = math.floor(secs / 86400)
    local h = math.floor((secs % 86400) / 3600)
    local m = math.floor((secs % 3600) / 60)
    if d > 0 then return ns.L("LOCK_DUR_DH", d, h) end
    return ns.L("LOCK_DUR_HM", h, m)
end

local TRACKED_CD_SPELLS = {}
for _, def in ipairs(ns.LOCKOUT_PROF_CDS) do
    if def.spells then
        for _, sid in ipairs(def.spells) do
            TRACKED_CD_SPELLS[sid] = true
        end
    end
end

function ns.IsTrackedCraftCdSpell(spellID)
    return spellID and TRACKED_CD_SPELLS[tonumber(spellID) or spellID] or false
end

local function ComputeClockRemaining(startTime, duration)
    if ns.IsSecretValue and (ns.IsSecretValue(startTime) or ns.IsSecretValue(duration)) then
        return nil
    end
    startTime = tonumber(startTime) or 0
    duration  = tonumber(duration) or 0
    if startTime <= 0 or duration < 3600 then return 0 end
    local nowGt = GetTime and GetTime() or 0
    if ns.IsSecretValue and ns.IsSecretValue(nowGt) then return nil end
    if nowGt <= 0 then return 0 end
    local rem = (startTime + duration) - nowGt
    if rem > duration + 5 then return 0 end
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
        if ok then return ComputeClockRemaining(startTime, duration) end
    end
    return 0
end

local function GetItemRemaining(itemID)
    if not itemID then return 0 end
    if C_Container and C_Container.GetItemCooldown then
        local ok, startTime, duration = pcall(C_Container.GetItemCooldown, itemID)
        if ok then return ComputeClockRemaining(startTime, duration) end
    end
    if GetItemCooldown then
        local ok, startTime, duration = pcall(GetItemCooldown, itemID)
        if ok then return ComputeClockRemaining(startTime, duration) end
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
        if ok and type(sec) == "number" and sec > 0 then return sec end
    end
    return 0
end

function ns.GetSecondsUntilDailyReset()
    if C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset then
        local ok, sec = pcall(C_DateAndTime.GetSecondsUntilDailyReset)
        if ok and type(sec) == "number" and sec > 0 then return sec end
    end
    if GetQuestResetTime then
        local ok, sec = pcall(GetQuestResetTime)
        if ok and type(sec) == "number" and sec > 0 then return sec end
    end
    return 0
end

function ns.GetDailyResetStart()
    local now = (GetServerTime and GetServerTime()) or (time and time()) or 0
    local left = ns.GetSecondsUntilDailyReset()
    if left <= 0 or left > 86400 then
        return now - (now % 86400)
    end
    local raw = now + left - 86400
    -- Snap to nearest 60s to prevent 1-2s jitter between local/server clock ticks
    return math.floor((raw + 30) / 60) * 60
end

function ns.IsSameResetDay(a, b)
    a = tonumber(a) or 0
    b = tonumber(b) or 0
    if a <= 0 or b <= 0 then return false end
    return math.abs(a - b) <= 180
end

local function GetOwnedRealCount()
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, REAL_CURRENCY_ID)
        if ok and type(info) == "table" and tonumber(info.quantity) then
            return tonumber(info.quantity) or 0
        end
    end
    if C_Item and C_Item.GetItemCount then
        local ok, cnt = pcall(C_Item.GetItemCount, REAL_ITEM_ID, true)
        if ok and tonumber(cnt) then return tonumber(cnt) or 0 end
    elseif GetItemCount then
        local ok, cnt = pcall(GetItemCount, REAL_ITEM_ID, true)
        if ok and tonumber(cnt) then return tonumber(cnt) or 0 end
    end
    return 0
end

local function MatchRaidEntry(instanceID, name)
    if instanceID and RAID_BY_MAP[instanceID] then return RAID_BY_MAP[instanceID] end
    local low = ns.Utf8Lower and ns.Utf8Lower(name or "") or string.lower(name or "")
    for _, r in ipairs(ns.LOCKOUT_RAIDS) do
        for _, pat in ipairs(r.pats or {}) do
            if low:find(pat, 1, true) then return r end
        end
    end
    return nil
end

local function MatchProfCdByRecipeName(rName)
    local low = ns.Utf8Lower and ns.Utf8Lower(rName or "") or string.lower(rName or "")
    for _, p in ipairs(ns.LOCKOUT_PROF_CDS) do
        for _, pat in ipairs(p.namePats or {}) do
            if low:find(pat, 1, true) then return p end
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

local function DetectOpenTradeSkillLine()
    if C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo then
        local ok, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if ok and type(info) == "table" and tonumber(info.professionID) then
            return tonumber(info.professionID), info.professionName
        end
    end
    if C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillLine then
        local ok, lineID, dName = pcall(C_TradeSkillUI.GetTradeSkillLine)
        if ok and tonumber(lineID) then
            return tonumber(lineID), dName
        end
    end
    return nil, nil
end

local function ScanTradeSkillCooldowns(profCds, extraCds, profScanned, now)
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

    local openLine, profName = DetectOpenTradeSkillLine()
    if openLine then
        profScanned[openLine] = now
    end

    local okIds, recipeIDs = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if not (okIds and type(recipeIDs) == "table") then return end

    local matchedMaxCd = {}
    local matchedSrc   = {}
    local matchedSeen  = {}

    for _, rid in ipairs(recipeIDs) do
        local okInf, info = pcall(C_TradeSkillUI.GetRecipeInfo, rid)
        if okInf and type(info) == "table" and info.learned then
            local matched = MatchProfCdByRecipeName(info.name)
            if matched then
                matchedSeen[matched.key] = true
            end
            if C_TradeSkillUI.GetRecipeCooldown then
                local okCd, cdSec = pcall(C_TradeSkillUI.GetRecipeCooldown, rid)
                cdSec = okCd and tonumber(cdSec) or nil
                if cdSec and cdSec >= 3600 then
                    if matched then
                        if not matchedMaxCd[matched.key] or cdSec > matchedMaxCd[matched.key] then
                            matchedMaxCd[matched.key] = cdSec
                            matchedSrc[matched.key]   = info.name
                        end
                    elseif cdSec >= 3600 then
                        extraCds[rid] = {
                            name   = info.name or ("Recipe #" .. tostring(rid)),
                            expire = now + cdSec,
                            prof   = profName or "?",
                        }
                    end
                end
            end
        end
    end

    -- Synchronize tracked trade-skill cooldowns only for the profession currently being scanned
    for _, def in ipairs(ns.LOCKOUT_PROF_CDS) do
        local isOpen = (openLine and def.line == openLine) or matchedSeen[def.key]
        if isOpen then
            profScanned[def.line] = now
            local cur = profCds[def.key]
            if cur then
                cur.scanned = true
                if (matchedMaxCd[def.key] or 0) > 0 then
                    cur.eligible = true
                    cur.expire   = now + matchedMaxCd[def.key]
                    cur.srcName  = matchedSrc[def.key]
                elseif def.usesTradeSkillCD then
                    cur.expire = 0
                end
            end
        end
    end
end

local function SyncUndermineRealsForChar(rec, dayStart, isLogout)
    local reals = type(rec.reals) == "table" and rec.reals or {}
    if not ns.IsSameResetDay(reals.dayStart, dayStart) then
        reals = { dayStart = dayStart, dungeons = {} }
    end
    reals.dayStart = dayStart
    if type(reals.dungeons) ~= "table" then reals.dungeons = {} end
    local ownedNow = GetOwnedRealCount()
    if (not isLogout) or ownedNow > 0 or (tonumber(reals.owned) or 0) == 0 then
        reals.owned = ownedNow
    end
    reals.cap   = REAL_CAP

    -- Read optional ForeverDungeonJournal tracking if loaded
    local fdj = rawget(_G, "ForeverDungeonJournal_NS")
    if type(fdj) == "table" and type(fdj.RealCount) == "function" then
        for _, d in ipairs(ns.LOCKOUT_REAL_DUNGEONS) do
            local ok, cnt, maxR = pcall(fdj.RealCount, d.fdj)
            if ok and tonumber(cnt) and tonumber(maxR) and tonumber(maxR) > 0 then
                local cur = type(reals.dungeons[d.key]) == "table" and reals.dungeons[d.key] or {}
                cur.max   = tonumber(maxR) or d.maxReals
                cur.count = math.max(tonumber(cur.count) or 0, tonumber(cnt) or 0)
                reals.dungeons[d.key] = cur
            end
        end
    end

    rec.reals = reals
end

local function IdentifyCurrentRealDungeon(bossHint)
    local instName, instanceID
    if GetInstanceInfo then
        local nm, _, _, _, _, _, _, iid = GetInstanceInfo()
        instName = ns.SafeString and ns.SafeString(nm, "") or (nm or "")
        if not (ns.IsSecretValue and ns.IsSecretValue(iid)) then
            instanceID = iid
        end
    end
    local subZone = ns.SafeString and ns.SafeString(GetSubZoneText and GetSubZoneText(), "") or (GetSubZoneText and GetSubZoneText() or "")
    local target  = ns.SafeString and ns.SafeString(UnitName and UnitName("target"), "") or ((UnitName and UnitName("target")) or "")
    local safeHint = ns.SafeString and ns.SafeString(bossHint, "") or (bossHint or "")
    local rawHay = string.format("%s %s %s %s", instName or "", subZone or "", target or "", safeHint or "")
    local hay = ns.Utf8Lower and ns.Utf8Lower(rawHay) or string.lower(rawHay)

    -- Prefer exact mapID + wing/boss disambiguation
    local candidates = {}
    for _, d in ipairs(ns.LOCKOUT_REAL_DUNGEONS) do
        if instanceID and d.mapID == instanceID then
            table.insert(candidates, d)
        end
    end
    if #candidates == 1 then
        return candidates[1]
    end
    local searchList = (#candidates > 1) and candidates or ns.LOCKOUT_REAL_DUNGEONS
    for _, d in ipairs(searchList) do
        for _, pat in ipairs(d.pats or {}) do
            if hay:find(pat, 1, true) then
                return d
            end
        end
    end
    if #candidates >= 1 then
        return candidates[1]
    end
    return nil
end

local function IsMyLootLine(chatText)
    if (ns.IsSecretValue and ns.IsSecretValue(chatText)) or type(chatText) ~= "string" or chatText == "" then return false end
    local low = ns.Utf8Lower and ns.Utf8Lower(chatText) or string.lower(chatText)
    -- Reject teammate loot lines ("<Player> receives loot", "<Игрок> получает добычу")
    local selfMarkers = {
        "you receive loot", "you receive item", "you receive currency", "you create",
        "вы получаете", "ваша добыча", "ви отримуєте", "ваша здобич",
    }
    for _, m in ipairs(selfMarkers) do
        if low:find(m, 1, true) then return true end
    end
    return false
end

function ns.RecordUndermineReal(chatText)
    if ns.IsSecretValue and ns.IsSecretValue(chatText) then
        return
    end
    if type(chatText) == "string" and not IsMyLootLine(chatText) then
        return
    end
    local qty = 1
    if type(chatText) == "string" then
        local mult = chatText:match("[xX](%d+)")
            or chatText:match("×(%d+)")
            or chatText:match("х(%d+)")
            or chatText:match("Х(%d+)")
            or chatText:match("(%d+)%s*шт")
            or chatText:match("%((%d+)%)")
        if mult and tonumber(mult) and tonumber(mult) > 0 and tonumber(mult) <= 20 then
            qty = tonumber(mult)
        end
    end
    local charKey = GetCurrentCharKey()
    if not charKey then return end
    local store = EnsureAccountStore()
    local rec = store.chars[charKey]
    if type(rec) ~= "table" then
        rec = ns.ScanCharacterLockouts("REAL_LOOT")
    end
    if type(rec) ~= "table" then return end

    local dayStart = ns.GetDailyResetStart()
    SyncUndermineRealsForChar(rec, dayStart)

    local rawTarget = UnitName and UnitName("target") or ""
    local safeTarget = ns.SafeString and ns.SafeString(rawTarget, "") or rawTarget
    local dung = IdentifyCurrentRealDungeon(safeTarget)
    if dung then
        local cur = type(rec.reals.dungeons[dung.key]) == "table" and rec.reals.dungeons[dung.key] or { count = 0, max = dung.maxReals }
        cur.max = cur.max or dung.maxReals
        cur.count = math.min(cur.max, (tonumber(cur.count) or 0) + qty)
        rec.reals.dungeons[dung.key] = cur
    end
    rec.reals.owned = math.min(REAL_CAP, math.max(GetOwnedRealCount(), (tonumber(rec.reals.owned) or 0)))
    rec.updatedAt = time and time() or 0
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
    local isLogout = (reason == "PLAYER_LOGOUT")
    local rawLvl = UnitLevel and tonumber(UnitLevel("player")) or 0
    local level = (rawLvl and rawLvl > 0) and rawLvl or (prev.level or 1)
    local faction = UnitFactionGroup and UnitFactionGroup("player") or (prev.faction or "Alliance")
    local profSummary = ns.GetPrimaryProfSummary and ns.GetPrimaryProfSummary(false, true) or (prev.profSummary or "-")

    local rec = {
        name          = name,
        realm         = realm,
        class         = (classEn and classEn ~= "" and classEn) or prev.class or "PRIEST",
        level         = level,
        faction       = faction,
        profSummary   = profSummary,
        updatedAt     = now,
        raids         = {},
        profCDs       = {},
        profScanned   = type(prev.profScanned) == "table" and prev.profScanned or {},
        extraCraftCDs = {},
        reals         = prev.reals,
        weekly        = type(prev.weekly) == "table" and prev.weekly or { active = {}, done = {} },
    }

    -- 1. Raid Lockouts (filter strictly to raids; preserve previous on PLAYER_LOGOUT teardown)
    local gotSaved = false
    if GetNumSavedInstances and GetSavedInstanceInfo then
        local numSaved = GetNumSavedInstances() or 0
        if numSaved > 0 then
            gotSaved = true
            for i = 1, numSaved do
                local rName, instID, reset, _, locked, _, _, isRaid, maxPlayers, diffName, numEncounters, encounterProgress, _, instanceID = GetSavedInstanceInfo(i)
                if locked and (tonumber(reset) or 0) > 0 and rName and (isRaid == true) then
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
                        isRaid     = true,
                    }
                end
            end
        end
    end
    if isLogout and not gotSaved and type(prev.raids) == "table" then
        for rKey, rv in pairs(prev.raids) do
            if type(rv) == "table" and (tonumber(rv.expire) or 0) > now then
                rec.raids[rKey] = rv
            end
        end
    end

    -- 2. Profession Cooldowns (preserve cached trade-skill CDs when TradeSkill UI is closed!)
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
                if PlayerHasItemAnywhere(iid) then hasAny = true break end
            end
            if not hasAny then
                local prevEntry = prevProfCDs[def.key]
                eligible = (prevEntry and prevEntry.eligible and (tonumber(prevEntry.expire) or 0) > now) and true or false
            end
        end

        local rem = 0
        local hadSecret = false
        if def.spells then
            for _, sid in ipairs(def.spells) do
                local r = GetSpellRemaining(sid)
                if r == nil then
                    hadSecret = true
                elseif r > rem then
                    rem = r
                end
            end
        end
        if def.items then
            for _, iid in ipairs(def.items) do
                local r = GetItemRemaining(iid)
                if r == nil then
                    hadSecret = true
                elseif r > rem then
                    rem = r
                end
            end
        end

        local prevEntry = prevProfCDs[def.key]
        local prevExp   = prevEntry and (tonumber(prevEntry.expire) or 0) or 0
        local isScanned = (not def.usesTradeSkillCD) or (rec.profScanned[def.line] ~= nil) or (prevEntry and prevEntry.scanned == true) or (prevExp > now)
        local expire    = 0

        if rem > 0 then
            expire = now + rem
            isScanned = true
        elseif prevExp > now then
            -- Never wipe active trade-skill or secret-masked combat CDs
            if def.usesTradeSkillCD or hadSecret then
                expire = prevExp
            else
                local spellKnown = false
                if def.spells then
                    for _, sid in ipairs(def.spells) do
                        if PlayerKnowsSpell(sid) then spellKnown = true break end
                    end
                end
                if not spellKnown then expire = prevExp end
            end
        end

        rec.profCDs[def.key] = {
            eligible = eligible and true or false,
            scanned  = isScanned and true or false,
            rank     = rank,
            expire   = expire,
            srcName  = prevEntry and prevEntry.srcName or nil,
        }
    end

    if type(prev.extraCraftCDs) == "table" then
        for rid, cd in pairs(prev.extraCraftCDs) do
            if type(cd) == "table" and (tonumber(cd.expire) or 0) > now then
                rec.extraCraftCDs[rid] = cd
            end
        end
    end
    ScanTradeSkillCooldowns(rec.profCDs, rec.extraCraftCDs, rec.profScanned, now)

    -- 3. Undermine Real Dungeons (Daily Boss Lockouts)
    SyncUndermineRealsForChar(rec, ns.GetDailyResetStart(), isLogout)

    -- 4. Weekly Quests
    local wk = rec.weekly
    if type(wk.active) ~= "table" then wk.active = {} end
    if type(wk.done) ~= "table" then wk.done = {} end
    if (tonumber(wk.resetAt) or 0) > 0 and now >= wk.resetAt then
        wk.done = {}
        wk.resetAt = 0
    end
    local secReset = ns.GetSecondsUntilWeeklyReset()
    if secReset > 0 then wk.resetAt = now + secReset end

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
        if numQ > 0 or not isLogout then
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
        if a.isCurrent ~= b.isCurrent then return a.isCurrent end
        local la = tonumber(a.data.level) or 0
        local lb = tonumber(b.data.level) or 0
        if la ~= lb then return la > lb end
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

function ns.GetRealDungeonColumns(continent)
    local cols = {}
    for _, d in ipairs(ns.LOCKOUT_REAL_DUNGEONS) do
        if not continent or d.continent == continent then
            table.insert(cols, {
                kind  = "REAL",
                key   = d.key,
                short = ns.GetLockoutLocalized(d.short),
                full  = ns.GetLockoutLocalized(d.name),
                def   = d,
            })
        end
    end
    return cols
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

    -- RAIDS view filtered by P1 / P2 / P3 / ALL
    local seen = {}
    for _, r in ipairs(ns.LOCKOUT_RAIDS) do
        if not phaseMode or phaseMode == "ALL" or r.phase == phaseMode then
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

    local dynKeys = {}
    for _, c in ipairs(chars or {}) do
        for rKey, rVal in pairs((c.data and c.data.raids) or {}) do
            if not seen[rKey] and type(rVal) == "table" and (tonumber(rVal.expire) or 0) > now then
                local matched = nil
                for _, r in ipairs(ns.LOCKOUT_RAIDS) do
                    if r.key == rKey then matched = r break end
                end
                if (not matched) or (phaseMode == "ALL") or (matched.phase == phaseMode) then
                    seen[rKey] = true
                    table.insert(dynKeys, { key = rKey, name = rVal.customName or rVal.name or rKey })
                end
            end
        end
    end
    table.sort(dynKeys, function(a, b) return tostring(a.name) < tostring(b.name) end)
    for _, dk in ipairs(dynKeys) do
        local matched = nil
        for _, r in ipairs(ns.LOCKOUT_RAIDS) do
            if r.key == dk.key then matched = r break end
        end
        local shortTxt = matched and ns.GetLockoutLocalized(matched.short) or (ns.Utf8Sub and ns.Utf8Sub(dk.name, 4) or string.sub(dk.name, 1, 4))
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
    local dayStart = ns.GetDailyResetStart()
    local st = {
        charCount      = #chars,
        activeRaids    = 0,
        readyProfs     = 0,
        cdProfs        = 0,
        weeklyDone     = 0,
        weeklyActive   = 0,
        realsToday     = 0,
        curActiveRaids = 0,
        curReadyProfs  = 0,
        curRealsOwned  = 0,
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
                elseif p.scanned ~= false then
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
        if c.isCurrent and type(d.reals) == "table" then
            st.curRealsOwned = tonumber(d.reals.owned) or 0
            if ns.IsSameResetDay(d.reals.dayStart, dayStart) then
                for _, dv in pairs(d.reals.dungeons or {}) do
                    if type(dv) == "table" then
                        st.realsToday = st.realsToday + (tonumber(dv.count) or 0)
                    end
                end
            end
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
    for _, info in pairs(rec.raids or {}) do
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
            elseif p.scanned ~= false then
                table.insert(pParts, def.short.en .. " READY")
            end
        end
    end
    if #pParts > 0 then
        table.insert(parts, "Prof CDs: " .. table.concat(pParts, ", "))
    end

    if type(rec.reals) == "table" and (tonumber(rec.reals.owned) or 0) > 0 then
        table.insert(parts, string.format("Undermine Reals: %d/%d", rec.reals.owned or 0, REAL_CAP))
    end

    local wk = rec.weekly or {}
    local wkActive = type(wk.active) == "table" and #wk.active or 0
    local wkDone = ((tonumber(wk.resetAt) or 0) <= 0 or now < wk.resetAt) and type(wk.done) == "table" and #wk.done or 0
    if wkActive > 0 or wkDone > 0 then
        table.insert(parts, string.format("Weekly quests: %d done, %d in log", wkDone, wkActive))
    end

    return table.concat(parts, " | ")
end
